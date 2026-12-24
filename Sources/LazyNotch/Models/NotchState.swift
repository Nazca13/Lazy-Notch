import AppKit
import CoreGraphics
import Foundation

enum NotchVisualState: String, Equatable {
    case compact
    case peek
    case expanded
    case dropShelf
    case timers
}

enum LyricsDisplayMode: String, CaseIterable, Identifiable {
    case motionGraphic = "motionGraphic"
    case standard = "standard"
    case hidden = "hidden"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .motionGraphic: return "Motion Graphic"
        case .standard: return "Standard"
        case .hidden: return "Hidden"
        }
    }

    var systemImageName: String {
        switch self {
        case .motionGraphic: return "sparkles"
        case .standard: return "text.alignleft"
        case .hidden: return "eye.slash"
        }
    }

    var next: LyricsDisplayMode {
        switch self {
        case .motionGraphic: return .standard
        case .standard: return .hidden
        case .hidden: return .motionGraphic
        }
    }
}

struct NotchMetrics: Equatable {
    // Sized for the largest scale (expanded pill + physical-notch inset + shadow at 100%, times largestScale).
    static let canvasSize = CGSize(
        width: 560 * CGFloat(NotchSizePreset.largestScale),
        height: 360 * CGFloat(NotchSizePreset.largestScale)
    )
    static let expandedWidth: CGFloat = 480
    static let topSnapThreshold: CGFloat = 28
    static let compactLyricsMaxWidth: CGFloat = 640
    static let compactLyricsFont = NSFont.systemFont(ofSize: 12.5, weight: .semibold)

    /// Natural width of a compact lyric line, used to size the pill around it.
    static func compactLyricsTextWidth(_ text: String) -> CGFloat {
        let trimmed = text.trimmingCharacters(in: .whitespaces) as NSString
        return ceil(trimmed.size(withAttributes: [.font: compactLyricsFont]).width)
    }

    static func size(
        for state: NotchVisualState,
        magneticProximity: CGFloat,
        lyricsVisible: Bool,
        hasPhysicalNotch: Bool,
        physicalNotchSize: CGSize,
        isIdle: Bool,
        isFloatingDetached: Bool,
        topInset: CGFloat = 0,
        compactLyrics: Bool = false,
        compactLyricsTextWidth: CGFloat = 0,
        maxWidth: CGFloat = .greatestFiniteMagnitude
    ) -> CGSize {
        let clampedMagnetic = max(0, min(1, magneticProximity))

        switch state {
        case .compact where compactLyrics:
            // Live lyric strip: stays readable even when idle, only breathes a little.
            // Grows with long lines (up to compactLyricsMaxWidth) so lyrics are never cut off.
            let widest = min(maxWidth, compactLyricsMaxWidth)
            if hasPhysicalNotch && !isFloatingDetached {
                let baseWidth = max(340, physicalNotchSize.width + 120, compactLyricsTextWidth * 0.9 + 36)
                return CGSize(
                    width: min(widest, baseWidth) + clampedMagnetic * 24,
                    height: max(28, physicalNotchSize.height) + 26 + clampedMagnetic * 4
                )
            }
            let baseWidth = max(isIdle ? 340 : 380, compactLyricsTextWidth * 0.9 + 104)
            return CGSize(
                width: min(widest, baseWidth) + clampedMagnetic * 30,
                height: (isIdle ? 30 : 34) + clampedMagnetic * 6
            )

        case .compact:
            if hasPhysicalNotch && !isFloatingDetached {
                let baseWidth = max(180, physicalNotchSize.width)
                let idleWings: CGFloat = isIdle ? 42 : 68
                let magneticBoost: CGFloat = clampedMagnetic * 34
                let baseHeight = max(28, physicalNotchSize.height)
                return CGSize(
                    width: baseWidth + idleWings + magneticBoost,
                    height: baseHeight + clampedMagnetic * 6
                )
            } else {
                // Dock-like resting pill that gently shrinks when idle and magnifies magnetically
                let baseWidth: CGFloat = isIdle ? 132 : 186
                let baseHeight: CGFloat = isIdle ? 24 : 32
                return CGSize(
                    width: baseWidth + clampedMagnetic * 48,
                    height: baseHeight + clampedMagnetic * 10
                )
            }

        case .peek:
            return CGSize(width: 360, height: 64 + topInset)

        case .expanded:
            let height: CGFloat = lyricsVisible ? 288 : 156
            return CGSize(width: expandedWidth, height: height + topInset)

        case .dropShelf:
            return CGSize(width: 440, height: 164 + topInset)

        case .timers:
            return CGSize(width: 440, height: 172 + topInset)
        }
    }

    static func bottomCornerRadius(
        for state: NotchVisualState,
        magneticProximity: CGFloat,
        isIdle: Bool
    ) -> CGFloat {
        let clampedMagnetic = max(0, min(1, magneticProximity))
        switch state {
        case .compact:
            return (isIdle ? 11 : 13) + clampedMagnetic * 3
        case .peek:
            return 22
        case .expanded, .dropShelf, .timers:
            return 28
        }
    }

    static func topEarRadius(
        for state: NotchVisualState,
        isFloatingDetached: Bool
    ) -> CGFloat {
        if isFloatingDetached {
            return 0
        }
        switch state {
        case .compact: return 8
        case .peek: return 11
        case .expanded, .dropShelf, .timers: return 14
        }
    }

    /// Clamps a panel origin so the notch remains reachable on screen.
    static func clampedOrigin(
        _ origin: CGPoint,
        panelSize: CGSize,
        visibleWidth: CGFloat,
        visibleHeight: CGFloat,
        screenFrame: CGRect
    ) -> CGPoint {
        let minX = screenFrame.minX - (panelSize.width - min(visibleWidth, panelSize.width)) / 2 + 8
        let maxX = screenFrame.maxX - (panelSize.width + min(visibleWidth, panelSize.width)) / 2 - 8
        let clampedX = min(max(origin.x, min(minX, maxX)), max(minX, maxX))

        let topDockedY = screenFrame.maxY - panelSize.height
        let minY = screenFrame.minY + 12 - (panelSize.height - visibleHeight)
        let clampedY = min(max(origin.y, minY), topDockedY)

        return CGPoint(x: clampedX, y: clampedY)
    }

    static func isNearTopEdge(originY: CGFloat, panelHeight: CGFloat, screenMaxY: CGFloat) -> Bool {
        let topDockedY = screenMaxY - panelHeight
        return abs(topDockedY - originY) <= topSnapThreshold
    }
}
