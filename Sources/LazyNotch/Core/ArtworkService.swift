import AppKit
import Foundation

/// Finds a cover when the player sends none (common for browsers): iTunes Search API, no key needed.
/// Covers are cached on disk so each song is looked up once.
final class ArtworkService {
    private struct SearchResponse: Decodable {
        struct Item: Decodable {
            let artistName: String?
            let trackName: String?
            let artworkUrl100: String?
        }
        let results: [Item]
    }

    private let session: URLSession
    private let cacheDirectory: URL

    init(session: URLSession = .shared) {
        self.session = session
        let cachesRoot = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        cacheDirectory = cachesRoot
            .appendingPathComponent("LazyNotch", isDirectory: true)
            .appendingPathComponent("artwork", isDirectory: true)
        try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        let directory = cacheDirectory
        DispatchQueue.global(qos: .utility).async { Self.prune(directory, keep: 400) }
    }

    /// Keeps the newest `keep` covers (about 20 MB) so the cache can't grow forever.
    static func prune(_ directory: URL, keep: Int) {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey]),
              files.count > keep else { return }
        let byAge = files.sorted {
            let a = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let b = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return a > b
        }
        byAge.dropFirst(keep).forEach { try? fm.removeItem(at: $0) }
    }

    func artwork(for track: TrackInfo) async -> Data? {
        guard !track.isMock, !track.cleanTitle.isEmpty else { return nil }
        let file = cacheDirectory.appendingPathComponent(LyricsService.cacheKey(for: track) + ".jpg")
        if let cached = try? Data(contentsOf: file) {
            return cached
        }

        guard var components = URLComponents(string: "https://itunes.apple.com/search") else { return nil }
        components.queryItems = [
            URLQueryItem(name: "term", value: "\(track.cleanArtist) \(track.cleanTitle)"),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "5")
        ]
        guard let url = components.url else { return nil }

        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 8
            let (data, _) = try await session.data(for: request)
            let items = try JSONDecoder().decode(SearchResponse.self, from: data).results
            guard let item = Self.bestMatch(items, artist: track.cleanArtist),
                  let small = item.artworkUrl100,
                  let large = URL(string: small.replacingOccurrences(of: "100x100bb", with: "600x600bb")) else {
                return nil
            }
            let (imageData, _) = try await session.data(from: large)
            guard NSImage(data: imageData) != nil else { return nil }
            try? imageData.write(to: file, options: .atomic)
            return imageData
        } catch {
            return nil
        }
    }

    /// Prefer a result by the same artist; iTunes ranks covers and live versions above the original.
    private static func bestMatch(_ items: [SearchResponse.Item], artist: String) -> SearchResponse.Item? {
        let wanted = artist.lowercased()
        let sameArtist = items.first { item in
            guard let name = item.artistName?.lowercased(), !wanted.isEmpty else { return false }
            return name.contains(wanted) || wanted.contains(name)
        }
        return sameArtist ?? items.first
    }
}
