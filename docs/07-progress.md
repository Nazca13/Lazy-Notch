# Project Progress Tracker — LazyNotch

Gunakan daftar periksa (*checklist*) ini untuk memantau progres pengembangan **LazyNotch** dari kerangka dasar hingga menjadi aplikasi `.app` final di macOS Monterey.

---

## Status Keseluruhan
* **Fase Aktif:** Fase 1–6 Build Complete -> Siap Uji Harian (*Daily Driver Test*)
* **Target Build:** macOS 12.0+ (`x86_64` built & signed; `arm64` siap via `swiftc`/SwiftPM)

---

## Fase 0: Setup & Arsitektur Dasar
- [x] Menyusun PRD lengkap (`docs/01-prd.md`)
- [x] Merancang arsitektur sistem & hybrid window (`docs/02-architecture.md`)
- [x] Mendokumentasikan kontrak `MediaRemote` & LRCLIB API (`docs/03-api.md`)
- [x] Menetapkan standar fisika animasi 60/120fps (`docs/04-animation-and-motion.md`)
- [x] Menyiapkan Master & Negative Prompt untuk AI Assistant (`docs/05-prompts.md` & `AGENTS.md`)
- [x] Menyiapkan kerangka proyek Swift (`Package.swift`, `Resources/Info.plist`, `scripts/build_app.sh`, `Sources/LazyNotch/App/main.swift`, struktur folder `Sources/LazyNotch/`)

---

## Fase 1: Floating Notch Shell & Spring Physics
- [x] Membuat `NotchPanel.swift` (borderless, non-activating, tampil di semua Space & Fullscreen)
- [x] Membuat `PassthroughHostingView.swift` (klik di luar kapsul notch tembus ke aplikasi di bawahnya)
- [x] Membuat `NotchShape.swift` (lengkungan atas khas Apple + morphing ke floating capsule saat detached)
- [x] Mengimplementasikan deteksi otomatis layar ber-*notch* fisik vs layar biasa (`safeAreaInsets.top`)
- [x] Mengimplementasikan transisi pegas (`Compact` <-> `Auto-Peek` <-> `Hover Expanded`) serta Dock-like idle shrink & magnetic proximity growth
- [x] Menambahkan fitur *floating draggable* (tarik bebas dengan `NSEvent.mouseLocation`, snap magnetik ke atas Menu Bar, simpan posisi di `UserDefaults`, double-click / menu untuk reset)

---

## Fase 2: Universal Media Engine (`MediaRemote.framework`)
- [x] Membuat `MediaRemoteBridge.swift` dengan dynamic loader (`dlopen`/`dlsym`) — terverifikasi lulus load di macOS Monterey
- [ ] Menguji deteksi metadata real-time dari **Spotify** (perlu uji runtime dengan pemutar aktif)
- [ ] Menguji deteksi metadata real-time dari **Apple Music** (perlu uji runtime dengan pemutar aktif)
- [ ] Menguji deteksi metadata real-time dari **YouTube Music** (Chrome / Safari / Arc) (perlu uji runtime dengan pemutar aktif)
- [x] Implementasi pembersih judul otomatis (`" - YouTube Music"`, `" - Topic"`, `"Artist - Song"`, dll.) — lulus unit test
- [x] Implementasi kontrol *Previous*, *Play/Pause*, *Next*, dan *Interactive Scrubber*

---

## Fase 3: Ambient Visuals & Live Visualizer
- [x] Membuat `ColorExtractor.swift` berbasis `CoreImage` (`CIAreaAverage` + sampling 4 kuadran)
- [x] Membuat `SpectrumVisualizerView.swift` (5 batang equalizer harmonik 60fps, berhenti saat *paused*)
- [x] Menyempurnakan `CompactNotchView.swift`, `AutoPeekNotchView`, dan `ExpandedNotchView.swift`
- [x] Mengimplementasikan fitur *Auto-Peek Banner* (muncul 2.8 detik saat lagu berganti)

---

## Fase 4: Dual-Mode Lyrics Engine (Standard & Motion Graphic)
- [x] Membuat `LyricsService.swift` (fetch dari LRCLIB API + fallback `/api/search` + `User-Agent: LazyNotch/1.0.0 (macOS 12.0)`)
- [x] Membuat LRC Timestamp Parser (`[mm:ss.xx]` / `[mm:ss.xxx]` / duplikat) dan *Binary Search* baris aktif — lulus unit test
- [x] Menambahkan *Disk & Memory Cache* (`~/Library/Caches/LazyNotch/lyrics/`)
- [x] Membangun **Mode 1: Standard Lyrics** (auto-scroll, vertical gradient mask, manual scroll override 3 detik)
- [x] Membangun **Mode 2: Motion Graphic Lyrics** (spring scale, progressive blur, tracking, karaoke sweep glow, ambient album aura)
- [x] Menambahkan tombol pengalih mode instan (`Motion Graphic` / `Standard` / `Hidden`)

---

## Fase 5: Quick File Drop Shelf & Menu Bar Companion
- [x] Membangun `FileDropShelfView.swift` (*drag-and-drop* transit file sementara di dalam *notch*)
- [x] Membangun `MenuBarController.swift` (ikon StatusBar kanan atas + pengaturan `UserDefaults` + toggle Demo Track + Reset Position)

---

## Fase 6: Optimization & Packaging (`.app` Release)
- [x] Menjalankan `./scripts/build_app.sh` (dengan fallback `swiftc -O`) untuk menghasilkan `build/LazyNotch.app` (zero warnings, ad-hoc signed)
- [x] Menjalankan unit test inti otomatis (**32 passed, 0 failed**)
- [x] Perbaikan error "LazyNotch is damaged or incomplete": `build_app.sh` kini membersihkan `._*`/xattr sebelum `codesign` dan memverifikasi signature (`codesign --verify --deep --strict`); bundle hasil rebuild terverifikasi bisa launch di macOS 12.7.4 (2026-12-23)
- [x] App icon dari `Resources/Branding/Logo.png` -> `Resources/AppIcon.icns` (grid ikon macOS 824/1024) via `swift scripts/make_icon.swift`; `CFBundleIconFile` di Info.plist (2026-12-23)
- [x] Bug fix (2026-12-23):
  - Klik tembus: panel default `ignoresMouseEvents = true`, aktif hanya saat kursor di atas pill (sebelumnya kanvas transparan 540×300 menelan klik di tengah atas layar); `hitTest` kini memakai koordinat window (NSHostingView flipped)
  - Idle shrink ala Dock: timer tidak lagi direset di setiap gerakan mouse; mengecil setelah 3 detik juga saat musik diputar, membesar lagi saat lagu/play-state berubah
  - Hover expand diberi jeda 0.22 detik (kursor yang lewat ke menu bar hanya magnet, tidak membuka panel)
  - `.drawingGroup()` dipindah hanya ke lapisan bentuk: ScrollView lirik/shelf & ProgressView (AppKit-backed) sebelumnya tidak bisa dirender
  - Tombol transport tidak lagi memakai `onLongPressGesture(minimumDuration: 0)` yang bisa menelan tap
  - Scroll trackpad di lirik terdeteksi (local monitor `.scrollWheel`) -> auto-scroll pause 3 detik
  - Mac dengan notch fisik: konten peek/expanded/shelf digeser di bawah housing kamera (`notchTopInset`)
  - Posisi floating di-clamp terhadap ukuran expanded, jadi panel tidak keluar layar saat membesar
  - Aura lirik tidak lagi mendorong layout keluar pill; sweep karaoke memakai satu `Text` + mask (sebelumnya tidak sejajar)
- [x] Redesain UI: design tokens `Views/NotchStyle.swift` (SF Pro, hitam pekat, hairline + shadow hanya saat floating, kontrol bergaya Apple dengan hover/press), palet fallback dari warna logo; diverifikasi lewat render offscreen 10 state
- [x] Settings window (2026-12-23): buka lewat menu bar "Settings…" (⌘,), membuka ulang `LazyNotch.app`, atau otomatis saat launch pertama; ikon logo tampil di Dock selama Settings terbuka. Pratinjau notch live + tab Appearance / Lyrics / Behavior:
  - Ukuran Small / Medium / Large (skala 0.8 / 0.9 / 1.0, default Medium)
  - Warna notch (preset + color picker, otomatis digelapkan agar teks putih terbaca) dan sumber aksen (cover album / LazyNotch / custom)
  - Sensitivitas hover Low / Medium / High (jeda buka 700 / 350 / 150 ms, radius magnet 40 / 80 / 130 pt); area klik = pill persis, tanpa margin
  - Di layar tanpa notch, notch menggantung di bawah menu bar (menu bar tetap bisa diklik); bisa dimatikan
- [x] Lirik live di notch ringkas (sing-along) dengan sweep karaoke, tetap tampil saat idle shrink; di Mac ber-notch tampil di baris bawah kamera
- [x] Ikon musik diganti piringan hitam berputar dengan cover lagu di tengah (sudut dari waktu lagu: berhenti saat pause)
- [x] Romanisasi lirik offline (あおい -> aoi, 夜に駆ける -> yoru ni kakeru, Korea/Cyrillic/dll via `StringTransform.toLatin`); tanpa terjemahan, default aktif
- [x] Redesain lyrics-first: lirik rata kiri besar, backdrop cover album di-blur, ikon utilitas pindah ke kanan atas, transport berdiri sendiri di tengah bawah; aura ungu & gradien dekoratif dihapus
- [x] Batch fitur 2026-12-23 (disetujui user):
  - Cover cadangan dari iTunes Search API (cache `~/Library/Caches/LazyNotch/artwork/`) saat pemutar tidak mengirim cover; label piringan diperbesar + penanda asimetris agar putaran terlihat
  - Buka saat login via LaunchAgent (`~/Library/LaunchAgents/com.lazynotch.app.launcher.plist`), path ikut diperbarui bila app dipindah
  - Geser timing lirik per lagu (−/+ 0.25 dtk, tersimpan per lagu, klik nilai untuk reset)
  - Pilih lirik manual (window Find Lyrics, LRCLIB search, pilihan tersimpan untuk lagu itu)
  - Resize notch dengan cursor (pegangan di bawah notch terbuka, detent + haptic di preset)
  - Header expanded: sleeve cover 3D + piringan yang keluar saat play
  - Lirik dua baris (huruf asli kecil di atas romaji), karaoke per kata (enhanced LRC; tag `<mm:ss>` dulu ikut tampil sebagai teks: diperbaiki)
  - Mode Sing (window besar, resizable, selalu di atas)
  - Shortcut global ⌃⌥ (Carbon hot keys, tanpa izin Accessibility)
  - Mode hemat (baterai / Reduce Motion) dan haptic
  - Timer fokus 15/25/50 menit + istirahat, cincin di notch, banner peek
- [x] Bug ditemukan oleh tes integrasi dan diperbaiki: crash di Mode Sing (range terbalik saat indeks baris aktif kedaluwarsa) dan crash `Index out of range` di `ForEach` lirik saat lirik berganti (Motion & Sing). Sekarang memakai `window(around:)` berbasis nilai + regression test
- [x] Persiapan GitHub: audit secret/data pribadi (bersih), `.gitignore` diperketat, README ditulis ulang (syarat, install, pemakaian, privasi, uninstall, batasan, ketentuan penggunaan). Lisensi belum dipilih
- [x] Performa (2026-12-23): CPU saat lagu diputar turun dari ~45% ke ~6–9% di Mac Intel. Penyebab: `.drawingGroup()` (NSView per grup), hosting view sebagai contentView langsung, dan animasi per-frame via TimelineView yang memicu layout penuh. Piringan & visualizer kini animasi Core Animation (`CoreAnimationViews.swift`), update Now Playing yang identik diabaikan
- [x] Sinar karaoke mengikuti nyanyian: pakai `lyricsfile` LRCLIB (`end_ms` per baris + timing kata), estimasi panjang nyanyian untuk LRC biasa; lagu dengan exact match tanpa timing kini mencari versi tersinkron (ranking: tersinkron, durasi cocok, bukan instrumental)
- [x] Cover lebih cepat/tidak diulang: identitas lagu tanpa durasi (browser mengirim durasi 0 lalu durasi asli, sebelumnya dianggap lagu baru dan semua lookup diulang)
- [x] Tes final 3x: 76 unit + 20 integrasi (termasuk jaringan nyata) + 17 render + smoke test app: semua lolos, 0 crash, 0 fault
- [x] Audit resource (2026-12-23), diukur dengan benchmark: notch ringkas saat lagu diputar 7.2% → 1.7% CPU, expanded 18.8% → 3.3%, pause 0%. Sweep karaoke kini mask Core Animation (`KaraokeTextView`, keyframe per kata), pergantian baris lirik dijadwalkan tepat (bukan polling 20 Hz), notifikasi MediaRemote digabung, cache cover dibatasi 400 file, timer diberi toleransi
- [x] Presisi lirik: offset timing global (Settings → Lyrics), koreksi posisi dari pemutar diterima mulai 0.15 dtk, baris berikutnya tampil redup lebih awal untuk dibaca. Bug: Mode Sing tidak maju saat lirik notch ringkas dimatikan (diperbaiki)
- [x] Timer: Pomodoro bisa diatur (fokus, istirahat pendek/panjang, ronde, auto-start, suara; pause/skip/reset, titik ronde), Timer hitung mundur (preset + ±1 menit), Stopwatch dengan lap; panel Timers di notch + badge di notch ringkas + tab Settings. Bug yang ditangkap tes: rekursi tak berujung `didSet` pada `@Published` (crash saat mengubah stepper), diperbaiki
- [x] Notch bisa dimatikan (2026-12-23): menu bar → Show Notch, Settings → Behavior → Show the notch, atau ⌃⌥H. Panel disembunyikan (`orderOut`), status tersimpan antar-launch; ikon menu bar, shortcut, timer, dan Mode Sing tetap jalan. ⌃⌥N dan Timers… menampilkan notch lagi. Tes 3x: 82 unit + 35 integrasi + 20 render lolos
- [x] Bug: cahaya karaoke kadang diam. Penyebab: mode hemat ("Calm animations on battery", aktif bawaan) ikut menghentikan sweep, jadi cahaya macet tiap Mac memakai baterai. Sekarang mode hemat hanya menghentikan piringan & bar; sweep (animasi Core Animation, murah) selalu jalan. Regression test di harness integrasi (gagal di kode lama, lolos di kode baru). Tes 3x: 82 unit + 36 integrasi + 20 render lolos
- [x] Audit bug menyeluruh (2026-12-23): scan pola crash (force unwrap, index), review race ganti lagu, media, hotkey, timer, thread. Bug diperbaiki:
  - Baris lirik basi setelah notch kembali dari panel Timers / peek / drop shelf: notch menampilkan baris lama (cahaya diam penuh) sampai baris berikutnya mulai. Sekarang baris aktif dihitung ulang setiap jadwal lirik diperbarui. Regression test deterministik (gagal di kode lama) + fuzz 400 aksi acak (expand, timers, seek, hide, Sing, pause, offset) dengan invarian baris tampil = baris dinyanyikan
  - Jadwal lirik tetap jalan saat notch disembunyikan: kini berhenti (kecuali Mode Sing terbuka)
  - Badge timer di notch ringkas memicu layout tiap detik walau timer di-pause: kini hanya saat berjalan
  - Enter berulang di Find Lyrics bisa memicu pencarian ganda: dicegah
  - Tes 3x: 82 unit + 38 integrasi + 20 render lolos. App asli: CPU 3.2% (notch tampil, lagu diputar), 0.7% (tersembunyi), 34 MB, 0 fault, 0 crash
- [x] Distribusi DMG (2026-12-23): `scripts/package_dmg.sh` membuat DMG universal (Intel + Apple Silicon, 3.4 MB) berisi app, pintasan Applications, dan petunjuk Gatekeeper; plus checksum SHA-256. Workflow GitHub Actions `release.yml` membuat Release berisi DMG setiap push tag `v*`. Diuji sebagai unduhan (quarantine): Gatekeeper menolak seperti diduga (tanpa Developer ID); setelah Open Anyway / `xattr -cr`, app berjalan normal (0 fault). Slice arm64 belum dijalankan di Mac Apple Silicon
- [x] Ukuran notch bebas (2026-12-24): Settings → Appearance → Size kini slider 70–200% (sebelumnya 3 pilihan, mentok 100%), untuk layar besar. Canvas panel ikut `largestScale` (1120×720), clamp posisi floating pakai ukuran saat ini. Build `swiftc` lolos, app jalan di 200% (panel 1120×720 di bawah menu bar)
- [x] v1.0.2 perbaikan (2026-12-24):
  - Notch dobel: dua salinan app (lama di /Applications + build baru, bundle id sama) jalan bersamaan. Sekarang app yang baru dibuka menutup salinan lain (`quitOtherInstances`)
  - Baris lirik muncul 2x saat ganti baris: flag up-next masih aktif satu frame saat baris maju (sempat tampil baris setelahnya), dan update posisi dari pemutar me-reset preview. Preview kini disimpan per id baris
  - Tempo cahaya: animasi dipatok ke waktu media saat posisi dibaca (`beginTime`), bukan saat commit; tidak di-restart tiap redraw SwiftUI (hover dll.) selama timing sama; drift posisi > 0.05 dtk dikoreksi (dulu 0.15)
  - Tanpa "…": pill notch ringkas melebar mengikuti panjang baris (maks 640 pt, dibatasi canvas), teks mengecil dulu sebelum terpotong; Standard lyrics membungkus baris penuh
  - Build `swiftc` 0 warning, sanity check ukuran lolos, app jalan (0.8% CPU, 39 MB, 0 fault). Tidak ada crash report di mesin ini
- [x] v1.0.3 update di dalam app (2026-12-24): `Core/Updater.swift` cek GitHub Releases (8 dtk setelah launch, lalu harian; bisa dimatikan), banner di notch saat ada versi baru, tombol Update di menu bar dan Settings → About. Alur: unduh DMG + `.sha256`, cocokkan SHA-256, mount read-only, salin app, cek bundle id + versi + codesign, lalu helper menunggu app keluar, menukar bundle (rollback kalau gagal) dan membuka ulang. Diuji end-to-end ke release asli v1.0.2: salinan 0.9.0 jadi 1.0.2, checksum palsu ditolak, folder temp & mount bersih
- [ ] Catatan lingkungan: `swift build`/`swift test` tidak jalan di mesin ini (CLT tanpa `PackageDescription` & `XCTest`); build memakai fallback `swiftc`, unit test belum bisa dijalankan ulang di sini (butuh Xcode penuh)
- [ ] Profiling CPU (< 0.5% idle, < 4% active) dan memori (< 65 MB) pada runtime nyata
- [ ] Pengujian harian penuh (*daily driver test*) di macOS Monterey
