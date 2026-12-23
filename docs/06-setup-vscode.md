# Setup & Build Guide — LazyNotch di VS Code (macOS Monterey)

Panduan lengkap untuk menyiapkan, menjalankan, men-*debug*, dan membungkus **LazyNotch** menjadi aplikasi macOS mandiri (`.app`) langsung dari **Visual Studio Code** tanpa membuka aplikasi Xcode.

---

## 1. Prasyarat Sistem

1. **Sistem Operasi:** macOS Monterey 12.0 atau lebih baru.
2. **Xcode Command Line Tools:** Wajib terinstal agar compiler `swiftc` dan Swift Package Manager (`swift`) tersedia.
   Cek di Terminal VS Code:
   ```bash
   xcode-select -p
   ```
   Jika belum terinstal, jalankan:
   ```bash
   xcode-select --install
   ```
3. **Ekstensi VS Code:**
   * Buka Extensions (`Cmd + Shift + X`) -> cari dan instal **Swift** (Publisher: *Swift Server Work Group* / *Apple*).

---

## 2. Menjalankan Proyek

1. Buka folder `LazyNotch/` di VS Code:
   ```bash
   cd LazyNotch
   code .
   ```
2. Jalankan kompilasi awal untuk memastikan lingkungan berjalan normal:
   ```bash
   swift build
   ```
3. Jalankan aplikasi secara langsung dari terminal:
   ```bash
   swift run
   ```

**Catatan Penting saat Pengujian:**
* Karena `app.setActivationPolicy(.accessory)` diaktifkan, ikon LazyNotch tidak akan muncul di Dock—perhatikan bagian paling atas tengah layar Anda (*Menu Bar* / *Notch*) dan ikon not musik di *Menu Bar* kanan atas.
* Untuk menghentikan aplikasi yang sedang berjalan dari terminal, tekan **`Ctrl + C`**.

---

## 3. Packaging Menjadi Aplikasi Mandiri (`LazyNotch.app`)

Workspace ini sudah dilengkapi script otomatis di `scripts/build_app.sh`. Jalankan perintah berikut di terminal:

```bash
chmod +x scripts/build_app.sh
./scripts/build_app.sh
```

Script tersebut akan:
1. Mengompilasi versi rilis berkecepatan tinggi (`swift build -c release`).
2. Membentuk struktur bundle standar `build/LazyNotch.app/Contents/MacOS/` dan `Contents/Resources/`.
3. Menyalin binary dan `Resources/Info.plist`.
4. Melakukan *ad-hoc code signing* (`codesign --force --deep --sign -`) agar macOS Monterey menyimpan izin akses aplikasi.

Setelah selesai, pindahkan `build/LazyNotch.app` ke folder `/Applications`.

---

## 4. Tips Troubleshooting di macOS Monterey

* **Error `symbol not found` pada `MediaRemote`:** Pastikan jalur framework menggunakan `/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote` dan jangan memanggilnya sebelum `NSApplication.shared` selesai diinisialisasi di `applicationDidFinishLaunching`.
* **Notch tidak terlihat saat aplikasi lain Fullscreen:** Pastikan `panel.collectionBehavior` menyertakan `.canJoinAllSpaces` dan `.fullScreenAuxiliary`, serta `panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 1)`.
* **Animasi terasa patah saat mode Debug:** Selalu uji performa puncak menggunakan `swift build -c release` atau `./scripts/build_app.sh` karena mode Debug menonaktifkan optimasi compiler Swift.
