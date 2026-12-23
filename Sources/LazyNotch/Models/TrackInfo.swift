import AppKit
import Foundation
import SwiftUI

struct LyricLine: Identifiable, Equatable, Codable {
    var id: Int
    let startTime: TimeInterval
    var endTime: TimeInterval
    let text: String
    /// Enhanced LRC word timing: when each word starts, and where it starts in `text` (0...1 of its length).
    var wordStarts: [TimeInterval]? = nil
    var wordOffsets: [Double]? = nil
    /// When the singer actually finishes the line. Usually earlier than `endTime` (the next line's
    /// start) because of breaths and instrumental gaps; the karaoke sweep must end here, not there.
    var singEnd: TimeInterval? = nil

    /// How much of the line is sung at `time` (0...1). Follows word timing when the lyrics have it.
    func sweepProgress(at time: TimeInterval) -> Double {
        let sungUntil = min(endTime, singEnd ?? endTime)
        guard let starts = wordStarts, let offsets = wordOffsets,
              !starts.isEmpty, starts.count == offsets.count else {
            return min(1, max(0, (time - startTime) / max(0.25, sungUntil - startTime)))
        }
        guard time >= starts[0] else { return 0 }
        let i = (starts.lastIndex { $0 <= time }) ?? 0
        let segmentEnd = i + 1 < starts.count ? starts[i + 1] : max(starts[i] + 0.05, sungUntil)
        let from = offsets[i]
        let to = i + 1 < offsets.count ? offsets[i + 1] : 1
        let fraction = min(1, max(0, (time - starts[i]) / max(0.05, segmentEnd - starts[i])))
        return from + (to - from) * fraction
    }
}

extension LyricLine {
    /// When the sweep is fully lit: the sung end when known, otherwise the next line's start.
    var sungUntil: TimeInterval { min(endTime, singEnd ?? endTime) }

    /// Keyframes for animating the sweep from `time` to the end of singing: progress values and their
    /// moments relative to `time` (seconds of song time). Word starts become keyframes, so the light
    /// keeps the singer's rhythm instead of moving at one even speed.
    func sweepKeyframes(from time: TimeInterval) -> (values: [Double], times: [TimeInterval]) {
        let end = sungUntil
        guard time < end else { return ([1], [0]) }
        // Starts at `time` (key time 0); a line that hasn't started yet holds at 0 until it does.
        var moments = [time]
        if startTime > time { moments.append(startTime) }
        moments += (wordStarts ?? []).filter { $0 > time && $0 > startTime && $0 < end }
        moments.append(end)
        return (moments.map { sweepProgress(at: $0) }, moments.map { $0 - time })
    }

    /// When to show `next` (dimmed) so it can be read before it is sung: once this line is finished,
    /// but no earlier than 4 s before `next` starts. Nil when there is no breathing room.
    static func upNextTime(current: LyricLine?, next: LyricLine?) -> TimeInterval? {
        guard let next = next else { return nil }
        let earliest = next.startTime - 4
        guard let current = current else { return earliest }
        let finished = current.sungUntil + 0.3
        guard finished < next.startTime - 0.2 else { return nil }
        return max(finished, earliest)
    }
}

/// One visible lyric line plus its position, so views never index into an array that may have changed.
struct LyricWindowItem: Identifiable, Equatable {
    let index: Int
    let line: LyricLine
    var id: Int { line.id }
}

extension Array where Element == LyricLine {
    /// The lines around `active` (or the start when nil). Safe for stale or out-of-range indices.
    func window(around active: Int?, before: Int, after: Int) -> [LyricWindowItem] {
        guard !isEmpty else { return [] }
        let anchor = Swift.min(Swift.max(active ?? 0, 0), count - 1)
        let start = Swift.max(0, anchor - before)
        let end = Swift.min(count - 1, anchor + after)
        return (start...end).map { LyricWindowItem(index: $0, line: self[$0]) }
    }
}

struct AlbumPalette: Equatable {
    let primary: Color
    let secondary: Color
    let accent: Color

    /// Brand palette sampled from the LazyNotch logo (violet, indigo, magenta).
    static let fallback = AlbumPalette(
        primary: Color(red: 0.55, green: 0.36, blue: 0.98),
        secondary: Color(red: 0.31, green: 0.27, blue: 0.90),
        accent: Color(red: 0.85, green: 0.36, blue: 0.93)
    )
}

struct TrackInfo: Equatable {
    let rawTitle: String
    let rawArtist: String
    let cleanTitle: String
    let cleanArtist: String
    let album: String
    let duration: TimeInterval
    let baseElapsedTime: TimeInterval
    let lastUpdateTimestamp: Date
    let playbackRate: Double
    let isPlaying: Bool
    let artworkData: Data?
    let isMock: Bool

    /// Identity of the song. Duration is left out on purpose: browsers often report 0 first and the
    /// real length a moment later, which must not count as a new song (it restarted every lookup).
    var signature: String {
        "\(cleanArtist.lowercased())|\(cleanTitle.lowercased())"
    }

    var displayTitle: String {
        cleanTitle.isEmpty ? rawTitle : cleanTitle
    }

    var displayArtist: String {
        cleanArtist.isEmpty ? rawArtist : cleanArtist
    }

    func currentElapsedTime(at now: Date = Date()) -> TimeInterval {
        let delta = isPlaying ? max(0, now.timeIntervalSince(lastUpdateTimestamp)) * playbackRate : 0
        let computed = baseElapsedTime + delta
        if duration > 0 {
            return min(max(0, computed), duration)
        }
        return max(0, computed)
    }

    func withPlaybackState(isPlaying: Bool, at now: Date = Date()) -> TrackInfo {
        let snapshotElapsed = currentElapsedTime(at: now)
        return TrackInfo(
            rawTitle: rawTitle,
            rawArtist: rawArtist,
            cleanTitle: cleanTitle,
            cleanArtist: cleanArtist,
            album: album,
            duration: duration,
            baseElapsedTime: snapshotElapsed,
            lastUpdateTimestamp: now,
            playbackRate: isPlaying ? 1.0 : 0.0,
            isPlaying: isPlaying,
            artworkData: artworkData,
            isMock: isMock
        )
    }

    func withElapsedTime(_ time: TimeInterval, at now: Date = Date()) -> TrackInfo {
        let clamped = duration > 0 ? min(max(0, time), duration) : max(0, time)
        return TrackInfo(
            rawTitle: rawTitle,
            rawArtist: rawArtist,
            cleanTitle: cleanTitle,
            cleanArtist: cleanArtist,
            album: album,
            duration: duration,
            baseElapsedTime: clamped,
            lastUpdateTimestamp: now,
            playbackRate: isPlaying ? playbackRate : 0.0,
            isPlaying: isPlaying,
            artworkData: artworkData,
            isMock: isMock
        )
    }

    static func sanitizeMetadata(title: String, artist: String) -> (title: String, artist: String) {
        var cleanedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        var cleanedArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines)

        let titleSuffixes = [
            " - YouTube Music",
            " | YouTube Music",
            " - YouTube",
            " | YouTube",
            " (Official Music Video)",
            " [Official Music Video]",
            " (Official Video)",
            " [Official Video]",
            " (Official Audio)",
            " [Official Audio]",
            " (Lyric Video)",
            " (Lyrics)",
            " [Lyrics]",
            " (Visualiser)",
            " (Visualizer)"
        ]

        for suffix in titleSuffixes {
            if let range = cleanedTitle.range(of: suffix, options: [.caseInsensitive, .anchored, .backwards]) {
                cleanedTitle.removeSubrange(range)
                cleanedTitle = cleanedTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        let artistSuffixes = [
            " - Topic",
            " VEVO",
            " Official"
        ]

        for suffix in artistSuffixes {
            if let range = cleanedArtist.range(of: suffix, options: [.caseInsensitive, .anchored, .backwards]) {
                cleanedArtist.removeSubrange(range)
                cleanedArtist = cleanedArtist.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        // If browser put "Artist - Song" inside title with empty/generic artist
        let lowerArtist = cleanedArtist.lowercased()
        let isGenericArtist = lowerArtist.isEmpty || lowerArtist == "youtube" || lowerArtist == "youtube music"
        if isGenericArtist, let separator = cleanedTitle.range(of: " - ") {
            let candidateArtist = String(cleanedTitle[..<separator.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            let candidateTitle = String(cleanedTitle[separator.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !candidateArtist.isEmpty && !candidateTitle.isEmpty {
                cleanedArtist = candidateArtist
                cleanedTitle = candidateTitle
            }
        }

        return (cleanedTitle, cleanedArtist)
    }

    static func demoTrack(at now: Date = Date()) -> TrackInfo {
        TrackInfo(
            rawTitle: "Midnight City (Demo Preview)",
            rawArtist: "LazyNotch Studio",
            cleanTitle: "Midnight City",
            cleanArtist: "LazyNotch Studio",
            album: "Monterey Nights",
            duration: 210,
            baseElapsedTime: 18,
            lastUpdateTimestamp: now,
            playbackRate: 1.0,
            isPlaying: true,
            artworkData: nil,
            isMock: true
        )
    }

    static let demoLyrics: [LyricLine] = [
        LyricLine(id: 0, startTime: 0, endTime: 10, text: "Floating softly above the screen"),
        LyricLine(id: 1, startTime: 10, endTime: 17, text: "Quiet like the macOS Dock at night"),
        LyricLine(id: 2, startTime: 17, endTime: 24, text: "Move the cursor close and watch it breathe"),
        LyricLine(id: 3, startTime: 24, endTime: 31, text: "Magnetic springs at sixty frames a second"),
        LyricLine(id: 4, startTime: 31, endTime: 38, text: "Every chord lights up the midnight glow"),
        LyricLine(id: 5, startTime: 38, endTime: 46, text: "Drag it anywhere across your space"),
        LyricLine(id: 6, startTime: 46, endTime: 54, text: "Or snap it back beneath the menu bar"),
        LyricLine(id: 7, startTime: 54, endTime: 65, text: "Play your real music to sync live lyrics")
    ]
}
