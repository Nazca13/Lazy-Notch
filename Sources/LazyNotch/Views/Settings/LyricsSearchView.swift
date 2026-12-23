import AppKit
import SwiftUI

/// Pick the right lyrics by hand when the automatic match is wrong or missing.
struct LyricsSearchView: View {
    @ObservedObject var viewModel: NotchViewModel
    let onDone: () -> Void

    @State private var query = ""
    @State private var results: [LyricsCandidate] = []
    @State private var isSearching = false
    @State private var hasSearched = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let track = viewModel.track {
                Text("Lyrics for \(track.displayTitle)")
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(1)
            }

            HStack {
                TextField("Song title and artist", text: $query, onCommit: runSearch)
                    .textFieldStyle(.roundedBorder)
                Button("Search", action: runSearch)
                    .keyboardShortcut(.defaultAction)
                    .disabled(query.trimmingCharacters(in: .whitespaces).isEmpty || isSearching)
            }

            Group {
                if isSearching {
                    HStack(spacing: 8) {
                        ProgressView().scaleEffect(0.6)
                        Text("Searching LRCLIB…").foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if results.isEmpty {
                    Text(hasSearched
                         ? "No lyrics found. Try fewer words, or the title in its original language."
                         : "Search, then pick the version that matches your song.")
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(results) { candidate in
                        row(candidate)
                    }
                }
            }
            .frame(minHeight: 240)
        }
        .padding(20)
        .frame(width: 520, height: 380)
        .onAppear {
            query = viewModel.lyricsSearchQuery
            runSearch()
        }
    }

    private func row(_ candidate: LyricsCandidate) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(candidate.trackName)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Text([candidate.artistName, candidate.albumName].filter { !$0.isEmpty }.joined(separator: ", "))
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if isSameLength(candidate) {
                Text("Same length")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(.green)
            }
            Text(candidate.isSynced ? "Synced" : "Text only")
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(candidate.isSynced ? .accentColor : .secondary)
            Text(formatTime(candidate.duration))
                .font(.system(size: 11).monospacedDigit())
                .foregroundColor(.secondary)
                .frame(width: 40, alignment: .trailing)
            Button("Use") {
                viewModel.useLyrics(candidate)
                onDone()
            }
        }
        .padding(.vertical, 3)
    }

    private func isSameLength(_ candidate: LyricsCandidate) -> Bool {
        guard let duration = viewModel.track?.duration, duration > 0, candidate.duration > 0 else { return false }
        return abs(duration - candidate.duration) <= 3
    }

    private func runSearch() {
        let text = query
        guard !isSearching, !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        isSearching = true
        Task {
            let found = await viewModel.searchLyrics(text)
            await MainActor.run {
                results = found
                isSearching = false
                hasSearched = true
            }
        }
    }

    private func formatTime(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
