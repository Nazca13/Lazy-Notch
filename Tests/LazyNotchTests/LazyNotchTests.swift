import XCTest
@testable import LazyNotch

final class LazyNotchTests: XCTestCase {
    func testAppDelegateBundleIdentifier() {
        XCTAssertEqual(AppDelegate.bundleIdentifier, "com.lazynotch.app")
    }

    func testSanitizeYouTubeMusicMetadata() {
        let result = TrackInfo.sanitizeMetadata(
            title: "Blinding Lights (Official Video) - YouTube Music",
            artist: "The Weeknd - Topic"
        )
        XCTAssertEqual(result.title, "Blinding Lights")
        XCTAssertEqual(result.artist, "The Weeknd")
    }

    func testSanitizeSplitArtistTitleWhenArtistGeneric() {
        let result = TrackInfo.sanitizeMetadata(
            title: "Daft Punk - Instant Crush - YouTube",
            artist: "YouTube"
        )
        XCTAssertEqual(result.artist, "Daft Punk")
        XCTAssertEqual(result.title, "Instant Crush")
    }

    func testElapsedTimeComputationPlayingAndPaused() {
        let baseDate = Date(timeIntervalSince1970: 1_000)
        let playing = TrackInfo(
            rawTitle: "Song",
            rawArtist: "Artist",
            cleanTitle: "Song",
            cleanArtist: "Artist",
            album: "",
            duration: 100,
            baseElapsedTime: 20,
            lastUpdateTimestamp: baseDate,
            playbackRate: 1.0,
            isPlaying: true,
            artworkData: nil,
            isMock: false
        )
        XCTAssertEqual(playing.currentElapsedTime(at: baseDate.addingTimeInterval(15)), 35, accuracy: 0.001)
        XCTAssertEqual(playing.currentElapsedTime(at: baseDate.addingTimeInterval(500)), 100, accuracy: 0.001)

        let paused = playing.withPlaybackState(isPlaying: false, at: baseDate.addingTimeInterval(10))
        XCTAssertEqual(paused.currentElapsedTime(at: baseDate.addingTimeInterval(60)), 30, accuracy: 0.001)
    }

    func testParseLRCWithMultipleTimestampsAndMilliseconds() {
        let sample = """
        [ar:Test Artist]
        [00:10.50] First line
        [00:15.250][01:02.00] Repeated chorus
        [00:20.00] Last verse
        """
        let lines = LyricsService.parseLRC(sample, trackDuration: 90)
        XCTAssertEqual(lines.count, 4)
        XCTAssertEqual(lines[0].startTime, 10.5, accuracy: 0.001)
        XCTAssertEqual(lines[0].endTime, 15.25, accuracy: 0.001)
        XCTAssertEqual(lines[1].text, "Repeated chorus")
        XCTAssertEqual(lines[2].text, "Last verse")
        XCTAssertEqual(lines[3].startTime, 62.0, accuracy: 0.001)
        XCTAssertEqual(lines[3].endTime, 90.0, accuracy: 0.001)
    }

    func testBinarySearchActiveLineIndex() {
        let lines = [
            LyricLine(id: 0, startTime: 5, endTime: 10, text: "A"),
            LyricLine(id: 1, startTime: 10, endTime: 20, text: "B"),
            LyricLine(id: 2, startTime: 20, endTime: 30, text: "C")
        ]
        XCTAssertNil(LyricsService.activeLineIndex(for: 2, in: lines))
        XCTAssertEqual(LyricsService.activeLineIndex(for: 5, in: lines), 0)
        XCTAssertEqual(LyricsService.activeLineIndex(for: 19.9, in: lines), 1)
        XCTAssertEqual(LyricsService.activeLineIndex(for: 45, in: lines), 2)
        XCTAssertNil(LyricsService.activeLineIndex(for: 10, in: []))
    }

    func testNotchDockShrinkAndMagneticGrowth() {
        let idle = NotchMetrics.size(
            for: .compact,
            magneticProximity: 0,
            lyricsVisible: false,
            hasPhysicalNotch: false,
            physicalNotchSize: .zero,
            isIdle: true,
            isFloatingDetached: false
        )
        let active = NotchMetrics.size(
            for: .compact,
            magneticProximity: 0,
            lyricsVisible: false,
            hasPhysicalNotch: false,
            physicalNotchSize: .zero,
            isIdle: false,
            isFloatingDetached: false
        )
        let magnetized = NotchMetrics.size(
            for: .compact,
            magneticProximity: 1.0,
            lyricsVisible: false,
            hasPhysicalNotch: false,
            physicalNotchSize: .zero,
            isIdle: false,
            isFloatingDetached: false
        )
        XCTAssertLessThan(idle.width, active.width)
        XCTAssertLessThan(active.width, magnetized.width)
        XCTAssertLessThan(idle.height, magnetized.height)
    }

    func testPhysicalNotchInsetFitsInsideCanvas() {
        let notch = CGSize(width: 200, height: 32)
        for state in [NotchVisualState.peek, .expanded, .dropShelf] {
            let plain = NotchMetrics.size(
                for: state, magneticProximity: 1, lyricsVisible: true,
                hasPhysicalNotch: true, physicalNotchSize: notch,
                isIdle: false, isFloatingDetached: false
            )
            let inset = NotchMetrics.size(
                for: state, magneticProximity: 1, lyricsVisible: true,
                hasPhysicalNotch: true, physicalNotchSize: notch,
                isIdle: false, isFloatingDetached: false, topInset: notch.height
            )
            XCTAssertEqual(inset.height - plain.height, notch.height, accuracy: 0.001)
            // Room left for the drop shadow below the pill.
            XCTAssertLessThanOrEqual(inset.height, NotchMetrics.canvasSize.height - 20)
            XCTAssertLessThanOrEqual(inset.width, NotchMetrics.canvasSize.width)
        }
    }

    func testCompactLyricsStripIsWiderAndFitsCanvas() {
        for physical in [false, true] {
            let plain = NotchMetrics.size(
                for: .compact, magneticProximity: 1, lyricsVisible: false,
                hasPhysicalNotch: physical, physicalNotchSize: CGSize(width: 200, height: 32),
                isIdle: false, isFloatingDetached: false
            )
            let lyrics = NotchMetrics.size(
                for: .compact, magneticProximity: 1, lyricsVisible: false,
                hasPhysicalNotch: physical, physicalNotchSize: CGSize(width: 200, height: 32),
                isIdle: false, isFloatingDetached: false, compactLyrics: true
            )
            XCTAssertGreaterThan(lyrics.width, plain.width)
            XCTAssertLessThanOrEqual(lyrics.width, NotchMetrics.canvasSize.width)
        }
    }

    func testSizePresetsAndReadableColors() {
        XCTAssertLessThan(NotchSizePreset.small.scale, NotchSizePreset.medium.scale)
        XCTAssertLessThan(NotchSizePreset.medium.scale, NotchSizePreset.large.scale)
        XCTAssertGreaterThan(NotchSizePreset.largestScale, NotchSizePreset.large.scale)
        XCTAssertEqual(NotchSizePreset.scaleRange.upperBound, NotchSizePreset.largestScale)

        let white = NotchAppearance.readableSurface(RGBColor(red: 1, green: 1, blue: 1))
        XCTAssertLessThanOrEqual(max(white.red, white.green, white.blue), NotchAppearance.maxSurfaceBrightness + 1e-9)
        let dark = RGBColor(red: 0.1, green: 0.05, blue: 0.2)
        XCTAssertEqual(NotchAppearance.readableSurface(dark), dark)
        XCTAssertNil(RGBColor(array: [0.1, 0.2]))
        XCTAssertEqual(RGBColor(array: [2, -1, 0.5]), RGBColor(red: 1, green: 0, blue: 0.5))
    }

    func testRomanizerWritesLyricsInLatinWithoutTranslating() {
        XCTAssertEqual(Romanizer.romanize("あおい", japanese: true), "aoi")
        XCTAssertEqual(Romanizer.romanize("夜に駆ける", japanese: true), "yoru ni kakeru")
        XCTAssertEqual(Romanizer.romanize("君の名は。", japanese: true), "kimi no na wa.")
        XCTAssertEqual(Romanizer.romanize("こんにちは", japanese: true), "konnichiwa")
        XCTAssertEqual(Romanizer.romanize("Love so sweet 愛してる", japanese: true), "Love so sweet aishi teru")
        XCTAssertEqual(Romanizer.romanize("Привет, мир", japanese: false), "Privet, mir")
        XCTAssertEqual(Romanizer.romanize("Hello world", japanese: false), "Hello world")
        XCTAssertTrue(Romanizer.looksJapanese(["Hello", "ありがとう"]))
        XCTAssertFalse(Romanizer.looksJapanese(["你好世界"]))
    }

    func testRomanizedLyricsKeepTiming() {
        let lines = [LyricLine(id: 0, startTime: 1, endTime: 2, text: "あおい")]
        let result = NotchViewModel.romanized(lines)
        XCTAssertEqual(result[0].text, "aoi")
        XCTAssertEqual(result[0].startTime, 1)
        XCTAssertEqual(result[0].endTime, 2)
    }

    func testEnhancedLRCWordTiming() {
        let lines = LyricsService.parseLRC("[00:10.00]<00:10.00>Hello <00:11.00>big <00:12.00>world<00:13.00>\n[00:14.00]Next", trackDuration: 30)
        XCTAssertEqual(lines[0].text, "Hello big world")
        XCTAssertEqual(lines[0].wordStarts, [10, 11, 12])
        XCTAssertEqual(lines[0].sweepProgress(at: 9), 0)
        XCTAssertEqual(lines[0].sweepProgress(at: 14), 1, accuracy: 0.001)
        XCTAssertNil(lines[1].wordStarts)
        XCTAssertEqual(lines[1].sweepProgress(at: 22), 0.5, accuracy: 0.001)
        XCTAssertTrue(LyricsService.parseLRC("[00:01.00]<00:01.00>", trackDuration: 5).isEmpty)
    }

    func testLyricWindowIsSafeForStaleIndices() {
        let lines = (0..<8).map { LyricLine(id: $0, startTime: Double($0), endTime: Double($0 + 1), text: "l\($0)") }
        XCTAssertEqual(lines.window(around: 2, before: 1, after: 2).map(\.index), [1, 2, 3, 4])
        XCTAssertEqual(lines.window(around: nil, before: 1, after: 2).map(\.index), [0, 1, 2])
        XCTAssertEqual(lines.window(around: 50, before: 1, after: 2).map(\.index), [6, 7])
        XCTAssertTrue([LyricLine]().window(around: 3, before: 1, after: 2).isEmpty)
    }

    func testFocusTimerAndCalmMode() {
        let start = Date(timeIntervalSince1970: 0)
        var timer = Countdown.running(1500, at: start)
        XCTAssertEqual(timer.progress(at: start.addingTimeInterval(750)), 0.5, accuracy: 0.001)
        XCTAssertEqual(timer.shortLabel(at: start), "25")
        XCTAssertEqual(timer.shortLabel(at: start.addingTimeInterval(1458)), "0:42")
        timer = timer.paused(at: start.addingTimeInterval(100)).resumed(at: start.addingTimeInterval(500))
        XCTAssertEqual(timer.remaining(at: start.addingTimeInterval(600)), 1300, accuracy: 0.001)
        XCTAssertTrue(TimersModel.nextPhase(after: .focus, completedRounds: 3, roundsUntilLongBreak: 4) == (.longBreak, 4))
        XCTAssertEqual(Stopwatch.label(83.47), "1:23.4")
        XCTAssertTrue(PowerState.shouldReduceMotion(calmOnBattery: true, onBattery: true, systemReduceMotion: false))
        XCTAssertFalse(PowerState.shouldReduceMotion(calmOnBattery: true, onBattery: false, systemReduceMotion: false))
        XCTAssertTrue(PowerState.shouldReduceMotion(calmOnBattery: false, onBattery: false, systemReduceMotion: true))
    }

    func testSizeDetentsAndLoginItem() throws {
        XCTAssertEqual(NotchSizePreset.clamped(0.2), 0.7)
        XCTAssertEqual(NotchSizePreset.snapped(0.905), 0.9)
        XCTAssertEqual(NotchSizePreset.snapped(0.86), 0.86)

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        try LoginItem.setEnabled(true, appPath: "/Applications/LazyNotch.app", in: dir)
        XCTAssertTrue(LoginItem.isEnabled(in: dir))
        LoginItem.refreshPathIfEnabled(appPath: "/tmp/Moved.app", in: dir)
        let args = NSDictionary(contentsOf: LoginItem.plistURL(in: dir))?["ProgramArguments"] as? [String]
        XCTAssertEqual(args?.last, "/tmp/Moved.app")
        try LoginItem.setEnabled(false, appPath: "", in: dir)
        XCTAssertFalse(LoginItem.isEnabled(in: dir))
    }

    func testTopEdgeSnapAndClamp() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let panelSize = NotchMetrics.canvasSize
        XCTAssertTrue(NotchMetrics.isNearTopEdge(originY: 900 - 300 - 15, panelHeight: 300, screenMaxY: 900))
        XCTAssertFalse(NotchMetrics.isNearTopEdge(originY: 900 - 300 - 80, panelHeight: 300, screenMaxY: 900))

        let clamped = NotchMetrics.clampedOrigin(
            CGPoint(x: 2000, y: 1200),
            panelSize: panelSize,
            visibleWidth: 200,
            visibleHeight: 40,
            screenFrame: screen
        )
        XCTAssertLessThanOrEqual(clamped.y, 600)
        XCTAssertLessThan(clamped.x, 1440)
    }

    func testUpdaterVersionsChecksumsAndReleaseParsing() {
        XCTAssertTrue(Updater.isNewer("1.0.10", than: "1.0.9"))
        XCTAssertTrue(Updater.isNewer("1.1", than: "1.0.9"))
        XCTAssertFalse(Updater.isNewer("1.0.2", than: "1.0.2"))
        XCTAssertFalse(Updater.isNewer("1.0.1", than: "1.0.2"))

        let hash = String(repeating: "ab", count: 32)
        XCTAssertEqual(Updater.expectedChecksum(from: "\(hash.uppercased())  LazyNotch.dmg\n"), hash)
        XCTAssertNil(Updater.expectedChecksum(from: "not a hash"))

        let json = """
        {"tag_name": "v1.2.0", "html_url": "https://github.com/Nazca13/Lazy-Notch/releases/tag/v1.2.0",
         "assets": [{"name": "LazyNotch.dmg", "browser_download_url": "https://example.com/LazyNotch.dmg"},
                    {"name": "LazyNotch.dmg.sha256", "browser_download_url": "https://example.com/LazyNotch.dmg.sha256"}]}
        """
        let release = Updater.parseRelease(Data(json.utf8))
        XCTAssertEqual(release?.version, "1.2.0")
        XCTAssertEqual(release?.dmg.lastPathComponent, "LazyNotch.dmg")
        // Without a checksum there is nothing to verify against: no update offered.
        XCTAssertNil(Updater.parseRelease(Data(json.replacingOccurrences(of: "LazyNotch.dmg.sha256", with: "other").utf8)))
    }
}
