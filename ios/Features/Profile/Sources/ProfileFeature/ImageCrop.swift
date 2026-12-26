import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass
import ImageIO
import UniformTypeIdentifiers
import HydraDesign

/// The size a cropped picture is saved at.
struct CropSpec: Equatable, Sendable {
    let outputWidth: Int
    let outputHeight: Int

    var aspect: CGFloat { CGFloat(outputWidth) / CGFloat(outputHeight) }

    static let avatar = CropSpec(outputWidth: 512, outputHeight: 512)
    static let banner = CropSpec(outputWidth: 1600, outputHeight: 400)
}

struct CroppedImage: Sendable {
    let bytes: Data
    let mimeType: String
}

/// How far a transform gesture moved and zoomed since the last step.
struct CropGestureStep: Equatable {
    var pan: CGSize
    var zoom: CGFloat

    static let none = CropGestureStep(pan: .zero, zoom: 1)

    /// This step followed by `next`.
    func then(_ next: CropGestureStep) -> CropGestureStep {
        CropGestureStep(pan: CGSize(width: pan.width + next.pan.width, height: pan.height + next.pan.height), zoom: zoom * next.zoom)
    }
}

/// The crop stage's arithmetic. Offsets are the image's top-left corner
/// relative to the frame's, so they're never positive; scales are points per image pixel.
enum CropMath {
    static let maxZoom: CGFloat = 5
    static let decodeMaxSide: CGFloat = 2048
    static let jpegQuality: CGFloat = 0.9

    /// The crop window: as large as fits the stage less `margin` on each side, centred.
    static func frame(stage: CGSize, margin: CGFloat, aspect: CGFloat) -> CGRect {
        let width = max(min(stage.width - margin * 2, (stage.height - margin * 2) * aspect), 1)
        let height = width / aspect
        return CGRect(x: (stage.width - width) / 2, y: (stage.height - height) / 2, width: width, height: height)
    }

    /// The smallest scale at which the image still covers the frame.
    static func minScale(frame: CGSize, image: CGSize) -> CGFloat {
        guard image.width > 0, image.height > 0 else { return 1 }
        return max(frame.width / image.width, frame.height / image.height)
    }

    /// The image centred in the frame at `scale`.
    static func centered(frame: CGSize, image: CGSize, scale: CGFloat) -> CGSize {
        CGSize(width: (frame.width - image.width * scale) / 2, height: (frame.height - image.height * scale) / 2)
    }

    /// `offset` moved back so the image still covers the frame.
    static func clamped(_ offset: CGSize, frame: CGSize, image: CGSize, scale: CGFloat) -> CGSize {
        CGSize(
            width: min(max(offset.width, min(frame.width - image.width * scale, 0)), 0),
            height: min(max(offset.height, min(frame.height - image.height * scale, 0)), 0)
        )
    }

    /// A pinch around `anchor` (in frame coordinates) from `scale` to `next`, plus a pan.
    static func zoomed(_ offset: CGSize, scale: CGFloat, next: CGFloat, anchor: CGPoint, pan: CGSize) -> CGSize {
        let ratio = next / scale
        return CGSize(
            width: (offset.width - anchor.x) * ratio + anchor.x + pan.width,
            height: (offset.height - anchor.y) * ratio + anchor.y + pan.height
        )
    }

    /// One step of a transform gesture, Compose's `detectTransformGestures`: the touches'
    /// centroid moved by `pan` and their spread grew by `zoom`. Only fingers down in both
    /// `previous` and `current` count, so a finger landing or lifting doesn't make the image jump.
    static func step(previous: [CGPoint], current: [CGPoint]) -> CropGestureStep {
        guard !current.isEmpty, current.count == previous.count else { return .none }
        let from = centroid(previous)
        let to = centroid(current)
        let fromSpread = spread(previous, around: from)
        let toSpread = spread(current, around: to)
        return CropGestureStep(
            pan: CGSize(width: to.x - from.x, height: to.y - from.y),
            zoom: fromSpread > 0 && toSpread > 0 ? toSpread / fromSpread : 1
        )
    }

    /// `step` applied at `centroid` (in frame coordinates): zoomed about it, panned, then clamped
    /// so the image still covers the frame. Android's `CropStage` gesture handler.
    static func transformed(
        scale: CGFloat, offset: CGSize, by step: CropGestureStep, centroid: CGPoint,
        frame: CGSize, image: CGSize, minScale: CGFloat
    ) -> (scale: CGFloat, offset: CGSize) {
        let next = min(max(scale * step.zoom, minScale), minScale * maxZoom)
        let moved = zoomed(offset, scale: scale, next: next, anchor: centroid, pan: step.pan)
        return (next, clamped(moved, frame: frame, image: image, scale: next))
    }

    private static func centroid(_ points: [CGPoint]) -> CGPoint {
        let count = CGFloat(points.count)
        return CGPoint(x: points.map(\.x).reduce(0, +) / count, y: points.map(\.y).reduce(0, +) / count)
    }

    private static func spread(_ points: [CGPoint], around centre: CGPoint) -> CGFloat {
        points.map { hypot($0.x - centre.x, $0.y - centre.y) }.reduce(0, +) / CGFloat(points.count)
    }

    /// The part of the image inside the frame, in image pixels.
    static func area(offset: CGSize, scale: CGFloat, frame: CGSize) -> CGRect {
        CGRect(x: -offset.width / scale, y: -offset.height / scale, width: frame.width / scale, height: frame.height / scale)
    }

    /// `area` rounded to whole pixels inside an image `size` big.
    static func pixelRect(_ area: CGRect, in size: CGSize) -> CGRect {
        let left = min(max(area.minX.rounded(), 0), max(size.width - 1, 0))
        let top = min(max(area.minY.rounded(), 0), max(size.height - 1, 0))
        let width = min(max(area.width.rounded(), 1), size.width - left)
        let height = min(max(area.height.rounded(), 1), size.height - top)
        return CGRect(x: left, y: top, width: width, height: height)
    }
}

/// The picked picture, upright and at most 2048 pixels on its long side; nil when it can't be read.
func decodeForCrop(_ data: Data) -> CGImage? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
    let options: [CFString: Any] = [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceShouldCacheImmediately: true,
        kCGImageSourceThumbnailMaxPixelSize: CropMath.decodeMaxSide,
    ]
    return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
}

/// `area` of `image`, scaled to `spec`: a PNG when the picture has transparency, else a JPEG.
func cropImage(_ image: CGImage, area: CGRect, spec: CropSpec) -> CroppedImage? {
    let rect = CropMath.pixelRect(area, in: CGSize(width: image.width, height: image.height))
    guard let region = image.cropping(to: rect) else { return nil }
    let png = region.hasAlpha
    let format = cropRendererFormat(opaque: !png)
    let size = CGSize(width: spec.outputWidth, height: spec.outputHeight)
    let scaled = UIGraphicsImageRenderer(size: size, format: format).image { _ in
        UIImage(cgImage: region).draw(in: CGRect(origin: .zero, size: size))
    }
    let bytes = png ? scaled.pngData() : scaled.jpegData(compressionQuality: CropMath.jpegQuality)
    return bytes.map { CroppedImage(bytes: $0, mimeType: png ? "image/png" : "image/jpeg") }
}

/// Pixel-sized, 8 bits a channel in sRGB like Android's ARGB_8888. The default range follows the
/// screen, and on a wide-colour iPhone renders (and saves) at 16 bits, doubling the upload.
func cropRendererFormat(opaque: Bool) -> UIGraphicsImageRendererFormat {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = opaque
    format.preferredRange = .standard
    return format
}

extension CGImage {
    var hasAlpha: Bool {
        switch alphaInfo {
        case .first, .last, .premultipliedFirst, .premultipliedLast: true
        default: false
        }
    }
}

/// Full-screen crop: drag the picture into place and pinch to resize it inside the frame.
struct ImageCropView: View {
    let image: CGImage
    let spec: CropSpec
    let title: String
    let onApply: @MainActor (CroppedImage) -> Void
    let onFailed: @MainActor () -> Void
    let onDismiss: @MainActor () -> Void

    @State private var stage: CGSize = .zero
    @State private var scale: CGFloat = 0
    @State private var offset: CGSize = .zero
    @State private var applying = false

    private var imageSize: CGSize { CGSize(width: image.width, height: image.height) }
    private var frame: CGRect { CropMath.frame(stage: stage, margin: 24, aspect: spec.aspect) }
    private var minScale: CGFloat { CropMath.minScale(frame: frame.size, image: imageSize) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(HydraFont.titleMedium)
                .foregroundStyle(HydraColors.muted)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 24)
                .padding(.top, 16)
            Text("Drag the image to reposition it, then pinch to resize it.", bundle: #bundle)
                .font(HydraFont.bodySmall)
                .foregroundStyle(HydraColors.secondary)
                .padding(.horizontal, 24)
                .padding(.top, 4)
            cropStage
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack(spacing: 12) {
                Button { onDismiss() } label: { Text("Cancel", bundle: #bundle).frame(maxWidth: .infinity) }
                    .hydraButton(.outline)
                Button(action: apply) { Text("Apply", bundle: #bundle).frame(maxWidth: .infinity) }
                    .hydraButton(.primary)
                    .disabled(applying || scale <= 0)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
        .background(HydraColors.background)
    }

    private var cropStage: some View {
        GeometryReader { proxy in
            let frame = frame
            let shown = scale > 0 ? scale : minScale
            ZStack(alignment: .topLeading) {
                Image(uiImage: UIImage(cgImage: image))
                    .resizable()
                    .frame(width: imageSize.width * shown, height: imageSize.height * shown)
                    .offset(x: frame.minX + offset.width, y: frame.minY + offset.height)
                    .accessibilityHidden(true)
                Path { path in
                    path.addRect(CGRect(origin: .zero, size: proxy.size))
                    path.addRoundedRect(in: frame, cornerSize: CGSize(width: HydraRadius.medium, height: HydraRadius.medium))
                }
                .fill(Color.black.opacity(0.6), style: FillStyle(eoFill: true))
                RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous)
                    .stroke(Color.white.opacity(0.8), lineWidth: 1)
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .contentShape(.rect)
            .clipped()
            .gesture(transform)
            .onChange(of: proxy.size, initial: true) { _, size in reset(stage: size) }
            .accessibilityElement()
            .accessibilityLabel(title)
            .accessibilityZoomAction { action in
                zoom(to: scale * (action.direction == .zoomIn ? 1.5 : 1 / 1.5), anchor: CGPoint(x: frame.width / 2, y: frame.height / 2))
            }
        }
    }

    /// One finger pans, two pinch about their centroid, and changing fingers mid-gesture carries on
    /// from where the picture is.
    private var transform: CropTransformGesture {
        CropTransformGesture { step, location in
            guard scale > 0 else { return }
            let centroid = CGPoint(x: location.x - frame.minX, y: location.y - frame.minY)
            let next = CropMath.transformed(
                scale: scale, offset: offset, by: step, centroid: centroid, frame: frame.size, image: imageSize, minScale: minScale
            )
            scale = next.scale
            offset = next.offset
        }
    }

    private func zoom(to target: CGFloat, anchor: CGPoint) {
        let next = min(max(target, minScale), minScale * CropMath.maxZoom)
        let moved = CropMath.zoomed(offset, scale: scale, next: next, anchor: anchor, pan: .zero)
        scale = next
        offset = CropMath.clamped(moved, frame: frame.size, image: imageSize, scale: next)
    }

    /// A new stage size starts over: the image covering the frame, centred.
    private func reset(stage size: CGSize) {
        stage = size
        let start = minScale
        scale = start
        offset = CropMath.centered(frame: frame.size, image: imageSize, scale: start)
    }

    private func apply() {
        guard scale > 0 else { return }
        applying = true
        let area = CropMath.area(offset: offset, scale: scale, frame: frame.size)
        let image = image
        let spec = spec
        Task {
            let cropped = await Task.detached(priority: .userInitiated) { cropImage(image, area: area, spec: spec) }.value
            if let cropped { onApply(cropped) } else { onFailed() }
        }
    }
}

/// Every finger on the crop stage as one transform, reported a step at a time. SwiftUI's
/// `MagnifyGesture` + `DragGesture` lose the zoom when one of two fingers lifts and pan with
/// a single finger of a pinch; this follows the centroid of all of them, as Compose does.
struct CropTransformGesture: UIGestureRecognizerRepresentable {
    /// The step, and where the fingers are now in the view's coordinates.
    let onChange: @MainActor (CropGestureStep, CGPoint) -> Void

    func makeUIGestureRecognizer(context: Context) -> CropTransformRecognizer {
        CropTransformRecognizer()
    }

    func handleUIGestureRecognizerAction(_ recognizer: CropTransformRecognizer, context: Context) {
        guard recognizer.state == .began || recognizer.state == .changed else { return }
        onChange(recognizer.takeStep(), context.converter.localLocation)
    }
}

final class CropTransformRecognizer: UIGestureRecognizer {
    private var step = CropGestureStep.none

    /// The movement since the last call.
    func takeStep() -> CropGestureStep {
        defer { step = .none }
        return step
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesMoved(touches, with: event)
        let down = (event.touches(for: self) ?? []).filter { $0.phase == .moved || $0.phase == .stationary }
        guard !down.isEmpty else { return }
        let previous = down.map { $0.previousLocation(in: view) }
        let current = down.map { $0.location(in: view) }
        step = step.then(CropMath.step(previous: previous, current: current))
        state = state == .possible ? .began : .changed
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesEnded(touches, with: event)
        finishIfLifted(event)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesCancelled(touches, with: event)
        finishIfLifted(event)
    }

    override func reset() {
        super.reset()
        step = .none
    }

    private func finishIfLifted(_ event: UIEvent) {
        let down = (event.touches(for: self) ?? []).filter { $0.phase != .ended && $0.phase != .cancelled }
        guard down.isEmpty else { return }
        state = state == .possible ? .failed : .ended
    }
}

#Preview("Crop a banner") {
    let size = CGSize(width: 1200, height: 800)
    let picture = UIGraphicsImageRenderer(size: size).image { context in
        UIColor(red: 0.11, green: 0.29, blue: 0.32, alpha: 1).setFill()
        context.fill(CGRect(origin: .zero, size: size))
        UIColor(red: 0.04, green: 0.12, blue: 0.14, alpha: 1).setFill()
        context.fill(CGRect(x: 0, y: 400, width: 1200, height: 400))
    }
    if let image = picture.cgImage {
        ImageCropView(image: image, spec: .banner, title: "Adjust banner", onApply: { _ in }, onFailed: {}, onDismiss: {})
            .preferredColorScheme(.dark)
    }
}
