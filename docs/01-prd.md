# Product Requirements Document (PRD) — LazyNotch

| Metadata | Detail |
| :--- | :--- |
| **Nama Produk** | LazyNotch |
| **Versi Dokumen** | 1.0 (Flagship Edition) |
| **Target Platform** | macOS 12.0 Monterey (dan versi lebih baru: Ventura, Sonoma, Sequoia) |
| **Arsitektur CPU** | Universal (`arm64` Apple Silicon & `x86_64` Intel Mac) |
| **Environment Dev** | Visual Studio Code + Swift 5.6+ + Xcode Command Line Tools |
| **Status** | Siap Eksekusi |

---

## 1. Visi & Latar Belakang Produk

### 1.1 Masalah yang Diselesaikan
Banyak aplikasi utilitas *notch* modern di macOS (seperti NotchMuse dan tiruan Dynamic Island lainnya) membatasi dukungan sistem operasi minimum pada macOS Sonoma (14.0) atau Sequoia (15.0) demi memanfaatkan API SwiftUI terbaru. Akibatnya, pengguna **macOS Monterey (12.0)**—yang secara historis justru merupakan sistem operasi pertama yang dirilis bersama MacBook ber-*notch*—tidak dapat menikmati pengalaman interaksi *notch* yang modern dan estetis.

Selain itu, banyak utilitas serupa hanya mendukung satu pemutar musik (misalnya Spotify saja) atau memiliki transisi jendela yang kaku dan patah-patah saat ukuran *notch* berubah.

### 1.2 Visi Produk
**LazyNotch** hadir sebagai *overlay* utilitas audio dan produktivitas ringan yang menyatu secara organik dengan area *notch* fisik (maupun bagian tengah atas layar pada MacBook tanpa *notch* fisik). LazyNotch dirancang dengan tiga prinsip utama:
1. **Zero-Friction ("Lazy"):** Informasi muncul otomatis pada momen yang tepat (seperti saat lagu berganti) dan melebar halus hanya ketika didekati kursor, tanpa mengganggu jendela kerja utama atau mencuri fokus keyboard (`nonactivatingPanel`).
2. **Universal Media Compatibility:** Mendeteksi dan mengontrol pemutaran audio dari hampir seluruh sumber di macOS—termasuk **Spotify**, **Apple Music**, **YouTube Music (Chrome, Safari, Arc, Brave, Firefox)**, serta pemutar media web lainnya.
3. **Hyper-Fluid Motion & Dual Lyrics:** Setiap perubahan ukuran, bentuk, dan pergantian lirik dirender pada *frame rate* maksimal layar (60Hz / 120Hz ProMotion) dengan fisika pegas (*spring physics*) dan dukungan tampilan lirik ganda: **Standard Scrolling Lyrics** dan **Kinetic Motion Graphic Lyrics**.

---

## 2. Target Pengguna & Skenario Penggunaan

* **Pengguna macOS Monterey (Intel maupun Apple Silicon):** Membutuhkan aplikasi *native* ringan yang tidak memaksa upgrade OS.
* **Pendengar Musik Multi-Platform:** Sering berpindah antara aplikasi desktop Spotify, Apple Music, dan tab browser YouTube Music.
* **Pengguna yang Mengutamakan Estetika & Fokus:** Ingin melihat lirik lagu atau mengganti trek dengan cepat tanpa membuka jendela browser/aplikasi penuh yang menutupi ruang kerja.

---

## 3. Spesifikasi Fitur Lengkap

### 3.1 Adaptive Notch Shell & Dynamic Physics (Core UI)
* **Deteksi Perangkat Keras Otomatis:**
  * Pada MacBook dengan *notch* fisik (`NSScreen.safeAreaInsets.top > 0`), LazyNotch menyelaraskan lebar dan tinggi awalnya tepat menutupi lekukan *notch* fisik sehingga tampak menyatu sempurna.
  * Pada MacBook tanpa *notch* fisik (`safeAreaInsets.top == 0`), LazyNotch membentuk kapsul hitam pekat (*pill-shaped island*) elegan di bagian tengah paling atas layar (`Menu Bar` center).
* **Tiga Status Ukuran (Morphing States):**
  1. **Compact / Idle State:** Menampilkan *thumbnail* sampul album mikro di sisi kiri dan *Live Audio Spectrum Visualizer* di sisi kanan (mengapit area *notch* fisik jika ada).
  2. **Auto-Peek Banner State:** Saat lagu baru mulai diputar, *notch* melebar perlahan selama **2.8 detik** untuk menampilkan sampul album, judul lagu, dan nama artis, lalu kembali menyusut ke mode *Compact*.
  3. **Expanded Interactive State (Hover / Click):** Saat kursor masuk ke area *notch*, kapsul melebar mulus menampilkan kontrol pemutaran lengkap, *progress bar* interaktif (*scrubbing*), informasi sumber pemutar, serta panel lirik (jika diaktifkan).
* **Always-on-Top & Fullscreen Support:** Muncul di atas *Menu Bar*, melintasi seluruh *Desktop Spaces*, dan tetap terlihat saat aplikasi lain berjalan dalam mode *Fullscreen*.

### 3.2 Universal Media Engine (All Players Support)
* **Integrasi Sistem Pusat (`MediaRemote.framework`):**
  * Membaca metadata *Now Playing* langsung dari daemon sistem macOS (`mediaremoted`), mencakup: Judul Lagu (`title`), Artis (`artist`), Album (`album`), Durasi Total (`duration`), Waktu Berjalan (`elapsedTime`), Kecepatan Putar (`playbackRate`), Status Putar (`isPlaying`), dan Gambar Sampul (`artworkData`).
  * Mendukung secara otomatis: Spotify, Apple Music, YouTube Music (via browser berbasis Chromium, WebKit, maupun Gecko), Tidal, Deezer, VLC, dan IINA.
* **Kontrol Pemutaran Dua Arah:**
  * Tombol *Previous Track*, *Play / Pause* (dengan animasi morphing ikon), dan *Next Track*.
  * *Interactive Scrubber / Timeline Bar*: Pengguna dapat menggeser posisi durasi lagu langsung dari dalam *notch* (`MRMediaRemoteSetElapsedTime`).

### 3.3 Dual-Mode Lyrics Engine (Fitur Unggulan)
Pengguna dapat beralih secara instan antara **Mode Lirik Biasa** dan **Mode Motion Graphic** melalui satu tombol ikon di sudut panel lirik, maupun menyembunyikan panel lirik untuk tampilan kontrol ringkas.

* **Pengambilan Lirik Otomatis (LRCLIB Integration):**
  * Mengambil data lirik berstempel waktu (`.lrc`) secara asinkron setiap kali metadata lagu berubah.
  * Sistem *caching* lokal di memori dan disk (`~/Library/Caches/LazyNotch/lyrics/`) sehingga lagu yang pernah diputar memuat lirik dalam **< 5 milidetik** tanpa koneksi ulang.
* **Mode A — Standard Lyrics (Lirik Biasa):**
  * Menampilkan daftar baris lirik yang bersih dengan tipografi kontras tinggi.
  * Otomatis menggulir (*auto-scroll*) menempatkan baris yang sedang dinyanyikan di bagian tengah dengan transisi halus.
  * Baris aktif berwarna putih terang (`opacity: 1.0`), sedangkan baris non-aktif berwarna abu-abu lembut (`opacity: 0.42`).
  * Mendukung *manual scrolling* menggunakan *trackpad/mouse wheel* untuk mengintip lirik bait berikutnya, lalu otomatis kembali mengikuti lagu setelah 3 detik diam.
* **Mode B — Motion Graphic / Kinetic Lyrics (Lirik Kinetik Dinamis):**
  * **Depth-of-Field Blur & Scale:** Baris aktif membesar (`scale: 1.06`) dan tajam (`blur: 0px`), sementara baris sebelum dan sesudahnya mengecil secara progresif (`scale: 0.92` -> `0.84`) dengan efek kabur bertingkat (`blur: 1.6px` -> `3.2px`).
  * **Kinetic Spring Entrance:** Setiap pergantian baris memicu animasi pegas elastis pada posisi vertikal (`offset Y`) dan jarak antarhuruf (`tracking`) yang terasa hidup.
  * **Line Progress Sweep / Karaoke Fill:** Efek sapuan cahaya / gradasi warna yang bergerak melintasi teks baris aktif secara proporsional terhadap rentang waktu antara *timestamp* baris aktif dan *timestamp* baris berikutnya.
  * **Ambient Chromatic Aura:** Latar belakang panel lirik menampilkan pendaran cahaya gradasi organik (*ambient glow*) yang warnanya diekstrak secara otomatis dari palet dominan *cover album* yang sedang diputar, berdenyut lembut selaras dengan ritme visual.

### 3.4 Ambient Visuals & Live Visualizer
* **Real-Time Album Color Extraction:** Mengekstrak 2–3 warna paling vibran dari *album art* untuk mewarnai *glow* tepi *notch*, batang *visualizer*, dan aksen *progress bar*.
* **Live Spectrum Visualizer:** 5 batang gelombang frekuensi di sisi kanan *notch* yang bergerak dengan kurva harmonik saat lagu berputar, dan menyusut menjadi titik/garis datar saat lagu dijeda (*paused*).

### 3.5 Quick Drop Shelf (Fitur Produktivitas Tambahan)
* Saat pengguna menyeret (*drag*) file dari Finder atau desktop mendekati area atas layar, LazyNotch otomatis terbuka menjadi **Temporary File Shelf** (rak transit sementara) sehingga pengguna bisa menaruh beberapa file sementara sebelum dipindahkan ke aplikasi atau folder tujuan.

### 3.6 Menu Bar Companion & Pengaturan Ringan
* Berjalan sebagai aplikasi *accessory* (`LSUIElement = true`) tanpa memenuhi *Dock*.
* Ikon minimalis di *Menu Bar* kanan atas berisi pengaturan cepat:
  * *Default Lyrics Mode* (`Motion Graphic` / `Standard` / `Hidden`)
  * *Enable Auto-Peek on Song Change* (On/Off)
  * *Enable File Drop Shelf* (On/Off)
  * *Quit LazyNotch*

---

## 4. Non-Functional Requirements (Standar Performa & Kehalusan)

1. **Frame Rate & Kehalusan Transisi (Wajib):**
   * Seluruh animasi perubahan bentuk *notch*, *hover*, *visualizer*, dan *motion graphic* lirik wajib berjalan stabil di **60 FPS** (layar standar) dan **120 FPS** (layar ProMotion MacBook Pro 14"/16") tanpa *frame drop*.
   * Dilarang mengubah ukuran jendela AppKit (`NSWindow.setFrame`) secara berulang dalam *animation loop*; perubahan ukuran visual dilakukan sepenuhnya di dalam kanvas GPU SwiftUI/CoreAnimation.
2. **Efisiensi CPU & Baterai:**
   * Penggunaan CPU saat *idle* (tidak ada lagu diputar): **< 0.5%**.
   * Penggunaan CPU saat lagu diputar dengan *Motion Graphic Lyrics* aktif: **< 4%**.
   * Penggunaan RAM total: **< 65 MB**.
   * Tidak ada *polling* AppleScript berulang; seluruh deteksi lagu menggunakan *event-driven notification* dari `MediaRemote`.
3. **Kompatibilitas macOS Monterey:**
   * Nol peringatan kompilasi (*zero compiler warnings*) pada target `.macOS(.v12)`.
   * Tidak menggunakan simbol API yang baru diperkenalkan di macOS 13.0+ tanpa pengecekan `#available(macOS 13.0, *)` beserta *fallback* native macOS 12.0.

---

## 5. Peta Jalan Pengembangan (Roadmap)

* **Fase 1 — Foundation & Hyper-Smooth Notch Shell:** Setup proyek, `NSPanel` transparan di atas *Menu Bar*, deteksi fisik *notch*, passthrough hit-testing, serta mesin animasi pegas (*Compact <-> Peek <-> Expanded*).
* **Fase 2 — Universal Media Engine:** Implementasi *bridge* `MediaRemote.framework` (metadata real-time, kontrol playback, sinkronisasi *elapsed time* akurat).
* **Fase 3 — Ambient Visuals:** Ekstraksi warna dominan *album art* dan *Live Spectrum Visualizer* 60/120fps.
* **Fase 4 — Dual-Mode Lyrics Engine:** Integrasi LRCLIB API, parser `.lrc`, *caching* lokal, Mode Standard Scrolling, dan Mode Kinetic Motion Graphic.
* **Fase 5 — Quick Drop Shelf & Menu Bar Settings:** Dukungan *drag-and-drop* file sementara dan menu preferensi persisten (`UserDefaults`).
* **Fase 6 — Packaging & Optimization:** Bundling menjadi `LazyNotch.app`, `Info.plist`, ad-hoc code signing, dan verifikasi akhir.
