import AppKit
import QuartzCore
import SwiftUI

// Continuous animations (spinning record, dancing bars) run as Core Animation layer animations.
// The render server drives them, so the app does no per-frame work. Driving them from SwiftUI
// (TimelineView) re-ran a full layout of the notch every frame: ~40% CPU on an Intel Mac.

// MARK: - Spinning record

struct RecordLayerView: NSViewRepresentable {
    let image: NSImage?
    let labelColor: NSColor
    let size: CGFloat
    let spinning: Bool

    func makeNSView(context: Context) -> RecordNSView { RecordNSView() }

    func updateNSView(_ view: RecordNSView, context: Context) {
        view.update(image: image, labelColor: labelColor, size: size, spinning: spinning)
    }
}

final class RecordNSView: NSView {
    private let disc = CALayer()
    private var renderedKey: String?
    private static let secondsPerTurn: CFTimeInterval = 2.4

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.addSublayer(disc)
        disc.contentsGravity = .resizeAspect
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // Clicks go to SwiftUI gestures behind (tap to expand, drag to move).
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        disc.frame = bounds
        CATransaction.commit()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        renderedKey = nil
    }

    func update(image: NSImage?, labelColor: NSColor, size: CGFloat, spinning: Bool) {
        let scale = window?.backingScaleFactor ?? 2
        let key = "\(image.map { ObjectIdentifier($0).hashValue } ?? 0)|\(labelColor)|\(size)|\(scale)"
        if key != renderedKey {
            renderedKey = key
            disc.contentsScale = scale
            disc.contents = Self.renderDisc(cover: image, labelColor: labelColor, size: size, scale: scale)
        }
        setSpinning(spinning)
    }

    /// Pause keeps the current angle; resume continues from it (standard CALayer pause technique).
    private func setSpinning(_ spinning: Bool) {
        if disc.animation(forKey: "spin") == nil {
            let spin = CABasicAnimation(keyPath: "transform.rotation.z")
            spin.fromValue = 0
            spin.toValue = -2 * Double.pi // clockwise, like a turntable
            spin.duration = Self.secondsPerTurn
            spin.repeatCount = .infinity
            spin.isRemovedOnCompletion = false
            disc.add(spin, forKey: "spin")
            if !spinning { pause() }
            return
        }
        if spinning && disc.speed == 0 { resume() }
        if !spinning && disc.speed != 0 { pause() }
    }

    private func pause() {
        let now = disc.convertTime(CACurrentMediaTime(), from: nil)
        disc.speed = 0
        disc.timeOffset = now
    }

    private func resume() {
        let pausedAt = disc.timeOffset
        disc.speed = 1
        disc.timeOffset = 0
        disc.beginTime = 0
        disc.beginTime = disc.convertTime(CACurrentMediaTime(), from: nil) - pausedAt
    }

    /// Draws the record once per cover/color/size: grooves, cover label, spindle hole.
    static func renderDisc(cover: NSImage?, labelColor: NSColor, size: CGFloat, scale: CGFloat) -> CGImage? {
        let pixels = max(1, Int((size * scale).rounded()))
        guard let ctx = CGContext(
            data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        let d = CGFloat(pixels)
        let rect = CGRect(x: 0, y: 0, width: d, height: d)

        ctx.setFillColor(NSColor(white: 0.06, alpha: 1).cgColor)
        ctx.fillEllipse(in: rect)
        ctx.setStrokeColor(NSColor(white: 1, alpha: 0.09).cgColor)
        ctx.setLineWidth(max(0.5, scale * 0.5))
        for ratio in [0.94, 0.84] as [CGFloat] {
            ctx.strokeEllipse(in: rect.insetBy(dx: d * (1 - ratio) / 2, dy: d * (1 - ratio) / 2))
        }

        let label = rect.insetBy(dx: d * 0.17, dy: d * 0.17)
        ctx.saveGState()
        ctx.addEllipse(in: label)
        ctx.clip()
        if let cgCover = cover?.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            // Aspect-fill the cover into the label circle.
            let w = CGFloat(cgCover.width), h = CGFloat(cgCover.height)
            let fill = max(label.width / w, label.height / h)
            let drawn = CGSize(width: w * fill, height: h * fill)
            ctx.interpolationQuality = .high
            ctx.draw(cgCover, in: CGRect(x: label.midX - drawn.width / 2, y: label.midY - drawn.height / 2,
                                         width: drawn.width, height: drawn.height))
        } else {
            // Printed label with an off-center mark, so the spin is visible without a cover.
            ctx.setFillColor((labelColor.usingColorSpace(.deviceRGB) ?? labelColor).cgColor)
            ctx.fill(label)
            ctx.setStrokeColor(NSColor(white: 1, alpha: 0.75).cgColor)
            ctx.setLineWidth(max(1, d * 0.045))
            ctx.setLineCap(.round)
            ctx.addArc(center: CGPoint(x: label.midX, y: label.midY), radius: label.width * 0.36,
                       startAngle: .pi * 0.15, endAngle: .pi * 0.65, clockwise: false)
            ctx.strokePath()
            let dot = d * 0.07
            ctx.setFillColor(NSColor(white: 1, alpha: 0.85).cgColor)
            ctx.fillEllipse(in: CGRect(x: label.midX - d * 0.17 - dot / 2, y: label.midY - d * 0.1 - dot / 2, width: dot, height: dot))
        }
        ctx.restoreGState()

        let hole = max(2 * scale, d * 0.08)
        let holeRect = CGRect(x: d / 2 - hole / 2, y: d / 2 - hole / 2, width: hole, height: hole)
        ctx.setFillColor(NSColor.black.cgColor)
        ctx.fillEllipse(in: holeRect)
        ctx.setStrokeColor(NSColor(white: 1, alpha: 0.25).cgColor)
        ctx.setLineWidth(max(0.5, scale * 0.5))
        ctx.strokeEllipse(in: holeRect)
        return ctx.makeImage()
    }
}

// MARK: - Spectrum bars

struct SpectrumLayerView: NSViewRepresentable {
    let barCount: Int
    let barWidth: CGFloat
    let color: NSColor
    let active: Bool
    let animated: Bool

    func makeNSView(context: Context) -> SpectrumNSView { SpectrumNSView() }

    func updateNSView(_ view: SpectrumNSView, context: Context) {
        view.update(barCount: barCount, barWidth: barWidth, color: color, active: active, animated: animated)
    }
}

final class SpectrumNSView: NSView {
    private var bars: [CALayer] = []
    private var barWidth: CGFloat = 2.4
    private var state: (active: Bool, animated: Bool)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let spacing = barWidth * 0.8
        let total = CGFloat(bars.count) * barWidth + CGFloat(max(0, bars.count - 1)) * spacing
        var x = (bounds.width - total) / 2
        for bar in bars {
            bar.bounds = CGRect(x: 0, y: 0, width: barWidth, height: bounds.height)
            bar.position = CGPoint(x: x + barWidth / 2, y: bounds.midY)
            bar.cornerRadius = barWidth / 2
            x += barWidth + spacing
        }
        CATransaction.commit()
    }

    func update(barCount: Int, barWidth: CGFloat, color: NSColor, active: Bool, animated: Bool) {
        if bars.count != barCount || self.barWidth != barWidth {
            bars.forEach { $0.removeFromSuperlayer() }
            bars = (0..<barCount).map { _ in CALayer() }
            bars.forEach { layer?.addSublayer($0) }
            self.barWidth = barWidth
            state = nil
            needsLayout = true
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for bar in bars {
            bar.backgroundColor = (active ? color : NSColor.white).cgColor
            bar.opacity = active ? 0.96 : 0.45
        }
        CATransaction.commit()

        guard state == nil || state! != (active, animated) else { return }
        state = (active, animated)
        for (index, bar) in bars.enumerated() {
            bar.removeAnimation(forKey: "dance")
            if active && animated {
                // Each bar bounces at its own pace; render server keeps them going with no app work.
                let dance = CABasicAnimation(keyPath: "transform.scale.y")
                dance.fromValue = 0.25 + 0.05 * Double(index % 2)
                dance.toValue = 0.85 + 0.15 * Double((index * 7) % 3) / 2
                dance.duration = 0.32 + 0.09 * Double((index * 5) % 4)
                dance.autoreverses = true
                dance.repeatCount = .infinity
                dance.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                dance.timeOffset = Double(index) * 0.13
                bar.add(dance, forKey: "dance")
                bar.transform = CATransform3DIdentity
            } else {
                // Still pattern while paused or in calm mode.
                let still: CGFloat = active ? [0.55, 0.85, 0.4, 0.7, 0.6][index % 5] : 0.25
                bar.transform = CATransform3DMakeScale(1, still, 1)
            }
        }
    }
}

// MARK: - Isolated SwiftUI island

/// Hosts a small, frequently-updating SwiftUI view (the karaoke sweep) in its own NSHostingView.
/// Its per-frame updates then lay out only this island, not the whole notch around it.
struct IsolatedHost<Content: View>: NSViewRepresentable {
    let content: Content

    func makeNSView(context: Context) -> IsolatedHostingView<Content> {
        IsolatedHostingView(rootView: content)
    }

    func updateNSView(_ view: IsolatedHostingView<Content>, context: Context) {
        view.rootView = content
    }
}

final class IsolatedHostingView<Content: View>: NSHostingView<Content> {
    required init(rootView: Content) {
        super.init(rootView: rootView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // The outer layout decides the size; never ask it to re-measure this island.
    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric)
    }

    override func invalidateIntrinsicContentSize() {}

    // Taps and drags belong to the notch around it.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

// MARK: - Karaoke line (static text, Core Animation sweep)

/// One lyric line whose karaoke light is a CAGradientLayer mask animated by the render server.
/// The text renders once per line; the sweep runs at full display rate with no app work per frame.
struct KaraokeTextView: NSViewRepresentable {
    enum Sweep: Equatable {
        /// Whole line dimmed (read-ahead preview).
        case dim
        /// Whole line lit (title, paused intro).
        case full
        /// Live line: progress follows `line` from song time `at` (read at `capturedAt`); animates while `playing`.
        case live(line: LyricLine, at: TimeInterval, rate: Double, playing: Bool, capturedAt: Date = Date())
    }

    let text: String
    let fontSize: CGFloat
    let sweep: Sweep
    var heavy = false
    var leading = false
    var dimOpacity: CGFloat = 0.45

    func makeNSView(context: Context) -> KaraokeNSView { KaraokeNSView() }

    func updateNSView(_ view: KaraokeNSView, context: Context) {
        view.configure(
            style: KaraokeText(text: text, fontSize: fontSize, heavy: heavy, leading: leading),
            sweep: sweep,
            dimOpacity: dimOpacity
        )
    }
}

struct KaraokeText: View, Equatable {
    var text = ""
    var fontSize: CGFloat = 12
    var heavy = false
    var leading = false

    /// Low enough that real lyric lines shrink to fit rather than end in "…".
    var minimumScale: CGFloat { heavy ? 0.35 : 0.5 }
    var nsFont: NSFont { NSFont.systemFont(ofSize: fontSize, weight: heavy ? .heavy : .semibold) }

    var body: some View {
        Text(text)
            .font(.system(size: fontSize, weight: heavy ? .heavy : .semibold))
            .foregroundColor(.white)
            .lineLimit(1)
            .minimumScaleFactor(minimumScale)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: leading ? .leading : .center)
    }
}

final class KaraokeNSView: NSView {
    private let host = IsolatedHostingView(rootView: KaraokeText())
    private let gradient = CAGradientLayer()
    private var style = KaraokeText()
    /// The live sweep now running, as song time at the reference date. Unchanged means steady playback.
    private var running: (line: LyricLine, anchor: TimeInterval, speed: Double)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        host.autoresizingMask = [.width, .height]
        addSubview(host)
        gradient.startPoint = CGPoint(x: 0, y: 0.5)
        gradient.endPoint = CGPoint(x: 1, y: 0.5)
        layer?.mask = gradient
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        host.frame = bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradient.frame = bounds
        spanGradientOverText()
        CATransaction.commit()
    }

    func configure(style: KaraokeText, sweep: KaraokeTextView.Sweep, dimOpacity: CGFloat) {
        if style != self.style {
            self.style = style
            host.rootView = style
            needsLayout = true
        }
        gradient.colors = [NSColor.white, NSColor.white, NSColor(white: 1, alpha: dimOpacity), NSColor(white: 1, alpha: dimOpacity)]
            .map(\.cgColor)
        applySweep(sweep)
    }

    private func applySweep(_ sweep: KaraokeTextView.Sweep) {
        var live: (line: LyricLine, now: TimeInterval, speed: Double, mediaNow: CFTimeInterval)?
        if case let .live(line, at, rate, playing, capturedAt) = sweep {
            let speed = playing ? max(0.1, rate) : 0
            let anchor = at - capturedAt.timeIntervalSinceReferenceDate * speed
            // Any SwiftUI redraw (hover, layout) re-sends the sweep. Restarting it each time made the light
            // stutter, so keep the running animation while the timing is the same.
            if let running = running, running.line == line, running.speed == speed,
               abs(running.anchor - anchor) < 0.008 {
                return
            }
            running = (line, anchor, speed)
            // Song time right now, not when SwiftUI built the view, paired with the same media time.
            let mediaNow = CACurrentMediaTime()
            live = (line, anchor + Date().timeIntervalSinceReferenceDate * speed, speed, mediaNow)
        } else {
            running = nil
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradient.removeAnimation(forKey: "sweep")
        switch sweep {
        case .dim:
            gradient.locations = Self.locations(0)
        case .full:
            gradient.locations = Self.locations(1)
        case .live:
            guard let live = live else { break }
            let (line, at, speed, mediaNow) = (live.line, live.now, live.speed, live.mediaNow)
            let start = line.sweepProgress(at: at)
            gradient.locations = Self.locations(start)
            if speed > 0, start < 1 {
                let frames = line.sweepKeyframes(from: at)
                let duration = (frames.times.last ?? 0) / speed
                if duration > 0.01, frames.values.count > 1 {
                    let animation = CAKeyframeAnimation(keyPath: "locations")
                    animation.values = frames.values.map(Self.locations)
                    animation.keyTimes = frames.times.map { NSNumber(value: $0 / (frames.times.last ?? 1)) }
                    animation.duration = duration
                    animation.calculationMode = .linear
                    // Starts at the moment `at` was read, so render/commit latency doesn't delay the light.
                    animation.beginTime = gradient.convertTime(mediaNow, from: nil)
                    animation.fillMode = .both
                    animation.isRemovedOnCompletion = false
                    // A lead-in (time before the line starts) keeps the first keyframe until singing begins.
                    gradient.add(animation, forKey: "sweep")
                }
            }
        }
        CATransaction.commit()
    }

    /// The light must travel across the drawn text, not the whole (wider) island.
    private func spanGradientOverText() {
        guard bounds.width > 0 else { return }
        let natural = (style.text as NSString).size(withAttributes: [.font: style.nsFont]).width
        let shrink = natural > bounds.width ? max(style.minimumScale, bounds.width / natural) : 1
        let drawn = min(bounds.width, natural * shrink)
        let left = style.leading ? 0 : (bounds.width - drawn) / 2
        gradient.startPoint = CGPoint(x: left / bounds.width, y: 0.5)
        gradient.endPoint = CGPoint(x: (left + drawn) / bounds.width, y: 0.5)
    }

    private static func locations(_ progress: Double) -> [NSNumber] {
        let p = min(1, max(0, progress))
        return [0, p, min(1, p + 0.04), 1].map { NSNumber(value: $0) }
    }
}
