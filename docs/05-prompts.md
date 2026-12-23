# AI Coding Assistant Prompts — LazyNotch (Master & Negative Prompts)

Gunakan dokumen ini saat bekerja dengan AI Coding Assistant di VS Code (seperti **Cursor**, **GitHub Copilot**, **Cline**, **Windsurf**, atau **Claude**). Tempelkan **Master System Prompt** dan **Negative Prompt** di awal sesi agar AI menghasilkan kode Swift berkualitas tinggi yang 100% kompatibel dengan **macOS Monterey (12.0)** dan memiliki animasi yang sangat halus.

---

## 1. MASTER SYSTEM PROMPT (Copy-Paste sebagai Custom Instructions / System Context)

```text
You are a Senior macOS Systems & UI Engineer specializing in AppKit, SwiftUI, CoreAnimation, and private macOS media frameworks, targeting macOS 12.0 Monterey (Swift 5.6+) via Swift Package Manager in VS Code.

PROJECT CONTEXT:
We are building "LazyNotch", a flagship, ultra-fluid dynamic notch overlay utility for macOS 12.0+.
Key capabilities:
1. Universal Media Engine via dynamically loaded `MediaRemote.framework` (`dlopen`/`dlsym`), supporting Spotify, Apple Music, YouTube Music (via browsers), and any macOS Now Playing source.
2. Dual-Mode Live Lyrics powered by LRCLIB API (`https://lrclib.net/api/get`), supporting both:
   - Mode 1: Standard smooth auto-scrolling lyrics.
   - Mode 2: Kinetic Motion Graphic lyrics (spring scale, progressive distance-based Gaussian blur, real-time karaoke sweep progress, and ambient album-art color aura).
3. Hyper-fluid 60Hz/120Hz ProMotion transitions using a fixed-size transparent `NSPanel` max-canvas and GPU-accelerated SwiftUI `NotchShape` morphing.
4. Temporary Quick File Drop Shelf when dragging files near the top notch area.

STRICT ARCHITECTURAL & PERFORMANCE RULES:
- Target OS: macOS 12.0 Monterey minimum. Every single SwiftUI modifier, AppKit API, and Swift concurrency construct MUST compile cleanly with zero warnings on `.macOS(.v12)`.
- Never animate `NSWindow` / `NSPanel` frame sizes (`setFrame`) during hover or state transitions. Keep the `NSPanel` fixed at maximum expanded dimensions (`isOpaque = false`, `backgroundColor = .clear`, `hasShadow = false`) and animate the visible `NotchShape` purely inside SwiftUI using `.interpolatingSpring(...)` and `.drawingGroup()`.
- Implement accurate mouse hit-testing on the hosting view so transparent areas outside the visible notch pill pass mouse clicks through to underlying apps (`hitTest` returns `nil` outside the active notch rect).
- Load `MediaRemote.framework` dynamically via `dlopen` and `dlsym` with strongly-typed `@convention(c)` function pointers. Never rely on AppleScript polling.
- Clean browser suffixes (e.g., " - YouTube Music", " - YouTube", " - Topic") from track metadata before querying LRCLIB.
- Always include a `User-Agent: LazyNotch/1.0.0 (macOS 12.0)` header on LRCLIB network requests and cancel in-flight tasks when tracks change rapidly.
- Pause all continuous animations (`TimelineView`, spectrum visualizer, ambient glow drift) immediately when `isPlaying == false` to keep idle CPU usage under 0.5%.
```

---

## 2. NEGATIVE PROMPT (Larangan Keras — Wajib Disertakan)

```text
NEGATIVE PROMPT / STRICT PROHIBITIONS:
- DO NOT use macOS 13.0+ (Ventura) or macOS 14.0+ (Sonoma) or macOS 15.0+ (Sequoia) APIs without an explicit `#available` check AND a native macOS 12.0 fallback. Specifically FORBIDDEN:
  * DO NOT use `@Observable` macro (Observation framework is macOS 14+). Always use `ObservableObject` and `@Published`.
  * DO NOT use `NavigationStack` or `NavigationSplitView` (macOS 13+).
  * DO NOT use `MeshGradient` (macOS 15+). Build ambient mesh/aura effects using layered `RadialGradient` views with `.blur(radius:)` and `.drawingGroup()`.
  * DO NOT use `contentTransition(.numericText())` or `symbolEffect(...)` without `#available(macOS 14.0, *)` fallback; use custom SwiftUI scale/opacity/blur transitions that work natively on macOS 12.0.
  * DO NOT use `Timer.publish` with tight intervals (like 0.01s) to drive layout updates; compute elapsed song time mathematically from `baseElapsedTime + (Date() - timestamp) * playbackRate`.
- DO NOT require an `.xcodeproj` or Xcode GUI storyboard/xib files. Everything must build cleanly via `swift build` and `swift run` from the command line.
- DO NOT leave placeholder comments like `// TODO: implement` or truncated code. Provide complete, compilable, production-ready Swift files.
```

---

## 3. PROMPT BERTAHAP PER FASE (Gunakan Secara Berurutan)

### Fase 1: Window Shell, NotchShape & Physics
```text
Using the Master System Prompt and Negative Prompt rules, implement Phase 1 of LazyNotch:
1. `NotchPanel.swift` and `PassthroughHostingView.swift`: A borderless, non-activating `NSPanel` at `.statusBar + 1` level with `[.canJoinAllSpaces, .fullScreenAuxiliary]`, centered at the top of `NSScreen.main`. Implement custom hit-testing so clicks outside the active notch bounds pass through to underlying windows.
2. `NotchShape.swift`: Custom `Shape` with concave top ears (flaring into the top screen edge) and continuous rounded bottom corners, conforming to `Animatable` so `width`, `height`, and `cornerRadius` morph seamlessly.
3. `NotchRootView.swift` & `NotchViewModel.swift`: Implement Compact, Auto-Peek, and Hover-Expanded states with `.interpolatingSpring(mass: 0.85, stiffness: 280, damping: 24)` and mock track data so I can test the 60/120fps hover transitions immediately via `swift run`.
```

### Fase 2: Universal Media Engine (`MediaRemote.framework`)
```text
Now implement Phase 2 of LazyNotch:
Create `MediaRemoteBridge.swift`. Dynamically load `/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote` using `dlopen` and `dlsym`.
- Subscribe to `kMRMediaRemoteNowPlayingInfoDidChangeNotification` and `kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification`.
- Extract title, artist, album, duration, elapsedTime, timestamp, playbackRate, isPlaying, and artworkData.
- Sanitize YouTube / YouTube Music suffixes (" - YouTube Music", " - YouTube", " - Topic") into clean track/artist fields while preserving display titles.
- Implement `togglePlayPause()`, `nextTrack()`, `previousTrack()`, and `seek(to time: Double)`.
- Connect `MediaRemoteBridge` to `NotchViewModel` and trigger a 2.8-second Auto-Peek banner whenever the track title/artist changes while in Compact state.
```

### Fase 3: Ambient Color Extractor & Spectrum Visualizer
```text
Now implement Phase 3 of LazyNotch:
1. `ColorExtractor.swift`: Using `CoreImage` (`CIAreaAverage` and quadrant sampling) on a background queue, extract a primary dominant color and secondary accent color from `artworkData`, boosting saturation/brightness so they glow cleanly against a pure black `#000000` notch.
2. `SpectrumVisualizerView.swift`: A 5-bar live audio equalizer using `TimelineView(.animation(minimumInterval: 1.0 / 60.0))` with harmonic sine waves tinted with the extracted album color. When `isPlaying` is false, smoothly collapse the bars into flat dots and stop the animation loop.
3. `ExpandedNotchView.swift`: Display high-res rounded album art with subtle colored shadow, clean typography, interactive scrubbing timeline bar, and Previous / Play-Pause / Next buttons with tactile spring feedback.
```

### Fase 4: Dual-Mode Lyrics Engine (Standard + Kinetic Motion Graphic)
```text
Now implement Phase 4 of LazyNotch:
1. `LyricsService.swift`:
   - Fetch lyrics asynchronously from `https://lrclib.net/api/get` (with fallback to `/api/search`) using `User-Agent: LazyNotch/1.0.0 (macOS 12.0)`.
   - Parse `[mm:ss.xx]` LRC timestamps and compute `endTime` for every line.
   - Cache responses in memory and `~/Library/Caches/LazyNotch/lyrics/` as JSON.
   - Provide binary search lookup for the active line index based on real-time calculated playback position.
2. `LyricsContainerView.swift`: Header toggle button to switch smoothly between `.standard`, `.motionGraphic`, and `.hidden` modes, backed by a subtle breathing radial aura using the album's dominant colors.
3. `StandardLyricsView.swift`: Smooth `ScrollViewReader` auto-centering active lines, vertical edge fade mask, and 3-second auto-resume after manual user scrolling.
4. `MotionLyricsView.swift`: Kinetic motion graphic renderer with distance-based spring scaling (`1.06` active -> `0.84` distant), progressive Gaussian blur (`0pt` -> `3.2pt`), dynamic letter-tracking, and a 60fps horizontal karaoke glow sweep across the active line proportional to `(currentTime - startTime) / (endTime - startTime)`.
```

### Fase 5: Quick File Drop Shelf & Menu Bar Companion
```text
Now implement Phase 5 of LazyNotch:
1. `FileDropShelfView.swift`: Detect NSDraggingInfo file URLs dragged near the top notch canvas, smoothly expanding the notch into a temporary drop shelf where users can hold multiple files and drag them back out to any app or folder.
2. `MenuBarController.swift`: Add a minimal `NSStatusItem` in the top-right macOS Menu Bar with persistent `UserDefaults` toggles for Default Lyrics Mode, Auto-Peek on Track Change, File Drop Shelf, and Quit LazyNotch.
```
