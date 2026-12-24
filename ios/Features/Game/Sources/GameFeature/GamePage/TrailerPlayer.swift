import SwiftUI
import AVKit
import Observation

/// Plays a trailer stream (Steam serves HLS, older titles MP4). Inline it's muted, looping and
/// chromeless, for the media carousel; otherwise it's the system player with its controls. The
/// player lives as long as this view and pauses while the app is in the background. An inline
/// preview also pauses while a pushed screen covers the page and goes on where it was on the way
/// back, instead of reloading behind a black frame.
struct TrailerPlayer: View {
    let url: String
    var autoplay = true
    var inline = false
    var paused = false
    var onFirstFrame: @MainActor () -> Void = {}
    var onError: @MainActor () -> Void = {}

    @State private var controller = TrailerController()
    @State private var onScreen = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        // One container, so the lifecycle modifiers below belong to it and not to whichever
        // child is showing.
        ZStack {
            Color.clear
            if let player = controller.player {
                if inline {
                    PlayerLayerView(player: player, onReadyForDisplay: onFirstFrame)
                } else {
                    SystemPlayerView(player: player, onRemoved: controller.release)
                }
            }
        }
        .accessibilityLabel(String(localized: "Play trailer", bundle: #bundle))
        // Runs again when the page comes back from under a pushed screen; `load` then resumes.
        .task(id: url) {
            controller.load(url: url, inline: inline, autoplay: autoplay && !paused, onError: onError)
        }
        .onAppear { onScreen = true }
        .onDisappear {
            onScreen = false
            if inline { controller.suspend() }
        }
        .onChange(of: paused) { _, paused in
            if paused { controller.suspend() } else { resumeInline() }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background: controller.player?.pause()
            case .active: resumeInline()
            default: break
            }
        }
    }

    private func resumeInline() {
        if inline && autoplay && onScreen && !paused { controller.player?.play() }
    }
}

@MainActor @Observable
final class TrailerController {
    private(set) var player: AVPlayer?
    @ObservationIgnored private var looper: AVPlayerLooper?
    @ObservationIgnored private var observations: [NSKeyValueObservation] = []
    @ObservationIgnored private var holdsPlayback = false
    @ObservationIgnored private var loaded: (url: String, inline: Bool)?

    func load(url: String, inline: Bool, autoplay: Bool, onError: @escaping @MainActor () -> Void) {
        if let player, let loaded, loaded.url == url, loaded.inline == inline {
            if inline && autoplay { player.play() }
            return
        }
        release()
        guard let streamURL = URL(string: url) else {
            onError()
            return
        }
        let item = AVPlayerItem(url: streamURL)
        let player: AVPlayer
        if inline {
            let queue = AVQueuePlayer()
            queue.isMuted = true
            let looper = AVPlayerLooper(player: queue, templateItem: item)
            observations.append(looper.observe(\.status, options: [.new]) { looper, _ in
                guard looper.status == .failed else { return }
                Task { @MainActor in onError() }
            })
            self.looper = looper
            player = queue
        } else {
            player = AVPlayer(playerItem: item)
            observations.append(item.observe(\.status, options: [.new]) { item, _ in
                guard item.status == .failed else { return }
                Task { @MainActor in onError() }
            })
        }
        player.preventsDisplaySleepDuringVideoPlayback = !inline
        // A muted preview never takes over a TV the phone is connected to.
        player.allowsExternalPlayback = !inline
        if !inline { TrailerAudioSession.enterPlayback() }
        holdsPlayback = !inline
        loaded = (url, inline)
        self.player = player
        if autoplay { player.play() }
    }

    /// Covered, not gone: keeps the player and where it was.
    func suspend() {
        player?.pause()
    }

    func release() {
        loaded = nil
        observations.forEach { $0.invalidate() }
        observations = []
        player?.pause()
        looper?.disableLooping()
        looper = nil
        player = nil
        if holdsPlayback {
            holdsPlayback = false
            TrailerAudioSession.leavePlayback()
        }
    }
}

/// Who hears a trailer. The app's session is ambient (mixes with other audio, quiet on silent),
/// which suits the muted inline preview: like Android's player, which never takes audio focus,
/// it leaves the person's music alone. The full-screen player is something they chose to watch,
/// so it plays out loud even on silent, as Android's media stream ignores the ringer, and other
/// audio resumes when it closes.
@MainActor
enum TrailerAudioSession {
    /// Set as the full-screen player loads; it activates the session only once it plays.
    static func enterPlayback(_ session: AVAudioSession = .sharedInstance()) {
        try? session.setCategory(.playback, mode: .moviePlayback)
    }

    /// Back to the app's ambient session, telling paused apps they can go on.
    static func leavePlayback(_ session: AVAudioSession = .sharedInstance()) {
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
    }
}

/// The system player, with its own controls (Android's stock Media3 controller).
private struct SystemPlayerView: UIViewControllerRepresentable {
    let player: AVPlayer
    let onRemoved: @MainActor () -> Void

    func makeCoordinator() -> SystemPlayerCoordinator { SystemPlayerCoordinator(onRemoved: onRemoved) }

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.delegate = context.coordinator
        controller.player = player
        controller.videoGravity = .resizeAspect
        controller.view.backgroundColor = .black
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        if controller.player !== player { controller.player = player }
    }

    static func dismantleUIViewController(_ controller: AVPlayerViewController, coordinator: SystemPlayerCoordinator) {
        controller.player = nil
        coordinator.onRemoved()
    }
}

@MainActor
private final class SystemPlayerCoordinator: NSObject, @MainActor AVPlayerViewControllerDelegate {
    let onRemoved: @MainActor () -> Void

    init(onRemoved: @escaping @MainActor () -> Void) { self.onRemoved = onRemoved }

    func playerViewController(
        _ controller: AVPlayerViewController,
        willEndFullScreenPresentationWithAnimationCoordinator transition: any UIViewControllerTransitionCoordinator
    ) {
        guard let player = controller.player, player.timeControlStatus != .paused else { return }
        transition.animate(alongsideTransition: nil) { _ in player.play() }
    }
}

/// An `AVPlayerLayer` with no controls or background, reporting its first rendered frame.
private struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer
    let onReadyForDisplay: @MainActor () -> Void

    func makeUIView(context: Context) -> PlayerLayerUIView {
        let view = PlayerLayerUIView()
        view.backgroundColor = .clear
        view.playerLayer.videoGravity = .resizeAspect
        view.attach(player, onReadyForDisplay: onReadyForDisplay)
        return view
    }

    func updateUIView(_ view: PlayerLayerUIView, context: Context) {
        if view.playerLayer.player !== player { view.attach(player, onReadyForDisplay: onReadyForDisplay) }
    }

    static func dismantleUIView(_ view: PlayerLayerUIView, coordinator: ()) {
        view.detach()
    }
}

private final class PlayerLayerUIView: UIView {
    override static var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    private var readiness: NSKeyValueObservation?

    func attach(_ player: AVPlayer, onReadyForDisplay: @escaping @MainActor () -> Void) {
        playerLayer.player = player
        readiness = playerLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) { layer, _ in
            guard layer.isReadyForDisplay else { return }
            Task { @MainActor in onReadyForDisplay() }
        }
    }

    func detach() {
        readiness?.invalidate()
        readiness = nil
        playerLayer.player = nil
    }
}
