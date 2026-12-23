# AGENTS.md — Autonomous AI Execution & Engineering Protocol for LazyNotch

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

## 4. Autonomous Execution Workflow
Execute the project sequentially from Phase 1 to Phase 6:
1. Verify baseline build: `swift build`
2. Implement **Phase 1** (Window Shell, `PassthroughHostingView`, `NotchShape`, Spring Morphing) -> verify `swift build`.
3. Implement **Phase 2** (`MediaRemoteBridge` + `NotchViewModel` live media sync & Auto-Peek) -> verify `swift build`.
4. Implement **Phase 3** (`ColorExtractor`, `SpectrumVisualizerView`, `CompactNotchView`, `ExpandedNotchView`) -> verify `swift build`.
5. Implement **Phase 4** (`LyricsService` LRCLIB client/cache + `StandardLyricsView` + `MotionLyricsView`) -> verify `swift build`.
6. Implement **Phase 5** (`FileDropShelfView` + `MenuBarController` + `UserDefaults` persistence) -> verify `swift build`.
7. Implement **Phase 6** (Run `./scripts/build_app.sh` to generate `build/LazyNotch.app` and mark all checkboxes complete in `docs/07-progress.md`).
