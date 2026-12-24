import SwiftUI
import UIKit

public struct EdgeSwipe: UIGestureRecognizerRepresentable {
    private let enabled: Bool
    private let onChanged: @MainActor (_ distance: CGFloat) -> Void
    private let onEnded: @MainActor (_ closes: Bool, _ width: CGFloat) -> Void

    public init(
        enabled: Bool = true,
        onChanged: @escaping @MainActor (_ distance: CGFloat) -> Void = { _ in },
        onEnded: @escaping @MainActor (_ closes: Bool, _ width: CGFloat) -> Void
    ) {
        self.enabled = enabled
        self.onChanged = onChanged
        self.onEnded = onEnded
    }

    public func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    public func makeUIGestureRecognizer(context: Context) -> UIScreenEdgePanGestureRecognizer {
        let swipe = UIScreenEdgePanGestureRecognizer()
        swipe.edges = .left
        swipe.delegate = context.coordinator
        return swipe
    }

    public func updateUIGestureRecognizer(_ recognizer: UIScreenEdgePanGestureRecognizer, context: Context) {
        recognizer.isEnabled = enabled
    }

    public func handleUIGestureRecognizerAction(_ recognizer: UIScreenEdgePanGestureRecognizer, context: Context) {
        let distance = max(recognizer.translation(in: nil).x, 0)
        let width = recognizer.view?.window?.bounds.width ?? 0
        switch recognizer.state {
        case .changed:
            onChanged(distance)
        case .ended:
            onEnded(FullscreenViewerMath.edgeSwipeCloses(distance: distance, velocity: recognizer.velocity(in: nil).x, width: width), width)
        case .cancelled, .failed:
            onEnded(false, width)
        default:
            break
        }
    }

    @MainActor
    public final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        public func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other is UIPanGestureRecognizer
        }
    }
}

extension View {
    public func closesOnEdgeSwipe(enabled: Bool = true, onClose: @escaping () -> Void) -> some View {
        modifier(EdgeSwipeToClose(enabled: enabled, onClose: onClose))
    }
}

private struct EdgeSwipeToClose: ViewModifier {
    private static let settleDuration: TimeInterval = 0.3

    let enabled: Bool
    let onClose: () -> Void
    @State private var distance: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .offset(x: distance)
            .gesture(EdgeSwipe(enabled: enabled, onChanged: { distance = $0 }, onEnded: finish))
    }

    private func finish(closes: Bool, width: CGFloat) {
        withAnimation(HydraMotion.animation(.spring(duration: Self.settleDuration), reduceMotion: reduceMotion)) {
            distance = closes ? width : 0
        } completion: {
            guard closes else { return }
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { onClose() }
        }
    }
}
