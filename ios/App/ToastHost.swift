import SwiftUI
import UIKit
import HydraDesign
import HydraUI

/// Android's snackbar as a glass toast over the tab bar. Holds 4 s, swipe down to dismiss,
/// announced to VoiceOver (`ToastCenter`). See the "Sheets, dialogs & toasts" artboard.
///
/// It's drawn in a window over the app's (`ToastWindow`), so a toast fired while a sheet or a
/// full-screen cover is up shows over it rather than under it. That window takes only the touches
/// that land on the toast; every other one goes through to the app.
struct ToastHost: View {
    let center: ToastCenter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let toast = center.toast {
                ToastView(
                    toast: toast,
                    perform: { center.performAction(of: toast.id) },
                    dismiss: { center.dismiss(toast.id) }
                )
                .id(toast.id)
                .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { center.setFrame($0) }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.4, bounce: 0.25), value: center.toast?.id)
        .padding(.horizontal, 16)
        .padding(.bottom, center.bottomInset + center.barHeight)
        .animation(HydraMotion.animation(HydraMotion.standard, reduceMotion: reduceMotion), value: center.bottomInset + center.barHeight)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }
}

private struct ToastView: View {
    let toast: Toast
    let perform: () -> Void
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            switch toast.style {
            case .success: Image(systemName: "checkmark").foregroundStyle(HydraColors.brandTeal)
            case .failure: Image(systemName: "exclamationmark.circle").foregroundStyle(HydraColors.errorText)
            case .info: EmptyView()
            }
            Text(toast.message)
                .font(HydraFont.bodyLarge)
                .foregroundStyle(HydraColors.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let action = toast.action {
                Button(action.title, action: perform)
                    .hydraButton(.outline, size: .regular)
            }
        }
        .fontWeight(.semibold)
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .frame(minHeight: 52)
        .hydraGlass()
        .gesture(DragGesture(minimumDistance: 10).onEnded { if $0.translation.height > 20 { dismiss() } })
    }
}

// MARK: - The toast's window

extension View {
    /// Shows `center`'s toasts over everything in this view's window scene, sheets and
    /// full-screen covers included. Apply it once, in the app shell.
    func toastWindow(_ center: ToastCenter) -> some View {
        background { ToastWindowAnchor(center: center) }
    }
}

/// Reads `center.toast` here, so the shell around it doesn't redraw for every toast.
private struct ToastWindowAnchor: View {
    let center: ToastCenter

    var body: some View {
        ToastWindowInstaller(center: center, presenting: center.toast != nil)
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
    }
}

/// Puts the toast window in the scene of the window this view is in, and takes it away with it.
private struct ToastWindowInstaller: UIViewRepresentable {
    let center: ToastCenter
    let presenting: Bool

    func makeCoordinator() -> ToastWindowController { ToastWindowController(center: center) }

    func makeUIView(context: Context) -> WindowProbe {
        let probe = WindowProbe()
        let controller = context.coordinator
        probe.onWindow = { [weak controller] window in controller?.install(over: window) }
        return probe
    }

    func updateUIView(_ probe: WindowProbe, context: Context) {
        context.coordinator.setPresenting(presenting)
    }

    static func dismantleUIView(_ probe: WindowProbe, coordinator: ToastWindowController) {
        coordinator.remove()
    }
}

/// Tells its owner which window it's in.
private final class WindowProbe: UIView {
    var onWindow: (@MainActor (UIWindow?) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        isUserInteractionEnabled = false
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        onWindow?(window)
    }
}

/// Owns the toast window: shows it while a toast is up (and while it leaves), hides it after, so
/// with no toast the app's own window is the only one on screen.
@MainActor
final class ToastWindowController {
    private let center: ToastCenter
    private var window: ToastWindow?
    private var presenting = false
    private var hiding: Task<Void, Never>?

    /// Long enough for the toast's exit spring to finish.
    private static let exitDuration: Duration = .milliseconds(600)

    init(center: ToastCenter) {
        self.center = center
    }

    func install(over appWindow: UIWindow?) {
        guard let appWindow, !(appWindow is ToastWindow), let scene = appWindow.windowScene else { return }
        if window?.windowScene === scene { return }
        remove()
        let window = ToastWindow(windowScene: scene)
        window.toasts = center
        // Over the app's window, and so over every sheet and cover it presents; under the keyboard.
        window.windowLevel = UIWindow.Level(rawValue: appWindow.windowLevel.rawValue + 1)
        window.backgroundColor = .clear
        window.overrideUserInterfaceStyle = .dark
        let host = ToastHostingController(rootView: ToastRoot(center: center))
        host.appWindow = appWindow
        host.view.backgroundColor = .clear
        window.rootViewController = host
        window.isHidden = !presenting
        self.window = window
    }

    func setPresenting(_ presenting: Bool) {
        guard presenting != self.presenting else { return }
        self.presenting = presenting
        hiding?.cancel()
        hiding = nil
        if presenting {
            window?.isHidden = false
            window?.rootViewController?.setNeedsStatusBarAppearanceUpdate()
        } else {
            hiding = Task { [weak self] in
                try? await Task.sleep(for: Self.exitDuration)
                guard !Task.isCancelled else { return }
                self?.window?.isHidden = true
            }
        }
    }

    func remove() {
        hiding?.cancel()
        window?.isHidden = true
        window = nil
    }
}

/// The toast's root: the app's dark scheme and tint, as the app's window has.
private struct ToastRoot: View {
    let center: ToastCenter

    var body: some View {
        ToastHost(center: center)
            .preferredColorScheme(.dark)
            .tint(HydraColors.muted)
    }
}

/// Takes only the touches on the toast; the rest fall through to the app's window.
final class ToastWindow: UIWindow {
    weak var toasts: ToastCenter?

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard toasts?.accepts(point) == true else { return nil }
        return super.hitTest(point, with: event)
    }
}

/// Leaves the status bar and the orientation to the app's window: while a toast shows, this
/// window is the frontmost one, and UIKit would otherwise ask it.
private final class ToastHostingController: UIHostingController<ToastRoot> {
    weak var appWindow: UIWindow?

    /// The controller UIKit asks in the app's window: the frontmost full-screen presentation (or
    /// one that takes over the status bar), then the child it defers to.
    private func appController(_ child: (UIViewController) -> UIViewController?) -> UIViewController? {
        guard var top = appWindow?.rootViewController else { return nil }
        while let presented = top.presentedViewController, !presented.isBeingDismissed,
              presented.modalPresentationCapturesStatusBarAppearance
                || [.fullScreen, .overFullScreen].contains(presented.modalPresentationStyle) {
            top = presented
        }
        while let next = child(top) { top = next }
        return top
    }

    override var prefersStatusBarHidden: Bool {
        appController { $0.childForStatusBarHidden }?.prefersStatusBarHidden ?? false
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        appController { $0.childForStatusBarStyle }?.preferredStatusBarStyle ?? .lightContent
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .all }
}
