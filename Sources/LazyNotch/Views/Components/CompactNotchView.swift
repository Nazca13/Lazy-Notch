import SwiftUI

struct CompactNotchView: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject private var timers: TimersModel

    init(viewModel: NotchViewModel) {
        self.viewModel = viewModel
        self.timers = viewModel.timers
    }

    var body: some View {
        if viewModel.showsCompactLyrics {
            lyricsLayout
        } else {
            standardLayout
        }
    }

    // MARK: - Live lyrics (sing along while working)

    @ViewBuilder
    private var lyricsLayout: some View {
        if viewModel.hasPhysicalNotch && !viewModel.isFloatingDetached {
            // Camera housing in the middle of the top row; lyric line underneath it.
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    vinyl(size: 20)
                    Spacer(minLength: max(120, viewModel.layoutNotchSize.width - 12))
                    trailing(isIdle: false)
                }
                .frame(height: max(28, viewModel.layoutNotchSize.height))
                CompactLyricLine(viewModel: viewModel)
                    .frame(height: 24)
            }
            .padding(.horizontal, 14)
        } else {
            HStack(spacing: 10) {
                vinyl(size: viewModel.isIdle ? 20 : 24)
                CompactLyricLine(viewModel: viewModel)
                trailing(isIdle: viewModel.isIdle)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func vinyl(size: CGFloat) -> some View {
        VinylArtworkView(
            image: viewModel.albumImage,
            track: viewModel.track,
            labelColor: viewModel.palette.primary,
            size: size,
            animated: !viewModel.reduceMotion
        )
    }

    // MARK: - Standard compact

    private var standardLayout: some View {
        let isIdle = viewModel.isIdle
        let mag = viewModel.magneticProximity

        return HStack(spacing: 8) {
            leading(isIdle: isIdle, magnetic: mag)

            if viewModel.hasPhysicalNotch && !viewModel.isFloatingDetached {
                // Leave the camera housing empty; content lives in the wings.
                Spacer(minLength: max(120, viewModel.layoutNotchSize.width - 12))
            } else {
                center(isIdle: isIdle, magnetic: mag)
            }

            trailing(isIdle: isIdle)
        }
        .padding(.horizontal, viewModel.isFloatingDetached ? 12 : 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func leading(isIdle: Bool, magnetic: CGFloat) -> some View {
        if viewModel.track != nil {
            vinyl(size: isIdle ? 18 : 22 + magnetic * 2)
        } else {
            Color.clear.frame(width: 14, height: 14)
        }
    }

    @ViewBuilder
    private func center(isIdle: Bool, magnetic: CGFloat) -> some View {
        if let track = viewModel.track, !isIdle || magnetic > 0.25 {
            Text(track.displayTitle)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(.white.opacity(0.9))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity)
                .transition(.opacity)
        } else {
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func trailing(isIdle: Bool) -> some View {
        if !viewModel.droppedFiles.isEmpty && !viewModel.isPlaying {
            HStack(spacing: 3) {
                Image(systemName: "tray.full.fill")
                    .font(.system(size: 10, weight: .semibold))
                Text("\(viewModel.droppedFiles.count)")
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
            }
            .foregroundColor(viewModel.palette.accent)
        } else if timers.badge != nil {
            TimerBadgeView(timers: timers, tint: viewModel.palette.accent, size: isIdle ? 13 : 15)
        } else if viewModel.track != nil {
            SpectrumVisualizerView(
                isPlaying: viewModel.isPlaying,
                primaryColor: viewModel.palette.primary,
                secondaryColor: viewModel.palette.accent,
                barCount: 4,
                maxHeight: isIdle ? 9 : 13,
                barWidth: 2.4,
                animated: !viewModel.reduceMotion
            )
        } else {
            Color.clear.frame(width: 14, height: 14)
        }
    }
}

struct AutoPeekNotchView: View {
    @ObservedObject var viewModel: NotchViewModel

    var body: some View {
        if let message = viewModel.bannerMessage {
            HStack(spacing: 12) {
                Image(systemName: viewModel.bannerSymbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(viewModel.palette.accent)
                    .frame(width: 40, height: 40)
                Text(message)
                    .font(NotchStyle.title)
                    .foregroundColor(NotchStyle.textPrimary)
                    .lineLimit(2)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            trackBanner
        }
    }

    private var trackBanner: some View {
        HStack(spacing: 12) {
            VinylArtworkView(image: viewModel.albumImage, track: viewModel.track, labelColor: viewModel.palette.primary, size: 40, animated: !viewModel.reduceMotion)

            VStack(alignment: .leading, spacing: 2) {
                Text(viewModel.track?.displayTitle ?? "Now Playing")
                    .font(NotchStyle.title)
                    .foregroundColor(NotchStyle.textPrimary)
                    .lineLimit(1)
                Text(viewModel.track?.displayArtist ?? "LazyNotch")
                    .font(NotchStyle.subtitle)
                    .foregroundColor(NotchStyle.textSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            SpectrumVisualizerView(
                isPlaying: viewModel.isPlaying,
                primaryColor: viewModel.palette.primary,
                secondaryColor: viewModel.palette.accent,
                barCount: 4,
                maxHeight: 16,
                barWidth: 3,
                animated: !viewModel.reduceMotion
            )
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The current synced lyric line with karaoke sweep; slides up when the line changes.
struct CompactLyricLine: View {
    @ObservedObject var viewModel: NotchViewModel
    /// The line shown dimmed to read ahead (once the current line is sung and it is close).
    /// Stored by id, not as a flag: a flag still set when the line advances flashed the line after next.
    @State private var upNextID: Int?

    var body: some View {
        let lines = viewModel.lyricsLines
        let index = viewModel.activeLyricIndex.flatMap { lines.indices.contains($0) ? $0 : nil }
        let current = index.map { lines[$0] }
        let nextIndex = (index ?? -1) + 1
        let next = lines.indices.contains(nextIndex) ? lines[nextIndex] : nil
        let previewing = next != nil && next?.id == upNextID
        let shown = previewing ? next : current
        let text = shown?.text.trimmingCharacters(in: .whitespaces) ?? ""
        // Before the first line (intro) show the title; instrumental gaps show a note.
        let display = shown == nil ? (viewModel.track?.displayTitle ?? "") : (text.isEmpty ? "♪" : text)

        KaraokeTextView(text: display, fontSize: 12.5, sweep: sweep(previewing: previewing, current: current))
            .opacity(shown == nil ? 0.6 : 1)
            .frame(maxWidth: .infinity)
            .id(shown?.id ?? -1)
            .transition(.asymmetric(
                insertion: .move(edge: .bottom).combined(with: .opacity),
                removal: .move(edge: .top).combined(with: .opacity)
            ))
            .clipped()
            .task(id: upNextKey(index: index)) {
                await scheduleUpNext(current: current, next: next)
            }
    }

    private func sweep(previewing: Bool, current: LyricLine?) -> KaraokeTextView.Sweep {
        if previewing { return .dim }
        guard let current = current, let track = viewModel.track else { return .full }
        return .live(
            line: current,
            at: viewModel.lyricsTime(),
            rate: track.playbackRate,
            playing: viewModel.isPlaying
        )
    }

    /// Re-plans whenever the line, play state, position or timing fix changes.
    private func upNextKey(index: Int?) -> String {
        let track = viewModel.track
        return "\(index ?? -1)|\(viewModel.isPlaying)|\(viewModel.lyricsOffset + viewModel.globalLyricsOffset)|\(track?.baseElapsedTime ?? 0)|\(track?.lastUpdateTimestamp.timeIntervalSince1970 ?? 0)"
    }

    /// Only changes `upNextID` when the answer changes, so a position update mid-preview doesn't
    /// hide and re-show the line (it used to slide in twice).
    private func scheduleUpNext(current: LyricLine?, next: LyricLine?) async {
        guard let next = next, let at = LyricLine.upNextTime(current: current, next: next) else {
            if upNextID != nil { upNextID = nil }
            return
        }
        let wait = (at - viewModel.lyricsTime()) / max(0.1, viewModel.track?.playbackRate ?? 1)
        if wait > 0 {
            if upNextID != nil { upNextID = nil }
            guard viewModel.isPlaying else { return }
            try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
            guard !Task.isCancelled else { return }
        }
        if upNextID != next.id {
            withAnimation(.easeInOut(duration: 0.25)) { upNextID = next.id }
        }
    }
}

