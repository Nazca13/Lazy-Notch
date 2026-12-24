import AppKit
import Combine

final class MenuBarController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let viewModel: NotchViewModel
    private let onResetPosition: () -> Void
    private let onOpenSettings: () -> Void
    private var menu: NSMenu

    init(viewModel: NotchViewModel, onResetPosition: @escaping () -> Void, onOpenSettings: @escaping () -> Void) {
        self.viewModel = viewModel
        self.onResetPosition = onResetPosition
        self.onOpenSettings = onOpenSettings
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.menu = NSMenu(title: "LazyNotch")
        super.init()

        if let button = statusItem.button {
            // Brand logo from the bundle icon, sized for the menu bar.
            let icon = (NSApp.applicationIconImage.copy() as? NSImage) ?? NSImage()
            icon.size = NSSize(width: 18, height: 18)
            button.image = icon
            button.toolTip = "LazyNotch"
        }

        menu.delegate = self
        rebuildMenu()
        statusItem.menu = menu
    }

    func menuWillOpen(_ menu: NSMenu) {
        rebuildMenu()
    }

    private func rebuildMenu() {
        menu.removeAllItems()

        let titleItem = NSMenuItem(title: "LazyNotch", action: nil, keyEquivalent: "")
        titleItem.isEnabled = false
        menu.addItem(titleItem)

        if let track = viewModel.track {
            let nowPlayingItem = NSMenuItem(title: "Now playing: \(track.displayTitle), \(track.displayArtist)", action: nil, keyEquivalent: "")
            nowPlayingItem.isEnabled = false
            menu.addItem(nowPlayingItem)
        }

        menu.addItem(.separator())

        let showItem = NSMenuItem(title: "Show Notch", action: #selector(handleToggleNotch), keyEquivalent: "h")
        showItem.target = self
        showItem.state = viewModel.isNotchHidden ? .off : .on
        menu.addItem(showItem)

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(handleOpenSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let updateTitle: String
        if case let .available(version) = viewModel.updater.state {
            updateTitle = "Update to \(version)…"
        } else {
            updateTitle = "Check for Updates…"
        }
        let updateItem = NSMenuItem(title: updateTitle, action: #selector(handleUpdate), keyEquivalent: "")
        updateItem.target = self
        menu.addItem(updateItem)

        let singItem = NSMenuItem(title: "Sing Mode", action: #selector(handleToggleSing), keyEquivalent: "l")
        singItem.target = self
        singItem.state = viewModel.isSingModeOpen ? .on : .off
        menu.addItem(singItem)

        let timers = viewModel.timers
        let pomodoroTitle: String
        if let p = timers.pomodoro, p.isRunning {
            pomodoroTitle = "Pause \(timers.phase.title) (\(p.clockLabel()) left)"
        } else if timers.pomodoro != nil && timers.pomodoro?.isFresh == false {
            pomodoroTitle = "Resume \(timers.phase.title)"
        } else {
            pomodoroTitle = "Start \(timers.phase.title) (\(timers.minutes(for: timers.phase)) min)"
        }
        let focusItem = NSMenuItem(title: pomodoroTitle, action: #selector(handleToggleFocus), keyEquivalent: "")
        focusItem.target = self
        menu.addItem(focusItem)

        let timersItem = NSMenuItem(title: "Timers…", action: #selector(handleOpenTimers), keyEquivalent: "t")
        timersItem.target = self
        menu.addItem(timersItem)

        let findItem = NSMenuItem(title: "Find Lyrics…", action: viewModel.track == nil ? nil : #selector(handleFindLyrics), keyEquivalent: "f")
        findItem.target = self
        menu.addItem(findItem)

        let toggleExpand = NSMenuItem(
            title: viewModel.visualState == .expanded ? "Collapse Notch" : "Expand Notch",
            action: viewModel.isNotchHidden ? nil : #selector(handleToggleExpand),
            keyEquivalent: "e"
        )
        toggleExpand.target = self
        menu.addItem(toggleExpand)

        let demoItem = NSMenuItem(
            title: "Preview Demo Track",
            action: #selector(handleToggleDemo),
            keyEquivalent: "d"
        )
        demoItem.target = self
        demoItem.state = viewModel.isDemoModeActive ? .on : .off
        menu.addItem(demoItem)

        menu.addItem(.separator())

        // Lyrics Mode Submenu
        let lyricsRoot = NSMenuItem(title: "Lyrics Mode", action: nil, keyEquivalent: "")
        let lyricsSubmenu = NSMenu(title: "Lyrics Mode")
        for mode in LyricsDisplayMode.allCases {
            let item = NSMenuItem(title: mode.title, action: #selector(handleSelectLyricsMode(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = mode.rawValue
            item.state = (viewModel.lyricsMode == mode) ? .on : .off
            lyricsSubmenu.addItem(item)
        }
        lyricsRoot.submenu = lyricsSubmenu
        menu.addItem(lyricsRoot)

        let autoPeekItem = NSMenuItem(
            title: "Auto-Peek on Song Change",
            action: #selector(handleToggleAutoPeek),
            keyEquivalent: ""
        )
        autoPeekItem.target = self
        autoPeekItem.state = viewModel.autoPeekEnabled ? .on : .off
        menu.addItem(autoPeekItem)

        let dropShelfItem = NSMenuItem(
            title: "Enable File Drop Shelf",
            action: #selector(handleToggleDropShelf),
            keyEquivalent: ""
        )
        dropShelfItem.target = self
        dropShelfItem.state = viewModel.dropShelfEnabled ? .on : .off
        menu.addItem(dropShelfItem)

        menu.addItem(.separator())

        let resetPosItem = NSMenuItem(
            title: "Reset Position (Top Center)",
            action: #selector(handleResetPosition),
            keyEquivalent: "r"
        )
        resetPosItem.target = self
        menu.addItem(resetPosItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "Quit LazyNotch",
            action: #selector(handleQuit),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)
    }

    @objc private func handleToggleNotch() {
        viewModel.isNotchHidden.toggle()
    }

    @objc private func handleToggleExpand() {
        viewModel.toggleExpandedManually()
    }

    @objc private func handleToggleDemo() {
        viewModel.toggleDemoMode()
    }

    @objc private func handleSelectLyricsMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let mode = LyricsDisplayMode(rawValue: raw) else { return }
        viewModel.lyricsMode = mode
    }

    @objc private func handleToggleAutoPeek() {
        viewModel.autoPeekEnabled.toggle()
    }

    @objc private func handleToggleDropShelf() {
        viewModel.dropShelfEnabled.toggle()
    }

    @objc private func handleResetPosition() {
        onResetPosition()
    }

    @objc private func handleToggleSing() {
        viewModel.onToggleSingMode?()
    }

    @objc private func handleToggleFocus() {
        viewModel.timers.togglePomodoro()
    }

    @objc private func handleOpenTimers() {
        viewModel.isNotchHidden = false
        if viewModel.visualState != .timers {
            viewModel.toggleTimersPanel()
        }
    }

    @objc private func handleFindLyrics() {
        viewModel.onOpenLyricsSearch?()
    }

    @objc private func handleUpdate() {
        viewModel.updateOrCheck()
    }

    @objc private func handleOpenSettings() {
        onOpenSettings()
    }

    @objc private func handleQuit() {
        NSApp.terminate(nil)
    }
}
