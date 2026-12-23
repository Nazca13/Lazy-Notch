import SwiftUI

/// Design tokens shared by every notch surface. Album palette drives accents; everything else is fixed.
enum NotchStyle {
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.58)
    static let textTertiary = Color.white.opacity(0.36)
    static let controlFill = Color.white.opacity(0.08)
    static let controlHover = Color.white.opacity(0.14)
    static let hairline = Color.white.opacity(0.10)
    static let track = Color.white.opacity(0.16)

    static let title = Font.system(size: 13, weight: .semibold)
    static let subtitle = Font.system(size: 11.5)
    static let caption = Font.system(size: 10, weight: .medium).monospacedDigit()
    static let label = Font.system(size: 11, weight: .medium)

    static let horizontalPadding: CGFloat = 18
    static let morph = Animation.interpolatingSpring(mass: 0.85, stiffness: 280, damping: 24)

    /// Karaoke sweep mask: lit up to `progress`, dimmed after. Applied to a single Text so both parts align.
    static func sweepMask(progress: CGFloat, dimOpacity: Double = 0.32) -> LinearGradient {
        let p = max(0, min(1, progress))
        return LinearGradient(
            stops: [
                .init(color: .white, location: 0),
                .init(color: .white, location: p),
                .init(color: .white.opacity(dimOpacity), location: min(1, p + 0.04)),
                .init(color: .white.opacity(dimOpacity), location: 1)
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }
}

/// Subtle press feedback without stealing the tap (unlike a zero-duration long-press gesture).
struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// Round glyph button with hover highlight, used for transport and utility controls.
struct NotchIconButton: View {
    let systemName: String
    let label: String
    var glyphSize: CGFloat = 12
    var diameter: CGFloat = 28
    var isActive = false
    var activeTint: Color = .white
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: glyphSize, weight: .semibold))
                .foregroundColor(isActive ? activeTint : .white.opacity(isHovering ? 0.95 : 0.62))
                .frame(width: diameter, height: diameter)
                .background(
                    Circle().fill(isHovering || isActive ? NotchStyle.controlHover : Color.clear)
                )
                .contentShape(Circle())
        }
        .buttonStyle(PressableButtonStyle())
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovering)
        .help(label)
        .accessibilityLabel(label)
    }
}

/// A spinning vinyl record with the cover as its center label.
/// The spin is a Core Animation layer animation: it pauses in place and costs the app nothing per frame.
struct VinylArtworkView: View {
    let image: NSImage?
    let track: TrackInfo?
    let labelColor: Color
    let size: CGFloat
    /// False in calm mode: the record stays still.
    var animated = true

    var body: some View {
        RecordLayerView(
            image: image,
            labelColor: NSColor(labelColor),
            size: size,
            spinning: track?.isPlaying == true && animated
        )
        .frame(width: size, height: size)
        // Light reflection stays still while the record turns underneath it.
        .overlay(
            AngularGradient(
                gradient: Gradient(colors: [
                    .clear, .white.opacity(0.14), .clear, .clear, .white.opacity(0.08), .clear, .clear
                ]),
                center: .center,
                angle: .degrees(-30)
            )
            .clipShape(Circle())
            .blendMode(.screen)
            .allowsHitTesting(false)
        )
        .overlay(Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5))
        .accessibilityHidden(true)
    }
}

/// Album artwork with brand-gradient placeholder when the source provides none.
struct ArtworkView: View {
    let image: NSImage?
    let palette: AlbumPalette
    let size: CGFloat
    let cornerRadius: CGFloat

    var body: some View {
        Group {
            if let image = image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Color.white.opacity(0.1)
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.system(size: size * 0.42, weight: .medium))
                            .foregroundColor(.white.opacity(0.5))
                    )
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(NotchStyle.hairline, lineWidth: 0.5)
        )
    }
}

/// Trackpad taps for moments that "click into place": docking, size detents.
enum Haptics {
    static func tick() {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }
}

/// Grab bar under the open notch: drag down to grow, up to shrink; double-click for Medium.
struct NotchResizeHandle: View {
    @ObservedObject var viewModel: NotchViewModel

    @State private var startScale: Double?
    @State private var isHovering = false

    var body: some View {
        Capsule(style: .continuous)
            .fill(Color.white.opacity(isHovering || startScale != nil ? 0.6 : 0.22))
            .frame(width: startScale != nil ? 44 : 36, height: 4)
            .frame(width: 90, height: 16)
            .contentShape(Rectangle())
            .onHover { hovering in
                isHovering = hovering
                if hovering { NSCursor.resizeUpDown.push() } else { NSCursor.pop() }
            }
            .onDisappear {
                if isHovering { NSCursor.pop() }
            }
            .gesture(
                // Window coordinates: the pill scales while you drag, the window does not.
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { value in
                        if startScale == nil {
                            startScale = viewModel.notchScale
                            viewModel.isDraggingPanel = true
                        }
                        let proposed = NotchSizePreset.snapped((startScale ?? 1) + Double(value.translation.height) / 500)
                        guard proposed != viewModel.notchScale else { return }
                        if NotchSizePreset.matching(proposed) != nil { Haptics.tick() }
                        viewModel.notchScale = proposed
                    }
                    .onEnded { _ in
                        startScale = nil
                        viewModel.isDraggingPanel = false
                    }
            )
            .onTapGesture(count: 2) {
                viewModel.notchScale = NotchSizePreset.medium.scale
                Haptics.tick()
            }
            .animation(.easeOut(duration: 0.15), value: isHovering)
            .help("Drag to resize (\(NotchSizePreset.percent(viewModel.notchScale))). Double-click for \(NotchSizePreset.percent(NotchSizePreset.medium.scale)).")
            .accessibilityLabel("Resize notch")
    }
}

/// Record sleeve (the cover) with the vinyl sliding out while the song plays and back in on pause.
/// The sleeve tilts in 3D as the record comes out; all of it is cheap transforms, no extra rendering.
struct RecordSleeveView: View {
    let image: NSImage?
    let track: TrackInfo?
    let palette: AlbumPalette
    let size: CGFloat
    var animated = true

    var body: some View {
        let isPlaying = track?.isPlaying == true
        ZStack(alignment: .leading) {
            VinylArtworkView(image: image, track: track, labelColor: palette.primary, size: size * 0.94, animated: animated)
                .offset(x: isPlaying ? size * 0.42 : size * 0.1)
                .shadow(color: .black.opacity(0.4), radius: 3, x: 1, y: 1)
            ArtworkView(image: image, palette: palette, size: size, cornerRadius: 6)
                .rotation3DEffect(
                    .degrees(isPlaying ? -16 : 0),
                    axis: (x: 0, y: 1, z: 0),
                    anchor: .leading,
                    perspective: 0.6
                )
                .shadow(color: .black.opacity(0.5), radius: 6, x: 3, y: 2)
        }
        .frame(width: size * 1.42, height: size, alignment: .leading)
        .animation(.interpolatingSpring(mass: 0.8, stiffness: 170, damping: 17), value: isPlaying)
    }
}

