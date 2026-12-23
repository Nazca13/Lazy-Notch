import Foundation

/// Open at login via a per-user LaunchAgent (works on macOS 12 without a helper app).
/// launchd reads the file at the next login; nothing runs until then.
enum LoginItem {
    static let label = "com.lazynotch.app.launcher"

    static var defaultDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents", isDirectory: true)
    }

    static func plistURL(in directory: URL = defaultDirectory) -> URL {
        directory.appendingPathComponent("\(label).plist")
    }

    static func isEnabled(in directory: URL = defaultDirectory) -> Bool {
        FileManager.default.fileExists(atPath: plistURL(in: directory).path)
    }

    /// `open -g` launches through LaunchServices in the background, like a normal login item.
    static func agentPlist(appPath: String) -> [String: Any] {
        [
            "Label": label,
            "ProgramArguments": ["/usr/bin/open", "-g", "-a", appPath],
            "RunAtLoad": true,
            "ProcessType": "Interactive"
        ]
    }

    static func setEnabled(_ enabled: Bool, appPath: String, in directory: URL = defaultDirectory) throws {
        let url = plistURL(in: directory)
        guard enabled else {
            if FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.removeItem(at: url)
            }
            return
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try PropertyListSerialization.data(fromPropertyList: agentPlist(appPath: appPath), format: .xml, options: 0)
        try data.write(to: url, options: .atomic)
    }

    /// The app may have been moved (e.g. into /Applications); keep the agent pointing at this copy.
    static func refreshPathIfEnabled(appPath: String, in directory: URL = defaultDirectory) {
        let url = plistURL(in: directory)
        guard let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let args = plist["ProgramArguments"] as? [String],
              args.last != appPath else { return }
        try? setEnabled(true, appPath: appPath, in: directory)
    }

    /// Only a real .app bundle can be registered (not a bare binary from `swift run`).
    static var canRegister: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }
}
