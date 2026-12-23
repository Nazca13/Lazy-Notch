import AppKit
import SwiftUI

/// Lyrics-first player: who is singing on top, the line to sing in the middle,
/// transport at the bottom. Utility actions stay small in the top-right corner.
struct ExpandedNotchView: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject private var timers: TimersModel
    let onResetPosition: () -> Void

    init(viewModel: NotchViewModel, onResetPosition: @escaping () -> Void) {
        self.viewModel = viewModel
        self.timers = viewModel.timers
        self.onResetPosition = onResetPosition
    }

    @State private var isScrubbing = false
    @State private var scrubValue: TimeInterval = 0
    @State private var isHoveringTimeline = false

    var body: some View {
        VStack(spacing: 0) {
            if let track = viewModel.track {
                header(track: track)

                if viewModel.lyricsMode != .hidden {
                    LyricsContainerView(viewModel: viewModel)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.top, 10)
                        .transition(.opacity)
                } else {
                    Spacer(minLength: 10)
                }

                timelineBar(track: track)
                    .padding(.top, 8)
                transport(track: track)
                    .padding(.top, 2)
            } else {
                emptyState
            }
        }
        .padding(.horizontal, NotchStyle.horizontalPadding)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .overlay(alignment: .bottom) {
            NotchResizeHandle(viewModel: viewModel)
        }
        .background(artworkBackdrop)
    }

    // MARK: - Backdrop

    /// The cover itself, blurred far out of focus: color comes from the song, not from decoration.
    @ViewBuilder
    private var artworkBackdrop: some View {
        if let image = viewModel.albumImage {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .blur(radius: 48)
                .opacity(0.38)
                .overlay(Color.black.opacity(0.35))
                .allowsHitTesting(false)
        }
    }

    // MARK: - Header

    private func header(track: TrackInfo) -> some View {
        HStack(spacing: 12) {
            RecordSleeveView(image: viewModel.albumImage, track: track, palette: viewModel.palette, size: 44, animated: !viewModel.reduceMotion)

            VStack(alignment: .leading, spacing: 2) {
                Text(track.displayTitle)
                    .font(NotchStyle.title)
                    .foregroundColor(NotchStyle.textPrimary)
                    .lineLimit(1)
                Text(track.displayArtist)
                    .font(NotchStyle.subtitle)
                    .foregroundColor(NotchStyle.textSecondary)
                    .lineLimit(1)
            }
            .help(track.album.isEmpty ? track.displayArtist : "\(track.displayArtist), \(track.album)")

            Spacer(minLength: 8)

            utilityButtons
        }
    }

    private var utilityButtons: some View {
        HStack(spacing: 2) {
            if viewModel.isFloatingDetached {
                NotchIconButton(systemName: "arrow.up.to.line", label: "Dock to the menu bar", glyphSize: 11, diameter: 26, action: onResetPosition)
            }
            NotchIconButton(
                systemName: "timer",
                label: "Pomodoro, timer and stopwatch",
                glyphSize: 11,
                diameter: 26,
                isActive: timers.badge != nil,
                activeTint: viewModel.palette.accent
            ) {
                viewModel.toggleTimersPanel()
            }
            NotchIconButton(
                systemName: "music.mic",
                label: viewModel.isSingModeOpen ? "Close Sing mode" : "Sing mode: big lyrics in their own window",
                glyphSize: 11,
                diameter: 26,
                isActive: viewModel.isSingModeOpen,
                activeTint: .white
            ) {
                viewModel.onToggleSingMode?()
            }
            NotchIconButton(
                systemName: viewModel.lyricsMode == .hidden ? "text.quote" : viewModel.lyricsMode.systemImageName,
                label: "Lyrics: \(viewModel.lyricsMode.title). Click to switch.",
                glyphSize: 11,
                diameter: 26,
                isActive: viewModel.lyricsMode != .hidden,
                activeTint: .white
            ) {
                viewModel.cycleLyricsMode()
            }
            NotchIconButton(
                systemName: viewModel.droppedFiles.isEmpty ? "tray" : "tray.full.fill",
                label: viewModel.droppedFiles.isEmpty ? "Open the file shelf" : "Open the file shelf (\(viewModel.droppedFiles.count) files)",
                glyphSize: 11,
                diameter: 26,
                isActive: !viewModel.droppedFiles.isEmpty,
                activeTint: viewModel.palette.accent
            ) {
                viewModel.toggleDropShelfTab()
            }
        }
    }

    // MARK: - Transport

    private func transport(track: TrackInfo) -> some View {
        HStack(spacing: 22) {
            NotchIconButton(systemName: "backward.fill", label: "Previous track", glyphSize: 14, diameter: 32) {
                viewModel.previousTrack()
            }
            Button(action: { viewModel.togglePlayPause() }) {
                Image(systemName: track.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.black)
                    .offset(x: track.isPlaying ? 0 : 1)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Color.white))
                    .contentShape(Circle())
            }
            .buttonStyle(PressableButtonStyle())
            .help(track.isPlaying ? "Pause" : "Play")
            .accessibilityLabel(track.isPlaying ? "Pause" : "Play")
            NotchIconButton(systemName: "forward.fill", label: "Next track", glyphSize: 14, diameter: 32) {
                viewModel.nextTrack()
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 36)
    }

    // MARK: - Timeline

    private func timelineBar(track: TrackInfo) -> some View {
        let duration = max(1, track.duration)
        return Group {
            if track.isPlaying && !isScrubbing {
                TimelineView(.periodic(from: Date(), by: 0.5)) { context in
                    scrubberRow(elapsed: track.currentElapsedTime(at: context.date), duration: duration)
                }
            } else {
                scrubberRow(elapsed: isScrubbing ? scrubValue : track.currentElapsedTime(), duration: duration)
            }
        }
    }

    private func scrubberRow(elapsed: TimeInterval, duration: TimeInterval) -> some View {
        let progress = max(0, min(1, elapsed / duration))
        let barHeight: CGFloat = (isScrubbing || isHoveringTimeline) ? 6 : 3
        return HStack(spacing: 10) {
            Text(formatTime(elapsed))
                .font(NotchStyle.caption)
                .foregroundColor(NotchStyle.textTertiary)
                .frame(width: 34, alignment: .leading)

            GeometryReader { geo in
                let width = max(1, geo.size.width)
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(NotchStyle.track)
                    Capsule(style: .continuous)
                        .fill(Color.white)
                        .frame(width: max(barHeight, width * CGFloat(progress)))
                }
                .frame(height: barHeight)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            isScrubbing = true
                            scrubValue = duration * Double(max(0, min(1, value.location.x / width)))
                        }
                        .onEnded { value in
                            let target = duration * Double(max(0, min(1, value.location.x / width)))
                            isScrubbing = false
                            viewModel.seek(to: target)
                        }
                )
            }
            .frame(height: 14)
            .onHover { isHoveringTimeline = $0 }
            .animation(.easeOut(duration: 0.15), value: barHeight)
            .accessibilityLabel("Playback position")

            Text("-" + formatTime(max(0, duration - elapsed)))
                .font(NotchStyle.caption)
                .foregroundColor(NotchStyle.textTertiary)
                .frame(width: 38, alignment: .trailing)
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Nothing playing")
                        .font(NotchStyle.title)
                        .foregroundColor(NotchStyle.textPrimary)
                    Text("Start a song in Spotify, Music or a browser. Lyrics show up here as it plays.")
                        .font(NotchStyle.subtitle)
                        .foregroundColor(NotchStyle.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                utilityButtons
            }

            Spacer(minLength: 10)

            Button(action: { viewModel.toggleDemoMode() }) {
                Text("Try it with a demo song")
                    .font(NotchStyle.label)
                    .foregroundColor(.black)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Color.white))
            }
            .buttonStyle(PressableButtonStyle())
            .padding(.leading, 56)
        }
        .padding(.bottom, 4)
    }

    private func formatTime(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
