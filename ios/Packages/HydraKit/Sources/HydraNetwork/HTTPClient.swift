import Foundation
import HydraShared

/// The session's access token, read by `HTTPClient` for requests to the Hydra API.
/// Mirrors Android's `AuthTokenSource`.
public protocol AuthTokenProvider: Sendable {
    /// The current access token, refreshed first once it's past its expiry; nil when signed out.
    func accessToken() async -> String?
    /// The API rejected `rejected` with 401: a newer token to retry with, or nil to give up.
    func refreshAfterRejection(_ rejected: String) async -> String?
}

/// One request. `path` is relative to `baseURL` (the API base when nil) and has no leading slash,
/// exactly like the Retrofit annotations on Android: `"catalogue/hot"`, `"games/\(shop)/\(id)/stats"`.
public struct HTTPRequest: Sendable {
    public enum Method: String, Sendable {
        case get = "GET", post = "POST", put = "PUT", patch = "PATCH", delete = "DELETE"
    }

    public var method: Method
    public var path: String
    public var query: [URLQueryItem]
    public var body: Data?
    public var headers: [String: String]
    /// Another host (Steam store, steam250). Requests there are never signed.
    public var baseURL: URL?

    public init(
        _ method: Method = .get,
        _ path: String,
        query: [URLQueryItem] = [],
        body: Data? = nil,
        headers: [String: String] = [:],
        baseURL: URL? = nil
    ) {
        self.method = method
        self.path = path
        self.query = query
        self.body = body
        self.headers = headers
        self.baseURL = baseURL
    }

    /// A request with a JSON body encoded by `HydraJSON`.
    public static func json(
        _ method: Method,
        _ path: String,
        body: some Encodable,
        query: [URLQueryItem] = []
    ) throws -> HTTPRequest {
        let data: Data
        do {
            data = try HydraJSON.encoder().encode(body)
        } catch {
            throw APIError.invalidRequest("Couldn't encode body for \(path): \(error)")
        }
        return HTTPRequest(method, path, query: query, body: data, headers: ["Content-Type": "application/json"])
    }
}

extension URLQueryItem {
    /// Query item that drops itself when `value` is nil: `.q("cursor", cursor)`.
    public static func q(_ name: String, _ value: (any CustomStringConvertible)?) -> URLQueryItem? {
        value.map { URLQueryItem(name: name, value: $0.description) }
    }
}

extension Array where Element == URLQueryItem {
    /// Builds a query from optional items, dropping nils: `.query(.q("take", 12), .q("skip", skip))`.
    public static func query(_ items: URLQueryItem?...) -> [URLQueryItem] {
        items.compactMap { $0 }
    }
}

/// Sends requests with async/await. Signs requests to the API host with the session's Bearer
/// token and, on a 401 to a signed request, refreshes once and retries, like Android's
/// `HydraAuthInterceptor`. Routes where sign-in is optional quietly go out unsigned when signed out.
public final class HTTPClient: Sendable {
    public let environment: HydraEnvironment
    private let session: URLSession
    private let tokens: (any AuthTokenProvider)?

    /// `tokens` is nil for the client the session manager itself uses, so refreshing can't recurse.
    /// Android's OkHttp setup: 20 s read timeout (URLSession has no separate connect timeout; the
    /// request timeout covers both) and the app's User-Agent on every call.
    public static let defaultSession: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 20
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
        configuration.httpAdditionalHeaders = ["User-Agent": "Hydra Mobile/\(version) (iOS)"]
        return URLSession(configuration: configuration)
    }()

    public init(environment: HydraEnvironment, session: URLSession = HTTPClient.defaultSession, tokens: (any AuthTokenProvider)? = nil) {
        self.environment = environment
        self.session = session
        self.tokens = tokens
    }

    /// Sends the request and returns the raw body; throws `APIError` for non-2xx answers.
    @discardableResult
    public func send(_ request: HTTPRequest) async throws -> Data {
        try await exchange(request).data
    }

    /// Like `send`, but also returns the 2xx status, for endpoints whose meaning depends on it
    /// (Retrofit's `Response<T>`, e.g. chat images: 201 stored vs 202 pending).
    public func exchange(_ request: HTTPRequest) async throws -> (data: Data, status: Int) {
        var urlRequest = try makeURLRequest(request)
        let signable = request.baseURL == nil && urlRequest.value(forHTTPHeaderField: "Authorization") == nil
        var token: String?
        if signable, let tokens, let current = await tokens.accessToken() {
            token = current
            urlRequest.setValue("Bearer \(current)", forHTTPHeaderField: "Authorization")
        }
        var (data, response) = try await perform(urlRequest)
        if response.statusCode == 401, let token, let tokens, let fresh = await tokens.refreshAfterRejection(token) {
            urlRequest.setValue("Bearer \(fresh)", forHTTPHeaderField: "Authorization")
            (data, response) = try await perform(urlRequest)
        }
        guard (200..<300).contains(response.statusCode) else {
            throw APIError.http(status: response.statusCode, body: data, headers: Self.headers(of: response))
        }
        return (data, response.statusCode)
    }

    /// Sends and decodes the body as `T`.
    public func decode<T: Decodable>(_ request: HTTPRequest, as type: T.Type = T.self) async throws -> T {
        let data = try await send(request)
        do {
            return try HydraJSON.decoder().decode(T.self, from: data)
        } catch {
            throw APIError.decoding("\(request.method.rawValue) \(request.path): \(error)")
        }
    }

    /// For endpoints that may answer with an empty body, `null` or 204 (Retrofit's `Dto?`).
    public func decodeIfPresent<T: Decodable>(_ request: HTTPRequest, as type: T.Type = T.self) async throws -> T? {
        let data = try await send(request)
        if data.isEmpty || data == Data("null".utf8) { return nil }
        do {
            return try HydraJSON.decoder().decode(T.self, from: data)
        } catch {
            throw APIError.decoding("\(request.method.rawValue) \(request.path): \(error)")
        }
    }

    /// The body as text, for HTML scraping (steam250).
    public func text(_ request: HTTPRequest) async throws -> String {
        String(decoding: try await send(request), as: UTF8.self)
    }

    private func makeURLRequest(_ request: HTTPRequest) throws -> URLRequest {
        let base = request.baseURL ?? environment.apiURL
        guard let resolved = URL(string: request.path, relativeTo: base),
              var components = URLComponents(url: resolved, resolvingAgainstBaseURL: true)
        else { throw APIError.invalidRequest("Bad path \(request.path)") }
        if !request.query.isEmpty {
            components.queryItems = (components.queryItems ?? []) + request.query
            // `+` is legal in a query but servers read it as a space; encode it like OkHttp does.
            components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        }
        guard let url = components.url else { throw APIError.invalidRequest("Bad query for \(request.path)") }
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = request.method.rawValue
        urlRequest.httpBody = request.body
        urlRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        if url.host() == environment.apiURL.host() {
            urlRequest.setValue("1", forHTTPHeaderField: "Hydra-Adult-Filter")
        }
        for (name, value) in request.headers {
            urlRequest.setValue(value, forHTTPHeaderField: name)
        }
        return urlRequest
    }

    private static func headers(of response: HTTPURLResponse) -> [String: String] {
        var headers: [String: String] = [:]
        for (name, value) in response.allHeaderFields {
            if let name = name as? String, let value = value as? String { headers[name] = value }
        }
        return headers
    }

    private func perform(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw APIError.transport(code: URLError.badServerResponse.rawValue) }
            return (data, http)
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            if error.isConnectivityFailure { throw APIError.offline }
            throw APIError.transport(code: error.code.rawValue)
        }
    }
}
