import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// Android's `ClassicsCoverViewer`: a classic's cover, lifted out of the hero like a card in your
/// hand. Dragging tilts it toward the finger and the light follows (the phone's tilt does too); a
/// tap or a sideways flick turns it over to the back: screenshots, the blurb, the age rating and a
/// barcode. It flies out of `origin`, the hero art's frame on screen, and lands back there on
/// close. `onSourceHiddenChange` tells the hero to hide its own art while the card is out, so
/// there's only ever one.
///
/// Present it in a `fullScreenCover` with a clear background and animations off: it fades its own
/// stage in over the page.
///
/// Debug states: `game.cover` opens it, `game.coverTilt` holds it tilted toward the top right,
/// `game.coverBack` opens it turned over.
struct ClassicsCoverViewer: View {
    let game: Game
    let screenshots: [String]
    let origin: CGRect?
    let onSourceHiddenChange: @MainActor (Bool) -> Void
    let onDismiss: @MainActor () -> Void

    /// How far the card turns at the edge of a drag, either way.
    static let maxTilt = 16.0
    /// The card's size on the stage, as a share of the screen; the art's own ratio decides which binds.
    static let widthShare = 0.78
    static let heightShare = 0.6
    /// Where the light rests when nothing touches the card: up and to the left, like a room's.
    static let restLight = CGPoint(x: 0.3, y: 0.18)
    /// How much the phone's own tilt turns the card and moves the light, next to a drag's.
    static let gyroShare = 0.6
    /// A sideways flick faster than this, in points per second, turns the card over.
    static let flingVelocity = 900.0

    @State private var image: UIImage?
    @State private var open = 0.0
    @State private var flip = 0.0
    @State private var flipTarget = 0.0
    @State private var tilt = CGPoint.zero
    @State private var light = ClassicsCoverViewer.restLight
    @State private var closing = false
    @State private var touched = false
    @State private var stageOrigin = CGPoint.zero
    @State private var device = DeviceTilt()
    @State private var accent = AccentColors.default
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // The stage is the whole screen, so the card centres on it and `origin`, in screen points,
        // lines up with it; the buttons sit over it, inside the safe area.
        GeometryReader { proxy in
            let stage = proxy.size
            ZStack {
                CoverBackdrop(url: game.coverUrl)
                    .opacity(min(max(open, 0), 1))
                    .contentShape(Rectangle())
                    .onTapGesture(perform: close)
                    .accessibilityHidden(true)
                if let image {
                    card(image, stage: stage)
                }
            }
        }
        .ignoresSafeArea()
        .onGeometryChange(for: CGPoint.self) { $0.frame(in: .global).origin } action: { stageOrigin = $0 }
        .overlay(alignment: .topLeading) {
            // Where the page's back button was, so the way out stays under the same thumb.
            Button(String(localized: "Close", bundle: #bundle), systemImage: "xmark", action: close)
                .labelStyle(.iconOnly)
                .hydraIconButton()
                .padding(.leading, 16)
                .padding(.top, 4)
                .opacity(min(max(open, 0), 1))
        }
        .overlay(alignment: .bottom) {
            Text("Drag to tilt · Tap to turn over", bundle: #bundle)
                .font(HydraFont.bodySmall)
                .foregroundStyle(HydraColors.secondary)
                .padding(.bottom, 32)
                .opacity(min(max(open, 0), 1) * (touched ? 0 : 1))
                .animation(.easeOut(duration: 0.4), value: touched)
                .accessibilityHidden(true)
        }
        .artworkAccent(game.coverUrl, into: $accent)
        .accessibilityAction(.escape, close)
        .gesture(EdgeSwipe { closes, _ in if closes { close() } })
        .task { await lift() }
        .onAppear { if !reduceMotion { device.start() } }
        .onDisappear {
            device.stop()
            onSourceHiddenChange(false)
        }
    }

    // MARK: The card

    private func card(_ image: UIImage, stage: CGSize) -> some View {
        let ratio = image.size.width / max(image.size.height, 1)
        let width = min(stage.width * Self.widthShare, stage.height * Self.heightShare * ratio)
        let size = CGSize(width: width, height: width / ratio)
        let center = CGPoint(x: stage.width / 2, y: stage.height / 2)
        let start = origin.map { box in
            // The hero's art box fits the art inside it, centred, as the hero draws it.
            let fitted = ratio > box.width / box.height
                ? CGSize(width: box.width, height: box.width / ratio)
                : CGSize(width: box.height * ratio, height: box.height)
            return CGRect(
                x: box.midX - stageOrigin.x - fitted.width / 2,
                y: box.midY - stageOrigin.y - fitted.height / 2,
                width: fitted.width,
                height: fitted.height
            )
        }
        let gyro = device.offset
        let backUp = cos(flipTarget * .pi / 180) < 0
        return CoverCard(
            open: open,
            flip: flip,
            tilt: CGPoint(
                x: min(max(tilt.x + gyro.x * Self.gyroShare, -1), 1),
                y: min(max(tilt.y - gyro.y * Self.gyroShare, -1), 1)
            ),
            light: CGPoint(x: light.x + gyro.x * 0.3, y: light.y - gyro.y * 0.3),
            size: size,
            center: center,
            start: start
        ) {
            Image(uiImage: image)
                .resizable()
        } back: {
            CoverBack(game: game, screenshots: screenshots, accent: accent)
        }
        .frame(width: size.width, height: size.height)
        .contentShape(Rectangle())
        .gesture(drag(size: size))
        .position(center)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(backUp ? String(localized: "\(game.title), back cover", bundle: #bundle) : String(localized: "\(game.title), front cover", bundle: #bundle))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { turnOver(1) }
        .accessibilityAction(named: Text("Turn over", bundle: #bundle)) { turnOver(1) }
    }

    private func drag(size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                touched = true
                let at = CGPoint(x: value.location.x / size.width, y: value.location.y / size.height)
                let target = CGPoint(x: min(max(at.x * 2 - 1, -1), 1), y: min(max(at.y * 2 - 1, -1), 1))
                withAnimation(reduceMotion ? nil : .interactiveSpring(response: 0.25, dampingFraction: 0.86)) {
                    tilt = target
                    light = at
                }
            }
            .onEnded { value in
                let moved = hypot(value.translation.width, value.translation.height) > 10
                if !moved {
                    turnOver(1)
                } else if abs(value.velocity.width) > Self.flingVelocity, abs(value.velocity.width) > abs(value.velocity.height) {
                    turnOver(value.velocity.width)
                }
                withAnimation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.45)) {
                    tilt = .zero
                    light = Self.restLight
                }
            }
    }

    // MARK: Motion

    /// Loads the art, draws a frame of it over the hero's, hides the hero's and lifts off.
    private func lift() async {
        guard let request = RemoteImageRequest(game.coverUrl),
              let loaded = try? await RemoteImageLoader.shared.image(for: request),
              loaded.size.width > 0, loaded.size.height > 0 else {
            // Without the art there's nothing to hold: leave before the empty stage blocks the page.
            onDismiss()
            return
        }
        // Closed while the art was loading: it's already on its way out, so don't lift it.
        guard !closing else { return }
        image = loaded
        #if DEBUG
        if DebugOpen.contains("game.coverBack") {
            flip = 180
            flipTarget = 180
        }
        if DebugOpen.contains("game.coverTilt") {
            tilt = CGPoint(x: 0.8, y: -0.7)
            light = CGPoint(x: 0.9, y: 0.15)
            touched = true
        }
        #endif
        await Task.yield()
        guard !closing else { return }
        onSourceHiddenChange(true)
        withAnimation(reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.8)) { open = 1 }
    }

    private func turnOver(_ direction: Double) {
        touched = true
        HydraHaptics.tick()
        flipTarget = ((flipTarget / 180).rounded() + (direction < 0 ? -1 : 1)) * 180
        withAnimation(reduceMotion ? nil : .spring(response: 0.7, dampingFraction: 0.7)) { flip = flipTarget }
    }

    private func close() {
        guard !closing else { return }
        closing = true
        // Lands face up, the way it left.
        flipTarget = (flipTarget / 360).rounded() * 360
        let done: @MainActor () -> Void = {
            onSourceHiddenChange(false)
            onDismiss()
        }
        if reduceMotion || origin == nil && image == nil {
            done()
            return
        }
        withAnimation(.timingCurve(0.3, 0, 0.8, 0.15, duration: 0.34)) {
            open = 0
            flip = flipTarget
            tilt = .zero
        } completion: {
            done()
        }
    }
}

/// The card itself, re-drawn on every frame of its springs: SwiftUI interpolates `open`, `flip`,
/// `tilt` and `light` here, so the lift's arc and the light move smoothly rather than jumping to
/// their end values.
private struct CoverCard<Front: View, Back: View>: View, Animatable {
    var open: Double
    var flip: Double
    var tilt: CGPoint
    var light: CGPoint
    let size: CGSize
    let center: CGPoint
    let start: CGRect?
    @ViewBuilder let front: Front
    @ViewBuilder let back: Back

    nonisolated var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<CGPoint.AnimatableData, CGPoint.AnimatableData>> {
        get { AnimatablePair(AnimatablePair(open, flip), AnimatablePair(tilt.animatableData, light.animatableData)) }
        set {
            open = newValue.first.first
            flip = newValue.first.second
            tilt.animatableData = newValue.second.first
            light.animatableData = newValue.second.second
        }
    }

    var body: some View {
        let progress = min(max(open, 0), 1)
        let lift = sin(progress * .pi)
        let flipRadians = flip * .pi / 180
        // A drag tilts the card toward the finger whichever face is up.
        let yaw = flip + tilt.x * ClassicsCoverViewer.maxTilt * cos(flipRadians) - lift * 10
        let pitch = -tilt.y * ClassicsCoverViewer.maxTilt + lift * 12
        let frontUp = cos(yaw * .pi / 180) >= 0
        let turned = min(1, hypot(tilt.x, tilt.y) * 1.4) + abs(sin(flipRadians)) * 0.4
        let strength = progress * (0.4 + 0.6 * min(1, turned))
        let scale: Double
        let offset: CGSize
        if let start {
            scale = start.width / size.width + (1 - start.width / size.width) * open
            offset = CGSize(width: (start.midX - center.x) * (1 - open), height: (start.midY - center.y) * (1 - open))
        } else {
            scale = 0.9 + 0.1 * open
            offset = .zero
        }
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return ZStack {
            front
                .coverLight(at: light, strength: strength)
                .opacity(frontUp ? 1 : 0)
            back
                .coverLight(at: light, strength: strength)
                // Drawn turned, so it reads the right way round once the card is.
                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                .opacity(frontUp ? 0 : 1)
        }
        .frame(width: size.width, height: size.height)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
        .rotation3DEffect(.degrees(pitch), axis: (x: 1, y: 0, z: 0), perspective: 0.45)
        .rotation3DEffect(.degrees(yaw), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
        .shadow(color: .black.opacity(0.5 * progress), radius: 24 * progress, y: 12 * progress)
        .scaleEffect(scale)
        .offset(offset)
        .opacity(start == nil ? progress : 1)
    }
}

private extension View {
    /// One soft light on the card: a glare where it falls, fading off toward the far side.
    func coverLight(at light: CGPoint, strength: Double) -> some View {
        overlay {
            GeometryReader { proxy in
                let reach = max(proxy.size.width, proxy.size.height)
                let point = UnitPoint(x: light.x, y: light.y)
                ZStack {
                    RadialGradient(
                        colors: [Color.white.opacity(0.3 * strength), .clear],
                        center: point,
                        startRadius: 0,
                        endRadius: reach * 0.7
                    )
                    RadialGradient(
                        stops: [.init(color: .clear, location: 0.4), .init(color: Color.black.opacity(0.22 * strength), location: 1)],
                        center: point,
                        startRadius: 0,
                        endRadius: reach * 1.3
                    )
                }
            }
            .allowsHitTesting(false)
        }
    }
}

/// The page behind the card: the art again, blurred to a wash of its colours, then darkened.
private struct CoverBackdrop: View {
    let url: String

    var body: some View {
        ZStack {
            Color.black
            RemoteImage(url, placeholderColor: .clear)
                .scaleEffect(1.2)
                .blur(radius: 48)
                .opacity(0.55)
            Color.black.opacity(0.55)
        }
        .ignoresSafeArea()
    }
}

/// The back of the cover, laid out like the ones on the shelf: the console's band, the title, a
/// strip of screenshots, the blurb, then the small print with the age rating and the barcode.
/// Printed sizes, like a real cover's: they scale with the card, not with Dynamic Type.
private struct CoverBack: View {
    let game: Game
    let screenshots: [String]
    let accent: AccentColors

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let platform = classicsBadgeLabel(platform: game.platform) ?? game.platform,
               !platform.trimmingCharacters(in: .whitespaces).isEmpty {
                Text(platform.uppercased())
                    .font(.system(size: 11, weight: .bold))
                    .tracking(1.5)
                    .foregroundStyle(accent.content)
                    .lineLimit(1)
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity, minHeight: 22, maxHeight: 22, alignment: .leading)
                    .background(accent.container)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(game.title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(HydraColors.muted)
                    .lineLimit(2)
                if !screenshots.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(Array(screenshots.prefix(3).enumerated()), id: \.offset) { _, url in
                            let shot = RoundedRectangle(cornerRadius: 2, style: .continuous)
                            Color.clear
                                .aspectRatio(4 / 3, contentMode: .fit)
                                .overlay { RemoteImage(url, placeholderColor: HydraColors.surfaceLow) }
                                .clipShape(shot)
                                .overlay(shot.strokeBorder(HydraColors.border, lineWidth: 1))
                        }
                    }
                }
                if let blurb = game.description?.trimmingCharacters(in: .whitespacesAndNewlines), !blurb.isEmpty {
                    Text(blurb)
                        .font(.system(size: 10))
                        .lineSpacing(2)
                        .foregroundStyle(HydraColors.body)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                } else {
                    Spacer(minLength: 0)
                }
                HStack(alignment: .bottom, spacing: 8) {
                    if let pegi = game.pegi {
                        VStack(spacing: 0) {
                            Text(String(pegi.age)).font(.system(size: 13, weight: .bold))
                            Text(verbatim: "PEGI").font(.system(size: 6, weight: .bold))
                        }
                        .foregroundStyle(.white)
                        .frame(width: 26, height: 32)
                        .background(Pegi.tone(pegi.age), in: RoundedRectangle(cornerRadius: 2, style: .continuous))
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        let credits = [game.developer, game.publisher == game.developer ? nil : game.publisher].compactMap { $0 }
                        ForEach(credits, id: \.self) { SmallPrint(text: $0) }
                        if let year = game.releaseYear {
                            let owner = game.publisher ?? game.developer
                            SmallPrint(text: owner.map { "© \(year) \($0)" } ?? "© \(year)")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    BarcodeLabel(digits: CoverBarcode.digits(objectId: game.objectId))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color(hex: 0x0D0D0D))
    }
}

private struct SmallPrint: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 8))
            .foregroundStyle(HydraColors.secondary)
            .lineLimit(1)
    }
}

private struct BarcodeLabel: View {
    let digits: String

    var body: some View {
        let modules = CoverBarcode.modules(digits)
        VStack(spacing: 1) {
            Canvas { context, size in
                let module = size.width / CGFloat(modules.count)
                for (index, bar) in modules.enumerated() where bar {
                    context.fill(Path(CGRect(x: CGFloat(index) * module, y: 0, width: module, height: size.height)), with: .color(.black))
                }
            }
            .frame(width: 76, height: 22)
            Text(digits)
                .font(.system(size: 7, design: .monospaced))
                .tracking(0.5)
                .foregroundStyle(.black)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 3)
        .background(.white, in: RoundedRectangle(cornerRadius: 1))
    }
}

#if DEBUG
#Preview("Front") {
    ClassicsCoverViewer(game: FakeData.classic, screenshots: [], origin: nil, onSourceHiddenChange: { _ in }, onDismiss: {})
        .preferredColorScheme(.dark)
}
#endif
