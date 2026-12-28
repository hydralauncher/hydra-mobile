import SwiftUI
import Observation

/// The shell's toast: which one shows, for how long, where it rests, and where it takes touches.
/// Android's `SnackbarHostState` with the app's snackbar host rules.
///
/// The app draws it in a window of its own over the app's, so a toast fired from a sheet or a
/// full-screen cover shows over it. That window lets every touch through to the app except those
/// on the toast (`accepts(_:)`), which is why the toast reports its frame.
@MainActor @Observable
public final class ToastCenter {
    /// The toast on screen. A new one replaces it.
    public private(set) var toast: Toast?
    /// The toast's padding from the bottom of the safe area. The shell keeps it on the tab bar or
    /// the banner (`ShellInsets.toastBottom(offline:bannerHeight:)`).
    public var bottomInset: CGFloat = ShellInsets.onTabBar.toast
    public private(set) var barHeight: CGFloat = 0
    @ObservationIgnored private var bars: [UUID: CGFloat] = [:]

    /// The toast's frame in its window, for hit-testing; `.null` until it's laid out.
    @ObservationIgnored public private(set) var frame: CGRect = .null
    @ObservationIgnored private let hold: Duration
    @ObservationIgnored private let announce: @MainActor (String) -> Void
    @ObservationIgnored private var expiry: Task<Void, Never>?

    /// How long a toast stays.
    public static let hold: Duration = .seconds(4)

    /// - Parameters:
    ///   - hold: how long each toast stays.
    ///   - announce: reads each message to VoiceOver.
    public init(
        hold: Duration = ToastCenter.hold,
        announce: @escaping @MainActor (String) -> Void = { AccessibilityNotification.Announcement($0).post() }
    ) {
        self.hold = hold
        self.announce = announce
    }

    func setBar(_ id: UUID, height: CGFloat?) {
        bars[id] = height
        let tallest = bars.values.max() ?? 0
        if tallest != barHeight { barHeight = tallest }
    }

    /// `@Environment(\.toast)` for the screens under the shell.
    public var action: ToastAction {
        ToastAction { [weak self] toast in self?.show(toast) }
    }

    /// Shows `toast` in place of the one showing, announces it, and hides it after `hold`.
    public func show(_ toast: Toast) {
        self.toast = toast
        announce(toast.message)
        expiry?.cancel()
        expiry = Task { [weak self, hold, id = toast.id] in
            try? await Task.sleep(for: hold)
            guard !Task.isCancelled else { return }
            self?.dismiss(id)
        }
    }

    /// Hides the toast `id`. One that has already been replaced stays replaced: a late swipe or an
    /// earlier toast's timer never hides a newer toast.
    public func dismiss(_ id: Toast.ID) {
        guard toast?.id == id else { return }
        toast = nil
        expiry?.cancel()
        expiry = nil
    }

    /// The toast's action button: runs the action, then hides the toast.
    public func performAction(of id: Toast.ID) {
        guard let toast, toast.id == id else { return }
        toast.action?.perform()
        dismiss(id)
    }

    /// Where the toast was laid out, in its window's coordinates.
    public func setFrame(_ frame: CGRect) {
        self.frame = frame
    }

    /// Whether a touch at `point` (window coordinates) is the toast's. Every other touch goes
    /// through to the app, sheets included.
    public func accepts(_ point: CGPoint) -> Bool {
        toast != nil && frame.contains(point)
    }
}

private struct ToastsRestAbove: ViewModifier {
    @Environment(ToastCenter.self) private var toasts: ToastCenter?
    @State private var id = UUID()
    @State private var height: CGFloat = 0
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
            .onAppear { shown = true }
            .onDisappear {
                shown = false
                toasts?.setBar(id, height: nil)
            }
            .onChange(of: shown ? height : nil) { _, height in toasts?.setBar(id, height: height) }
    }
}

extension View {
    public func toastsRestAbove() -> some View {
        modifier(ToastsRestAbove())
    }
}
