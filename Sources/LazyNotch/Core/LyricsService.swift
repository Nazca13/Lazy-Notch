import Foundation

/// One LRCLIB search hit the user can pick when automatic matching chose the wrong song.
struct LyricsCandidate: Identifiable, Equatable {
    let id: Int
    let trackName: String
    let artistName: String
    let albumName: String
    let duration: TimeInterval
    let syncedLyrics: String?
    let plainLyrics: String?
    var lyricsfile: String? = nil

    var isSynced: Bool { !(syncedLyrics ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

enum LyricsFetchResult: Equatable {
    case synced([LyricLine])
    case plain([LyricLine])
    case notFound
}

final class LyricsService {
    private struct LRCLIBResponse: Decodable {
        let id: Int?
        let trackName: String?
        let artistName: String?
        let albumName: String?
        let duration: Double?
        let syncedLyrics: String?
        let plainLyrics: String?
        let instrumental: Bool?
        /// Newer LRCLIB format (YAML) with the real end of each sung line and, sometimes, word timing.
        var lyricsfile: String? = nil
    }

    private struct CachedLyricsPayload: Codable {
        let isSynced: Bool
        let lines: [LyricLine]
        let savedAt: Date
    }

    private static let userAgent = "LazyNotch/1.0.0 (macOS 12.0)"
    private static let timestampRegex = try! NSRegularExpression(
        pattern: #"\[(\d{1,2}):(\d{2})\.(\d{2,3})\]"#,
        options: []
    )
    private static let wordTimestampRegex = try! NSRegularExpression(
        pattern: #"<(\d{1,2}):(\d{2})\.(\d{2,3})>"#,
        options: []
    )

    private static func seconds(_ ns: NSString, _ match: NSTextCheckingResult) -> TimeInterval? {
        guard match.numberOfRanges == 4,
              let minutes = Double(ns.substring(with: match.range(at: 1))),
              let secs = Double(ns.substring(with: match.range(at: 2))) else { return nil }
        let fractionString = ns.substring(with: match.range(at: 3))
        guard let fraction = Double(fractionString) else { return nil }
        return minutes * 60 + secs + fraction / (fractionString.count == 3 ? 1000 : 100)
    }

    /// Splits enhanced-LRC content ("<00:01.00>Hello <00:01.50>world") into clean text plus word timing.
    static func parseWordTiming(_ content: String) -> (text: String, starts: [TimeInterval]?, offsets: [Double]?) {
        let ns = content as NSString
        let matches = wordTimestampRegex.matches(in: content, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return (content, nil, nil) }

        var clean = ""
        var starts: [TimeInterval] = []
        var rawOffsets: [Int] = []
        var cursor = 0
        for match in matches {
            clean += ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            if let t = seconds(ns, match) {
                starts.append(t)
                rawOffsets.append(clean.count)
            }
            cursor = match.range.location + match.range.length
        }
        clean += ns.substring(from: cursor)

        let leading = clean.prefix { $0.isWhitespace }.count
        let trimmed = clean.trimmingCharacters(in: .whitespaces)
        let length = max(1, trimmed.count)
        let offsets = rawOffsets.map { min(1, max(0, Double($0 - leading) / Double(length))) }
        // A trailing tag marks the end of the last word, not a new word.
        if offsets.count > 1, offsets.last == 1 {
            return (trimmed, Array(starts.dropLast()), Array(offsets.dropLast()))
        }
        return (trimmed, starts.isEmpty ? nil : starts, starts.isEmpty ? nil : offsets)
    }

    private let session: URLSession
    private let cacheDirectory: URL
    private var memoryCache: [String: CachedLyricsPayload] = [:]
    private let lock = NSLock()

    init(session: URLSession = .shared) {
        self.session = session
        let cachesRoot = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.cacheDirectory = cachesRoot
            .appendingPathComponent("LazyNotch", isDirectory: true)
            .appendingPathComponent("lyrics", isDirectory: true)
        try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
    }

    func fetchLyrics(for track: TrackInfo) async -> LyricsFetchResult {
        if track.isMock {
            return .synced(TrackInfo.demoLyrics)
        }

        let key = Self.cacheKey(for: track)

        if let cached = loadFromCache(key: key) {
            if cached.lines.isEmpty {
                return .notFound
            }
            return cached.isSynced ? .synced(cached.lines) : .plain(cached.lines)
        }

        guard !track.cleanTitle.isEmpty else {
            return .notFound
        }

        // 1. Exact match. Use it right away only when it has timing.
        let exact = await requestExactMatch(track: track).flatMap { convertResponse($0, duration: track.duration) }
        if case .synced? = exact {
            if !Task.isCancelled { saveToCache(exact!, key: key) }
            return exact!
        }

        if Task.isCancelled { return .notFound }

        // 2. Search: often has a synced version when the exact match is text only (common for
        //    Japanese songs), and helps YouTube Music's merged titles.
        let searched = await requestSearchFallback(track: track).flatMap { convertResponse($0, duration: track.duration) }
        if case .synced? = searched {
            if !Task.isCancelled { saveToCache(searched!, key: key) }
            return searched!
        }

        // 3. No timing anywhere: text-only lyrics are still better than nothing.
        if let textOnly = exact ?? searched {
            if !Task.isCancelled { saveToCache(textOnly, key: key) }
            return textOnly
        }

        if !Task.isCancelled {
            saveToCache(.notFound, key: key)
        }
        return .notFound
    }

    // MARK: - Networking

    private func requestExactMatch(track: TrackInfo) async -> LRCLIBResponse? {
        guard var components = URLComponents(string: "https://lrclib.net/api/get") else { return nil }
        var items = [
            URLQueryItem(name: "track_name", value: track.cleanTitle),
            URLQueryItem(name: "artist_name", value: track.cleanArtist)
        ]
        if !track.album.isEmpty {
            items.append(URLQueryItem(name: "album_name", value: track.album))
        }
        if track.duration > 1 {
            items.append(URLQueryItem(name: "duration", value: String(Int(track.duration.rounded()))))
        }
        components.queryItems = items

        guard let url = components.url else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                return nil
            }
            return try JSONDecoder().decode(LRCLIBResponse.self, from: data)
        } catch {
            return nil
        }
    }

    private func requestSearchFallback(track: TrackInfo) async -> LRCLIBResponse? {
        guard var components = URLComponents(string: "https://lrclib.net/api/search") else { return nil }
        let query = [track.cleanTitle, track.cleanArtist]
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        components.queryItems = [URLQueryItem(name: "q", value: query)]

        guard let url = components.url else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                return nil
            }
            let candidates = try JSONDecoder().decode([LRCLIBResponse].self, from: data)
            return Self.bestCandidate(candidates, duration: track.duration)
        } catch {
            return nil
        }
    }

    // MARK: - Manual Search

    func search(_ query: String) async -> [LyricsCandidate] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, var components = URLComponents(string: "https://lrclib.net/api/search") else { return [] }
        components.queryItems = [URLQueryItem(name: "q", value: trimmed)]
        guard let url = components.url else { return [] }
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await session.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return [] }
            return try JSONDecoder().decode([LRCLIBResponse].self, from: data).enumerated().compactMap { index, item in
                guard !(item.syncedLyrics ?? "").isEmpty || !(item.plainLyrics ?? "").isEmpty else { return nil }
                return LyricsCandidate(
                    id: item.id ?? -index - 1,
                    trackName: item.trackName ?? "Unknown title",
                    artistName: item.artistName ?? "",
                    albumName: item.albumName ?? "",
                    duration: item.duration ?? 0,
                    syncedLyrics: item.syncedLyrics,
                    plainLyrics: item.plainLyrics,
                    lyricsfile: item.lyricsfile
                )
            }
        } catch {
            return []
        }
    }

    /// Converts the picked candidate and remembers it for this song, so the choice sticks.
    func useCandidate(_ candidate: LyricsCandidate, for track: TrackInfo) -> LyricsFetchResult {
        let response = LRCLIBResponse(
            id: candidate.id, trackName: candidate.trackName, artistName: candidate.artistName,
            albumName: candidate.albumName, duration: candidate.duration,
            syncedLyrics: candidate.syncedLyrics, plainLyrics: candidate.plainLyrics, instrumental: nil,
            lyricsfile: candidate.lyricsfile
        )
        let result = convertResponse(response, duration: track.duration) ?? .notFound
        saveToCache(result, key: Self.cacheKey(for: track))
        return result
    }

    /// v2: entries now carry sung-line ends; older cache files lack them and are fetched again once.
    static func cacheKey(for track: TrackInfo) -> String {
        "v2_" + sanitizeFileKey(track.signature)
    }

    /// Best search hit: synced first, then same length as the playing song, then real sung timing.
    /// Instrumental/karaoke uploads rank last. Ties keep LRCLIB's own order.
    private static func bestCandidate(_ candidates: [LRCLIBResponse], duration: TimeInterval) -> LRCLIBResponse? {
        var best: (score: Int, item: LRCLIBResponse)?
        for item in candidates {
            let hasSynced = !(item.syncedLyrics ?? "").isEmpty || (item.lyricsfile ?? "").contains("start_ms")
            guard hasSynced || !(item.plainLyrics ?? "").isEmpty else { continue }
            let score = rank(
                name: item.trackName ?? "",
                hasSynced: hasSynced,
                hasSungEnds: (item.lyricsfile ?? "").contains("end_ms"),
                candidateDuration: item.duration,
                trackDuration: duration
            )
            if best == nil || score > best!.score { best = (score, item) }
        }
        return best?.item
    }

    static func rank(name: String, hasSynced: Bool, hasSungEnds: Bool, candidateDuration: Double?, trackDuration: TimeInterval) -> Int {
        var score = 0
        if hasSynced { score += 8 }
        if let d = candidateDuration, trackDuration > 1, abs(d - trackDuration) <= 3 { score += 4 }
        if hasSungEnds { score += 1 }
        let lower = name.lowercased()
        if ["inst", "karaoke", "off vocal", "instrumental"].contains(where: lower.contains) { score -= 6 }
        return score
    }

    private func convertResponse(_ response: LRCLIBResponse, duration: TimeInterval) -> LyricsFetchResult? {
        if let file = response.lyricsfile {
            let parsed = Self.parseLyricsfile(file, trackDuration: duration)
            if !parsed.isEmpty {
                return .synced(parsed)
            }
        }
        if let synced = response.syncedLyrics, !synced.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let parsed = Self.withEstimatedSingEnds(Self.parseLRC(synced, trackDuration: duration))
            if !parsed.isEmpty {
                return .synced(parsed)
            }
        }
        if let plain = response.plainLyrics, !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let lines = plain
                .components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .enumerated()
                .map { idx, text in
                    LyricLine(id: idx, startTime: 0, endTime: 0, text: text)
                }
            if !lines.isEmpty {
                return .plain(lines)
            }
        }
        return nil
    }

    // MARK: - LRC Parsing & Binary Search

    static func parseLRC(_ lrcText: String, trackDuration: TimeInterval) -> [LyricLine] {
        var entries: [(time: TimeInterval, text: String, starts: [TimeInterval]?, offsets: [Double]?)] = []

        for rawLine in lrcText.components(separatedBy: .newlines) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }

            let nsLine = trimmed as NSString
            let fullRange = NSRange(location: 0, length: nsLine.length)
            let matches = timestampRegex.matches(in: trimmed, options: [], range: fullRange)
            guard !matches.isEmpty else { continue }

            let lastMatchEnd = matches.last!.range.location + matches.last!.range.length
            let rawContent = nsLine.substring(from: lastMatchEnd).trimmingCharacters(in: .whitespacesAndNewlines)
            let words = parseWordTiming(rawContent)
            guard !words.text.isEmpty else { continue }

            for match in matches {
                guard let timestamp = seconds(nsLine, match) else { continue }
                // Word times belong to one occurrence; repeated chorus stamps fall back to line timing.
                let keepWords = matches.count == 1
                entries.append((
                    time: timestamp,
                    text: words.text,
                    starts: keepWords ? words.starts : nil,
                    offsets: keepWords ? words.offsets : nil
                ))
            }
        }

        entries.sort { $0.time < $1.time }

        return entries.enumerated().map { index, entry in
            let nextTime: TimeInterval
            if index + 1 < entries.count {
                nextTime = max(entry.time + 0.25, entries[index + 1].time)
            } else if trackDuration > entry.time {
                nextTime = trackDuration
            } else {
                nextTime = entry.time + 4.0
            }
            return LyricLine(
                id: index,
                startTime: entry.time,
                endTime: nextTime,
                text: entry.text,
                wordStarts: entry.starts,
                wordOffsets: entry.offsets
            )
        }
    }

    // MARK: - Sung timing

    /// Parses LRCLIB's `lyricsfile` YAML: lines with `start_ms` / `end_ms` and optional `words`.
    /// Only the fields LazyNotch needs are read; anything unexpected is skipped.
    static func parseLyricsfile(_ yaml: String, trackDuration: TimeInterval) -> [LyricLine] {
        struct Raw { var text = ""; var start: Double?; var end: Double?; var words: [(text: String, start: Double?)] = [] }
        var raws: [Raw] = []
        var current: Raw?
        var inLines = false

        for rawLine in yaml.components(separatedBy: .newlines) {
            let indent = rawLine.prefix { $0 == " " }.count
            let content = rawLine.trimmingCharacters(in: .whitespaces)
            guard !content.isEmpty, !content.hasPrefix("#") else { continue }

            if indent == 0 && !content.hasPrefix("-") {
                inLines = content == "lines:"
                continue
            }
            guard inLines else { continue }

            if indent == 0, content.hasPrefix("- text:") {
                if let finished = current { raws.append(finished) }
                current = Raw(text: yamlScalar(after: "- text:", in: content))
            } else if indent == 2, content.hasPrefix("start_ms:") {
                current?.start = Double(yamlScalar(after: "start_ms:", in: content)).map { $0 / 1000 }
            } else if indent == 2, content.hasPrefix("end_ms:") {
                current?.end = Double(yamlScalar(after: "end_ms:", in: content)).map { $0 / 1000 }
            } else if indent == 2, content.hasPrefix("- text:") {
                current?.words.append((yamlScalar(after: "- text:", in: content), nil))
            } else if indent == 4, content.hasPrefix("start_ms:"), current?.words.isEmpty == false {
                let last = current!.words.count - 1
                current!.words[last].start = Double(yamlScalar(after: "start_ms:", in: content)).map { $0 / 1000 }
            }
        }
        if let finished = current { raws.append(finished) }

        let timed = raws
            .compactMap { raw -> Raw? in
                let text = raw.text.trimmingCharacters(in: .whitespaces)
                guard raw.start != nil, !text.isEmpty else { return nil }
                var copy = raw
                copy.text = text
                return copy
            }
            .sorted { ($0.start ?? 0) < ($1.start ?? 0) }

        return timed.enumerated().map { index, raw in
            let start = raw.start ?? 0
            let next: TimeInterval
            if index + 1 < timed.count {
                next = max(start + 0.25, timed[index + 1].start ?? start)
            } else if trackDuration > start {
                next = trackDuration
            } else {
                next = (raw.end ?? start) + 4
            }
            let words = wordTiming(raw.words, in: raw.text)
            return LyricLine(
                id: index,
                startTime: start,
                endTime: next,
                text: raw.text,
                wordStarts: words?.starts,
                wordOffsets: words?.offsets,
                singEnd: raw.end.map { min(next, max(start + 0.2, $0)) }
            )
        }
    }

    /// Word starts plus where each word begins in the line (0...1), found by searching left to right.
    private static func wordTiming(_ words: [(text: String, start: Double?)], in line: String) -> (starts: [TimeInterval], offsets: [Double])? {
        guard words.count > 1 else { return nil }
        let length = Double(max(1, line.count))
        var cursor = line.startIndex
        var starts: [TimeInterval] = []
        var offsets: [Double] = []
        for word in words {
            let needle = word.text.trimmingCharacters(in: .whitespaces)
            guard let start = word.start, !needle.isEmpty,
                  let found = line.range(of: needle, range: cursor..<line.endIndex) else { return nil }
            starts.append(start)
            offsets.append(Double(line.distance(from: line.startIndex, to: found.lowerBound)) / length)
            cursor = found.upperBound
        }
        return (starts, offsets)
    }

    /// Reads a YAML scalar after `key`: plain, 'single quoted' ('' escapes) or "double quoted".
    private static func yamlScalar(after key: String, in content: String) -> String {
        var value = String(content.dropFirst(key.count)).trimmingCharacters(in: .whitespaces)
        if value.count >= 2, value.hasPrefix("'"), value.hasSuffix("'") {
            value = String(value.dropFirst().dropLast()).replacingOccurrences(of: "''", with: "'")
        } else if value.count >= 2, value.hasPrefix("\""), value.hasSuffix("\"") {
            value = String(value.dropFirst().dropLast())
                .replacingOccurrences(of: "\\\"", with: "\"")
                .replacingOccurrences(of: "\\n", with: " ")
                .replacingOccurrences(of: "\\\\", with: "\\")
        }
        return value
    }

    /// Rough time to sing `text`: Japanese characters ~ one or two morae, letters ~ a fraction of a syllable.
    static func estimatedSingDuration(_ text: String) -> TimeInterval {
        var seconds = 0.0
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x3040...0x30FF: seconds += 0.14          // kana: one mora
            case 0x4E00...0x9FFF: seconds += 0.24          // kanji: usually two morae
            case 0xAC00...0xD7AF: seconds += 0.2           // hangul syllable
            default:
                if scalar.properties.isAlphabetic { seconds += 0.075 }
                else if scalar == " " { seconds += 0.03 }
            }
        }
        return max(0.8, seconds)
    }

    /// Plain LRC only says when lines start. When a gap is clearly longer than the line takes to sing,
    /// end the sweep at the estimated sung end instead of dragging it across the pause.
    static func withEstimatedSingEnds(_ lines: [LyricLine]) -> [LyricLine] {
        lines.map { line in
            guard line.wordStarts == nil, line.singEnd == nil else { return line }
            let gap = line.endTime - line.startTime
            let estimate = estimatedSingDuration(line.text) * 1.3
            guard estimate * 1.25 < gap else { return line }
            var copy = line
            copy.singEnd = line.startTime + estimate
            return copy
        }
    }

    static func activeLineIndex(for elapsedTime: TimeInterval, in lines: [LyricLine]) -> Int? {
        guard !lines.isEmpty else { return nil }
        if elapsedTime < lines[0].startTime {
            return nil
        }

        var low = 0
        var high = lines.count - 1
        var result = 0

        while low <= high {
            let mid = (low + high) / 2
            if lines[mid].startTime <= elapsedTime {
                result = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return result
    }

    // MARK: - Caching

    private func loadFromCache(key: String) -> CachedLyricsPayload? {
        lock.lock()
        if let hit = memoryCache[key] {
            lock.unlock()
            return hit
        }
        lock.unlock()

        let fileURL = cacheDirectory.appendingPathComponent("\(key).json")
        guard let data = try? Data(contentsOf: fileURL),
              let payload = try? JSONDecoder().decode(CachedLyricsPayload.self, from: data) else {
            return nil
        }

        // Refresh missing entries after 24 hours
        if payload.lines.isEmpty && Date().timeIntervalSince(payload.savedAt) > 86_400 {
            return nil
        }

        lock.lock()
        memoryCache[key] = payload
        lock.unlock()
        return payload
    }

    private func saveToCache(_ result: LyricsFetchResult, key: String) {
        let payload: CachedLyricsPayload
        switch result {
        case .synced(let lines):
            payload = CachedLyricsPayload(isSynced: true, lines: lines, savedAt: Date())
        case .plain(let lines):
            payload = CachedLyricsPayload(isSynced: false, lines: lines, savedAt: Date())
        case .notFound:
            payload = CachedLyricsPayload(isSynced: false, lines: [], savedAt: Date())
        }

        lock.lock()
        if memoryCache.count > 64 {
            memoryCache.removeAll()
        }
        memoryCache[key] = payload
        lock.unlock()

        let fileURL = cacheDirectory.appendingPathComponent("\(key).json")
        if let data = try? JSONEncoder().encode(payload) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    static func sanitizeFileKey(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let cleaned = raw.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        let joined = String(cleaned)
        return String(joined.prefix(120))
    }
}
