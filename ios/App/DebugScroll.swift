#if DEBUG
import HydraUI
import UIKit

/// `-HydraOpen shell.scrollToEnd` (Debug only): scrolls the screen's main scroll view to its end, to
/// screenshot what rests on the bottom of a screen (its last row, the offline banner). The biggest
/// vertical scroll view on screen in the app's window is the screen's.
@MainActor
enum DebugScroll {
    static func toEnd() {
        guard let target = screenScrollView() else { return }
        target.setContentOffset(CGPoint(x: target.contentOffset.x, y: end(of: target)), animated: false)
    }

    static func throughToEnd() async {
        guard let target = await longPage() else { return }
        let step: CGFloat = 900
        let pauseBetweenSteps = Duration.milliseconds(8)
        let rounding: CGFloat = 1
        while target.contentOffset.y < end(of: target) - rounding {
            guard target.window != nil else { return }
            target.contentOffset.y = min(target.contentOffset.y + step, end(of: target))
            try? await Task.sleep(for: pauseBetweenSteps)
        }
        DebugOpen.scrolledThroughToEnd = true
    }

    private static func longPage() async -> UIScrollView? {
        let screens: CGFloat = 10
        let pauseBetweenLooks = Duration.milliseconds(500)
        while !Task.isCancelled {
            try? await Task.sleep(for: pauseBetweenLooks)
            if let page = screenScrollView(), page.contentSize.height > page.bounds.height * screens { return page }
        }
        return nil
    }

    private static func end(of view: UIScrollView) -> CGFloat {
        max(-view.adjustedContentInset.top, view.contentSize.height + view.adjustedContentInset.bottom - view.bounds.height)
    }

    private static func screenScrollView() -> UIScrollView? {
        let windows = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }
        guard let window = windows.first else { return nil }
        let candidates = scrollViews(in: window).compactMap { view -> (UIScrollView, CGFloat)? in
            guard view.contentSize.height > view.bounds.height, !view.isHidden, view.alpha > 0 else { return nil }
            let visible = view.convert(view.bounds, to: window).intersection(window.bounds)
            return visible.isNull ? nil : (view, visible.width * visible.height)
        }
        return candidates.max { $0.1 < $1.1 }?.0
    }

    private static func scrollViews(in view: UIView) -> [UIScrollView] {
        view.subviews.flatMap { subview in
            (subview as? UIScrollView).map { [$0] + scrollViews(in: $0) } ?? scrollViews(in: subview)
        }
    }
}
#endif
