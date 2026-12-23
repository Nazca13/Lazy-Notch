import Darwin
import Foundation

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

final class MediaRemoteBridge {
    typealias RegisterFn = @convention(c) (DispatchQueue) -> Void
    typealias GetNowPlayingInfoFn = @convention(c) (DispatchQueue, @escaping ([String: Any]) -> Void) -> Void
    typealias GetIsPlayingFn = @convention(c) (DispatchQueue, @escaping (Bool) -> Void) -> Void
    typealias SendCommandFn = @convention(c) (UInt32, AnyObject?) -> Bool
    typealias SetElapsedTimeFn = @convention(c) (Double) -> Void

    private static let frameworkPath = "/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote"

    private let handle: UnsafeMutableRawPointer?
    private let registerForNotifications: RegisterFn?
    private let getNowPlayingInfo: GetNowPlayingInfoFn?
    private let getIsPlaying: GetIsPlayingFn?
    private let sendCommand: SendCommandFn?
    private let setElapsedTime: SetElapsedTimeFn?

    private let callbackQueue = DispatchQueue(label: "com.lazynotch.mediaremote", qos: .userInitiated)
    private var observers: [NSObjectProtocol] = []
    private var isStarted = false
    private var refreshPending = false // touched only on callbackQueue

    var onTrackUpdate: ((TrackInfo?) -> Void)?
    var onPlayingStateChange: ((Bool) -> Void)?

    var isAvailable: Bool {
        handle != nil && getNowPlayingInfo != nil
    }

    init() {
        let opened = dlopen(Self.frameworkPath, RTLD_LAZY)
        self.handle = opened

        guard let lib = opened else {
            self.registerForNotifications = nil
            self.getNowPlayingInfo = nil
            self.getIsPlaying = nil
            self.sendCommand = nil
            self.setElapsedTime = nil
            return
        }

        if let sym = dlsym(lib, "MRMediaRemoteRegisterForNowPlayingNotifications") {
            self.registerForNotifications = unsafeBitCast(sym, to: RegisterFn.self)
        } else {
            self.registerForNotifications = nil
        }

        if let sym = dlsym(lib, "MRMediaRemoteGetNowPlayingInfo") {
            self.getNowPlayingInfo = unsafeBitCast(sym, to: GetNowPlayingInfoFn.self)
        } else {
            self.getNowPlayingInfo = nil
        }

        if let sym = dlsym(lib, "MRMediaRemoteGetNowPlayingApplicationIsPlaying") {
            self.getIsPlaying = unsafeBitCast(sym, to: GetIsPlayingFn.self)
        } else {
            self.getIsPlaying = nil
        }

        if let sym = dlsym(lib, "MRMediaRemoteSendCommand") {
            self.sendCommand = unsafeBitCast(sym, to: SendCommandFn.self)
        } else {
            self.sendCommand = nil
        }

        if let sym = dlsym(lib, "MRMediaRemoteSetElapsedTime") {
            self.setElapsedTime = unsafeBitCast(sym, to: SetElapsedTimeFn.self)
        } else {
            self.setElapsedTime = nil
        }
    }

    deinit {
        stop()
        if let lib = handle {
            dlclose(lib)
        }
    }

    func start() {
        guard !isStarted, isAvailable else { return }
        isStarted = true

        registerForNotifications?(callbackQueue)

        let notificationNames = [
            resolvedNotificationName("kMRMediaRemoteNowPlayingInfoDidChangeNotification", fallback: "kMRMediaRemoteNowPlayingInfoDidChangeNotification"),
            resolvedNotificationName("kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification", fallback: "kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification"),
            resolvedNotificationName("kMRMediaRemoteNowPlayingApplicationDidChangeNotification", fallback: "kMRMediaRemoteNowPlayingApplicationDidChangeNotification")
        ]

        let center = NotificationCenter.default
        for name in notificationNames {
            let observer = center.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
                self?.scheduleRefresh()
            }
            observers.append(observer)
        }

        refresh()
    }

    func stop() {
        let center = NotificationCenter.default
        for observer in observers {
            center.removeObserver(observer)
        }
        observers.removeAll()
        isStarted = false
    }

    /// MediaRemote posts several notifications per change (info, play state, app); answer them with
    /// one refresh. Positions come with their own timestamp, so the short wait costs no accuracy.
    private func scheduleRefresh() {
        callbackQueue.async { [weak self] in
            guard let self = self, !self.refreshPending else { return }
            self.refreshPending = true
            self.callbackQueue.asyncAfter(deadline: .now() + 0.06) { [weak self] in
                self?.refreshPending = false
                self?.refresh()
            }
        }
    }

    func refresh() {
        guard let getNowPlayingInfo = getNowPlayingInfo else { return }

        let fetchIsPlaying: (@escaping (Bool?) -> Void) -> Void = { [weak self] completion in
            guard let getIsPlaying = self?.getIsPlaying, let queue = self?.callbackQueue else {
                completion(nil)
                return
            }
            getIsPlaying(queue) { playing in
                completion(playing)
            }
        }

        fetchIsPlaying { [weak self] playingFlag in
            guard let self = self else { return }
            if let flag = playingFlag {
                DispatchQueue.main.async {
                    self.onPlayingStateChange?(flag)
                }
            }

            getNowPlayingInfo(self.callbackQueue) { [weak self] info in
                guard let self = self else { return }
                let track = Self.parseTrackInfo(from: info, isPlayingOverride: playingFlag)
                DispatchQueue.main.async {
                    self.onTrackUpdate?(track)
                }
            }
        }
    }

    @discardableResult
    func togglePlayPause() -> Bool {
        sendCommand?(MRCommand.togglePlayPause.rawValue, nil) ?? false
    }

    @discardableResult
    func nextTrack() -> Bool {
        sendCommand?(MRCommand.nextTrack.rawValue, nil) ?? false
    }

    @discardableResult
    func previousTrack() -> Bool {
        sendCommand?(MRCommand.previousTrack.rawValue, nil) ?? false
    }

    func seek(to time: TimeInterval) {
        setElapsedTime?(max(0, time))
    }

    private func resolvedNotificationName(_ symbolName: String, fallback: String) -> Notification.Name {
        if let lib = handle, let sym = dlsym(lib, symbolName) {
            let cfPtr = sym.assumingMemoryBound(to: CFString?.self).pointee
            if let value = cfPtr as String? {
                return Notification.Name(value)
            }
        }
        return Notification.Name(fallback)
    }

    private static func parseTrackInfo(from info: [String: Any], isPlayingOverride: Bool?) -> TrackInfo? {
        let rawTitle = (info["kMRMediaRemoteNowPlayingInfoTitle"] as? String) ?? ""
        let rawArtist = (info["kMRMediaRemoteNowPlayingInfoArtist"] as? String) ?? ""
        let album = (info["kMRMediaRemoteNowPlayingInfoAlbum"] as? String) ?? ""

        let trimmedTitle = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return nil }

        let cleaned = TrackInfo.sanitizeMetadata(title: rawTitle, artist: rawArtist)
        let duration = (info["kMRMediaRemoteNowPlayingInfoDuration"] as? Double)
            ?? (info["kMRMediaRemoteNowPlayingInfoDuration"] as? NSNumber)?.doubleValue
            ?? 0
        let elapsed = (info["kMRMediaRemoteNowPlayingInfoElapsedTime"] as? Double)
            ?? (info["kMRMediaRemoteNowPlayingInfoElapsedTime"] as? NSNumber)?.doubleValue
            ?? 0
        let timestamp = (info["kMRMediaRemoteNowPlayingInfoTimestamp"] as? Date) ?? Date()
        let playbackRate = (info["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? Double)
            ?? (info["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? NSNumber)?.doubleValue
            ?? ((isPlayingOverride ?? false) ? 1.0 : 0.0)
        let isPlaying = isPlayingOverride ?? (playbackRate > 0.001)
        let artworkData = info["kMRMediaRemoteNowPlayingInfoArtworkData"] as? Data

        return TrackInfo(
            rawTitle: rawTitle,
            rawArtist: rawArtist,
            cleanTitle: cleaned.title,
            cleanArtist: cleaned.artist,
            album: album,
            duration: max(0, duration),
            baseElapsedTime: max(0, elapsed),
            lastUpdateTimestamp: timestamp,
            playbackRate: isPlaying ? max(playbackRate, 1.0) : 0.0,
            isPlaying: isPlaying,
            artworkData: artworkData,
            isMock: false
        )
    }
}
