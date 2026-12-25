import Testing
import UIKit
@testable import SearchFeature

@MainActor
struct InteractivePopTests {
    private final class Arrivals {
        var count = 0
    }

    private func observer(_ arrivals: Arrivals) -> InteractivePopObserver.Controller {
        let controller = InteractivePopObserver.Controller()
        controller.onArrive = { arrivals.count += 1 }
        return controller
    }

    private func show(_ controller: UIViewController) {
        controller.beginAppearanceTransition(true, animated: true)
        controller.endAppearanceTransition()
    }

    private func hide(_ controller: UIViewController) {
        controller.beginAppearanceTransition(false, animated: true)
        controller.endAppearanceTransition()
    }

    @Test func arrivesOnlyWhenTheSlideEnds() {
        let arrivals = Arrivals()
        let controller = observer(arrivals)
        controller.beginAppearanceTransition(true, animated: true)
        #expect(arrivals.count == 0)
        controller.endAppearanceTransition()
        #expect(arrivals.count == 1)
    }

    @Test func aCancelledBackSwipeIsNotAnArrival() {
        let arrivals = Arrivals()
        let controller = observer(arrivals)
        show(controller)
        controller.beginAppearanceTransition(false, animated: true)
        controller.beginAppearanceTransition(true, animated: true)
        controller.endAppearanceTransition()
        #expect(arrivals.count == 1)
    }

    @Test func comingBackFromAGameArrivesAgain() {
        let arrivals = Arrivals()
        let controller = observer(arrivals)
        show(controller)
        hide(controller)
        show(controller)
        #expect(arrivals.count == 2)
    }

    @Test func aCancelledSwipeBackFromAGameArrivesOnceItCompletes() {
        let arrivals = Arrivals()
        let controller = observer(arrivals)
        show(controller)
        hide(controller)
        controller.beginAppearanceTransition(true, animated: true)
        hide(controller)
        #expect(arrivals.count == 1)
        show(controller)
        #expect(arrivals.count == 2)
    }
}
