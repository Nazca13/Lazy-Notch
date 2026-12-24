import AppKit
import SwiftUI

/// Big, resizable sing-along window: drag it anywhere, make it as large as you like.
/// Type scales with the window, so it works as a small corner panel or full-screen karaoke.
struct SingModeView: View {
    @ObservedObject var viewModel: NotchViewModel

    var body: some View {
        GeometryReader { geo in
            let scale = min(1.8, max(0.7, min(geo.size.width / 640, geo.size.height / 400)))
            ZStack {
                backdrop
                VStack(alignment: .leading, spacing: 0) {
                    header(scale: scale)
                    Spacer(minLength: 12 * scale)
                    lyrics(scale: scale)
                    Spacer(minLength: 12 * scale)
                    LyricsTimingControl(viewModel: viewModel)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .padding(.horizontal, 28 * scale)
                .padding(.top, 34)
                .padding(.bottom, 18)
            }
        }
        .frame(minWidth: 420, minHeight: 260)
        .background(Color.black)
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var backdrop: some View {
        if let image = viewModel.albumImage {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .blur(radius: 70)
                .opacity(0.45)
                .overlay(Color.black.opacity(0.35))
                .clipped()
        }
    }

    private func header(scale: CGFloat) -> some View {
        HStack(spacing: 12) {
            VinylArtworkView(
                image: viewModel.albumImage,
                track: viewModel.track,
                labelColor: viewModel.palette.primary,
                size: 40 * scale,
                animated: !viewModel.reduceMotion
            )
            VStack(alignment: .leading, spacing: 2) {
                Text(viewModel.track?.displayTitle ?? "Nothing playing")
                    .font(.system(size: 15 * scale, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text(viewModel.track?.displayArtist ?? "Start a song to sing along")
                    .font(.system(size: 12 * scale))
                    .foregroundColor(NotchStyle.textSecondary)
                    .lineLimit(1)
            }
        }
    }

    @ViewBuilder
    private func lyrics(scale: CGFloat) -> some View {
        if viewModel.lyricsStatus == .synced, !viewModel.lyricsLines.isEmpty {
            // Re-rendered only when the line changes; the sweep itself is Core Animation.
            stack(now: Date(), scale: scale)
        } else {
            Text(placeholder)
                .font(.system(size: 18 * scale, weight: .semibold))
                .foregroundColor(NotchStyle.textSecondary)
        }
    }

    private var placeholder: String {
        switch viewModel.lyricsStatus {
        case .loading: return "Finding lyrics…"
        case .plain: return "These lyrics have no timing, so they can't follow the song."
        case .notFound: return "No lyrics found for this song."
        default: return "Lyrics appear here while a song plays."
        }
    }

    private func stack(now: Date, scale: CGFloat) -> some View {
        let active = viewModel.activeLyricIndex ?? -1
        let time = viewModel.lyricsTime(at: now)
        // Values, not indices: lyrics can change between renders (new song, picked lyrics).
        let window = viewModel.lyricsLines.window(around: viewModel.activeLyricIndex, before: 1, after: 2)

        return VStack(alignment: .leading, spacing: 10 * scale) {
            ForEach(window) { item in
                let line = item.line
                let index = item.index
                let isActive = index == active
                VStack(alignment: .leading, spacing: 2) {
                    if isActive, let original = viewModel.originalText(for: line) {
                        Text(original)
                            .font(.system(size: 15 * scale, weight: .medium))
                            .foregroundColor(NotchStyle.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.4)
                    }
                    if isActive {
                        KaraokeTextView(
                            text: line.text.isEmpty ? "♪" : line.text,
                            fontSize: 36 * scale,
                            sweep: .live(line: line, at: time, rate: viewModel.track?.playbackRate ?? 1,
                                         playing: viewModel.isPlaying),
                            heavy: true,
                            leading: true,
                            dimOpacity: 0.4
                        )
                        .frame(height: 46 * scale)
                    } else {
                        Text(line.text.isEmpty ? "♪" : line.text)
                            .font(.system(size: 22 * scale, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.3)
                            .opacity(index < active ? 0.3 : 0.45)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture { viewModel.seek(toLyric: line) }
                .id(line.id)
                .transition(.opacity.combined(with: .offset(y: 16 * scale)))
            }
        }
        .animation(.interpolatingSpring(mass: 0.7, stiffness: 200, damping: 22), value: active)
    }
}

/// "Lyrics early/late" fix for this song: − / + in quarter seconds, click the value to reset.
struct LyricsTimingControl: View {
    @ObservedObject var viewModel: NotchViewModel
    var compact = false

    var body: some View {
        HStack(spacing: 2) {
            NotchIconButton(systemName: "minus", label: "Show lyrics later", glyphSize: 9, diameter: 22) {
                viewModel.adjustLyricsOffset(by: -0.25)
            }
            Button(action: { viewModel.resetLyricsOffset() }) {
                Text(offsetLabel)
                    .font(NotchStyle.caption)
                    .foregroundColor(viewModel.lyricsOffset == 0 ? NotchStyle.textTertiary : .white)
                    .frame(minWidth: 40)
            }
            .buttonStyle(.plain)
            .help("Lyrics timing for this song. Click to reset.")
            NotchIconButton(systemName: "plus", label: "Show lyrics earlier", glyphSize: 9, diameter: 22) {
                viewModel.adjustLyricsOffset(by: 0.25)
            }
            if !compact {
                NotchIconButton(systemName: "magnifyingglass", label: "Wrong lyrics? Search for the right ones", glyphSize: 10, diameter: 22) {
                    viewModel.onOpenLyricsSearch?()
                }
            }
        }
        .padding(.horizontal, 4)
        .background(Capsule().fill(Color.black.opacity(0.35)))
    }

    private var offsetLabel: String {
        if viewModel.lyricsOffset == 0 { return "Timing" }
        return String(format: "%+.2fs", viewModel.lyricsOffset)
    }
}
