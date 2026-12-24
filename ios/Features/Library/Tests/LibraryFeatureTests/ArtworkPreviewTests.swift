import SwiftUI
import Testing
import HydraModel
@testable import LibraryFeature

@MainActor
struct ArtworkPreviewTests {
    private func size(of kind: ArtworkKind, classicCover: Bool = false, in space: CGSize = ArtworkPreview.slot) -> CGSize {
        UIHostingController(rootView: ArtworkPreview(kind: kind, url: nil, classicCover: classicCover, busy: false)).sizeThatFits(in: space)
    }

    @Test(arguments: [false, true]) func theCoverFillsItsSlot(classicCover: Bool) {
        #expect(size(of: .cover, classicCover: classicCover) == CGSize(width: 98, height: 147))
    }

    @Test func theOtherKindsKeepTheirShapes() {
        #expect(size(of: .icon) == CGSize(width: 72, height: 72))
        #expect(abs(size(of: .logo).height - 98 * 9 / 16) < 1)
        let hero = size(of: .hero, in: CGSize(width: 384, height: 1_000))
        #expect(hero.width == 384)
        #expect(abs(hero.height - 124) < 1)
    }
}
