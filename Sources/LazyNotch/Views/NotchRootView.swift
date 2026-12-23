import SwiftUI

struct NotchRootView: View {
    @ObservedObject var viewModel: NotchViewModel
    let onDragChanged: (CGSize) -> Void
    let onDragEnded: (CGSize) -> Void
    let onResetPosition: () -> Void

    var body: some View {
        let targetSize = viewModel.activeSize
        let baseSize = viewModel.baseActiveSize
        let detachProgress: CGFloat = viewModel.isFloatingDetached ? 1.0 : 0.0
        let shape = NotchShape(
            topEarRadius: viewModel.topEarRadius,
            bottomCornerRadius: viewModel.bottomCornerRadius,
            detachProgress: detachProgress
        )

        ZStack(alignment: .top) {
            Color.clear

            ZStack {
                // Surface (black by default, matching the hardware notch).
                shape
                    .fill(viewModel.surfaceColor.color)
                    .overlay(shape.stroke(NotchStyle.hairline, lineWidth: viewModel.isFloatingDetached ? 1 : 0))

                // No drawingGroup anywhere: on macOS each one is an NSView that re-lays out the whole panel every frame.
                contentView
                    .padding(.top, viewModel.visualState == .compact ? 0 : viewModel.notchTopInset)
                    .clipShape(shape)
            }
            // Lay out at base size, then scale as one unit so the user's size setting keeps proportions.
            .frame(width: baseSize.width, height: baseSize.height)
            .scaleEffect(CGFloat(viewModel.notchScale), anchor: .top)
            .frame(width: targetSize.width, height: targetSize.height, alignment: .top)
            .shadow(
                color: Color.black.opacity(viewModel.isFloatingDetached ? 0.5 : (viewModel.visualState == .compact ? 0 : 0.35)),
                radius: viewModel.isFloatingDetached ? 20 : 12,
                x: 0,
                y: viewModel.isFloatingDetached ? 10 : 4
            )
            .contentShape(shape)
            .gesture(
                DragGesture(minimumDistance: 5, coordinateSpace: .global)
                    .onChanged { value in
                        viewModel.isDraggingPanel = true
                        onDragChanged(value.translation)
                    }
                    .onEnded { value in
                        onDragEnded(value.translation)
                        viewModel.isDraggingPanel = false
                    }
            )
            .simultaneousGesture(
                TapGesture(count: 2).onEnded {
                    onResetPosition()
                }
            )
            .onTapGesture {
                if viewModel.visualState == .compact || viewModel.visualState == .peek {
                    viewModel.toggleExpandedManually()
                }
            }
            .animation(.interpolatingSpring(mass: 0.85, stiffness: 280, damping: 24), value: viewModel.visualState)
            .animation(.interpolatingSpring(mass: 0.72, stiffness: 260, damping: 24), value: viewModel.magneticProximity)
            .animation(.interpolatingSpring(mass: 0.85, stiffness: 280, damping: 24), value: viewModel.isFloatingDetached)
            .animation(.interpolatingSpring(mass: 0.85, stiffness: 280, damping: 24), value: viewModel.lyricsMode)
            .animation(.interpolatingSpring(mass: 0.9, stiffness: 220, damping: 26), value: viewModel.isIdleShrunk)
            // Follow the resize handle 1:1 while dragging; spring only for preset changes.
            .animation(viewModel.isDraggingPanel ? .interactiveSpring() : NotchStyle.morph, value: viewModel.notchScale)
        }
        .frame(width: NotchMetrics.canvasSize.width, height: NotchMetrics.canvasSize.height, alignment: .top)
        .background(Color.clear)
    }

    @ViewBuilder
    private var contentView: some View {
        switch viewModel.visualState {
        case .compact:
            CompactNotchView(viewModel: viewModel)
                .transition(.opacity.combined(with: .scale(scale: 0.88, anchor: .top)))
        case .peek:
            AutoPeekNotchView(viewModel: viewModel)
                .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .top)))
        case .expanded:
            ExpandedNotchView(viewModel: viewModel, onResetPosition: onResetPosition)
                .transition(.opacity.combined(with: .scale(scale: 0.95, anchor: .top)))
        case .timers:
            TimersPanelView(viewModel: viewModel)
                .transition(.opacity.combined(with: .scale(scale: 0.95, anchor: .top)))
        case .dropShelf:
            FileDropShelfView(viewModel: viewModel)
                .transition(.opacity.combined(with: .scale(scale: 0.95, anchor: .top)))
        }
    }
}
