import SwiftUI
import UIKit

struct InteractivePopObserver: UIViewControllerRepresentable {
    let onArrive: @MainActor () -> Void
    let onStart: @MainActor () -> Void
    let onCancel: @MainActor () -> Void

    func makeUIViewController(context: Context) -> Controller { Controller() }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.onArrive = onArrive
        controller.onStart = onStart
        controller.onCancel = onCancel
    }

    final class Controller: UIViewController {
        var onArrive: @MainActor () -> Void = {}
        var onStart: @MainActor () -> Void = {}
        var onCancel: @MainActor () -> Void = {}
        private var onScreen = false

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            guard !onScreen else { return }
            onScreen = true
            onArrive()
        }

        override func viewDidDisappear(_ animated: Bool) {
            super.viewDidDisappear(animated)
            onScreen = false
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            guard let coordinator = transitionCoordinator, coordinator.isInteractive else { return }
            onStart()
            coordinator.animate(alongsideTransition: nil) { [weak self] context in
                MainActor.assumeIsolated {
                    guard let self, context.isCancelled else { return }
                    self.onCancel()
                }
            }
        }
    }
}
