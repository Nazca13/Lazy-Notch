import SwiftUI

struct SpectrumVisualizerView: View {
    let isPlaying: Bool
    let primaryColor: Color
    let secondaryColor: Color
    var barCount: Int = 5
    var maxHeight: CGFloat = 14
    var barWidth: CGFloat = 2.6
    /// False in calm mode: bars hold a still pattern instead of dancing.
    var animated = true

    var body: some View {
        SpectrumLayerView(
            barCount: barCount,
            barWidth: barWidth,
            color: NSColor(primaryColor),
            active: isPlaying,
            animated: animated
        )
        .frame(width: CGFloat(barCount) * barWidth * 1.8, height: maxHeight)
        .accessibilityHidden(true)
    }
}

