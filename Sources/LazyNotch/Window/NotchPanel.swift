import AppKit
import CoreGraphics

final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init(canvasSize: CGSize = NotchMetrics.canvasSize) {
        super.init(
            contentRect: CGRect(origin: .zero, size: canvasSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isFloatingPanel = true
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 1)
        collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .stationary,
            .ignoresCycle
        ]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isMovable = false
        isMovableByWindowBackground = false
        acceptsMouseMovedEvents = true
        // Click-through by default; AppDelegate enables events only while the cursor is over the pill.
        ignoresMouseEvents = true
    }

    /// Set from Settings: hang below the menu bar on screens without a camera notch.
    var dockBelowMenuBar = true

    /// The area the notch docks into: whole screen on notched displays, below the menu bar otherwise.
    func dockFrame(of screen: NSScreen) -> CGRect {
        let full = screen.frame
        guard dockBelowMenuBar, screen.safeAreaInsets.top == 0 else { return full }
        return CGRect(x: full.minX, y: full.minY, width: full.width, height: screen.visibleFrame.maxY - full.minY)
    }

    func positionAtTopCenter(on screen: NSScreen? = nil) {
        guard let targetScreen = screen ?? NSScreen.main ?? NSScreen.screens.first else { return }
        let frame = dockFrame(of: targetScreen)
        let origin = CGPoint(
            x: frame.midX - self.frame.width / 2,
            y: frame.maxY - self.frame.height
        )
        setFrameOrigin(origin)
    }

    func restoreOrigin(_ savedOrigin: CGPoint?, isFloatingDetached: Bool) {
        guard let targetScreen = screenForPoint(savedOrigin) ?? NSScreen.main ?? NSScreen.screens.first else {
            return
        }
        guard let saved = savedOrigin else {
            positionAtTopCenter(on: targetScreen)
            return
        }

        let clamped = NotchMetrics.clampedOrigin(
            saved,
            panelSize: frame.size,
            visibleWidth: Self.reservedVisibleSize(for: frame.size).width,
            visibleHeight: Self.reservedVisibleSize(for: frame.size).height,
            screenFrame: dockFrame(of: targetScreen)
        )

        if !isFloatingDetached {
            let docked = CGPoint(x: clamped.x, y: dockFrame(of: targetScreen).maxY - frame.height)
            setFrameOrigin(docked)
        } else {
            setFrameOrigin(clamped)
        }
    }

    /// Moves the panel during an explicit user drag while keeping it within screen bounds.
    /// Returns whether the panel snapped to the top Menu Bar edge.
    @discardableResult
    func moveWithUserDrag(to proposedOrigin: CGPoint) -> Bool {
        let anchorPoint = CGPoint(
            x: proposedOrigin.x + frame.width / 2,
            y: proposedOrigin.y + frame.height - 20
        )
        let targetScreen = screenForPoint(anchorPoint) ?? screen ?? NSScreen.main ?? NSScreen.screens.first
        guard let screenFrame = targetScreen.map(dockFrame(of:)) else {
            setFrameOrigin(proposedOrigin)
            return false
        }

        var clamped = NotchMetrics.clampedOrigin(
            proposedOrigin,
            panelSize: frame.size,
            visibleWidth: Self.reservedVisibleSize(for: frame.size).width,
            visibleHeight: Self.reservedVisibleSize(for: frame.size).height,
            screenFrame: screenFrame
        )

        let shouldSnapTop = NotchMetrics.isNearTopEdge(
            originY: clamped.y,
            panelHeight: frame.height,
            screenMaxY: screenFrame.maxY
        )

        if shouldSnapTop {
            clamped.y = screenFrame.maxY - frame.height
            // Gentle horizontal magnet back toward screen center
            let centerX = screenFrame.midX - frame.width / 2
            if abs(clamped.x - centerX) <= 22 {
                clamped.x = centerX
            }
        }

        setFrameOrigin(clamped)
        return !shouldSnapTop
    }

    /// Clamp against the largest expanded pill, so expanding never pushes content off-screen.
    private static func reservedVisibleSize(for panelSize: CGSize) -> CGSize {
        CGSize(width: NotchMetrics.expandedWidth * CGFloat(NotchSizePreset.largestScale), height: panelSize.height - 24)
    }

    static func physicalNotchInfo(for screen: NSScreen? = NSScreen.main ?? NSScreen.screens.first) -> (hasNotch: Bool, size: CGSize) {
        guard let screen = screen else { return (false, .zero) }
        if screen.safeAreaInsets.top > 0 {
            let leftWidth = screen.auxiliaryTopLeftArea?.width ?? 0
            let rightWidth = screen.auxiliaryTopRightArea?.width ?? 0
            let calculatedWidth = max(180, screen.frame.width - leftWidth - rightWidth)
            return (true, CGSize(width: calculatedWidth, height: screen.safeAreaInsets.top))
        }
        return (false, .zero)
    }

    private func screenForPoint(_ point: CGPoint?) -> NSScreen? {
        guard let point = point else { return nil }
        return NSScreen.screens.first(where: { $0.frame.contains(point) })
    }
}
