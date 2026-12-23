# System Architecture — LazyNotch

Dokumen ini menjelaskan arsitektur teknis **LazyNotch** untuk **macOS Monterey (12.0+)** menggunakan pola **AppKit + SwiftUI Hybrid** dengan arsitektur reaktif berbasis *Combine* (`ObservableObject`).

---

## 1. Diagram Arsitektur Tingkat Tinggi

```text
+-----------------------------------------------------------------------------------+
|                               macOS 12.0 Monterey                                 |
|                                                                                   |
|  +-----------------------------+               +-------------------------------+  |
|  |   mediaremoted (System)     |               |    LRCLIB REST API (HTTPS)    |  |
|  | (Spotify, Apple Music, YTM) |               |   (Synced .lrc & Plain Text)  |  |
|  +--------------+--------------+               +---------------+---------------+  |
+-----------------|----------------------------------------------|------------------+
                  | C-Bridge (dlopen/dlsym)                      | URLSession (async)
                  v                                              v
+-----------------------------------+          +------------------------------------+
|       MediaRemoteBridge.swift     |          |        LyricsService.swift         |
| - Observer Notifikasi Playback    |          | - Fetch & Parse Timestamp .lrc     |
| - Ekstrak Metadata & Artwork      |          | - Memory + Disk LRU Cache          |
| - Kontrol Play/Pause/Next/Seek    |          | - Binary Search Baris Aktif        |
+-----------------+-----------------+          +-----------------+------------------+
                  |                                              |
                  +----------------------+-----------------------+
                                         |
                                         v
                  +----------------------------------------------+
                  |            NotchViewModel.swift              |
                  |         (Single Source of Truth)             |
                  | - PlaybackState (Track, Time, Colors)        |
                  | - NotchVisualState (Compact/Peek/Expanded)   |
                  | - LyricsState (Mode, Lines, ActiveIndex)     |
                  +----------------------+-----------------------+
                                         |
                                         v
                  +----------------------------------------------+
                  |         AppKit + SwiftUI Render Layer        |
                  |                                              |
                  |  +----------------------------------------+  |
                  |  |     NotchPanel (NSPanel Overlay)       |  |
                  |  |  - Fixed Max-Canvas Frame (Anti-Lag)   |  |
                  |  |  - Dynamic Mouse Hit-Testing           |  |
                  |  |  - level = .statusBar + 1              |  |
                  |  +-------------------+--------------------+  |
                  |                      | NSHostingView         |
                  |                      v                       |
                  |  +----------------------------------------+  |
                  |  |        NotchRootView (SwiftUI)         |  |
                  |  |  - GPU-Accelerated Spring Morphing     |  |
                  |  |  - CompactIslandView                 |  |
                  |  |  - ExpandedPlayerView                  |  |
                  |  |  - DualLyricsView (Standard & Motion)  |  |
                  |  +----------------------------------------+  |
                  +----------------------------------------------+
```

---

## 2. Keputusan Arsitektur Kunci

### 2.1 Rahasia Transisi "Super Duper Smooth": Static Max-Canvas `NSPanel`
Pada macOS, mengubah ukuran `NSWindow` atau `NSPanel` secara animasi setiap frame (`setFrame(_:display:animate:)`) memaksa WindowServer macOS melakukan realokasi *backing store* dan *shadow recalculation* di CPU, yang menyebabkan animasi terasa berat atau patah-patah (*stutter*), terutama saat *hover* cepat.

**Solusi Arsitektur LazyNotch:**
1. **`NSPanel` berukuran tetap (Max Canvas):** Jendela AppKit dibuat sekali dengan ukuran maksimum area ekspansi (misalnya `width: 520pt, height: 260pt`) yang diposisikan tepat di tengah paling atas layar (`x = (screenWidth - 520) / 2, y = screenHeight - 260`).
2. **Transparansi Penuh:** `panel.isOpaque = false`, `panel.backgroundColor = .clear`, `panel.hasShadow = false`.
3. **Morphing 100% di GPU (SwiftUI):** Di dalam kanvas transparan tersebut, bentuk *notch* hitam pekat (`NotchShape`) dianimasikan menggunakan `withAnimation(.interpolatingSpring(...))` dan `.drawingGroup()` (Metal layer backing). Hasilnya adalah transisi **120Hz ProMotion murni tanpa beban WindowServer**.
4. **Smart Hit-Testing (`PassthroughHostingView`):** Subclass `NSHostingView` menimpa `hitTest(_ point: NSPoint) -> NSView?`. Jika koordinat klik/hover berada di luar kotak aktif kapsul *notch* saat ini, `hitTest` mengembalikan `nil` sehingga event mouse langsung menembus ke aplikasi di belakangnya.

### 2.2 Universal Media Integration (`MediaRemote.framework`)
Alih-alih menulis skrip terpisah untuk Spotify, Apple Music, dan ekstensi browser untuk YouTube Music, LazyNotch memuat framework sistem `/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote` secara dinamis saat runtime menggunakan `dlopen` dan `dlsym`.

**Alasan Teknis:**
* Menghindari error *linker* saat kompilasi di VS Code / Swift Package Manager.
* Bekerja identik di macOS Monterey Intel maupun Apple Silicon.
* Mendukung semua aplikasi yang terdaftar di *macOS Now Playing Center* secara otomatis.

### 2.3 Akurasi Waktu Lirik Tanpa Polling Berat
Untuk sinkronisasi lirik *Motion Graphic* dengan presisi milidetik tanpa menguras baterai:
1. Saat lagu mulai diputar, `MediaRemote` memberikan `elapsedTime` awal, `timestamp` saat info dicatat, dan `playbackRate` (`1.0` saat *playing*, `0.0` saat *paused*).
2. Aplikasi menghitung posisi waktu lagu saat ini secara matematis:
   $$	ext{currentTime} = 	ext{baseElapsedTime} + (	ext{Date.now} - 	ext{lastUpdateTimestamp}) 	imes 	ext{playbackRate}$$
3. Timer sinkronisasi UI berjalan hanya ketika `isPlaying == true` dan panel lirik sedang terlihat, menggunakan interval `0.05s` (20Hz untuk indeks baris) dan `TimelineView(.animation)` khusus untuk animasi sapuan halus. Saat lagu *paused*, timer dihentikan total (`0% CPU`).

---

## 3. Struktur Direktori Proyek

```text
LazyNotch/
├── AGENTS.md                              # Protokol eksekusi otonom AI Agent
├── CLAUDE.md                              # Salinan instruksi untuk Claude Agent
├── README.md                              # Peta navigasi dokumentasi & struktur proyek
├── Package.swift                          # Konfigurasi SPM (Target: macOS 12.0)
├── docs/                                  # Dokumentasi teknis bernomor (01–07)
├── Resources/
│   └── Info.plist                         # LSUIElement = true, Bundle Identifier
├── scripts/
│   └── build_app.sh                       # Script build release & packaging .app
├── Sources/
│   └── LazyNotch/
│       ├── App/
│       │   ├── main.swift                 # Entry point NSApplication & AppDelegate
│       │   └── MenuBarController.swift    # Ikon StatusBar & menu pengaturan cepat
│       ├── Core/
│       │   ├── MediaRemoteBridge.swift    # Dynamic loader MediaRemote.framework
│       │   ├── LyricsService.swift        # Client LRCLIB API + LRC Parser + Disk Cache
│       │   └── ColorExtractor.swift       # Ekstraksi warna dominan album art (CoreImage)
│       ├── Models/
│       │   ├── TrackInfo.swift            # Model metadata lagu, lirik LRC, & palet warna
│       │   └── NotchState.swift           # Enum state (compact, peek, expanded, dropShelf)
│       ├── ViewModels/
│       │   └── NotchViewModel.swift       # State coordinator & timer kalkulasi waktu
│       ├── Window/
│       │   ├── NotchPanel.swift           # Subclass NSPanel (floating, allSpaces, fullScreen)
│       │   └── PassthroughHostingView.swift # NSHostingView dengan hit-test akurat
│       └── Views/
│           ├── NotchRootView.swift        # Kontainer utama & animasi morphing kapsul
│           ├── Shapes/
│           │   └── NotchShape.swift       # Custom Shape dengan lekukan sudut atas khas Apple
│           ├── Components/
│           │   ├── CompactNotchView.swift # Tampilan mini (Artwork mikro + Visualizer)
│           │   ├── ExpandedNotchView.swift # Tampilan kontrol lengkap + Scrubber
│           │   ├── SpectrumVisualizerView.swift # Equalizer animasi 5 batang
│           │   └── FileDropShelfView.swift # Area drag-and-drop file sementara
│           └── Lyrics/
│               ├── LyricsContainerView.swift # Switcher Mode Lirik & Ambient Glow
│               ├── StandardLyricsView.swift  # Mode 1: Lirik Biasa (Smooth Auto-Scroll)
│               └── MotionLyricsView.swift    # Mode 2: Kinetic Motion Graphic Lyrics
└── Tests/
    └── LazyNotchTests/
        └── LazyNotchTests.swift           # Unit test target
```

---

## 4. Manajemen State & Concurrency (macOS 12.0 Safe)

* **UI & ViewModel:** Seluruh properti `@Published` di `NotchViewModel` wajib diperbarui di `@MainActor` (`DispatchQueue.main.async`).
* **Pemrosesan Gambar & Jaringan:**
  * Dekode gambar `NSImage` dari `Data` mentah `MediaRemote` dan ekstraksi palet warna dijalankan di background queue (`DispatchQueue.global(qos: .userInitiated)`).
  * Permintaan jaringan ke `lrclib.net` menggunakan `URLSession.shared.data(from:)` dengan `Task` terstruktur (`async/await` didukung penuh di Swift 5.6 pada macOS 12.0) dan pembatalan otomatis (`task.cancel()`) jika pengguna cepat-cepat menekan tombol *Next* beberapa kali berturut-turut.
