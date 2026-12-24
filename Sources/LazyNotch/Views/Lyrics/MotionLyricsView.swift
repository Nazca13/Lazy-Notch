import SwiftUI

/// Sing-along view: the current line big and bold with a karaoke sweep, one line of context above,
/// two lines of look-ahead below. Left-aligned like a lyric sheet, so the eye always starts in one place.
struct MotionLyricsView: View {
    @ObservedObject var viewModel: NotchViewModel

    var body: some View {
        // No per-frame timeline: the active line's light is a Core Animation sweep.
        lyricsStack(now: Date())
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func lyricsStack(now: Date) -> some View {
        let activeIdx = viewModel.activeLyricIndex ?? -1
        let elapsed = viewModel.lyricsTime(at: now)
        // Values, not indices: lyrics can change between renders (new song, picked lyrics).
        let window = viewModel.lyricsLines.window(around: viewModel.activeLyricIndex, before: 1, after: 2)

        return VStack(alignment: .leading, spacing: 6) {
            ForEach(window) { item in
                kineticLine(line: item.line, elapsed: elapsed, offsetFromActive: item.index - activeIdx)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        viewModel.seek(toLyric: item.line)
                    }
                    .help("Jump to this line")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .animation(.interpolatingSpring(mass: 0.7, stiffness: 220, damping: 22), value: activeIdx)
    }

    private func kineticLine(line: LyricLine, elapsed: TimeInterval, offsetFromActive: Int) -> some View {
        let isActive = offsetFromActive == 0
        let distance = abs(offsetFromActive)
        let opacity: Double = isActive ? 1 : (offsetFromActive < 0 ? 0.28 : (distance == 1 ? 0.5 : 0.3))
        let blurRadius: CGFloat = distance >= 2 ? 0.8 : 0

        let text = line.text.trimmingCharacters(in: .whitespaces)

        return VStack(alignment: .leading, spacing: 1) {
            // Original script (e.g. 夜に駆ける) in small type above the romaji being sung.
            if isActive, let original = viewModel.originalText(for: line) {
                Text(original)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(NotchStyle.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
            }
            if isActive {
                KaraokeTextView(
                    text: text.isEmpty ? "♪" : text,
                    fontSize: 19,
                    sweep: .live(line: line, at: elapsed, rate: viewModel.track?.playbackRate ?? 1,
                                 playing: viewModel.isPlaying),
                    heavy: true,
                    leading: true,
                    dimOpacity: 0.4
                )
                .frame(height: 25)
            } else {
                Text(text.isEmpty ? "♪" : text)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
            }
        }
            .frame(maxWidth: .infinity, alignment: .leading)
            .blur(radius: blurRadius)
            .opacity(opacity)
            .transition(.opacity.combined(with: .offset(y: 10)))
    }
}
