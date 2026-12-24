import CoreGraphics
import SwiftUI
import Testing
@testable import HydraDesign

@Suite struct AdaptiveLayoutTests {
    @Test func columnsMatchGridCellsAdaptive() {
        #expect(AdaptiveLayout.columnCount(available: 370, minWidth: 136, spacing: 12) == 2)
        #expect(AdaptiveLayout.adaptiveColumnWidth(available: 370, minWidth: 136, spacing: 12) == 179)
        #expect(AdaptiveLayout.columnCount(available: 1148, minWidth: 136, spacing: 12) == 7)
        #expect(abs(AdaptiveLayout.adaptiveColumnWidth(available: 1148, minWidth: 136, spacing: 12) - 153.714) < 0.001)
    }

    @Test func alwaysAtLeastOneColumn() {
        #expect(AdaptiveLayout.columnCount(available: 80, minWidth: 136, spacing: 12) == 1)
        #expect(AdaptiveLayout.adaptiveColumnWidth(available: 80, minWidth: 136, spacing: 12) == 80)
    }

    @Test func rowItemsPeekOnPhonesAndFillOnWideWindows() {
        #expect(AdaptiveLayout.rowItemWidth(rowWidth: 402, compactWidth: 118, minWidth: 136, edgePadding: 16, spacing: 12) == 118)
        let wide = AdaptiveLayout.rowItemWidth(rowWidth: 1180, compactWidth: 118, minWidth: 136, edgePadding: 16, spacing: 12)
        #expect(abs(wide - AdaptiveLayout.adaptiveColumnWidth(available: 1148, minWidth: 136, spacing: 12)) < 0.001)
        #expect(AdaptiveLayout.rowItemWidth(rowWidth: 600, compactWidth: 118, minWidth: 136, edgePadding: 16, spacing: 12) != 118)
    }
}

@Suite struct HeroScrollTests {
    @Test func slidUnderFollowsTheScroll() {
        let bar = HeroBarState(scrolled: 0, barBottom: 0)
        #expect(bar.slidUnder(top: 100, length: 20) == 0)
        #expect(HeroBarState(scrolled: 110).slidUnder(top: 100, length: 20) == 0.5)
        #expect(HeroBarState(scrolled: 500).slidUnder(top: 100, length: 20) == 1)
    }

    @Test func barBottomMovesTheThreshold() {
        // The hero runs under a 100 pt bar: a heading 300 down reaches it after 200 of scroll.
        #expect(HeroBarState(scrolled: 200, barBottom: 100).title(top: 300) == 0)
        #expect(HeroBarState(scrolled: 212, barBottom: 100).title(top: 300) == 0.5)
    }

    @Test func fillCompletesAsTheHeroBottomReachesTheBar() {
        #expect(HeroBarState(scrolled: 352).fill(heroHeight: 400) == 0)
        #expect(HeroBarState(scrolled: 376).fill(heroHeight: 400) == 0.5)
        #expect(HeroBarState(scrolled: 400).fill(heroHeight: 400) == 1)
    }

    @Test func fadePinsAndCoversTheArtwork() {
        let rest = HeroScrollMath.effect(scrolled: 0, height: 300, fadeDistance: 200, parallax: 1)
        #expect(rest.shift == 0 && rest.fade == 0)
        let half = HeroScrollMath.effect(scrolled: 100, height: 300, fadeDistance: 200, parallax: 1)
        #expect(half.shift == 100 && half.fade == 0.5)
        let parallax = HeroScrollMath.effect(scrolled: 100, height: 300, fadeDistance: 200, parallax: 0.5)
        #expect(parallax.shift == 50)
        // Past its own height the artwork is gone; overscroll at the top doesn't move it.
        let past = HeroScrollMath.effect(scrolled: 900, height: 300, fadeDistance: 200, parallax: 1)
        #expect(past.shift == 300 && past.fade == 1)
        let bounce = HeroScrollMath.effect(scrolled: -40, height: 300, fadeDistance: 200, parallax: 1)
        #expect(bounce.shift == 0 && bounce.fade == 0)
    }

    @Test func stretchCoversWhatAPullUncovers() {
        // Pulled 70 down, a 280 hero zoomed from its bottom edge reaches 70 above its own top: 350.
        #expect(280 * HeroScrollMath.stretch(pull: HeroBarState(scrolled: -70).pull, height: 280) == 350)
        // At rest, scrolled up or not measured yet, it keeps its size.
        #expect(HeroScrollMath.stretch(pull: HeroBarState(scrolled: 0).pull, height: 280) == 1)
        #expect(HeroScrollMath.stretch(pull: HeroBarState(scrolled: 120).pull, height: 280) == 1)
        #expect(HeroScrollMath.stretch(pull: 70, height: 0) == 1)
    }

    @Test func pulledFollowsOnlyAPullDown() {
        #expect(HeroBarState(scrolled: 0).pulled == 0)
        #expect(HeroBarState(scrolled: 60).pulled == 0)
        #expect(HeroBarState(scrolled: -HeroBarState.pullFadeDistance / 2).pulled == 0.5)
        #expect(HeroBarState(scrolled: -300).pulled == 1)
    }
}

@Suite struct SideBySideOrStackedTests {
    @Test func shareSplitsTheWidthAfterGaps() {
        #expect(SideBySideOrStackedMath.share(available: 370, count: 2, spacing: 10) == 180)
        #expect(SideBySideOrStackedMath.share(available: 370, count: 0, spacing: 10) == 370)
    }

    @Test func sideBySideOnlyWhenEveryChildFits() {
        #expect(SideBySideOrStackedMath.fitsSideBySide(idealWidths: [150, 180], available: 370, spacing: 10))
        #expect(!SideBySideOrStackedMath.fitsSideBySide(idealWidths: [150, 181], available: 370, spacing: 10))
    }
}

@Suite struct TabsTests {
    @Test func segmentTitlesCarryTheCount() {
        #expect(HydraTab("All").segmentTitle == "All")
        #expect(HydraTab("Unlocked", count: 12).segmentTitle == "Unlocked 12")
        #expect(HydraTab("Unlocked", count: 12).spokenLabel == "Unlocked 12")
        #expect(HydraTab("Newest", accessibilityLabel: "Newest, tap for oldest").spokenLabel == "Newest, tap for oldest")
    }

    @Test func segmentedOnlyWithoutIconsOrScrolling() {
        let plain = [HydraTab("All"), HydraTab("Unread", count: 3)]
        #expect(HydraTabRowLayout.prefersSegmented(plain, scrollable: false))
        #expect(!HydraTabRowLayout.prefersSegmented(plain, scrollable: true))
        #expect(!HydraTabRowLayout.prefersSegmented([HydraTab("Newest", systemImage: "arrow.down")], scrollable: false))
        #expect(!HydraTabRowLayout.prefersSegmented([], scrollable: false))
    }

    /// Android's tab labels grow with the font scale; the segmented control's titles don't, so
    /// larger text gets the capsules.
    @Test func segmentedOnlyUpToTheLargestStandardTextSize() {
        let plain = [HydraTab("Friends"), HydraTab("Global")]
        #expect(HydraTabRowLayout.prefersSegmented(plain, scrollable: false, typeSize: .xSmall))
        #expect(HydraTabRowLayout.prefersSegmented(plain, scrollable: false, typeSize: .large))
        #expect(HydraTabRowLayout.prefersSegmented(plain, scrollable: false, typeSize: .xxxLarge))
        #expect(!HydraTabRowLayout.prefersSegmented(plain, scrollable: false, typeSize: .accessibility1))
        #expect(!HydraTabRowLayout.prefersSegmented(plain, scrollable: false, typeSize: .accessibility5))
        #expect(!HydraTabRowLayout.prefersSegmented([HydraTab("Newest", systemImage: "arrow.down")], scrollable: false, typeSize: .large))
    }
}

@Suite struct FullscreenViewerTests {
    @Test func backdropFadesToThirtyPercent() {
        #expect(FullscreenViewerMath.backdropOpacity(dismissDrag: 0, dismissDistance: 100) == 1)
        #expect(abs(FullscreenViewerMath.backdropOpacity(dismissDrag: 125, dismissDistance: 100) - 0.5) < 1e-9)
        #expect(abs(FullscreenViewerMath.backdropOpacity(dismissDrag: -1000, dismissDistance: 100) - 0.3) < 1e-9)
    }

    @Test func doubleTapZoomsTowardsThePoint() {
        let size = CGSize(width: 400, height: 800)
        #expect(FullscreenViewerMath.zoomOffset(towards: CGPoint(x: 200, y: 400), in: size, scale: 2.5) == .zero)
        #expect(FullscreenViewerMath.zoomOffset(towards: CGPoint(x: 100, y: 400), in: size, scale: 2.5) == CGSize(width: 150, height: 0))
    }

    @Test func panStopsAtTheEdges() {
        let size = CGSize(width: 400, height: 800)
        #expect(FullscreenViewerMath.clampedOffset(CGSize(width: 1000, height: -1000), size: size, scale: 2) == CGSize(width: 200, height: -400))
        #expect(FullscreenViewerMath.clampedOffset(CGSize(width: 50, height: 50), size: size, scale: 1) == .zero)
    }
    @Test func atOneTimesOnlyAVerticalDragIsTheViewersSoSidewaysPages() {
        #expect(FullscreenViewerMath.panBegins(zoomed: false, dx: 2, dy: 30))
        #expect(!FullscreenViewerMath.panBegins(zoomed: false, dx: -30, dy: 2))
        #expect(!FullscreenViewerMath.panBegins(zoomed: false, dx: 10, dy: 10))
        #expect(FullscreenViewerMath.panBegins(zoomed: true, dx: -30, dy: 2))
    }

    @Test func anEdgeSwipeClosesPastHalfwayOrWithSpeedAndNotWhenTakenBack() {
        #expect(FullscreenViewerMath.edgeSwipeCloses(distance: 210, velocity: 0, width: 400))
        #expect(!FullscreenViewerMath.edgeSwipeCloses(distance: 190, velocity: 0, width: 400))
        #expect(FullscreenViewerMath.edgeSwipeCloses(distance: 60, velocity: 800, width: 400))
        #expect(!FullscreenViewerMath.edgeSwipeCloses(distance: 300, velocity: -800, width: 400))
    }

    @Test func aFlickDismissesBeforeTheDistance() {
        #expect(!FullscreenViewerMath.dismisses(drag: 40, projected: 60, dismissDistance: 110))
        #expect(FullscreenViewerMath.dismisses(drag: 120, projected: 120, dismissDistance: 110))
        #expect(FullscreenViewerMath.dismisses(drag: -40, projected: -300, dismissDistance: 110))
        let flick = FullscreenViewerMath.projectedEnd(translation: CGSize(width: 0, height: 40), velocity: CGSize(width: 0, height: 1000))
        #expect(abs(flick.height - 539) < 1)
        #expect(abs(FullscreenViewerMath.projectionSeconds - 0.499) < 0.001)
        #expect(FullscreenViewerMath.projectedEnd(translation: CGSize(width: 5, height: 40), velocity: .zero) == CGSize(width: 5, height: 40))
    }
}

@Suite struct MotionTests {
    @Test func easeOutMatchesCSS() {
        #expect(CubicBezierEasing.easeOut(0) == 0)
        #expect(CubicBezierEasing.easeOut(1) == 1)
        #expect(abs(CubicBezierEasing.easeOut(0.5) - 0.68464) < 1e-4)
        #expect(abs(CubicBezierEasing.easeOut(0.25) - 0.37814) < 1e-4)
    }

    @Test func linearCurveIsIdentity() {
        let linear = CubicBezierEasing(0, 0, 1, 1)
        for x in stride(from: 0.0, through: 1.0, by: 0.1) {
            #expect(abs(linear(x) - x) < 1e-5)
        }
    }

    @Test func reduceMotionDropsTheAnimation() {
        #expect(HydraMotion.animation(.default, reduceMotion: true) == nil)
        #expect(HydraMotion.animation(.default, reduceMotion: false) != nil)
    }
}

/// Deterministic generator so a burst can be checked.
private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state
    }
}

@Suite struct LikeBurstTests {
    @Test func rollsEightRaysWithinAndroidsRanges() {
        var generator = SeededGenerator(state: 7)
        let particles = LikeBurst.roll(using: &generator)
        #expect(particles.count == 8)
        for (index, particle) in particles.enumerated() {
            let reach = (particle.x * particle.x + particle.y * particle.y).squareRoot()
            #expect(reach >= 0.68 - 1e-9 && reach < 1.18)
            var angle = atan2(particle.y, particle.x) * 180 / .pi
            if angle < -30 { angle += 360 }
            #expect(abs(angle - Double(index) * 45) <= 16 + 1e-9)
            #expect(particle.delay >= 0 && particle.delay < 70)
            #expect(particle.duration >= 468 && particle.duration < 732)
            #expect(particle.endScale >= 0.35 && particle.endScale < 0.75)
            #expect(particle.size >= 0.6 && particle.size < 1.4)
        }
        #expect(LikeBurst.duration * 1000 >= particles.map { $0.delay + $0.duration }.max()!)
    }

    @Test func thePopEasesOnAndroidsOvershootingCurve() {
        // PopEasing, cubic-bezier(0.34, 1.96, 0.64, 1): about 1.235 at the curve's midpoint, so
        // each segment of the pop springs past its target before settling on it.
        #expect(LikeBurst.popScale == 0.82 && LikeBurst.popDuration == 0.35)
        #expect(HydraMotion.popCurve.value(at: 0) == 0)
        #expect(abs(HydraMotion.popCurve.value(at: 1) - 1) < 1e-9)
        #expect(HydraMotion.popCurve.value(at: 0.4925) > 1.2)
    }

    @Test func dotsPopInThenFlyOutAndFade() {
        let dot = LikeBurst.Particle(x: 1, y: 0, delay: 10, duration: 100, endScale: 0.5, size: 1)
        #expect(LikeBurst.frame(of: dot, elapsedMillis: 10) == nil)
        #expect(LikeBurst.frame(of: dot, elapsedMillis: 110) == nil)
        let popped = LikeBurst.frame(of: dot, elapsedMillis: 29.999)!
        #expect(popped.alpha > 0.99 && abs(popped.reach - 0.25) < 0.01 && popped.scale > 0.99)
        let late = LikeBurst.frame(of: dot, elapsedMillis: 109.9)!
        #expect(late.alpha < 0.01 && late.reach > 0.99 && abs(late.scale - 0.5) < 0.01)
    }
}

@Suite struct ColorMathTests {
    @Test func relativeLuminance() {
        #expect(ColorMath.relativeLuminance(red: 1, green: 1, blue: 1) == 1)
        #expect(ColorMath.relativeLuminance(red: 0, green: 0, blue: 0) == 0)
        // sRGB mid grey is about 21% luminance.
        #expect(abs(ColorMath.relativeLuminance(red: 0.5, green: 0.5, blue: 0.5) - 0.214) < 0.001)
    }

    @Test func monogramInkFollowsTheBackground() {
        #expect(ColorMath.prefersDarkContent(on: HydraColors.muted))
        #expect(ColorMath.prefersDarkContent(on: Color(hex: 0xE9E2C8)))
        #expect(!ColorMath.prefersDarkContent(on: HydraColors.brandBlue))
        #expect(!ColorMath.prefersDarkContent(on: Color(hex: 0x8A4B2A)))
    }

    @MainActor @Test func avatarMonogram() {
        #expect(Avatar.monogram(for: "marrow") == "M")
        #expect(Avatar.monogram(for: "élan") == "É")
        #expect(Avatar.monogram(for: "") == "?")
    }
}

@Suite struct IconButtonMetricsTests {
    @Test func neverBelowTheTouchTarget() {
        for size in ControlSize.allCases {
            #expect(44 * HydraIconButtonMetrics.scale(for: size) >= 44)
        }
        #expect(44 * HydraIconButtonMetrics.scale(for: .large) == 48)
        #expect(HydraIconButtonMetrics.imageScale(for: .small) == .small)
    }
}
