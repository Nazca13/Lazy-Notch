import AppKit
import Carbon
import Combine
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    static let bundleIdentifier = "com.lazynotch.app"

    private let viewModel = NotchViewModel()
    private var panel: NotchPanel?
    private var hostingView: PassthroughHostingView<NotchRootView>?
    private var menuBarController: MenuBarController?
    private var settingsController: AppWindowController?
    private var lyricsSearchController: AppWindowController?
    private var singController: AppWindowController?
    private var dockSettingObserver: AnyCancellable?
    private var scaleObserver: AnyCancellable?
    private var hiddenObserver: AnyCancellable?

    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var screenObserver: NSObjectProtocol?

    private var dragAnchorMouseScreen: CGPoint?
    private var dragAnchorPanelOrigin: CGPoint?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        quitOtherInstances()

        let panel = NotchPanel(canvasSize: NotchMetrics.canvasSize)
        panel.dockBelowMenuBar = viewModel.dockBelowMenuBar
        panel.notchScale = viewModel.notchScale
        self.panel = panel

        let rootView = NotchRootView(
            viewModel: viewModel,
            onDragChanged: { [weak self] _ in
                self?.handlePanelDragChanged()
            },
            onDragEnded: { [weak self] _ in
                self?.handlePanelDragEnded()
            },
            onResetPosition: { [weak self] in
                self?.resetPanelPosition()
            }
        )

        let hosting = PassthroughHostingView(rootView: rootView)
        hosting.frame = CGRect(origin: .zero, size: NotchMetrics.canvasSize)
        hosting.autoresizingMask = [.width, .height]
        hosting.activeRectProvider = { [weak self] in
            self?.viewModel.activeRectInWindow ?? .zero
        }
        hosting.isDropEnabledProvider = { [weak self] in
            self?.viewModel.dropShelfEnabled ?? false
        }
        hosting.onDragEntered = { [weak self] in
            self?.viewModel.handleFileDragEntered()
        }
        hosting.onDragExited = { [weak self] in
            self?.viewModel.handleFileDragExited()
        }
        hosting.onFilesDropped = { [weak self] urls in
            self?.viewModel.addDroppedFiles(urls)
        }

        self.hostingView = hosting
        // Host inside a plain container: as a window's direct contentView, NSHostingView recomputes
        // window size limits on every animation frame, which cost ~50% CPU on an Intel Mac.
        let container = NSView(frame: CGRect(origin: .zero, size: NotchMetrics.canvasSize))
        container.autoresizesSubviews = true
        container.addSubview(hosting)
        panel.contentView = container

        viewModel.onRequestResetPosition = { [weak self] in
            self?.resetPanelPosition()
        }

        panel.restoreOrigin(
            viewModel.savedOrigin,
            isFloatingDetached: viewModel.isFloatingDetached
        )
        viewModel.updatePhysicalNotchInfo(for: panel.screen)

        settingsController = AppWindowController(
            title: "LazyNotch Settings",
            rootView: SettingsView(viewModel: viewModel) { [weak self] in
                self?.viewModel.clearSavedPosition()
            }
        )
        viewModel.onOpenLyricsSearch = { [weak self] in self?.showLyricsSearch() }
        viewModel.onOpenSettings = { [weak self] in self?.settingsController?.show() }
        viewModel.onToggleSingMode = { [weak self] in self?.toggleSingMode() }
        menuBarController = MenuBarController(
            viewModel: viewModel,
            onResetPosition: { [weak self] in self?.viewModel.clearSavedPosition() },
            onOpenSettings: { [weak self] in self?.settingsController?.show() }
        )
        installMainMenu()

        dockSettingObserver = viewModel.$dockBelowMenuBar.dropFirst().sink { [weak self] below in
            guard let self = self, let panel = self.panel else { return }
            panel.dockBelowMenuBar = below
            if !self.viewModel.isFloatingDetached {
                panel.restoreOrigin(self.viewModel.savedOrigin, isFloatingDetached: false)
            }
        }

        scaleObserver = viewModel.$notchScale.dropFirst().sink { [weak self] scale in
            self?.panel?.notchScale = scale
        }

        // Also shows the panel on launch unless the user turned the notch off.
        hiddenObserver = viewModel.$isNotchHidden.sink { [weak self] hidden in
            guard let panel = self?.panel else { return }
            if hidden {
                panel.ignoresMouseEvents = true
                panel.orderOut(nil)
            } else {
                panel.orderFrontRegardless()
            }
        }

        viewModel.onShortcutsChanged = { [weak self] in self?.updateShortcuts() }
        updateShortcuts()

        installMouseMonitors()
        installScreenChangeObserver()
        viewModel.start()

        // First launch: show Settings so the user sees the app opened and where it lives.
        let launchedKey = "lazynotch.hasLaunchedBefore"
        if !UserDefaults.standard.bool(forKey: launchedKey) {
            UserDefaults.standard.set(true, forKey: launchedKey)
            settingsController?.show()
        }
    }

    /// Opening LazyNotch.app again (Finder, Spotlight, Dock) brings up Settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        settingsController?.show()
        return false
    }

    /// Minimal app menu, visible only while Settings makes the app a regular app.
    private func installMainMenu() {
        let appMenu = NSMenu(title: "LazyNotch")
        appMenu.addItem(withTitle: "Settings…", action: #selector(openSettingsFromMenu), keyEquivalent: ",").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide LazyNotch Settings", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: "Quit LazyNotch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        // Standard editing commands so ⌘C / ⌘V / ⌘A work in the lyrics search field.
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")

        let mainMenu = NSMenu()
        let appItem = NSMenuItem()
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)
        let windowItem = NSMenuItem()
        windowItem.submenu = editMenu
        mainMenu.addItem(windowItem)
        NSApp.mainMenu = mainMenu
    }

    @objc private func openSettingsFromMenu() {
        settingsController?.show()
    }

    // MARK: - Global Shortcuts (⌃⌥ + key)

    private func updateShortcuts() {
        guard viewModel.globalShortcutsEnabled else {
            HotKeyCenter.shared.unregisterAll()
            return
        }
        let mods = HotKeyCenter.modifiers
        HotKeyCenter.shared.register([
            .init(keyCode: UInt32(kVK_Space), modifiers: mods) { [weak self] in self?.viewModel.togglePlayPause() },
            .init(keyCode: UInt32(kVK_RightArrow), modifiers: mods) { [weak self] in self?.viewModel.nextTrack() },
            .init(keyCode: UInt32(kVK_LeftArrow), modifiers: mods) { [weak self] in self?.viewModel.previousTrack() },
            .init(keyCode: UInt32(kVK_ANSI_N), modifiers: mods) { [weak self] in
                self?.viewModel.isNotchHidden = false
                self?.viewModel.toggleExpandedManually()
            },
            .init(keyCode: UInt32(kVK_ANSI_L), modifiers: mods) { [weak self] in self?.toggleSingMode() },
            .init(keyCode: UInt32(kVK_ANSI_F), modifiers: mods) { [weak self] in self?.viewModel.timers.togglePomodoro() },
            .init(keyCode: UInt32(kVK_ANSI_H), modifiers: mods) { [weak self] in self?.viewModel.isNotchHidden.toggle() }
        ])
    }

    // MARK: - Lyrics Search & Sing Mode Windows

    /// A fresh window each time, so the search starts from the current song.
    private func showLyricsSearch() {
        guard viewModel.track != nil else { return }
        lyricsSearchController?.close()
        let controller = AppWindowController(
            title: "Find Lyrics",
            rootView: LyricsSearchView(viewModel: viewModel) { [weak self] in
                self?.lyricsSearchController?.close()
            }
        )
        lyricsSearchController = controller
        controller.show()
    }

    private func toggleSingMode() {
        if let sing = singController, sing.isVisible {
            sing.close()
            return
        }
        if singController == nil {
            singController = AppWindowController(
                title: "Sing",
                rootView: SingModeView(viewModel: viewModel),
                styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
                showsInDock: false
            ) { [weak self] window in
                window.titlebarAppearsTransparent = true
                window.titleVisibility = .hidden
                window.isMovableByWindowBackground = true
                window.level = .floating
                window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
                window.setContentSize(CGSize(width: 640, height: 400))
                window.minSize = CGSize(width: 420, height: 260)
                window.setFrameAutosaveName("LazyNotchSingWindow")
                NotificationCenter.default.addObserver(
                    forName: NSWindow.willCloseNotification, object: window, queue: .main
                ) { _ in self?.viewModel.isSingModeOpen = false }
            }
        }
        singController?.show()
        viewModel.isSingModeOpen = true
    }

    func applicationWillTerminate(_ notification: Notification) {
        HotKeyCenter.shared.unregisterAll()
        viewModel.stop()
        if let monitor = globalMouseMonitor {
            NSEvent.removeMonitor(monitor)
        }
        if let monitor = localMouseMonitor {
            NSEvent.removeMonitor(monitor)
        }
        if let observer = screenObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    // MARK: - Smooth Screen-Coordinate Panel Dragging

    private func handlePanelDragChanged() {
        guard let panel = panel else { return }
        let currentMouse = NSEvent.mouseLocation

        if dragAnchorMouseScreen == nil || dragAnchorPanelOrigin == nil {
            dragAnchorMouseScreen = currentMouse
            dragAnchorPanelOrigin = panel.frame.origin
        }

        guard let anchorMouse = dragAnchorMouseScreen,
              let anchorOrigin = dragAnchorPanelOrigin else {
            return
        }

        let proposed = CGPoint(
            x: anchorOrigin.x + (currentMouse.x - anchorMouse.x),
            y: anchorOrigin.y + (currentMouse.y - anchorMouse.y)
        )

        let detached = panel.moveWithUserDrag(to: proposed)
        if viewModel.isFloatingDetached != detached {
            if !detached { Haptics.tick() }
            withAnimation(.interpolatingSpring(mass: 0.78, stiffness: 280, damping: 24)) {
                viewModel.isFloatingDetached = detached
            }
        }
    }

    private func handlePanelDragEnded() {
        guard let panel = panel else { return }
        dragAnchorMouseScreen = nil
        dragAnchorPanelOrigin = nil
        viewModel.persistPosition(origin: panel.frame.origin, detached: viewModel.isFloatingDetached)
    }

    private func resetPanelPosition() {
        guard let panel = panel else { return }
        dragAnchorMouseScreen = nil
        dragAnchorPanelOrigin = nil
        withAnimation(.interpolatingSpring(mass: 0.85, stiffness: 280, damping: 24)) {
            viewModel.isFloatingDetached = false
        }
        panel.positionAtTopCenter()
        viewModel.updatePhysicalNotchInfo(for: panel.screen)
        viewModel.persistPosition(origin: panel.frame.origin, detached: false)
    }

    /// Two copies (e.g. /Applications and a fresh build) would draw two notches. The newest launch wins,
    /// so opening an updated copy replaces the old one.
    private func quitOtherInstances() {
        let me = ProcessInfo.processInfo.processIdentifier
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleIdentifier)
        where app.processIdentifier != me {
            if !app.terminate() { app.forceTerminate() }
        }
    }

    // MARK: - Mouse Proximity & Display Observers

    private func installMouseMonitors() {
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] _ in
            self?.handleMouseMoved()
        }

        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .scrollWheel]) { [weak self] event in
            if event.type == .scrollWheel {
                if self?.viewModel.visualState == .expanded {
                    self?.viewModel.notifyManualLyricsScroll()
                }
            } else {
                self?.handleMouseMoved()
            }
            return event
        }
    }

    private func handleMouseMoved() {
        guard let panel = panel, !viewModel.isNotchHidden else { return }
        viewModel.updateMouseLocation(NSEvent.mouseLocation, panelFrame: panel.frame)
        // Only the exact pill takes clicks (not the hover margin), so nearby menu bar items stay clickable.
        let pill = viewModel.activeRectInWindow.offsetBy(dx: panel.frame.minX, dy: panel.frame.minY)
        let interactive = pill.contains(NSEvent.mouseLocation) || viewModel.isDraggingPanel
        if panel.ignoresMouseEvents == interactive {
            panel.ignoresMouseEvents = !interactive
        }
    }

    private func installScreenChangeObserver() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self = self, let panel = self.panel else { return }
            panel.restoreOrigin(
                self.viewModel.savedOrigin,
                isFloatingDetached: self.viewModel.isFloatingDetached
            )
            self.viewModel.updatePhysicalNotchInfo(for: panel.screen)
        }
    }
}
