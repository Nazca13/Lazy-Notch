# CLAUDE.md — Autonomous AI Execution & Engineering Protocol for LazyNotch

> **ATTENTION AI CODING AGENT / MODEL:**
> You have been handed a complete, self-contained macOS Swift project workspace (**LazyNotch**).
> Before writing or modifying any code, read this file and the specification documents inside `docs/` in full.

---

## 1. Project Mission & Deliverable
Build **LazyNotch**, a flagship, ultra-fluid (`60Hz / 120Hz ProMotion`) dynamic notch overlay utility for **macOS 12.0 Monterey (and newer)** using **Swift 5.6+**, **AppKit**, and **SwiftUI** via **Swift Package Manager** (no `.xcodeproj` required).

### Core Pillars You Must Implement:
1. **Hyper-Smooth Notch Shell (`NSPanel` + GPU SwiftUI Morphing):**
   - Borderless, non-activating `NSPanel` floating above the Menu Bar (`.statusBar + 1`) across all Spaces and Fullscreen apps (`[.canJoinAllSpaces, .fullScreenAuxiliary]`).
   - **Static Max-Canvas Rule:** Keep the `NSPanel` frame fixed at maximum expanded dimensions (`520 x 260 pt`) and animate the visible `NotchShape` purely inside SwiftUI using `.interpolatingSpring(...)` + `.drawingGroup()`. Never animate `NSWindow.setFrame`.
   - Accurate mouse passthrough hit-testing (`PassthroughHostingView`) so transparent pixels outside the active notch pill forward clicks to underlying apps.
2. **Universal Media Engine (`MediaRemote.framework`):**
   - Dynamically load `/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote` via `dlopen` and `dlsym`.
   - Support **Spotify**, **Apple Music**, **YouTube Music** (Chrome, Safari, Arc, Brave, Firefox), and any macOS Now Playing source.
   - Clean browser suffixes (`" - YouTube Music"`, `" - YouTube"`, `" - Topic"`) before querying lyrics.
   - Support Play/Pause, Next, Previous, and interactive timeline scrubbing (`MRMediaRemoteSetElapsedTime`).
3. **Dual-Mode Live Lyrics Engine (`LRCLIB API`):**
   - Fetch synced `.lrc` and plain lyrics from `https://lrclib.net/api/get` (fallback `/api/search`) with `User-Agent: LazyNotch/1.0.0 (macOS 12.0)` and disk/memory caching.
   - **Mode 1 — Standard Lyrics:** Smooth `ScrollViewReader` auto-centering, top/bottom vertical fade mask, manual scroll override with 3-second auto-resume.
   - **Mode 2 — Kinetic Motion Graphic Lyrics:** Distance-based spring scaling (`1.06` -> `0.84`), progressive Gaussian blur (`0pt` -> `3.2pt`), dynamic letter-tracking, 60fps real-time karaoke glow sweep across the active line, and an ambient chromatic aura extracted from album artwork.
4. **Ambient Visuals & Quick File Drop Shelf:**
   - CoreImage dominant color extraction (`CIAreaAverage` + quadrant sampling) for album glow and visualizer tint.
   - 5-bar harmonic `SpectrumVisualizerView` (collapses and stops animation when paused).
   - Temporary drag-and-drop file shelf (`FileDropShelfView`) when dragging files near the top notch area, plus a `MenuBarController` companion (`NSStatusItem`).

---

## 2. Mandatory Reading Order
Inspect these files inside `docs/` before executing each phase:
1. `docs/01-prd.md` — Complete product requirements, states, UX flows, and performance budgets.
2. `docs/02-architecture.md` — Hybrid AppKit/SwiftUI architecture, directory layout, threading model.
3. `docs/03-api.md` — Exact `MediaRemote.framework` C symbols, LRCLIB REST contracts, LRC timestamp parser.
4. `docs/04-animation-and-motion.md` — Spring constants, `NotchShape` geometry, Standard vs. Motion Graphic lyrics math.
5. `docs/05-prompts.md` — Master System Prompt, Negative Prompt, and Phase 1–5 implementation prompts.
6. `docs/06-setup-vscode.md` — Build commands and `.app` bundle packaging workflow.
7. `docs/07-progress.md` — Living checklist; **update this file as you complete each task**.

---

## 3. Strict Technical Constraints & Negative Rules (macOS 12.0 Monterey)
- **Minimum Deployment Target:** `.macOS(.v12)`. Every API must compile with **zero warnings** on macOS 12.0 Monterey.
- **FORBIDDEN APIs (Do NOT use without `#available` + native macOS 12 fallback):**
  - `@Observable` macro (macOS 14+) -> Use `ObservableObject` and `@Published`.
  - `NavigationStack` / `NavigationSplitView` (macOS 13+).
  - `MeshGradient` (macOS 15+) -> Use layered `RadialGradient` + `.blur(radius:)` + `.drawingGroup()`.
  - `.contentTransition(.numericText())` or `.symbolEffect(...)` (macOS 13+/14+).
  - Tight `Timer.publish` intervals (`0.01s`) for time tracking -> Compute elapsed time mathematically via `baseElapsedTime + (Date().timeIntervalSince(lastTimestamp)) * playbackRate`.
- **Zero Idle CPU Waste:** Stop `TimelineView`, spectrum visualizer, and ambient glow animations immediately when `isPlaying == false` or when collapsed without active playback.
- **No Truncated Files:** Always output complete, compilable Swift files without `// TODO` stubs.

---

## 3b. Commands & Environment Notes
- Release DMG: `./scripts/package_dmg.sh` -> `build/LazyNotch.dmg` (fixed name: README links `releases/latest/download/LazyNotch.dmg`) (universal x86_64 + arm64 via `ARCHS`, ~2.5 min; run under `caffeinate -i` or a sleeping Mac stretches it to hours). Pushing a `v*` tag runs `.github/workflows/release.yml`, which builds the DMG and attaches it to a GitHub Release.
- Build/package app: `./scripts/build_app.sh` -> `build/LazyNotch.app` (tries SwiftPM, falls back to `swiftc`; strips xattrs, ad-hoc signs, verifies). Launch with `open build/LazyNotch.app`.
- Tests: `swift test` (all) or `swift test --filter LazyNotchTests/testParseLRCWithMultipleTimestampsAndMilliseconds` (single). Needs full Xcode: on a Command Line Tools-only machine (as on the current Monterey dev Mac) `PackageDescription` and `XCTest` are missing, so `swift build`/`swift test` fail and only the `swiftc` fallback works.
- Pure logic lives in testable statics: `TrackInfo.sanitizeMetadata`, `LyricsService.parseLRC` / `activeLineIndex`, `NotchMetrics` (size, dock shrink, magnetic growth, snap/clamp). Put new geometry/parsing logic there, not inside views.
- App icon: source `Resources/Branding/Logo.png`; regenerate `Resources/AppIcon.icns` with `swift scripts/make_icon.swift` after changing the logo.
- Visual tokens (fonts, colors, `NotchIconButton`, `ArtworkView`) live in `Views/NotchStyle.swift`; use them instead of ad-hoc values.
- Mouse model: the panel is click-through (`ignoresMouseEvents = true`) except while the cursor is over the pill; `AppDelegate.handleMouseMoved` flips it from global/local monitors. Do not set it permanently to `false` (that swallows clicks across the whole transparent canvas).
- User settings live on `NotchViewModel` as `@Published` + `UserDefaults` (keys in `DefaultsKey`); presets/pure logic in `Models/NotchAppearance.swift`. The pill is laid out at `baseActiveSize` and scaled by `notchScale`; `activeSize` / `activeRectInWindow` are the scaled values used for hit-testing.
- Lyrics keep two copies (`originalLyricsLines`, `romanizedLyricsLines`); `Core/Romanizer.swift` uses the Japanese `CFStringTokenizer` (kanji get Japanese readings) and `StringTransform.toLatin` for other scripts. LRCLIB lookups always use the original title.
- Visual QA without Screen Recording permission: host views in your own NSWindow and capture it with `CGWindowListCreateImage(.null, .optionIncludingWindow, windowID, ...)`. `cacheDisplay(in:to:)` misrenders masks/Metal layers and is not trustworthy.
- In SwiftUI `ForEach` over lyrics, iterate values (`lyricsLines.window(around:before:after:)` → `LyricWindowItem`), never indices into `lyricsLines`: lyrics change between renders and stale indices crash.
- Extra windows (Settings, Find Lyrics, Sing) go through `App/AppWindowController.swift`, which keeps the Dock icon visible until the last such window closes. The notch panel itself can never become key, so any text input needs one of these windows.
- Lyrics timing everywhere uses `viewModel.lyricsTime(at:)` (playback time + per-song offset) and `LyricLine.sweepProgress(at:)`; seeking to a line uses `seek(toLyric:)`.
- Continuous animation belongs in Core Animation, not SwiftUI timelines (each SwiftUI tick re-lays out the notch on macOS 12): spinning record and bars in `RecordLayerView` / `SpectrumLayerView`, the karaoke light in `KaraokeTextView` (CAGradientLayer mask + keyframes from `LyricLine.sweepKeyframes`). A small view that must tick often goes in `IsolatedHost`. Measure with a benchmark (getrusage over 20 s), not `top` snapshots.
- In a `@Published` property's `didSet`, only re-assign when the value actually changes (`if x != clamped { x = clamped; return }`); an unconditional re-assign recurses until the stack overflows.
- `NotchViewModel.isNotchHidden` turns the notch off: `AppDelegate` observes it to `orderOut` / `orderFrontRegardless` the panel and skips mouse tracking while hidden. The menu bar item stays the way back.
- Calm mode (`viewModel.reduceMotion`) stops only the record spin and spectrum bars. Never tie the karaoke sweep to it: on battery it froze the light.
- Timers (Pomodoro, countdown, stopwatch) live in `ViewModels/TimersModel.swift`, owned by `NotchViewModel.timers`; views that show them observe it directly. End events use `asyncAfter(wallDeadline:)` so they survive sleep.
- Do not use `.drawingGroup()` (overrides the older guidance above). On macOS it creates an NSView (RenderBoxView); when its content animates every frame it forces a full NSHostingView layout per frame (measured ~40–50% CPU on Intel while a song played). It also breaks ScrollView/ProgressView. Use `.compositingGroup()` when blending needs grouping. Keep `NSHostingView` inside a plain container view, never as the panel's direct `contentView`.
- Progress is reported in `docs/07-progress.md` (not a root `progress.md`); update it after each task.

## 4. Autonomous Execution Workflow
Execute the project sequentially from Phase 1 to Phase 6:
1. Verify baseline build: `swift build`
2. Implement **Phase 1** (Window Shell, `PassthroughHostingView`, `NotchShape`, Spring Morphing) -> verify `swift build`.
3. Implement **Phase 2** (`MediaRemoteBridge` + `NotchViewModel` live media sync & Auto-Peek) -> verify `swift build`.
4. Implement **Phase 3** (`ColorExtractor`, `SpectrumVisualizerView`, `CompactNotchView`, `ExpandedNotchView`) -> verify `swift build`.
5. Implement **Phase 4** (`LyricsService` LRCLIB client/cache + `StandardLyricsView` + `MotionLyricsView`) -> verify `swift build`.
6. Implement **Phase 5** (`FileDropShelfView` + `MenuBarController` + `UserDefaults` persistence) -> verify `swift build`.
7. Implement **Phase 6** (Run `./scripts/build_app.sh` to generate `build/LazyNotch.app` and mark all checkboxes complete in `docs/07-progress.md`).
