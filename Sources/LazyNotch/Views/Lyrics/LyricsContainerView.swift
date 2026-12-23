import SwiftUI

struct LyricsContainerView: View {
    @ObservedObject var viewModel: NotchViewModel

    @State private var isHovering = false

    var body: some View {
        Group {
            switch viewModel.lyricsStatus {
            case .idle:
                placeholder("Waiting for the song details…", icon: "music.note.list")
            case .loading:
                HStack(spacing: 8) {
                    ProgressView()
                        .scaleEffect(0.6)
                    Text("Finding lyrics…")
                        .font(NotchStyle.subtitle)
                        .foregroundColor(NotchStyle.textSecondary)
                }
            case .notFound:
                VStack(spacing: 8) {
                    placeholder("No lyrics found for this song", icon: "text.badge.xmark")
                    Button(action: { viewModel.onOpenLyricsSearch?() }) {
                        Text("Search lyrics")
                            .font(NotchStyle.label)
                            .foregroundColor(.black)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Color.white))
                    }
                    .buttonStyle(PressableButtonStyle())
                }
            case .synced, .plain:
                if viewModel.lyricsMode == .motionGraphic && viewModel.lyricsStatus == .synced {
                    MotionLyricsView(viewModel: viewModel)
                } else {
                    StandardLyricsView(viewModel: viewModel)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        // Timing fix and lyric search appear only while you point at the lyrics.
        .overlay(alignment: .topTrailing) {
            if isHovering && viewModel.lyricsStatus == .synced {
                LyricsTimingControl(viewModel: viewModel)
                    .transition(.opacity)
            }
        }
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.15)) { isHovering = hovering }
        }
    }

    private func placeholder(_ message: String, icon: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(NotchStyle.textTertiary)
            Text(message)
                .font(NotchStyle.subtitle)
                .foregroundColor(NotchStyle.textSecondary)
        }
    }
}
