import AppKit
import SwiftUI

/// Where the notch takes its accent colors from.
enum AccentSource: String, CaseIterable, Identifiable {
    case album
    case brand
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .album: return "Album artwork"
        case .brand: return "LazyNotch"
        case .custom: return "Custom"
        }
    }
}

/// Plain sRGB triple so colors persist in UserDefaults and stay testable without AppKit.
struct RGBColor: Equatable {
    var red: Double
    var green: Double
    var blue: Double

    static let black = RGBColor(red: 0, green: 0, blue: 0)
    static let brandViolet = RGBColor(red: 0.55, green: 0.36, blue: 0.98)

    var color: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: 1) }

    var array: [Double] { [red, green, blue] }

    init(red: Double, green: Double, blue: Double) {
        self.red = min(max(red, 0), 1)
        self.green = min(max(green, 0), 1)
        self.blue = min(max(blue, 0), 1)
    }

    init?(array: [Double]?) {
        guard let a = array, a.count == 3 else { return nil }
        self.init(red: a[0], green: a[1], blue: a[2])
    }

    init(_ color: Color) {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? .black
        self.init(red: Double(ns.redComponent), green: Double(ns.greenComponent), blue: Double(ns.blueComponent))
    }

    /// Multiplies channels so the brightest one is at most `maxBrightness` (HSB value), keeping hue.
    func capped(brightness maxBrightness: Double) -> RGBColor {
        let value = max(red, green, blue)
        guard value > maxBrightness, value > 0 else { return self }
        let k = maxBrightness / value
        return RGBColor(red: red * k, green: green * k, blue: blue * k)
    }

    func mixed(with other: RGBColor, amount: Double) -> RGBColor {
        RGBColor(
            red: red + (other.red - red) * amount,
            green: green + (other.green - green) * amount,
            blue: blue + (other.blue - blue) * amount
        )
    }
}

/// Named detents on the size slider; the whole notch (layout and text) scales together.
enum NotchSizePreset: String, CaseIterable, Identifiable {
    case small
    case medium
    case large

    var id: String { rawValue }

    var title: String {
        switch self {
        case .small: return "Small"
        case .medium: return "Medium"
        case .large: return "Large"
        }
    }

    var scale: Double {
        switch self {
        case .small: return 0.8
        case .medium: return 0.9
        case .large: return 1.0
        }
    }

    /// Upper end of the slider, for big external displays. The panel canvas is sized for it.
    static let largestScale = 2.0
    /// Free range for the size slider and resize handle; presets are points inside it.
    static let scaleRange: ClosedRange<Double> = 0.7...largestScale

    /// "85%": how sizes are shown to the user.
    static func percent(_ scale: Double) -> String {
        "\(Int((scale * 100).rounded()))%"
    }

    static func clamped(_ scale: Double) -> Double {
        min(max(scale, scaleRange.lowerBound), scaleRange.upperBound)
    }

    /// The preset this scale matches, or nil for a custom size.
    static func matching(_ scale: Double) -> NotchSizePreset? {
        allCases.first { abs($0.scale - scale) < 0.005 }
    }

    /// Snaps to a preset when the drag lands within `tolerance` of it (a detent), else keeps the value.
    static func snapped(_ scale: Double, tolerance: Double = 0.015) -> Double {
        let value = clamped(scale)
        return allCases.first { abs($0.scale - value) <= tolerance }?.scale ?? value
    }
}

/// How eagerly the notch reacts to the pointer. Low suits menu-bar-heavy work; High feels like the Dock.
enum HoverSensitivity: String, CaseIterable, Identifiable {
    case low
    case medium
    case high

    var id: String { rawValue }

    var title: String {
        switch self {
        case .low: return "Low"
        case .medium: return "Medium"
        case .high: return "High"
        }
    }

    /// Pointer must rest this long on the pill before it expands.
    var expandDelay: TimeInterval {
        switch self {
        case .low: return 0.7
        case .medium: return 0.35
        case .high: return 0.15
        }
    }

    /// Distance (pt) at which the pill starts to grow toward the pointer.
    var magneticRadius: CGFloat {
        switch self {
        case .low: return 40
        case .medium: return 80
        case .high: return 130
        }
    }

    /// Extra margin (pt) around the pill that still counts as "on the notch".
    var hoverPadding: CGFloat {
        switch self {
        case .low, .medium: return 0
        case .high: return 6
        }
    }
}

enum NotchAppearance {
    /// Text is always white, so the notch surface must stay dark enough to read on.
    static let maxSurfaceBrightness = 0.35

    static func readableSurface(_ color: RGBColor) -> RGBColor {
        color.capped(brightness: maxSurfaceBrightness)
    }

    /// Builds a full palette from one picked color: deeper secondary, lighter accent.
    static func palette(from color: RGBColor) -> AlbumPalette {
        AlbumPalette(
            primary: color.color,
            secondary: color.mixed(with: .black, amount: 0.35).color,
            accent: color.mixed(with: RGBColor(red: 1, green: 1, blue: 1), amount: 0.3).color
        )
    }
}
