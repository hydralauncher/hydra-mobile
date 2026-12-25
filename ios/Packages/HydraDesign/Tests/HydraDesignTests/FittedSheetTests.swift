import SwiftUI
import Testing
@testable import HydraDesign

@Suite struct FittedSheetTests {
    @Test func waitsForTheContentToBeMeasured() {
        #expect(FittedSheetParts(header: 96, content: nil, footer: 80).height == nil)
    }

    @Test func heightIsHeaderContentAndFooterRoundedUp() {
        #expect(FittedSheetParts(header: 96.4, content: 300.2, footer: 80).height == 477)
    }

    @Test func anEmptyBodyStillFitsTheHeader() {
        #expect(FittedSheetParts(header: 132, content: 0, footer: 0).height == 132)
    }

    @Test func aCappedBodyStopsGrowingAndScrolls() {
        #expect(FittedSheetParts(maxContent: 480, header: 92, content: 900, footer: 0).height == 572)
        #expect(FittedSheetParts(maxContent: 480, header: 92, content: 160, footer: 0).height == 252)
    }

    @Test func shortContentStillGetsTheMinimumHeight() {
        #expect(FittedSheetParts(minHeight: 440, header: 96, content: 80).height == 440)
        #expect(FittedSheetParts(minHeight: 440, header: 96, content: 600).height == 696)
        #expect(FittedSheetParts(minHeight: 440, header: 96, content: nil).height == nil)
    }
}
