# Animation & Motion Engineering Specification — LazyNotch

Dokumen ini menjadi acuan utama untuk mencapai standar kualitas visual **Super Duper Smooth (60Hz / 120Hz ProMotion)** pada setiap transisi **LazyNotch** di macOS Monterey.

---

## 1. Prinsip Fisika Animasi (Spring Physics Standard)

Hindari kurva linear atau `easeInOut` kaku untuk perubahan bentuk *notch*. Gunakan kurva pegas (*interpolating spring*) yang memiliki momentum alami:

| Nama Preset | Parameter SwiftUI | Kapan Digunakan |
| :--- | :--- | :--- |
| **`notchMorphSpring`** | `.interpolatingSpring(mass: 0.85, stiffness: 280, damping: 24)` | Perubahan ukuran *notch* saat *Hover*, *Auto-Peek*, dan *Collapse*. Cepat merespons, sedikit memantul organik, tanpa bergetar berlebihan. |
| **`lyricKineticSpring`** | `.interpolatingSpring(mass: 0.7, stiffness: 220, damping: 21)` | Pergantian baris aktif pada **Motion Graphic Lyrics** (skala, posisi Y, dan blur). |
| **`microInteraction`** | `.spring(response: 0.25, dampingFraction: 0.75)` | Klik tombol *Play/Pause*, *Next*, *Previous*, dan perpindahan mode lirik. |
| **`ambientBreath`** | `.easeInOut(duration: 3.2).repeatForever(autoreverses: true)` | Denyut halus pendaran warna *album art* di latar belakang panel lirik. |

---

## 2. Arsitektur Transisi Bentuk Notch (`NotchShape`)

### 2.1 Geometrik Khas Apple Notch
* **Tepi Atas:** Sudut melengkung keluar (*concave outward ears* / *inverse fillet*) di kiri dan kanan atas agar menyatu mulus dengan bilah *Menu Bar* atas layar.
* **Tepi Bawah:** Sudut membulat mulus (*continuous rounded corners* / squircle) dengan radius dinamis:
  * Mode *Compact*: `bottomCornerRadius = 12pt`
  * Mode *Auto-Peek*: `bottomCornerRadius = 18pt`
  * Mode *Expanded + Lyrics*: `bottomCornerRadius = 24pt`
* Seluruh parameter `width`, `height`, dan `bottomCornerRadius` diimplementasikan sebagai `animatableData` (`AnimatablePair`) di dalam `struct NotchShape: Shape`, sehingga perubahan ukuran dihitung langsung oleh mesin interpolasi SwiftUI di setiap *frame*.

### 2.2 Koreografi State Transition
1. **Compact -> Hover Expanded:**
   * Konten mini (*CompactNotchView*) memudar keluar (`opacity: 0, scale: 0.85`) dalam `0.12s`.
   * Bersamaan dengan itu, `NotchShape` melebar menggunakan `notchMorphSpring`.
   * Konten kontrol (*ExpandedNotchView*) masuk dengan transisi `.opacity.combined(with: .scale(scale: 0.94, anchor: .top))` setelah jeda `0.04s` agar tidak terjadi tabrakan visual saat kapsul masih sempit.
2. **Song Change -> Auto-Peek:**
   * Saat judul lagu berubah dan posisi saat ini adalah `Compact`, state otomatis berpindah ke `Auto-Peek` (`width: 340pt, height: 64pt`).
   * *Album art* muncul dengan efek rotasi mikro dan skala (`scale: 0.8 -> 1.0`).
   * Setelah `2.8 detik` (jika kursor tidak berada di atas *notch*), state kembali menyusut mulus ke `Compact`.

---

## 3. Spesifikasi Dual-Mode Lyrics

### 3.1 Mode 1: Standard Lyrics (Lirik Biasa)
Dirancang untuk keterbacaan maksimal dan ketenangan visual:
* **Layout:** `ScrollViewReader` vertikal di dalam area tinggi `120pt` dengan `LazyVStack(spacing: 8)`.
* **Masking Tepi:** Diberi `.mask()` berupa `LinearGradient` vertikal (`clear -> black (15%) -> black (85%) -> clear`) sehingga baris lirik di bagian paling atas dan bawah memudar halus ke latar belakang hitam.
* **Styling Baris:**
  * **Baris Aktif (`index == activeIndex`):** Font `.system(size: 13.5, weight: .bold, design: .rounded)`, warna `.white`, `opacity: 1.0`.
  * **Baris Lainnya:** Font `.system(size: 12.5, weight: .medium, design: .rounded)`, warna `.white.opacity(0.42)`.
* **Auto-Center Scroll:** Setiap perubahan `activeIndex`, `proxy.scrollTo(activeIndex, anchor: .center)` dipanggil di dalam `withAnimation(.easeInOut(duration: 0.35))`.

### 3.2 Mode 2: Motion Graphic / Kinetic Lyrics
Dirancang untuk pengalaman visual sinematik setara pemutar musik modern:
* **Jendela Fokus 3–5 Baris:** Menampilkan baris aktif di pusat perhatian, dikelilingi oleh 1–2 baris sebelumnya dan 1–2 baris berikutnya.
* **Transformasi Berbasis Jarak (`distance = abs(index - activeIndex)`):**
  * **Skala (`scaleEffect`):**
    * `distance == 0` (Aktif): `1.06`
    * `distance == 1`: `0.92`
    * `distance >= 2`: `0.84`
  * **Progressive Blur (`blur(radius:)`):**
    * `distance == 0`: `0.0 pt` (Tajam sempurna)
    * `distance == 1`: `1.6 pt`
    * `distance >= 2`: `3.2 pt`
  * **Opasitas (`opacity`):**
    * `distance == 0`: `1.0`
    * `distance == 1`: `0.48`
    * `distance >= 2`: `0.20`
  * **Kinetic Vertical Offset & Letter Tracking:**
    * Saat baris menjadi aktif, `tracking` meluas halus dari `0.0` ke `0.4pt` menggunakan `lyricKineticSpring`.
    * Baris yang baru saja lewat terdorong sedikit ke atas (`offset.y = -4`) dengan efek menyusut.
* **Karaoke Progress Glow pada Baris Aktif:**
  * Menggunakan `TimelineView(.animation(minimumInterval: 1.0 / 60.0))` saat `isPlaying == true`.
  * Menghitung rasio progres baris aktif:
    $$p = 	ext{clamp}\left(rac{	ext{currentTime} - 	ext{line.startTime}}{	ext{line.endTime} - 	ext{line.startTime}}, 0.0, 1.0ight)$$
  * Teks baris aktif dirender dengan lapisan *overlay* teks putih bercahaya (`shadow(color: dominantAlbumColor.opacity(0.65), radius: 8)`) yang dipotong (*clipped*) secara horizontal sesuai nilai $p$, menciptakan efek sapuan cahaya mengalir mengikuti vokal penyanyi secara *real-time*.
* **Ambient Chromatic Aura (Latar Dinamis):**
  * Di belakang teks lirik terdapat dua lingkaran gradasi radial ber-blur tinggi (`blur(radius: 36)`) yang mengambil warna dominan dan warna aksen dari *album art*, bergerak perlahan (*floating drift*) dengan durasi siklus `4.5 detik`.

---

## 4. Optimasi Performa GPU di macOS Monterey
* Gunakan `.drawingGroup()` pada `MotionLyricsView` dan `SpectrumVisualizerView` agar SwiftUI menggabungkan lapisan blur, bayangan, dan gradasi ke dalam satu tekstur Metal tunggal sebelum dikirim ke layar.
* Nonaktifkan seluruh animasi berulang (`TimelineView` dan *ambient breath*) secara otomatis ketika `isPlaying == false` atau ketika state *notch* berada di mode `Compact` tanpa visualizer aktif.
