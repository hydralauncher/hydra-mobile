import Testing
import UIKit
import HydraDesign
@testable import HydraUI

@MainActor
struct ClassicCoverTests {
    private static let first = "https://covers.invalid/first.png"
    private static let second = "https://covers.invalid/second.png"

    private func loaded(_ url: String) throws -> ClassicsCover.Loaded {
        ClassicsCover.Loaded(request: try #require(RemoteImageRequest(url)), image: UIImage())
    }

    @Test func aCoverShowsTheImageItLoaded() throws {
        let loaded = try loaded(Self.first)
        #expect(ClassicsCover.image(for: Self.first, loaded: loaded) === loaded.image)
    }

    @Test func aReusedCoverNeverShowsThePreviousGame() throws {
        let loaded = try loaded(Self.first)
        #expect(ClassicsCover.image(for: Self.second, loaded: loaded) == nil)
        #expect(ClassicsCover.image(for: "", loaded: loaded) == nil)
    }

    @Test func aCoverAlreadyInMemoryShowsAtOnce() throws {
        let url = "https://covers.invalid/\(#function).png"
        let cached = try loaded(url)
        RemoteImageLoader.shared.memory.insert(cached.image, forKey: cached.request.memoryKey)
        #expect(ClassicsCover.image(for: url, loaded: try loaded(Self.first)) === cached.image)
    }
}
