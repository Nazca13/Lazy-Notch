import AppKit
import SwiftUI

/// A regular window hosting SwiftUI (Settings, lyrics search, Sing mode).
/// While any Dock-visible window is open the app shows its logo in the Dock;
/// when the last one closes it goes back to living in the menu bar and notch.
final class AppWindowController: NSObject, NSWindowDelegate {
    private static var dockVisibleWindows = Set<ObjectIdentifier>()

    let window: NSWindow
    private let showsInDock: Bool

    init<Content: View>(
        title: String,
        rootView: Content,
        styleMask: NSWindow.StyleMask = [.titled, .closable, .miniaturizable],
        showsInDock: Bool = true,
        configure: ((NSWindow) -> Void)? = nil
    ) {
        window = NSWindow(contentRect: .zero, styleMask: styleMask, backing: .buffered, defer: false)
        self.showsInDock = showsInDock
        super.init()
        window.title = title
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: rootView)
        window.setContentSize(window.contentView?.fittingSize ?? CGSize(width: 480, height: 400))
        window.delegate = self
        configure?(window)
    }

    var isVisible: Bool { window.isVisible }

    func show() {
        if showsInDock {
            Self.dockVisibleWindows.insert(ObjectIdentifier(self))
            NSApp.setActivationPolicy(.regular)
        }
        if !window.isVisible && window.frameAutosaveName.isEmpty {
            window.center()
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close() {
        window.performClose(nil)
    }

    func windowWillClose(_ notification: Notification) {
        guard showsInDock else { return }
        Self.dockVisibleWindows.remove(ObjectIdentifier(self))
        if Self.dockVisibleWindows.isEmpty {
            NSApp.setActivationPolicy(.accessory)
        }
    }
}
