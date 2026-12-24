import SwiftUI
import Testing
import HydraModel
@testable import LibraryFeature

@MainActor
struct ArtworkPreviewTests {
    private static let coverSize = CGSize(width: 98, height: 147)
    private static let iconSize = CGSize(width: 72, height: 72)
    private static let logoRatio: CGFloat = 16 / 9
    private static let heroRatio: CGFloat = 1920 / 620
    private static let heroSpace = CGSize(width: 384, height: 1_000)
    private static let pixelRounding: CGFloat = 1

    private func size(of kind: ArtworkKind, classicCover: Bool = false, in space: CGSize = coverSize) -> CGSize {
        UIHostingController(rootView: ArtworkPreview(kind: kind, url: nil, classicCover: classicCover, busy: false)).sizeThatFits(in: space)
    }

    @Test(arguments: [false, true]) func theCoverFillsItsSlot(classicCover: Bool) {
        #expect(size(of: .cover, classicCover: classicCover) == Self.coverSize)
    }

    @Test func theOtherKindsKeepTheirShapes() {
        #expect(size(of: .icon) == Self.iconSize)

        let logo = size(of: .logo)
        #expect(logo.width == Self.coverSize.width)
        #expect(abs(logo.height - Self.coverSize.width / Self.logoRatio) < Self.pixelRounding)

        let hero = size(of: .hero, in: Self.heroSpace)
        #expect(hero.width == Self.heroSpace.width)
        #expect(abs(hero.height - Self.heroSpace.width / Self.heroRatio) < Self.pixelRounding)
    }
}
