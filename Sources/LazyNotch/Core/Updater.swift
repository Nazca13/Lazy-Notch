import AppKit
import CryptoKit
import Foundation

/// Updates LazyNotch in place from the latest GitHub release: downloads the DMG, checks its SHA-256,
/// copies the app out, then a small helper swaps it over this bundle after we quit and reopens it.
/// Nobody has to uninstall or drag anything again.
final class Updater: ObservableObject {
    enum State: Equatable {
        case idle
        case checking
        case upToDate
        case available(version: String)
        /// Downloading / verifying / installing, with a short description of the step.
        case working(String)
        case failed(String)
    }

    struct Release: Equatable {
        let version: String
        let dmg: URL
        let checksum: URL
        let page: URL
    }

    static let latestReleaseAPI = URL(string: "https://api.github.com/repos/Nazca13/Lazy-Notch/releases/latest")!
    static let releasesPage = URL(string: "https://github.com/Nazca13/Lazy-Notch/releases/latest")!
    static let bundleIdentifier = "com.lazynotch.app"
    private static let automaticChecksKey = "lazynotch.automaticUpdateChecks"
    private static let announcedVersionKey = "lazynotch.announcedUpdateVersion"

    @Published private(set) var state: State = .idle
    @Published var automaticChecks: Bool {
        didSet {
            UserDefaults.standard.set(automaticChecks, forKey: Self.automaticChecksKey)
            scheduleAutomaticChecks()
        }
    }
    private(set) var release: Release?
    private var dailyTimer: Timer?
    /// Called once per new version found by an automatic check (the notch shows a banner).
    var onUpdateFound: ((String) -> Void)?

    let currentVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"

    init() {
        automaticChecks = UserDefaults.standard.object(forKey: Self.automaticChecksKey) as? Bool ?? true
    }

    var isBusy: Bool {
        switch state {
        case .checking, .working: return true
        default: return false
        }
    }

    func scheduleAutomaticChecks() {
        dailyTimer?.invalidate()
        dailyTimer = nil
        guard automaticChecks else { return }
        // A little after launch, then daily. Silent: no error messages for background checks.
        let first = Timer(timeInterval: 8, repeats: false) { [weak self] _ in self?.check(silently: true) }
        RunLoop.main.add(first, forMode: .common)
        let daily = Timer(timeInterval: 24 * 3600, repeats: true) { [weak self] _ in self?.check(silently: true) }
        daily.tolerance = 600
        RunLoop.main.add(daily, forMode: .common)
        dailyTimer = daily
    }

    func check(silently: Bool = false) {
        guard !isBusy else { return }
        if !silently { state = .checking }
        var request = URLRequest(url: Self.latestReleaseAPI, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("LazyNotch/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: request) { [weak self] data, response, _ in
            let ok = (response as? HTTPURLResponse)?.statusCode == 200
            let release = ok ? data.flatMap(Self.parseRelease) : nil
            DispatchQueue.main.async { self?.finishCheck(release, silently: silently) }
        }.resume()
    }

    private func finishCheck(_ found: Release?, silently: Bool) {
        guard let found = found else {
            if !silently { state = .failed("Couldn't reach GitHub. Check your connection and try again.") }
            return
        }
        guard Self.isNewer(found.version, than: currentVersion) else {
            release = nil
            if !silently || state == .checking { state = .upToDate }
            return
        }
        release = found
        state = .available(version: found.version)
        let defaults = UserDefaults.standard
        if silently, defaults.string(forKey: Self.announcedVersionKey) != found.version {
            defaults.set(found.version, forKey: Self.announcedVersionKey)
            onUpdateFound?(found.version)
        }
    }

    /// Downloads, verifies and installs the found release, then quits so the helper can swap the app.
    func install() {
        guard let release = release, !isBusy else { return }
        let destination = Bundle.main.bundleURL
        guard Self.canReplace(destination) else {
            state = .failed("LazyNotch can't replace itself in this folder. Download the new version and move it to Applications.")
            return
        }
        state = .working("Downloading \(release.version)…")
        Self.prepare(release, progress: { [weak self] step in
            DispatchQueue.main.async { self?.state = .working(step) }
        }) { [weak self] result in
            DispatchQueue.main.async {
                switch result {
                case let .failure(error):
                    self?.state = .failed(error.message)
                case let .success(staged):
                    do {
                        try Self.swapAndRelaunch(
                            staged: staged,
                            destination: destination,
                            waitingFor: ProcessInfo.processInfo.processIdentifier,
                            relaunch: true
                        )
                        self?.state = .working("Restarting…")
                        NSApp.terminate(nil)
                    } catch {
                        self?.state = .failed("Couldn't start the installer. Try again.")
                    }
                }
            }
        }
    }

    func openDownloadPage() {
        NSWorkspace.shared.open(release?.page ?? Self.releasesPage)
    }

    // MARK: - Pure logic (tested)

    /// The release JSON from GitHub, or nil when it lacks the DMG or its checksum.
    static func parseRelease(_ data: Data) -> Release? {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let tag = json["tag_name"] as? String,
              let assets = json["assets"] as? [[String: Any]] else { return nil }
        func asset(_ name: String) -> URL? {
            assets.first { ($0["name"] as? String) == name }
                .flatMap { $0["browser_download_url"] as? String }
                .flatMap(URL.init(string:))
        }
        guard let dmg = asset("LazyNotch.dmg"), let checksum = asset("LazyNotch.dmg.sha256") else { return nil }
        let page = (json["html_url"] as? String).flatMap(URL.init(string:)) ?? releasesPage
        let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        return Release(version: version, dmg: dmg, checksum: checksum, page: page)
    }

    /// "1.0.10" is newer than "1.0.9"; missing parts count as 0.
    static func isNewer(_ candidate: String, than current: String) -> Bool {
        let a = candidate.split(separator: ".").map { Int($0) ?? 0 }
        let b = current.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0
            let y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    /// The hash from a `shasum -a 256` line ("<64 hex>  LazyNotch.dmg").
    static func expectedChecksum(from text: String) -> String? {
        guard let first = text.split(whereSeparator: { $0 == " " || $0 == "\n" }).first else { return nil }
        let hex = first.lowercased()
        guard hex.count == 64, hex.allSatisfy(\.isHexDigit) else { return nil }
        return hex
    }

    static func canReplace(_ bundle: URL) -> Bool {
        let path = bundle.path
        guard bundle.pathExtension == "app", !path.contains("/AppTranslocation/") else { return false }
        let fm = FileManager.default
        return fm.isWritableFile(atPath: bundle.deletingLastPathComponent().path) && fm.isWritableFile(atPath: path)
    }

    // MARK: - Install pipeline

    struct UpdateError: Error {
        let message: String
    }

    /// Downloads the DMG and checksum, verifies, mounts, and copies the app into a fresh temp folder.
    /// Calls back (on a background queue) with the staged LazyNotch.app.
    static func prepare(
        _ release: Release,
        progress: @escaping (String) -> Void,
        completion: @escaping (Result<URL, UpdateError>) -> Void
    ) {
        let work = FileManager.default.temporaryDirectory.appendingPathComponent("LazyNotchUpdate-\(UUID().uuidString)")
        let dmgURL = work.appendingPathComponent("LazyNotch.dmg")
        func fail(_ message: String) {
            try? FileManager.default.removeItem(at: work)
            completion(.failure(UpdateError(message: message)))
        }
        do {
            try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        } catch {
            return fail("Couldn't create a temporary folder.")
        }

        URLSession.shared.dataTask(with: release.checksum) { data, response, _ in
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  let expected = data.flatMap({ String(data: $0, encoding: .utf8) }).flatMap(expectedChecksum) else {
                return fail("Couldn't download the update's checksum.")
            }
            URLSession.shared.downloadTask(with: release.dmg) { temp, response, _ in
                guard (response as? HTTPURLResponse)?.statusCode == 200, let temp = temp,
                      (try? FileManager.default.moveItem(at: temp, to: dmgURL)) != nil else {
                    return fail("The download didn't finish. Try again.")
                }
                DispatchQueue.global(qos: .userInitiated).async {
                    progress("Verifying…")
                    guard let bytes = try? Data(contentsOf: dmgURL),
                          SHA256.hash(data: bytes).map({ String(format: "%02x", $0) }).joined() == expected else {
                        return fail("The download is damaged (checksum mismatch). Nothing was changed.")
                    }
                    progress("Installing…")
                    do {
                        completion(.success(try stageApp(from: dmgURL, in: work, expectedVersion: release.version)))
                    } catch let error as UpdateError {
                        fail(error.message)
                    } catch {
                        fail("Couldn't open the update.")
                    }
                }
            }.resume()
        }.resume()
    }

    private static func stageApp(from dmg: URL, in work: URL, expectedVersion: String) throws -> URL {
        let mount = work.appendingPathComponent("mnt")
        let staged = work.appendingPathComponent("LazyNotch.app")
        try run("/usr/bin/hdiutil", ["attach", dmg.path, "-nobrowse", "-readonly", "-noautoopen", "-mountpoint", mount.path])
        defer { _ = try? run("/usr/bin/hdiutil", ["detach", mount.path, "-force"]) }
        try run("/usr/bin/ditto", [mount.appendingPathComponent("LazyNotch.app").path, staged.path])

        // Only install what is really LazyNotch at the advertised version, with an intact signature.
        guard let info = Bundle(url: staged)?.infoDictionary,
              info["CFBundleIdentifier"] as? String == bundleIdentifier,
              info["CFBundleShortVersionString"] as? String == expectedVersion else {
            throw UpdateError(message: "The downloaded app doesn't look like LazyNotch \(expectedVersion).")
        }
        try run("/usr/bin/xattr", ["-cr", staged.path])
        try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", staged.path])
        return staged
    }

    /// Starts a helper that waits for `pid` to exit, swaps `destination` for `staged` (restoring the old
    /// app if the copy fails), optionally reopens it, and removes the temp folder.
    static func swapAndRelaunch(staged: URL, destination: URL, waitingFor pid: Int32, relaunch: Bool) throws {
        let script = """
        while kill -0 "$1" 2>/dev/null; do sleep 0.2; done
        OLD="$3.old-update"
        rm -rf "$OLD"
        if mv "$3" "$OLD"; then
          if ditto "$2" "$3"; then rm -rf "$OLD"; else rm -rf "$3"; mv "$OLD" "$3"; fi
        fi
        xattr -cr "$3" 2>/dev/null
        rm -rf "$(dirname "$2")"
        if [ "$4" = 1 ]; then open "$3"; fi
        """
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/sh")
        helper.arguments = ["-c", script, "lazynotch-update", String(pid), staged.path, destination.path, relaunch ? "1" : "0"]
        helper.standardOutput = FileHandle.nullDevice
        helper.standardError = FileHandle.nullDevice
        try helper.run()
    }

    @discardableResult
    private static func run(_ tool: String, _ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw UpdateError(message: "Installing failed at \((tool as NSString).lastPathComponent). Nothing was changed.")
        }
        return String(decoding: output, as: UTF8.self)
    }
}
