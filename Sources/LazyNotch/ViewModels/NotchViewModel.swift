import AppKit
import Combine
import Foundation
import SwiftUI

enum LyricsLoadStatus: Equatable {
    case idle
    case loading
    case synced
    case plain
    case notFound
}

final class NotchViewModel: ObservableObject {
    private enum DefaultsKey {
        static let lyricsMode = "lazynotch.lyricsMode"
        static let autoPeekEnabled = "lazynotch.autoPeekEnabled"
        static let dropShelfEnabled = "lazynotch.dropShelfEnabled"
        static let isFloatingDetached = "lazynotch.isFloatingDetached"
        static let savedOriginX = "lazynotch.savedOriginX"
        static let savedOriginY = "lazynotch.savedOriginY"
        static let notchSize = "lazynotch.notchSize"
        static let notchScale = "lazynotch.notchScale"
        static let compactLyricsEnabled = "lazynotch.compactLyricsEnabled"
        static let hoverSensitivity = "lazynotch.hoverSensitivity"
        static let dockBelowMenuBar = "lazynotch.dockBelowMenuBar"
        static let romanizeLyrics = "lazynotch.romanizeLyrics"
        static let lyricsOffsets = "lazynotch.lyricsOffsets"
        static let globalLyricsOffset = "lazynotch.globalLyricsOffset"
        static let showOriginalScript = "lazynotch.showOriginalScript"
        static let calmOnBattery = "lazynotch.calmOnBattery"
        static let globalShortcuts = "lazynotch.globalShortcuts"
        static let notchHidden = "lazynotch.notchHidden"
        static let surfaceColor = "lazynotch.surfaceColor"
        static let accentSource = "lazynotch.accentSource"
        static let customAccent = "lazynotch.customAccent"
        static let expandOnHover = "lazynotch.expandOnHover"
        static let idleShrinkEnabled = "lazynotch.idleShrinkEnabled"
    }

    // MARK: - Published State

    @Published var visualState: NotchVisualState = .compact
    @Published var magneticProximity: CGFloat = 0.0
    @Published var isCursorInsideNotch = false
    @Published var isDraggingPanel = false
    @Published var isFloatingDetached: Bool

    @Published var track: TrackInfo?
    @Published var albumImage: NSImage?
    @Published var palette: AlbumPalette = .fallback

    @Published var lyricsLines: [LyricLine] = [] { didSet { refreshCompactLyricsWidth() } }
    @Published var lyricsStatus: LyricsLoadStatus = .idle
    @Published var activeLyricIndex: Int? {
        didSet { if activeLyricIndex != oldValue { refreshCompactLyricsWidth() } }
    }
    /// Widest of the current and next compact lyric line (next shows dimmed ahead), so the pill fits both.
    private(set) var compactLyricsTextWidth: CGFloat = 0
    @Published var isManualScrolling = false

    @Published var lyricsMode: LyricsDisplayMode {
        didSet {
            defaults.set(lyricsMode.rawValue, forKey: DefaultsKey.lyricsMode)
            updateLyricSyncTimer()
        }
    }
    @Published var autoPeekEnabled: Bool {
        didSet {
            defaults.set(autoPeekEnabled, forKey: DefaultsKey.autoPeekEnabled)
        }
    }
    @Published var dropShelfEnabled: Bool {
        didSet {
            defaults.set(dropShelfEnabled, forKey: DefaultsKey.dropShelfEnabled)
            if !dropShelfEnabled && visualState == .dropShelf {
                collapseToCompact()
            }
        }
    }

    // MARK: - Appearance & Behavior Settings

    /// Overall notch size (0.7...1.0). Set from a preset or by dragging the resize handle.
    @Published var notchScale: Double {
        didSet {
            let clamped = NotchSizePreset.clamped(notchScale)
            if clamped != notchScale { notchScale = clamped; return }
            defaults.set(notchScale, forKey: DefaultsKey.notchScale)
        }
    }

    /// The matching preset, or nil while a custom size is in use.
    var notchSize: NotchSizePreset? {
        get { NotchSizePreset.matching(notchScale) }
        set { if let preset = newValue { notchScale = preset.scale } }
    }
    @Published var compactLyricsEnabled: Bool {
        didSet {
            defaults.set(compactLyricsEnabled, forKey: DefaultsKey.compactLyricsEnabled)
            updateLyricSyncTimer()
        }
    }

    @Published var hoverSensitivity: HoverSensitivity {
        didSet { defaults.set(hoverSensitivity.rawValue, forKey: DefaultsKey.hoverSensitivity) }
    }
    /// On screens without a camera notch, hang below the menu bar so menus stay clickable.
    @Published var dockBelowMenuBar: Bool {
        didSet { defaults.set(dockBelowMenuBar, forKey: DefaultsKey.dockBelowMenuBar) }
    }

    /// Show Japanese, Korean, Cyrillic and other scripts in Latin letters (あおい → aoi).
    @Published var romanizeLyrics: Bool {
        didSet {
            defaults.set(romanizeLyrics, forKey: DefaultsKey.romanizeLyrics)
            showLyricsInChosenScript()
        }
    }
    /// Mirrors the LaunchAgent file; reverts if writing it fails.
    @Published var openAtLogin: Bool {
        didSet {
            guard openAtLogin != LoginItem.isEnabled() else { return }
            do {
                try LoginItem.setEnabled(openAtLogin, appPath: Bundle.main.bundlePath)
            } catch {
                NSLog("LazyNotch: could not update login item: \(error.localizedDescription)")
                openAtLogin = LoginItem.isEnabled()
            }
        }
    }

    /// Per-song timing fix in seconds. Positive shows lyrics earlier (use it when lyrics lag behind).
    @Published private(set) var lyricsOffset: Double = 0
    /// Timing fix for every song (e.g. a browser that reports its position a little late).
    @Published var globalLyricsOffset: Double {
        didSet {
            let clamped = (min(2, max(-2, globalLyricsOffset)) * 100).rounded() / 100
            if clamped != globalLyricsOffset { globalLyricsOffset = clamped; return }
            defaults.set(globalLyricsOffset, forKey: DefaultsKey.globalLyricsOffset)
            updateActiveLyricIndex()
            updateLyricSyncTimer()
        }
    }

    // MARK: Calm mode, shortcuts, focus timer

    /// True when animations should rest: system "Reduce motion", or on battery with calm mode on.
    @Published private(set) var reduceMotion = false
    @Published var calmOnBattery: Bool {
        didSet {
            defaults.set(calmOnBattery, forKey: DefaultsKey.calmOnBattery)
            refreshMotionPreference()
        }
    }
    @Published var globalShortcutsEnabled: Bool {
        didSet {
            defaults.set(globalShortcutsEnabled, forKey: DefaultsKey.globalShortcuts)
            onShortcutsChanged?()
        }
    }
    /// Turns the notch off; the menu bar icon, shortcuts, timers and Sing mode keep working.
    @Published var isNotchHidden: Bool {
        didSet {
            defaults.set(isNotchHidden, forKey: DefaultsKey.notchHidden)
            if isNotchHidden && visualState != .compact { collapseToCompact() }
            updateLyricSyncTimer()
        }
    }
    /// Pomodoro, timer and stopwatch (observed directly by the views that show them).
    let timers = TimersModel()
    /// In-place updates from GitHub releases (observed directly by Settings → About).
    let updater = Updater()
    /// Short message shown in the peek banner (timer events), with its SF Symbol.
    @Published private(set) var bannerMessage: String?
    @Published private(set) var bannerSymbol = "timer"
    /// Asks the Settings window to switch tab (0 Appearance, 1 Lyrics, 2 Behavior, 3 Timers).
    @Published var settingsTabRequest: Int?
    var onOpenSettings: (() -> Void)?
    private var bannerWorkItem: DispatchWorkItem?
    private var motionPollTimer: Timer?
    private var accessibilityObserver: NSObjectProtocol?

    /// With romanized lyrics, also show the original script in small type above the active line.
    @Published var showOriginalScript: Bool {
        didSet { defaults.set(showOriginalScript, forKey: DefaultsKey.showOriginalScript) }
    }
    private var originalTextByID: [Int: String] = [:]

    private var originalLyricsLines: [LyricLine] = []
    private var romanizedLyricsLines: [LyricLine] = []


    /// Collapsed notch shows the live lyric line so you can sing along while working.
    var showsCompactLyrics: Bool {
        compactLyricsEnabled && track != nil && lyricsStatus == .synced && !lyricsLines.isEmpty
    }
    @Published var surfaceColor: RGBColor {
        didSet {
            let readable = NotchAppearance.readableSurface(surfaceColor)
            if readable != surfaceColor { surfaceColor = readable; return }
            defaults.set(surfaceColor.array, forKey: DefaultsKey.surfaceColor)
        }
    }
    @Published var accentSource: AccentSource {
        didSet {
            defaults.set(accentSource.rawValue, forKey: DefaultsKey.accentSource)
            applyPalette()
        }
    }
    @Published var customAccent: RGBColor {
        didSet {
            defaults.set(customAccent.array, forKey: DefaultsKey.customAccent)
            applyPalette()
        }
    }
    @Published var expandOnHover: Bool {
        didSet { defaults.set(expandOnHover, forKey: DefaultsKey.expandOnHover) }
    }
    @Published var idleShrinkEnabled: Bool {
        didSet {
            defaults.set(idleShrinkEnabled, forKey: DefaultsKey.idleShrinkEnabled)
            if idleShrinkEnabled {
                scheduleIdleShrink()
            } else {
                cancelIdleShrink()
                isIdleShrunk = false
            }
        }
    }

    /// Palette extracted from the current artwork; `palette` is what views draw with.
    private var albumPalette: AlbumPalette = .fallback

    @Published var droppedFiles: [URL] = []
    @Published var isDemoModeActive = false
    @Published var isIdleShrunk = true

    @Published var hasPhysicalNotch = false
    @Published var physicalNotchSize: CGSize = .zero

    // MARK: - Dependencies & Timers

    let mediaBridge = MediaRemoteBridge()
    private let colorExtractor = ColorExtractor()
    private let lyricsService = LyricsService()
    private let artworkService = ArtworkService()
    private var artworkTask: Task<Void, Never>?
    private let defaults = UserDefaults.standard

    private var lastTrackSignature: String?
    private var lyricsTask: Task<Void, Never>?
    private var autoPeekWorkItem: DispatchWorkItem?
    private var hoverExpandWorkItem: DispatchWorkItem?
    private var hoverCollapseWorkItem: DispatchWorkItem?
    private var idleShrinkWorkItem: DispatchWorkItem?
    private var manualScrollWorkItem: DispatchWorkItem?
    private var lyricSyncTimer: Timer?
    private var stateBeforeDropShelf: NotchVisualState = .compact

    var onRequestResetPosition: (() -> Void)?
    var onOpenLyricsSearch: (() -> Void)?
    var onShortcutsChanged: (() -> Void)?
    var onToggleSingMode: (() -> Void)?
    @Published var isSingModeOpen = false {
        didSet { if isSingModeOpen != oldValue { updateLyricSyncTimer() } }
    }
    var onSavePosition: ((CGPoint, Bool) -> Void)?

    // MARK: - Computed Properties

    var isPlaying: Bool {
        track?.isPlaying ?? false
    }

    var shouldShowLyrics: Bool {
        lyricsMode != .hidden && visualState == .expanded && track != nil
    }

    /// Dock-like resting state: shrinks after inactivity, even while music plays.
    var isIdle: Bool {
        isIdleShrunk && droppedFiles.isEmpty
    }

    /// Height hidden behind a physical camera housing; content must start below it.
    /// In base (unscaled) points, so after scaling it still matches the real camera housing.
    var notchTopInset: CGFloat {
        hasPhysicalNotch && !isFloatingDetached ? layoutNotchSize.height : 0
    }

    /// Physical notch size expressed in base layout points (hardware size divided by the user scale).
    var layoutNotchSize: CGSize {
        let scale = CGFloat(notchScale)
        return CGSize(width: physicalNotchSize.width / scale, height: physicalNotchSize.height / scale)
    }

    /// Visible pill size in window points (after the user's size setting).
    var activeSize: CGSize {
        let base = baseActiveSize
        let scale = CGFloat(notchScale)
        return CGSize(width: base.width * scale, height: base.height * scale)
    }

    /// Layout size before scaling; views lay out at this size and are scaled as a whole.
    var baseActiveSize: CGSize {
        NotchMetrics.size(
            for: visualState,
            magneticProximity: isCursorInsideNotch || visualState != .compact ? 1.0 : magneticProximity,
            lyricsVisible: lyricsMode != .hidden && track != nil,
            hasPhysicalNotch: hasPhysicalNotch,
            physicalNotchSize: layoutNotchSize,
            isIdle: isIdle,
            isFloatingDetached: isFloatingDetached,
            topInset: notchTopInset,
            compactLyrics: showsCompactLyrics,
            compactLyricsTextWidth: compactLyricsTextWidth,
            maxWidth: NotchMetrics.canvasSize.width / CGFloat(notchScale) - 40
        )
    }

    private func refreshCompactLyricsWidth() {
        let index = activeLyricIndex ?? -1
        let texts = [index, index + 1].compactMap { lyricsLines.indices.contains($0) ? lyricsLines[$0].text : nil }
        let shown = texts.isEmpty ? [track?.displayTitle ?? ""] : texts
        compactLyricsTextWidth = shown.map(NotchMetrics.compactLyricsTextWidth).max() ?? 0
    }

    var bottomCornerRadius: CGFloat {
        NotchMetrics.bottomCornerRadius(
            for: visualState,
            magneticProximity: magneticProximity,
            isIdle: isIdle
        )
    }

    var topEarRadius: CGFloat {
        NotchMetrics.topEarRadius(
            for: visualState,
            isFloatingDetached: isFloatingDetached
        )
    }

    var activeRectInWindow: CGRect {
        let size = activeSize
        let canvas = NotchMetrics.canvasSize
        return CGRect(
            x: (canvas.width - size.width) / 2,
            y: canvas.height - size.height,
            width: size.width,
            height: size.height
        )
    }

    var savedOrigin: CGPoint? {
        guard defaults.object(forKey: DefaultsKey.savedOriginX) != nil,
              defaults.object(forKey: DefaultsKey.savedOriginY) != nil else {
            return nil
        }
        return CGPoint(
            x: defaults.double(forKey: DefaultsKey.savedOriginX),
            y: defaults.double(forKey: DefaultsKey.savedOriginY)
        )
    }

    // MARK: - Init / Lifecycle

    init() {
        let storedMode = defaults.string(forKey: DefaultsKey.lyricsMode)
            .flatMap { LyricsDisplayMode(rawValue: $0) } ?? .motionGraphic
        self.lyricsMode = storedMode

        if defaults.object(forKey: DefaultsKey.autoPeekEnabled) != nil {
            self.autoPeekEnabled = defaults.bool(forKey: DefaultsKey.autoPeekEnabled)
        } else {
            self.autoPeekEnabled = true
        }

        if defaults.object(forKey: DefaultsKey.dropShelfEnabled) != nil {
            self.dropShelfEnabled = defaults.bool(forKey: DefaultsKey.dropShelfEnabled)
        } else {
            self.dropShelfEnabled = true
        }

        self.isFloatingDetached = defaults.bool(forKey: DefaultsKey.isFloatingDetached)

        let legacyPreset = defaults.string(forKey: DefaultsKey.notchSize).flatMap { NotchSizePreset(rawValue: $0) }
        self.notchScale = NotchSizePreset.clamped(
            defaults.object(forKey: DefaultsKey.notchScale) as? Double ?? legacyPreset?.scale ?? NotchSizePreset.medium.scale
        )
        self.compactLyricsEnabled = defaults.object(forKey: DefaultsKey.compactLyricsEnabled) as? Bool ?? true
        self.hoverSensitivity = defaults.string(forKey: DefaultsKey.hoverSensitivity)
            .flatMap { HoverSensitivity(rawValue: $0) } ?? .medium
        self.dockBelowMenuBar = defaults.object(forKey: DefaultsKey.dockBelowMenuBar) as? Bool ?? true
        self.romanizeLyrics = defaults.object(forKey: DefaultsKey.romanizeLyrics) as? Bool ?? true
        self.globalLyricsOffset = defaults.object(forKey: DefaultsKey.globalLyricsOffset) as? Double ?? 0
        self.showOriginalScript = defaults.object(forKey: DefaultsKey.showOriginalScript) as? Bool ?? true
        self.calmOnBattery = defaults.object(forKey: DefaultsKey.calmOnBattery) as? Bool ?? true
        self.globalShortcutsEnabled = defaults.object(forKey: DefaultsKey.globalShortcuts) as? Bool ?? true
        self.isNotchHidden = defaults.bool(forKey: DefaultsKey.notchHidden)
        if LoginItem.canRegister {
            LoginItem.refreshPathIfEnabled(appPath: Bundle.main.bundlePath)
        }
        self.openAtLogin = LoginItem.isEnabled()
        self.surfaceColor = NotchAppearance.readableSurface(
            RGBColor(array: defaults.array(forKey: DefaultsKey.surfaceColor) as? [Double]) ?? .black
        )
        self.accentSource = defaults.string(forKey: DefaultsKey.accentSource)
            .flatMap { AccentSource(rawValue: $0) } ?? .album
        self.customAccent = RGBColor(array: defaults.array(forKey: DefaultsKey.customAccent) as? [Double]) ?? .brandViolet
        self.expandOnHover = defaults.object(forKey: DefaultsKey.expandOnHover) as? Bool ?? true
        self.idleShrinkEnabled = defaults.object(forKey: DefaultsKey.idleShrinkEnabled) as? Bool ?? true

        applyPalette()
        updatePhysicalNotchInfo()
        timers.onEvent = { [weak self] symbol, message in self?.showBanner(message, symbol: symbol) }
        configureMediaBridge()
    }

    deinit {
        stop()
    }

    func start() {
        refreshMotionPreference()
        updater.onUpdateFound = { [weak self] version in
            self?.showBanner("LazyNotch \(version) is ready. Menu bar → Update", symbol: "arrow.down.circle")
        }
        updater.scheduleAutomaticChecks()
        // Power source changes are rare; a slow poll is cheaper than an IOKit run-loop source.
        motionPollTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            self?.refreshMotionPreference()
        }
        motionPollTimer?.tolerance = 10 // let macOS batch this wakeup with others
        accessibilityObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.refreshMotionPreference() }
        mediaBridge.start()
        scheduleIdleShrink()
    }

    func stop() {
        motionPollTimer?.invalidate()
        motionPollTimer = nil
        if let observer = accessibilityObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            accessibilityObserver = nil
        }
        timers.stopAll()
        bannerWorkItem?.cancel()
        mediaBridge.stop()
        lyricsTask?.cancel()
        artworkTask?.cancel()
        autoPeekWorkItem?.cancel()
        hoverExpandWorkItem?.cancel()
        hoverCollapseWorkItem?.cancel()
        idleShrinkWorkItem?.cancel()
        manualScrollWorkItem?.cancel()
        lyricSyncTimer?.invalidate()
        lyricSyncTimer = nil
    }

    func updatePhysicalNotchInfo(for screen: NSScreen? = nil) {
        let info = NotchPanel.physicalNotchInfo(for: screen)
        hasPhysicalNotch = info.hasNotch
        physicalNotchSize = info.size
    }

    func persistPosition(origin: CGPoint, detached: Bool) {
        isFloatingDetached = detached
        defaults.set(detached, forKey: DefaultsKey.isFloatingDetached)
        defaults.set(Double(origin.x), forKey: DefaultsKey.savedOriginX)
        defaults.set(Double(origin.y), forKey: DefaultsKey.savedOriginY)
    }

    func clearSavedPosition() {
        isFloatingDetached = false
        defaults.set(false, forKey: DefaultsKey.isFloatingDetached)
        defaults.removeObject(forKey: DefaultsKey.savedOriginX)
        defaults.removeObject(forKey: DefaultsKey.savedOriginY)
        onRequestResetPosition?()
    }

    // MARK: - MediaRemote Integration

    private func configureMediaBridge() {
        mediaBridge.onTrackUpdate = { [weak self] newTrack in
            guard let self = self else { return }
            if self.isDemoModeActive && newTrack == nil {
                return
            }
            if newTrack != nil && self.isDemoModeActive {
                self.isDemoModeActive = false
            }
            self.handleIncomingTrack(newTrack)
        }

        mediaBridge.onPlayingStateChange = { [weak self] playing in
            guard let self = self else { return }
            if self.isDemoModeActive { return }
            guard let current = self.track, current.isPlaying != playing else { return }
            self.track = current.withPlaybackState(isPlaying: playing)
            self.wakeFromIdle()
            self.updateLyricSyncTimer()
        }
    }

    private func handleIncomingTrack(_ incoming: TrackInfo?) {
        guard let incoming = incoming else {
            track = nil
            albumImage = nil
            albumPalette = .fallback
            applyPalette()
            lyricsLines = []
            originalLyricsLines = []
            romanizedLyricsLines = []
            originalTextByID = [:]
            lyricsStatus = .idle
            activeLyricIndex = nil
            lastTrackSignature = nil
            lyricsTask?.cancel()
            artworkTask?.cancel()
            updateLyricSyncTimer()
            scheduleIdleShrink()
            return
        }

        // Browsers re-send Now Playing info constantly. Skip updates that change nothing on screen,
        // otherwise every one of them re-renders the whole notch.
        if let current = track, Self.isSameMoment(current, incoming),
           incoming.artworkData == nil || albumImage != nil {
            return
        }

        let isNewTrack = incoming.signature != lastTrackSignature
        let playStateChanged = incoming.isPlaying != track?.isPlaying
        track = incoming

        if isNewTrack || playStateChanged {
            wakeFromIdle()
        }

        if isNewTrack {
            lastTrackSignature = incoming.signature
            lyricsOffset = storedLyricsOffset(for: incoming.signature)
            updateArtworkAndPalette(for: incoming)
            fetchLyrics(for: incoming)

            if autoPeekEnabled && visualState == .compact && !isDraggingPanel {
                triggerAutoPeek()
            }
        } else if let data = incoming.artworkData, albumImage == nil {
            updateArtworkAndPalette(for: incoming)
            _ = data
        }

        updateActiveLyricIndex()
        updateLyricSyncTimer()
    }

    /// Same song, same play state, and the position agrees within 0.05 s. Anything further off is applied,
    /// so the karaoke light never runs more than a frame or three away from the player.
    static func isSameMoment(_ a: TrackInfo, _ b: TrackInfo, at now: Date = Date()) -> Bool {
        a.signature == b.signature
            && a.isPlaying == b.isPlaying
            && abs(a.duration - b.duration) < 1
            && a.album == b.album
            && abs(a.currentElapsedTime(at: now) - b.currentElapsedTime(at: now)) < 0.05
    }

    private func updateArtworkAndPalette(for track: TrackInfo) {
        artworkTask?.cancel()
        guard track.artworkData == nil else {
            applyArtwork(track.artworkData, for: track)
            return
        }
        // Player sent no cover (typical for browsers): show the record label now, look the cover up online.
        albumImage = nil
        applyArtwork(nil, for: track)
        artworkTask = Task { [weak self, artworkService] in
            guard let data = await artworkService.artwork(for: track), !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                guard let self = self, self.lastTrackSignature == track.signature, self.albumImage == nil else { return }
                self.applyArtwork(data, for: track)
            }
        }
    }

    private func applyArtwork(_ data: Data?, for track: TrackInfo) {
        if let data = data {
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let decoded = NSImage(data: data)
                DispatchQueue.main.async {
                    guard self?.lastTrackSignature == track.signature else { return }
                    withAnimation(.easeInOut(duration: 0.3)) {
                        self?.albumImage = decoded
                    }
                }
            }
        }

        colorExtractor.extractPalette(from: data, cacheKey: track.signature) { [weak self] extracted in
            guard self?.lastTrackSignature == track.signature else { return }
            self?.albumPalette = extracted
            withAnimation(.easeInOut(duration: 0.45)) {
                self?.applyPalette()
            }
        }
    }

    private func fetchLyrics(for track: TrackInfo) {
        lyricsTask?.cancel()
        lyricsLines = []
        originalLyricsLines = []
        romanizedLyricsLines = []
        originalTextByID = [:]
        activeLyricIndex = nil
        lyricsStatus = .loading

        lyricsTask = Task { [weak self] in
            guard let self = self else { return }
            let result = await self.lyricsService.fetchLyrics(for: track)
            guard !Task.isCancelled else { return }
            // Romanize off the main thread; the setting only picks which copy is shown.
            let fetched: [LyricLine]
            switch result {
            case .synced(let lines), .plain(let lines): fetched = lines
            case .notFound: fetched = []
            }
            let romanized = Self.romanized(fetched)
            await MainActor.run {
                guard self.lastTrackSignature == track.signature else { return }
                self.showLyricsResult(result, original: fetched, romanized: romanized)
            }
        }
    }

    private func showLyricsResult(_ result: LyricsFetchResult, original: [LyricLine], romanized: [LyricLine]) {
        originalLyricsLines = original
        romanizedLyricsLines = romanized
        originalTextByID = Dictionary(original.map { ($0.id, $0.text) }, uniquingKeysWith: { first, _ in first })
        switch result {
        case .synced:
            showLyricsInChosenScript()
            lyricsStatus = .synced
            updateActiveLyricIndex()
        case .plain:
            showLyricsInChosenScript()
            lyricsStatus = .plain
            activeLyricIndex = nil
        case .notFound:
            lyricsLines = []
            lyricsStatus = .notFound
            activeLyricIndex = nil
        }
        updateLyricSyncTimer()
    }

    // MARK: - Manual Lyrics Search

    func searchLyrics(_ query: String) async -> [LyricsCandidate] {
        await lyricsService.search(query)
    }

    /// Original-script text for a displayed line, only when it differs from what is shown.
    func originalText(for line: LyricLine) -> String? {
        guard romanizeLyrics, showOriginalScript, let original = originalTextByID[line.id],
              original != line.text else { return nil }
        return original
    }

    /// Suggested search text for the current song.
    var lyricsSearchQuery: String {
        guard let track = track else { return "" }
        return [track.cleanTitle, track.cleanArtist].filter { !$0.isEmpty }.joined(separator: " ")
    }

    func useLyrics(_ candidate: LyricsCandidate) {
        guard let track = track else { return }
        lyricsTask?.cancel()
        let result = lyricsService.useCandidate(candidate, for: track)
        let lines: [LyricLine]
        switch result {
        case .synced(let l), .plain(let l): lines = l
        case .notFound: lines = []
        }
        showLyricsResult(result, original: lines, romanized: Self.romanized(lines))
    }

    // MARK: - Playback Controls

    func togglePlayPause() {
        guard let current = track else { return }
        track = current.withPlaybackState(isPlaying: !current.isPlaying)
        if !current.isMock {
            mediaBridge.togglePlayPause()
        }
        updateLyricSyncTimer()
    }

    func nextTrack() {
        if track?.isMock == true {
            track = TrackInfo.demoTrack()
            updateActiveLyricIndex()
            return
        }
        mediaBridge.nextTrack()
    }

    func previousTrack() {
        if track?.isMock == true {
            track = TrackInfo.demoTrack().withElapsedTime(0)
            updateActiveLyricIndex()
            return
        }
        mediaBridge.previousTrack()
    }

    func seek(to time: TimeInterval) {
        guard let current = track else { return }
        track = current.withElapsedTime(time)
        updateActiveLyricIndex()
        updateLyricSyncTimer()
        if !current.isMock {
            mediaBridge.seek(to: time)
        }
    }

    func toggleDemoMode() {
        isDemoModeActive.toggle()
        if isDemoModeActive {
            // Demo has no artwork, so it shows the brand fallback palette.
            handleIncomingTrack(TrackInfo.demoTrack())
            withAnimation(.interpolatingSpring(mass: 0.85, stiffness: 280, damping: 24)) {
                visualState = .expanded
            }
        } else {
            handleIncomingTrack(nil)
            mediaBridge.refresh()
        }
    }

    // MARK: - Magnetic Hover & Idle Dock Shrink

    func updateMouseLocation(_ screenPoint: CGPoint, panelFrame: CGRect) {
        guard !isDraggingPanel else { return }

        let activeWindowRect = activeRectInWindow
        let activeScreenRect = CGRect(
            x: panelFrame.minX + activeWindowRect.minX,
            y: panelFrame.minY + activeWindowRect.minY,
            width: activeWindowRect.width,
            height: activeWindowRect.height
        )

        let padding = hoverSensitivity.hoverPadding
        let inside = activeScreenRect.insetBy(dx: -padding, dy: -padding).contains(screenPoint)

        if inside {
            cancelIdleShrink()
            if isIdleShrunk {
                isIdleShrunk = false
            }
            if !isCursorInsideNotch {
                isCursorInsideNotch = true
                handlePointerEntered()
            }
            if magneticProximity != 1.0 {
                withAnimation(.interpolatingSpring(mass: 0.65, stiffness: 320, damping: 26)) {
                    magneticProximity = 1.0
                }
            }
            return
        }

        if isCursorInsideNotch {
            isCursorInsideNotch = false
            handlePointerExited()
        }

        // Smooth Dock-like magnetic proximity curve outside the pill
        let distance = Self.distance(from: screenPoint, to: activeScreenRect)
        let target: CGFloat
        let radius = hoverSensitivity.magneticRadius
        if distance >= radius {
            target = 0
        } else {
            let normalized = 1.0 - (distance / radius)
            target = pow(normalized, 1.35)
        }

        if target > 0.05 {
            if isIdleShrunk || idleShrinkWorkItem != nil {
                cancelIdleShrink()
                isIdleShrunk = false
            }
        } else if visualState == .compact {
            scheduleIdleShrink()
        }

        if abs(target - magneticProximity) > 0.015 {
            withAnimation(.interpolatingSpring(mass: 0.72, stiffness: 260, damping: 24)) {
                magneticProximity = target
            }
        }
    }

    func handlePointerEntered() {
        hoverCollapseWorkItem?.cancel()
        autoPeekWorkItem?.cancel()

        guard expandOnHover, visualState == .compact || visualState == .peek else { return }

        let item = DispatchWorkItem { [weak self] in
            guard let self = self, self.isCursorInsideNotch, !self.isDraggingPanel,
                  self.visualState == .compact || self.visualState == .peek else { return }
            withAnimation(.interpolatingSpring(mass: 0.85, stiffness: 280, damping: 24)) {
                self.visualState = .expanded
            }
            self.updateLyricSyncTimer()
        }
        hoverExpandWorkItem?.cancel()
        hoverExpandWorkItem = item
        // Dwell delay: a cursor passing by on its way to the menu bar only magnifies, never expands.
        DispatchQueue.main.asyncAfter(deadline: .now() + hoverSensitivity.expandDelay, execute: item)
    }

    func handlePointerExited() {
        hoverExpandWorkItem?.cancel()
        guard visualState == .expanded || visualState == .dropShelf || visualState == .timers else { return }

        let item = DispatchWorkItem { [weak self] in
            guard let self = self, !self.isCursorInsideNotch, !self.isDraggingPanel else { return }
            self.collapseToCompact()
        }
        hoverCollapseWorkItem?.cancel()
        hoverCollapseWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.38, execute: item)
    }

    func toggleExpandedManually() {
        autoPeekWorkItem?.cancel()
        hoverCollapseWorkItem?.cancel()
        withAnimation(.interpolatingSpring(mass: 0.85, stiffness: 280, damping: 24)) {
            if visualState == .expanded {
                visualState = .compact
            } else {
                isIdleShrunk = false
                visualState = .expanded
            }
        }
        updateLyricSyncTimer()
    }

    func toggleDropShelfTab() {
        withAnimation(.interpolatingSpring(mass: 0.85, stiffness: 280, damping: 24)) {
            if visualState == .dropShelf {
                visualState = .expanded
            } else {
                visualState = .dropShelf
            }
        }
        updateLyricSyncTimer()
    }

    func collapseToCompact() {
        autoPeekWorkItem?.cancel()
        withAnimation(.interpolatingSpring(mass: 0.85, stiffness: 280, damping: 24)) {
            visualState = .compact
        }
        updateLyricSyncTimer()
        scheduleIdleShrink()
    }

    private func triggerAutoPeek() {
        autoPeekWorkItem?.cancel()
        cancelIdleShrink()
        withAnimation(.interpolatingSpring(mass: 0.85, stiffness: 280, damping: 24)) {
            isIdleShrunk = false
            visualState = .peek
        }

        let item = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            if self.visualState == .peek && !self.isCursorInsideNotch {
                self.collapseToCompact()
            }
        }
        autoPeekWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.8, execute: item)
    }

    /// Starts the idle countdown once; repeated calls (every mouse move) must not postpone it.
    private func scheduleIdleShrink() {
        guard idleShrinkEnabled, !isIdleShrunk, idleShrinkWorkItem == nil, !isCursorInsideNotch, droppedFiles.isEmpty else { return }
        let item = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            self.idleShrinkWorkItem = nil
            guard !self.isCursorInsideNotch, self.magneticProximity < 0.05,
                  self.visualState == .compact, self.droppedFiles.isEmpty else { return }
            withAnimation(.interpolatingSpring(mass: 0.9, stiffness: 220, damping: 26)) {
                self.isIdleShrunk = true
            }
        }
        idleShrinkWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0, execute: item)
    }

    private func cancelIdleShrink() {
        idleShrinkWorkItem?.cancel()
        idleShrinkWorkItem = nil
    }

    /// Something happened (new track, play/pause): grow back, then rest again later.
    private func wakeFromIdle() {
        cancelIdleShrink()
        if isIdleShrunk {
            withAnimation(.interpolatingSpring(mass: 0.9, stiffness: 220, damping: 26)) {
                isIdleShrunk = false
            }
        }
        scheduleIdleShrink()
    }

    // MARK: - Calm Mode

    func refreshMotionPreference() {
        let value = PowerState.shouldReduceMotion(
            calmOnBattery: calmOnBattery,
            onBattery: PowerState.isOnBattery,
            systemReduceMotion: PowerState.systemReducesMotion
        )
        if value != reduceMotion { reduceMotion = value }
    }

    // MARK: - Timers

    func toggleTimersPanel() {
        withAnimation(.interpolatingSpring(mass: 0.85, stiffness: 280, damping: 24)) {
            visualState = visualState == .timers ? .expanded : .timers
        }
        updateLyricSyncTimer()
    }

    func openTimerSettings() {
        settingsTabRequest = 3
        onOpenSettings?()
    }

    /// Menu bar update item: installs a found update, otherwise checks and shows the result in Settings.
    func updateOrCheck() {
        if case .available = updater.state {
            updater.install()
        } else {
            updater.check()
        }
        settingsTabRequest = 4
        onOpenSettings?()
    }

    /// Peeks the notch with a one-line message, then clears it.
    func showBanner(_ message: String, symbol: String = "timer") {
        bannerWorkItem?.cancel()
        bannerSymbol = symbol
        bannerMessage = message
        if visualState == .compact {
            triggerAutoPeek()
        }
        let item = DispatchWorkItem { [weak self] in
            if self?.bannerMessage == message { self?.bannerMessage = nil }
        }
        bannerWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.2, execute: item)
    }

    // MARK: - Lyrics Timing

    /// Song position used for lyrics: playback time plus this song's timing fix.
    func lyricsTime(at date: Date = Date()) -> TimeInterval {
        (track?.currentElapsedTime(at: date) ?? 0) + lyricsOffset + globalLyricsOffset
    }

    func adjustLyricsOffset(by delta: Double) {
        setLyricsOffset(((lyricsOffset + delta) * 100).rounded() / 100)
    }

    func resetLyricsOffset() {
        setLyricsOffset(0)
    }

    /// Seek so that `line` is the one being sung.
    func seek(toLyric line: LyricLine) {
        seek(to: max(0, line.startTime - lyricsOffset - globalLyricsOffset + 0.01))
    }

    private func setLyricsOffset(_ value: Double) {
        let clamped = min(10, max(-10, value))
        lyricsOffset = clamped
        guard let signature = track?.signature else { return }
        var all = defaults.dictionary(forKey: DefaultsKey.lyricsOffsets) as? [String: Double] ?? [:]
        all[signature] = clamped == 0 ? nil : clamped
        defaults.set(all, forKey: DefaultsKey.lyricsOffsets)
        updateActiveLyricIndex()
        updateLyricSyncTimer()
    }

    private func storedLyricsOffset(for signature: String) -> Double {
        (defaults.dictionary(forKey: DefaultsKey.lyricsOffsets) as? [String: Double])?[signature] ?? 0
    }

    // MARK: - Settings

    private func showLyricsInChosenScript() {
        lyricsLines = romanizeLyrics ? romanizedLyricsLines : originalLyricsLines
    }

    /// Same timing, text written in Latin letters (no translation). Japanese is detected per song.
    static func romanized(_ lines: [LyricLine]) -> [LyricLine] {
        let japanese = Romanizer.looksJapanese(lines.map(\.text))
        return lines.map { line in
            LyricLine(id: line.id, startTime: line.startTime, endTime: line.endTime,
                      text: Romanizer.romanize(line.text, japanese: japanese),
                      wordStarts: line.wordStarts, wordOffsets: line.wordOffsets, singEnd: line.singEnd)
        }
    }

    func resetAppearance() {
        notchScale = NotchSizePreset.medium.scale
        surfaceColor = .black
        accentSource = .album
        customAccent = .brandViolet
    }

    private func applyPalette() {
        switch accentSource {
        case .album: palette = albumPalette
        case .brand: palette = .fallback
        case .custom: palette = NotchAppearance.palette(from: customAccent)
        }
    }

    // MARK: - Drag & Drop Shelf

    func handleFileDragEntered() {
        guard dropShelfEnabled else { return }
        hoverCollapseWorkItem?.cancel()
        if visualState != .dropShelf {
            stateBeforeDropShelf = visualState
            withAnimation(.interpolatingSpring(mass: 0.85, stiffness: 280, damping: 24)) {
                visualState = .dropShelf
            }
        }
    }

    func handleFileDragExited() {
        guard visualState == .dropShelf, droppedFiles.isEmpty, !isCursorInsideNotch else { return }
        withAnimation(.interpolatingSpring(mass: 0.85, stiffness: 280, damping: 24)) {
            visualState = stateBeforeDropShelf == .expanded ? .expanded : .compact
        }
    }

    func addDroppedFiles(_ urls: [URL]) {
        let existing = Set(droppedFiles)
        let uniqueNew = urls.filter { !existing.contains($0) }
        guard !uniqueNew.isEmpty else { return }
        withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
            droppedFiles.append(contentsOf: uniqueNew)
            visualState = .dropShelf
        }
    }

    func removeDroppedFile(_ url: URL) {
        withAnimation(.spring(response: 0.25, dampingFraction: 0.78)) {
            droppedFiles.removeAll { $0 == url }
        }
    }

    func clearDroppedFiles() {
        withAnimation(.spring(response: 0.25, dampingFraction: 0.78)) {
            droppedFiles.removeAll()
        }
    }

    // MARK: - Lyrics Timing & Manual Scroll Override

    func cycleLyricsMode() {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
            lyricsMode = lyricsMode.next
        }
    }

    func notifyManualLyricsScroll() {
        if !isManualScrolling {
            isManualScrolling = true
        }
        manualScrollWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            withAnimation(.easeInOut(duration: 0.35)) {
                self?.isManualScrolling = false
            }
        }
        manualScrollWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0, execute: item)
    }

    /// Wakes exactly when the next lyric line starts (instead of polling 20 times a second):
    /// line changes land on time and the CPU sleeps in between.
    private func updateLyricSyncTimer() {
        lyricSyncTimer?.invalidate()
        lyricSyncTimer = nil
        let notchShowsLyrics = !isNotchHidden && (shouldShowLyrics || (showsCompactLyrics && visualState == .compact))
        let lyricsOnScreen = notchShowsLyrics || isSingModeOpen
        // Lines may have passed while lyrics were off screen (timers panel, peek, hidden notch).
        if lyricsOnScreen { updateActiveLyricIndex() }
        guard isPlaying, lyricsOnScreen, lyricsStatus == .synced, let track = track else { return }
        let now = lyricsTime()
        guard let next = lyricsLines.first(where: { $0.startTime > now }) else { return }
        // +2 ms so the timer never fires a hair before the boundary and re-arms for the same line.
        let delay = max(0.01, (next.startTime - now) / max(0.1, track.playbackRate) + 0.002)
        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            self?.updateActiveLyricIndex()
            self?.updateLyricSyncTimer()
        }
        timer.tolerance = 0.004
        RunLoop.main.add(timer, forMode: .common)
        lyricSyncTimer = timer
    }

    private func updateActiveLyricIndex() {
        guard track != nil, lyricsStatus == .synced, !lyricsLines.isEmpty else {
            if activeLyricIndex != nil {
                activeLyricIndex = nil
            }
            return
        }
        let index = LyricsService.activeLineIndex(for: lyricsTime(), in: lyricsLines)
        if index != activeLyricIndex {
            withAnimation(.interpolatingSpring(mass: 0.7, stiffness: 220, damping: 21)) {
                activeLyricIndex = index
            }
        }
    }

    private static func distance(from point: CGPoint, to rect: CGRect) -> CGFloat {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return sqrt(dx * dx + dy * dy)
    }
}
