import AppKit
import SwiftUI

struct FileDropShelfView: View {
    @ObservedObject var viewModel: NotchViewModel

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                Text("Shelf")
                    .font(NotchStyle.title)
                    .foregroundColor(NotchStyle.textPrimary)
                if !viewModel.droppedFiles.isEmpty {
                    Text("\(viewModel.droppedFiles.count)")
                        .font(NotchStyle.caption)
                        .foregroundColor(NotchStyle.textTertiary)
                }

                Spacer()

                if !viewModel.droppedFiles.isEmpty {
                    NotchIconButton(systemName: "trash", label: "Clear shelf", glyphSize: 11, diameter: 24) {
                        viewModel.clearDroppedFiles()
                    }
                }
                NotchIconButton(systemName: "xmark", label: "Close shelf", glyphSize: 10, diameter: 24) {
                    viewModel.toggleDropShelfTab()
                }
            }

            if viewModel.droppedFiles.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "tray.and.arrow.down")
                        .font(.system(size: 20, weight: .regular))
                        .foregroundColor(NotchStyle.textSecondary)
                    Text("Drop files here to keep them handy")
                        .font(NotchStyle.subtitle)
                        .foregroundColor(NotchStyle.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                )
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(viewModel.droppedFiles, id: \.self) { url in
                            ShelfFileTile(url: url) {
                                viewModel.removeDroppedFile(url)
                            }
                        }
                    }
                    .padding(.horizontal, 2)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(.horizontal, NotchStyle.horizontalPadding)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct ShelfFileTile: View {
    let url: URL
    let onRemove: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 4) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 36, height: 36)

                Text(url.lastPathComponent)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(NotchStyle.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(width: 68)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(NotchStyle.controlFill)
            )
            .onTapGesture(count: 2) {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
            .onDrag {
                NSItemProvider(object: url as NSURL)
            }

            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 13))
                    .foregroundColor(.white.opacity(0.8))
                    .background(Circle().fill(Color.black))
            }
            .buttonStyle(PressableButtonStyle())
            .help("Remove from shelf")
            .accessibilityLabel("Remove \(url.lastPathComponent) from shelf")
            .offset(x: 4, y: -4)
        }
        .padding(.top, 4)
        .padding(.trailing, 4)
    }
}
