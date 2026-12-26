import CoreGraphics
import Foundation
import HydraModel
import ImageIO
import UniformTypeIdentifiers

// Port of Android's `chat/ChatImages.kt`.

/// The API's image limits, mirrored so a file it would refuse never leaves the device (as on desktop).
enum ChatImageLimits {
    static let perMessage = 4
    static let stillMaxBytes: Int64 = 2 * 1024 * 1024
    static let gifMaxBytes: Int64 = 8 * 1024 * 1024
    static let messageMaxBytes: Int64 = 16 * 1024 * 1024

    /// Longest side of a still after it's scaled down for sending.
    static let maxSide = 1568
}

/// Scales `width` × `height` down so neither side passes `maxSide`.
func fitWithin(width: Int, height: Int, maxSide: Int) -> (width: Int, height: Int) {
    // Float math and round-half-up, as Kotlin's `Float.roundToInt()`.
    let scale = min(min(Float(maxSide) / Float(width), Float(maxSide) / Float(height)), 1)
    return (max(1, Int((Float(width) * scale).rounded())), max(1, Int((Float(height) * scale).rounded())))
}

/// Kotlin's `ChatImageException`: why a picked image can't be sent.
struct ChatImageFailure: Error, Sendable, Equatable {
    let error: ChatImageError

    init(_ error: ChatImageError) {
        self.error = error
    }
}

/// Turns a picked image into one ready to send.
protocol ChatImagePreparer: Sendable {
    /// Throws `ChatImageFailure` when the image can't be sent.
    func prepare(uri: String) async throws -> ChatDraftImage

    /// Deletes the prepared copy of an image that won't be sent.
    func discard(image: ChatDraftImage)

    /// Deletes every prepared copy, on sign-out.
    func clear()
}

extension ChatImagePreparer {
    /// Adds the images at `uris` to a composer already holding `held`: up to four per message, and
    /// 16 MB together. The pick says why any were left out, the first reason first.
    func pick(uris: [String], held: [ChatDraftImage]) async throws -> ChatImagePick {
        let room = max(ChatImageLimits.perMessage - held.count, 0)
        var error: ChatImageError? = uris.count > room ? .tooMany : nil
        var total = held.reduce(Int64(0)) { $0 + $1.bytes }
        var added: [ChatDraftImage] = []
        for uri in uris.prefix(room) {
            let image: ChatDraftImage
            do {
                image = try await prepare(uri: uri)
            } catch let failure as ChatImageFailure {
                error = error ?? failure.error
                continue
            }
            if total + image.bytes > ChatImageLimits.messageMaxBytes {
                discard(image: image)
                error = error ?? .tooLarge
                continue
            }
            total += image.bytes
            added.append(image)
        }
        return ChatImagePick(images: added, error: error)
    }
}

/// Prepares images like desktop: a still is redrawn upright as a JPEG, at most 1568px on its longest
/// side and 2 MB, which also drops its metadata, location included. A GIF goes as it is, so it stays
/// animated, up to 8 MB. Copies go to the app's caches until they're sent.
///
/// Android's `AndroidChatImagePreparer`, on ImageIO and CoreGraphics: `uri` is a file URL or path
/// (what the photo picker hands over), typed by its extension the way Android's content resolver
/// types a file, or by its contents when it has none.
final class ImageIOChatImagePreparer: ChatImagePreparer {
    static let gif = "image/gif"
    static let jpeg = "image/jpeg"
    /// The chat's background, under transparent pixels: JPEG has no alpha.
    static let stillBackground: (red: CGFloat, green: CGFloat, blue: CGFloat) = (0x12 / 255.0, 0x12 / 255.0, 0x12 / 255.0)
    static let jpegQualities = [85, 75, 65, 50]

    private let directory: URL
    private let stillMaxBytes: Int64

    /// `stillMaxBytes` is the API's limit.
    init(
        directory: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appending(path: "chat-images", directoryHint: .isDirectory),
        stillMaxBytes: Int64 = ChatImageLimits.stillMaxBytes
    ) {
        self.directory = directory
        self.stillMaxBytes = stillMaxBytes
    }

    func prepare(uri: String) async throws -> ChatDraftImage {
        try Task.checkCancellation()
        guard let source = Self.fileURL(uri), let type = Self.contentType(of: source), type.conforms(to: .image) else {
            throw ChatImageFailure(.unsupported)
        }
        do {
            return try type.conforms(to: .gif) ? prepareGif(source) : prepareStill(source)
        } catch let failure as ChatImageFailure {
            throw failure
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw ChatImageFailure(.unreadable)
        }
    }

    func discard(image: ChatDraftImage) {
        try? FileManager.default.removeItem(atPath: image.path)
    }

    func clear() {
        try? FileManager.default.removeItem(at: directory)
    }

    private func prepareGif(_ source: URL) throws -> ChatDraftImage {
        guard let bytes = try Self.readAtMost(source, limit: ChatImageLimits.gifMaxBytes) else {
            throw ChatImageFailure(.gifTooLarge)
        }
        guard let image = CGImageSourceCreateWithData(bytes as CFData, nil),
              let size = Self.pixelSize(image), size.width > 0, size.height > 0
        else { throw ChatImageFailure(.unreadable) }
        return try save(bytes, contentType: Self.gif, extension: "gif", width: size.width, height: size.height)
    }

    private func prepareStill(_ source: URL) throws -> ChatDraftImage {
        guard let image = CGImageSourceCreateWithURL(source as CFURL, nil), CGImageSourceGetCount(image) > 0 else {
            throw ChatImageFailure(.unreadable)
        }
        let decoded = try decodeUpright(image)
        let (width, height) = fitWithin(width: decoded.width, height: decoded.height, maxSide: ChatImageLimits.maxSide)
        guard let canvas = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { throw ChatImageFailure(.unreadable) }
        // JPEG has no alpha: transparent pixels land on the chat's background.
        let background = Self.stillBackground
        canvas.setFillColor(red: background.red, green: background.green, blue: background.blue, alpha: 1)
        canvas.fill(CGRect(x: 0, y: 0, width: width, height: height))
        canvas.interpolationQuality = .high
        canvas.draw(decoded, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let redrawn = canvas.makeImage() else { throw ChatImageFailure(.unreadable) }
        for quality in Self.jpegQualities {
            let bytes = try Self.jpegData(redrawn, quality: quality)
            if Int64(bytes.count) <= stillMaxBytes {
                return try save(bytes, contentType: Self.jpeg, extension: "jpg", width: width, height: height)
            }
        }
        throw ChatImageFailure(.tooLarge)
    }

    /// Decodes at most about twice the size it's sent at, turned the way the camera held it (every
    /// EXIF orientation, as Android's `ImageDecoder` applies them).
    private func decodeUpright(_ image: CGImageSource) throws -> CGImage {
        guard let size = Self.pixelSize(image), size.width > 0, size.height > 0 else { throw ChatImageFailure(.unreadable) }
        let properties = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any]
        let orientation = (properties?[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        // Orientations 5–8 turn the picture a quarter, swapping its sides.
        let (uprightWidth, uprightHeight) = (5...8).contains(orientation) ? (size.height, size.width) : (size.width, size.height)
        let sample = Self.sampleSize(width: uprightWidth, height: uprightHeight)
        let longest = max(Self.divideRoundingUp(uprightWidth, sample), Self.divideRoundingUp(uprightHeight, sample))
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: longest,
        ]
        guard let decoded = CGImageSourceCreateThumbnailAtIndex(image, 0, options as CFDictionary) else {
            throw ChatImageFailure(.unreadable)
        }
        return decoded
    }

    private func save(_ bytes: Data, contentType: String, extension fileExtension: String, width: Int, height: Int) throws -> ChatDraftImage {
        let id = UUID().uuidString.lowercased()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appending(path: "\(id).\(fileExtension)", directoryHint: .notDirectory)
        try bytes.write(to: file)
        return ChatDraftImage(id: id, path: file.path, contentType: contentType, width: width, height: height, bytes: Int64(bytes.count))
    }

    static func sampleSize(width: Int, height: Int) -> Int {
        var sample = 1
        while max(width, height) / (sample * 2) >= ChatImageLimits.maxSide { sample *= 2 }
        return sample
    }

    private static func divideRoundingUp(_ value: Int, _ divisor: Int) -> Int {
        (value + divisor - 1) / divisor
    }

    private static func pixelSize(_ image: CGImageSource) -> (width: Int, height: Int)? {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any],
              let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue
        else { return nil }
        return (width, height)
    }

    private static func jpegData(_ image: CGImage, quality: Int) throws -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw ChatImageFailure(.unreadable)
        }
        // No properties but the quality: nothing of the original's metadata goes along.
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: Double(quality) / 100] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw ChatImageFailure(.unreadable) }
        return data as Data
    }

    /// A `file:` URL or a plain path; anything else isn't a picked file.
    static func fileURL(_ uri: String) -> URL? {
        if let url = URL(string: uri), let scheme = url.scheme {
            return scheme == "file" ? url : nil
        }
        return uri.isEmpty ? nil : URL(fileURLWithPath: uri)
    }

    /// The file's type from its extension, or from its contents when it has none.
    static func contentType(of file: URL) -> UTType? {
        if !file.pathExtension.isEmpty { return UTType(filenameExtension: file.pathExtension) }
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil), let identifier = CGImageSourceGetType(source) else {
            return nil
        }
        return UTType(identifier as String)
    }

    /// The whole file, or nil once it passes `limit` bytes.
    static func readAtMost(_ file: URL, limit: Int64) throws -> Data? {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var out = Data()
        while true {
            guard let chunk = try handle.read(upToCount: 64 * 1024), !chunk.isEmpty else { return out }
            out.append(chunk)
            if Int64(out.count) > limit { return nil }
        }
    }
}
