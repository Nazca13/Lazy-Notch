<p align="center">
  <img src="Resources/Branding/Logo.png" width="128" alt="LazyNotch logo">
</p>

<h1 align="center">LazyNotch</h1>

<p align="center">
  Live, singable lyrics in your Mac's notch. Built for macOS Monterey and later.
</p>

<p align="center">
  <a href="https://github.com/Nazca13/Lazy-Notch/releases/latest/download/LazyNotch.dmg"><b>Download LazyNotch for Mac</b></a><br>
  <sub>Free. macOS 12 Monterey or later. Intel and Apple Silicon.</sub>
</p>

<p align="center">
  <img src="docs/images/compact-lyrics.png" width="400" alt="Collapsed notch showing the current lyric line with a spinning record">
</p>

LazyNotch turns the top of your screen into a small music companion. While a song plays, the line you should be singing sits in the notch with a karaoke sweep, so you can sing along while you work. Point at the notch and it opens into a full player with lyrics, controls and the album cover.

It works with any app that shows up in macOS "Now Playing": Spotify, Apple Music, and YouTube or YouTube Music in Safari, Chrome, Arc, Brave or Firefox.

## Features

**Lyrics you can sing along to**
- Synced lyrics from [LRCLIB](https://lrclib.net), with a karaoke sweep paced by the singer: it finishes when the line is actually sung, not when the next one starts, and goes word by word when the lyrics include word timing. Fast songs stay in step.
- The current line stays visible in the collapsed notch, even when it shrinks while idle.
- Japanese, Korean, Russian and other scripts can be shown in Latin letters, offline and without translation: `あおい` becomes `aoi`, `夜に駆ける` becomes `yoru ni kakeru`. The original script can appear above the line being sung.
- Lyrics out of sync? Nudge the timing for that song with − / +, or for every song in Settings → Lyrics (handy when your browser reports its position a little late). LazyNotch remembers both.
- When a line is sung and the next one is close, the collapsed notch shows the next line dimmed so you can read ahead.
- Wrong song matched? Search and pick the right lyrics yourself.
- **Sing mode**: a big, resizable window with large lyrics. Keep it in a corner or make it full screen for karaoke.

<p align="center">
  <img src="docs/images/expanded.png" width="440" alt="Expanded notch with lyrics, timeline and playback controls">
</p>

**A notch that behaves like the Dock**
- Shrinks when you leave it alone, grows as your pointer comes close, and opens when the pointer rests on it.
- Drag it anywhere on screen to float it. Drag it back to the top and it snaps into place.
- On Macs without a notch it hangs just below the menu bar, so your menus stay clickable.
- A spinning record with the song's cover as its label. When a player sends no cover (common with browsers), LazyNotch looks one up.

**Make it yours**
- Any size from 70% to 200% with a slider in Settings (go big on large external displays), or by dragging the handle under the open notch.
- Pick the notch color and the accent color (from the album, the LazyNotch palette, or your own).
- Choose how eagerly it reacts to the pointer: Low, Medium or High.
- Calm mode stops the spinning and dancing animations on battery, and whenever macOS "Reduce motion" is on.

**Small extras**
- **Timers** in the notch (clock button, menu bar → Timers…, or ⌃⌥F):
  - Pomodoro with your own focus, short-break and long-break lengths, rounds before a long break, pause, skip and auto-start.
  - A countdown timer with presets from 1 to 60 minutes, fine-tuned by the minute.
  - A stopwatch with laps.
  - The time left shows in the collapsed notch, and a chime plus a short banner tell you when time is up.
- A file shelf: drop files on the notch to keep them handy, then drag them out again.
- Keyboard shortcuts that work in any app.
- Opens at login if you want it to.

<p align="center">
  <img src="docs/images/focus-peek.png" width="340" alt="Notch announcing a 25-minute focus session">
</p>

<p align="center">
  <img src="docs/images/sing-mode.png" width="420" alt="Sing mode window with large lyrics">
  <img src="docs/images/settings.png" width="300" alt="Settings window with live preview">
</p>

## Requirements

| | |
|---|---|
| macOS | 12.0 Monterey or later (developed and tested on 12.7, Intel) |
| Mac | Intel or Apple Silicon |
| To build | Xcode or the Command Line Tools with Swift 5.7 or later (`xcode-select --install`) |
| Internet | For lyrics (lrclib.net) and missing covers (iTunes Search). Everything else works offline. |
| Music | Any player that appears in macOS Now Playing |

> **macOS 15.4 and later:** Apple limited which apps can read Now Playing information. LazyNotch reads it through the system's private `MediaRemote` framework, so on those versions the song may not be detected. See [Known limitations](#known-limitations).

## Install

No GitHub account needed.

1. **[Download LazyNotch.dmg](https://github.com/Nazca13/Lazy-Notch/releases/latest/download/LazyNotch.dmg)** (always the newest version).
2. Open the downloaded file and drag **LazyNotch** onto **Applications**.
3. Open LazyNotch from your Applications folder.

**First launch.** LazyNotch is free and is not signed with a paid Apple Developer ID, so macOS asks you to confirm once:

- **macOS 15 Sequoia and later:** open the app once, close the warning, then go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.
- **macOS 12 to 14:** Control-click LazyNotch in Applications, choose **Open**, then **Open** again.
- **Still blocked, or "LazyNotch is damaged"?** Run this once in Terminal, then open the app again:

  ```bash
  xattr -cr /Applications/LazyNotch.app
  ```

Older versions and the checksum file (`LazyNotch.dmg.sha256`) are on the [Releases page](https://github.com/Nazca13/Lazy-Notch/releases).

### Updating

You only install once. LazyNotch checks GitHub for a new version (shortly after launch, then daily) and tells you in the notch. Click **Update** in the menu bar, or in **Settings → About**: it downloads the new version, checks it against the published SHA-256, replaces itself and reopens. Your settings stay. Turn automatic checks off in Settings → About.

Coming from 1.0.2 or older (no Update button yet)? Download the DMG once more and replace the app; after that, updates are one click.

### Build from source (developers only)

You only need this to change the code. Needs the Xcode Command Line Tools (`xcode-select --install`). Takes about a minute.

```bash
git clone https://github.com/Nazca13/Lazy-Notch.git
cd Lazy-Notch
./scripts/build_app.sh
cp -R build/LazyNotch.app /Applications/
open /Applications/LazyNotch.app
```

`./scripts/package_dmg.sh` builds the universal DMG yourself (`build/LazyNotch.dmg`).

## How to use

LazyNotch has no Dock icon while it runs. You'll find it in two places: the **notch** at the top of the screen and the **logo in the menu bar**. On first launch the Settings window opens so you can see it started.

| To do this | Do this |
|---|---|
| Open the player | Rest the pointer on the notch, or click it |
| Close it | Move the pointer away |
| Float the notch | Drag it anywhere |
| Put it back at the top | Drag it to the top edge, or double-click it |
| Resize | Settings → Appearance → Size slider, or drag the small bar under the open notch (double-click it for 90%) |
| Fix lyrics timing | Point at the lyrics, then use − / + (click the value to reset) |
| Pick other lyrics | Point at the lyrics and click the magnifying glass, or menu bar → Find Lyrics… |
| Sing mode | Microphone button in the open notch, or menu bar → Sing Mode |
| Settings | Menu bar logo → Settings…, or open LazyNotch.app again |
| Hide the notch | Menu bar logo → Show Notch (uncheck), Settings → Behavior, or ⌃⌥H. LazyNotch stays in the menu bar and timers keep running |

### Keyboard shortcuts

Shortcuts work in any app and need no extra permission. Turn them off in Settings → Behavior.

| Shortcut | Action |
|---|---|
| ⌃⌥ Space | Play or pause |
| ⌃⌥ → | Next song |
| ⌃⌥ ← | Previous song |
| ⌃⌥ N | Open or close the notch |
| ⌃⌥ L | Sing mode |
| ⌃⌥ F | Start or pause the Pomodoro |
| ⌃⌥ H | Hide or show the notch |

## Privacy

LazyNotch has no accounts, analytics or tracking. It makes these network requests:

- **lrclib.net**: song title, artist, album and length, to find lyrics.
- **itunes.apple.com**: artist and title, to find a cover when your player doesn't provide one.
- **api.github.com / github.com**: to check for and download a new LazyNotch version (no personal data; turn off in Settings → About).

Data stays on your Mac:

| What | Where |
|---|---|
| Settings and per-song lyrics timing | `~/Library/Preferences/com.lazynotch.app.plist` |
| Cached lyrics and covers | `~/Library/Caches/LazyNotch/` |
| Open at login (only if you turn it on) | `~/Library/LaunchAgents/com.lazynotch.app.launcher.plist` |

Files you drop on the shelf are only referenced, never copied or uploaded.

## Uninstall

1. Menu bar logo → Quit LazyNotch.
2. Delete `/Applications/LazyNotch.app`.
3. Optionally remove its data:

```bash
rm -rf ~/Library/Caches/LazyNotch
rm -f ~/Library/LaunchAgents/com.lazynotch.app.launcher.plist
defaults delete com.lazynotch.app
```

## Known limitations

- **Private framework.** Song information comes from Apple's private `MediaRemote` framework. Apple can change it at any time. This is also why LazyNotch can't be on the App Store.
- **macOS 15.4+.** Newer macOS versions restrict `MediaRemote` for third-party apps, so song detection may not work there.
- **Lyrics coverage** depends on LRCLIB, a community database. Some songs, especially non-English ones, may be missing or out of sync. Use Find Lyrics… or the timing buttons.
- **Romanization** uses the transliteration built into macOS. Korean follows Apple's system (`사랑해` becomes `salanghae`, not `saranghae`). Song titles are not romanized, only lyrics.
- **The visualizer is decorative.** It doesn't react to the actual audio, which would need an extra audio driver on macOS 12.
- **Macs with a physical notch** are supported in code but were not tested on real hardware.

## Development

```bash
./scripts/build_app.sh                 # build build/LazyNotch.app (release)
swift build                            # debug build (needs a working SwiftPM)
swift test                             # unit tests (needs full Xcode for XCTest)
swift scripts/make_icon.swift          # regenerate the app icon from Resources/Branding/Logo.png
./scripts/package_dmg.sh               # universal (Intel + Apple Silicon) DMG in build/
```

**Releasing.** Bump `CFBundleShortVersionString` in `Resources/Info.plist`, then push a tag (`git tag v1.0.0 && git push origin v1.0.0`). The GitHub Actions workflow in `.github/workflows/release.yml` builds the DMG and attaches it to a GitHub Release.

On a Mac with only the Command Line Tools, SwiftPM may fail with `no such module 'PackageDescription'`. The build script then falls back to compiling with `swiftc` directly, so building still works. The XCTest suite needs full Xcode.

Project layout:

```
Sources/LazyNotch/
  App/          app lifecycle, menu bar, windows, keyboard shortcuts
  Core/         Now Playing bridge, lyrics, covers, romanization, login item
  Models/       track, lyrics, sizes, colors, focus timer
  ViewModels/   NotchViewModel: the single source of state
  Views/        notch, lyrics, Sing mode, Settings (SwiftUI)
  Window/       the floating notch panel and its click-through behavior
docs/           product spec, architecture, API notes, progress log
```

The design and architecture notes live in [`docs/`](docs/).

## Terms of use

By building or using LazyNotch you agree to the following:

- **No warranty.** LazyNotch is provided "as is", without warranty of any kind. You use it at your own risk. The authors are not liable for any damage or data loss.
- **Personal use of lyrics.** Lyrics are fetched on demand from LRCLIB, a community-run database, and shown for your personal sing-along use. Song lyrics are copyrighted by their songwriters and publishers. Don't use LazyNotch to copy, publish or redistribute lyrics.
- **Album covers** come from your music player or from Apple's iTunes Search API and remain the property of their owners. Use of the iTunes Search API is subject to Apple's terms.
- **Third-party services.** LazyNotch depends on lrclib.net and itunes.apple.com. They may change, rate-limit or stop at any time, and LazyNotch may stop finding lyrics or covers as a result.
- **Not affiliated.** LazyNotch is an independent project, not affiliated with or endorsed by Apple, Spotify, Google/YouTube or LRCLIB. Product names and logos belong to their owners.
- **Private APIs.** LazyNotch uses undocumented macOS interfaces, which may break with system updates.

## License

LazyNotch is released under the [MIT License](LICENSE). You may use, copy, modify and share it, including in other projects, as long as you keep the copyright and license notice. Lyrics, album covers and third-party services are not covered by this license; see [Terms of use](#terms-of-use).

## Credits

- Lyrics: [LRCLIB](https://lrclib.net), a free and open lyrics database.
- Covers fallback: [iTunes Search API](https://performance-partners.apple.com/search-api).
