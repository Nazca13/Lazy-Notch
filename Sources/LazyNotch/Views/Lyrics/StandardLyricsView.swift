import SwiftUI

struct StandardLyricsView: View {
    @ObservedObject var viewModel: NotchViewModel

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 8) {
                    Spacer().frame(height: 36)

                    ForEach(Array(viewModel.lyricsLines.enumerated()), id: \.element.id) { index, line in
                        let isActive = (viewModel.lyricsStatus == .synced && index == viewModel.activeLyricIndex)
                        Text(line.text)
                            .font(.system(size: isActive ? 16 : 13, weight: isActive ? .heavy : .semibold))
                            .foregroundColor(isActive ? .white : NotchStyle.textTertiary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id(index)
                            .onTapGesture {
                                if viewModel.lyricsStatus == .synced {
                                    viewModel.seek(toLyric: line)
                                }
                            }
                            .animation(.easeInOut(duration: 0.25), value: isActive)
                    }

                    Spacer().frame(height: 36)
                }
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 6).onChanged { _ in
                    viewModel.notifyManualLyricsScroll()
                }
            )
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: .black, location: 0.16),
                        .init(color: .black, location: 0.84),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .onAppear {
                if let idx = viewModel.activeLyricIndex {
                    proxy.scrollTo(idx, anchor: .center)
                }
            }
            .onChange(of: viewModel.activeLyricIndex) { newIndex in
                guard !viewModel.isManualScrolling, let idx = newIndex else { return }
                withAnimation(.easeInOut(duration: 0.35)) {
                    proxy.scrollTo(idx, anchor: .center)
                }
            }
            .onChange(of: viewModel.isManualScrolling) { manual in
                guard !manual, let idx = viewModel.activeLyricIndex else { return }
                withAnimation(.easeInOut(duration: 0.35)) {
                    proxy.scrollTo(idx, anchor: .center)
                }
            }
        }
    }
}
