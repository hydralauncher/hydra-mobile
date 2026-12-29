import Foundation
import HydraNetwork

/// What a screen shows while it loads from the network. Android's `LoadState`.
public enum LoadState<Value> {
    case loading
    case loaded(Value)
    case failed(any Error)

    public var value: Value? {
        if case let .loaded(value) = self { value } else { nil }
    }

    public var isLoading: Bool {
        if case .loading = self { true } else { false }
    }

    public var error: (any Error)? {
        if case let .failed(error) = self { error } else { nil }
    }

    /// The item doesn't exist (404 from the API, or a repository's `NotFoundError`).
    public var isNotFound: Bool {
        guard let error else { return false }
        return error is NotFoundError || (error as? APIError)?.isNotFound == true
    }

    public var isAdultContentHidden: Bool { error?.isAdultContentHidden == true }

    public var isOffline: Bool {
        (error as? APIError)?.isOffline == true
    }

    public func map<T>(_ transform: (Value) -> T) -> LoadState<T> {
        switch self {
        case .loading: .loading
        case let .loaded(value): .loaded(transform(value))
        case let .failed(error): .failed(error)
        }
    }
}

/// Thrown by repositories when the thing asked for doesn't exist. Android's `NotFoundException`.
public struct NotFoundError: Error, Sendable, Equatable {
    public let message: String

    public init(_ message: String) {
        self.message = message
    }
}

public struct AdultContentHiddenError: Error, Sendable, Equatable {
    public init() {}
}

extension Error {
    public var isAdultContentHidden: Bool {
        self is AdultContentHiddenError || (self as? APIError)?.serverMessage == "game/adult-content-hidden"
    }
}

/// Like `try?` for optional sections of a page, but never swallows cancellation.
/// Android's `attempt { }`.
public func attempt<T>(_ body: () async throws -> T) async throws -> T? {
    do {
        return try await body()
    } catch is CancellationError {
        throw CancellationError()
    } catch {
        return nil
    }
}

/// Like `attempt`, but keeps the failure. Android's `attemptResult { }`.
public func attemptResult<T>(_ body: () async throws -> T) async throws -> Result<T, any Error> {
    do {
        return .success(try await body())
    } catch is CancellationError {
        throw CancellationError()
    } catch {
        return .failure(error)
    }
}
