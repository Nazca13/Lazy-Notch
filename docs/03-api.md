# API & System Bridge Specification — LazyNotch

Dokumen ini merinci seluruh kontrak integrasi sistem dan API eksternal yang digunakan oleh **LazyNotch** pada macOS Monterey (12.0+).

---

## 1. System Bridge: `MediaRemote.framework` (macOS Private API)

`MediaRemote.framework` dimuat secara dinamis menggunakan C dynamic linking (`dlopen` / `dlsym`) agar kompatibel dengan Swift Package Manager tanpa *bridging header* kompleks.

### 1.1 Path Framework
```swift
let frameworkPath = "/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote"
```

### 1.2 Simbol Fungsi yang Digunakan

| Nama Simbol C | Signature Swift (`@convention(c)`) | Fungsi |
| :--- | :--- | :--- |
| `MRMediaRemoteRegisterForNowPlayingNotifications` | `(DispatchQueue) -> Void` | Mendaftarkan aplikasi untuk menerima notifikasi perubahan lagu/status dari sistem. |
| `MRMediaRemoteGetNowPlayingInfo` | `(DispatchQueue, @escaping ([String: Any]) -> Void) -> Void` | Mengambil kamus (*dictionary*) metadata lagu yang sedang aktif. |
| `MRMediaRemoteGetNowPlayingApplicationIsPlaying` | `(DispatchQueue, @escaping (Bool) -> Void) -> Void` | Mengecek apakah sumber audio sedang berputar (`true`) atau dijeda (`false`). |
| `MRMediaRemoteSendCommand` | `(UInt32, AnyObject?) -> Bool` | Mengirim perintah kontrol media ke pemutar aktif. |
| `MRMediaRemoteSetElapsedTime` | `(Double) -> Void` | Melompat (*seek*) ke detik tertentu pada lagu yang sedang diputar. |

### 1.3 Kode Perintah (`MRCommand` Constants)
```swift
enum MRCommand: UInt32 {
    case play = 0
    case pause = 1
    case togglePlayPause = 2
    case stop = 3
    case nextTrack = 4
    case previousTrack = 5
    case advanceRepeatMode = 6
    case advanceShuffleMode = 7
}
```

### 1.4 Notification Names (`NotificationCenter.default`)
Dengarkan notifikasi berikut pada `NotificationCenter.default` setelah memanggil `MRMediaRemoteRegisterForNowPlayingNotifications`:
* `kMRMediaRemoteNowPlayingInfoDidChangeNotification`
* `kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification`
* `kMRMediaRemoteNowPlayingApplicationDidChangeNotification`

### 1.5 Key Metadata dalam Kamus `NowPlayingInfo`
* `kMRMediaRemoteNowPlayingInfoTitle` (`String`): Judul lagu.
* `kMRMediaRemoteNowPlayingInfoArtist` (`String`): Nama artis / nama channel YouTube.
* `kMRMediaRemoteNowPlayingInfoAlbum` (`String`): Nama album.
* `kMRMediaRemoteNowPlayingInfoDuration` (`Double`): Durasi total lagu dalam detik.
* `kMRMediaRemoteNowPlayingInfoElapsedTime` (`Double`): Posisi detik terakhir yang dilaporkan.
* `kMRMediaRemoteNowPlayingInfoTimestamp` (`Date`): Waktu (`Date`) saat `elapsedTime` tersebut dicatat.
* `kMRMediaRemoteNowPlayingInfoPlaybackRate` (`Double`): `1.0` (playing), `0.0` (paused).
* `kMRMediaRemoteNowPlayingInfoArtworkData` (`Data`): Byte gambar sampul album (JPEG/PNG).

> **Catatan Pembersihan Judul YouTube Music:**
> Browser sering menambahkan akhiran seperti `" - YouTube Music"` atau `" - YouTube"` pada judul, atau `" - Topic"` pada nama artis. `MediaRemoteBridge` wajib membersihkan sufiks tersebut secara otomatis sebelum melakukan pencarian lirik ke LRCLIB.

---

## 2. External REST API: LRCLIB (Synced & Plain Lyrics)

LazyNotch menggunakan **LRCLIB** (`https://lrclib.net`), layanan penyedia lirik tersinkronisasi terbuka yang gratis dan tidak memerlukan API Key.

### 2.1 Primary Endpoint: Exact / Signature Match
* **Method:** `GET`
* **URL:** `https://lrclib.net/api/get`
* **Headers:**
  * `User-Agent: LazyNotch/1.0.0 (macOS 12.0)` *(Wajib disertakan sesuai etika API LRCLIB)*
* **Query Parameters:**
  * `track_name` *(String, Required)* — Judul lagu yang sudah dibersihkan.
  * `artist_name` *(String, Required)* — Nama artis utama.
  * `album_name` *(String, Optional)* — Nama album (meningkatkan akurasi kecocokan).
  * `duration` *(Int, Optional)* — Durasi lagu dalam detik (LRCLIB mencocokkan dalam toleransi ±2 detik).

**Contoh Request:**
```http
GET https://lrclib.net/api/get?track_name=Blinding+Lights&artist_name=The+Weeknd&duration=200
```

**Contoh Response Sukses (`200 OK`):**
```json
{
  "id": 3396226,
  "name": "Blinding Lights",
  "trackName": "Blinding Lights",
  "artistName": "The Weeknd",
  "albumName": "After Hours",
  "duration": 200.0,
  "instrumental": false,
  "plainLyrics": "I've been tryna call
I've been on my own for long enough...",
  "syncedLyrics": "[00:13.42] I've been tryna call
[00:16.18] I've been on my own for long enough
[00:18.95] Maybe you can show me how to love, maybe"
}
```

### 2.2 Fallback Endpoint: Search Query
Jika endpoint `/api/get` mengembalikan `404 Not Found` (sering terjadi pada video musik YouTube yang judulnya menggabungkan artis dan judul lagu dalam satu string), lakukan *fallback* ke endpoint pencarian:
* **Method:** `GET`
* **URL:** `https://lrclib.net/api/search?q={cleaned_title}+{cleaned_artist}`
* Ambil elemen pertama dari array hasil yang memiliki `syncedLyrics != null` (atau `plainLyrics != null` jika hanya lirik biasa yang tersedia).

### 2.3 Algoritma LRC Parser (`[mm:ss.xx]`)
Setiap baris pada `syncedLyrics` mengikuti format standar LRC:
* Pola Regex: `^\[(\d{2}):(\d{2})\.(\d{2,3})\](.*)$`
* Konversi waktu ke `TimeInterval` (detik):
  $$	ext{startTime} = (	ext{minutes} 	imes 60.0) + 	ext{seconds} + \left(rac{	ext{fraction}}{	ext{fraction.count} == 3 ? 1000.0 : 100.0}ight)$$
* Pengisian `endTime`: Untuk setiap baris indeks $i$, `lines[i].endTime = lines[i + 1].startTime` (dan untuk baris terakhir, `endTime = trackDuration`). Nilai `endTime` ini krusial untuk menghitung persentase progres animasi sapuan (*karaoke sweep*) pada **Mode Motion Graphic**.
* Pencarian Baris Aktif: Gunakan algoritma **Binary Search** ($O(\log n)$) terhadap `currentElapsedTime` agar pencarian baris tetap instan meskipun lirik memiliki ratusan baris.

---

## 3. Local Color Extraction Engine (`CoreImage`)

Untuk menghasilkan efek *Ambient Album Glow* tanpa membebani CPU:
1. Perkecil `NSImage` *album art* ke ukuran mini `16x16` piksel.
2. Terapkan filter CoreImage `CIAreaAverage` untuk mendapatkan warna rata-rata utama, dan sampel 4 kuadran sudut untuk mendapatkan warna aksen kedua.
3. Tingkatkan saturasi (`saturation * 1.35`) dan jaga kecerahan minimum (`brightness >= 0.45`) agar pendar cahaya tetap terlihat estetis di atas latar belakang *notch* hitam pekat (`#000000`).
