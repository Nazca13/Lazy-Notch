import Foundation

/// A pausable countdown (Pomodoro phases and the plain timer). Pure value; the clock is passed in.
struct Countdown: Equatable {
    let duration: TimeInterval
    /// Set while running; nil while paused or not started yet.
    var startedAt: Date?
    /// Time already counted before the current run (accumulates across pauses).
    var elapsedBeforeStart: TimeInterval = 0

    static func ready(_ duration: TimeInterval) -> Countdown {
        Countdown(duration: max(1, duration), startedAt: nil)
    }

    static func running(_ duration: TimeInterval, at now: Date = Date()) -> Countdown {
        Countdown(duration: max(1, duration), startedAt: now)
    }

    var isRunning: Bool { startedAt != nil }
    /// Not started yet (shows the full time, Start begins it).
    var isFresh: Bool { startedAt == nil && elapsedBeforeStart == 0 }

    func elapsed(at now: Date = Date()) -> TimeInterval {
        let running = startedAt.map { max(0, now.timeIntervalSince($0)) } ?? 0
        return min(duration, elapsedBeforeStart + running)
    }

    func remaining(at now: Date = Date()) -> TimeInterval { duration - elapsed(at: now) }

    /// 0 at the start, 1 when time is up.
    func progress(at now: Date = Date()) -> Double { elapsed(at: now) / duration }

    func paused(at now: Date = Date()) -> Countdown {
        Countdown(duration: duration, startedAt: nil, elapsedBeforeStart: elapsed(at: now))
    }

    func resumed(at now: Date = Date()) -> Countdown {
        isRunning ? self : Countdown(duration: duration, startedAt: now, elapsedBeforeStart: elapsedBeforeStart)
    }

    /// Compact badge text: "24" while more than a minute is left, then "0:42".
    func shortLabel(at now: Date = Date()) -> String {
        let seconds = Int(remaining(at: now).rounded(.up))
        return seconds >= 60 ? "\(Int((Double(seconds) / 60).rounded(.up)))" : String(format: "0:%02d", seconds)
    }

    /// Big clock text: "24:13" or "1:02:03".
    func clockLabel(at now: Date = Date()) -> String {
        Countdown.clock(Int(remaining(at: now).rounded(.up)))
    }

    static func clock(_ totalSeconds: Int) -> String {
        let s = max(0, totalSeconds)
        return s >= 3600
            ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
            : String(format: "%d:%02d", s / 60, s % 60)
    }
}

/// Stopwatch with laps. Pure value; the clock is passed in.
struct Stopwatch: Equatable {
    var startedAt: Date?
    var elapsedBeforeStart: TimeInterval = 0
    /// Lap totals (time since start at each lap), oldest first.
    var laps: [TimeInterval] = []

    var isRunning: Bool { startedAt != nil }
    var isZero: Bool { startedAt == nil && elapsedBeforeStart == 0 }

    func elapsed(at now: Date = Date()) -> TimeInterval {
        elapsedBeforeStart + (startedAt.map { max(0, now.timeIntervalSince($0)) } ?? 0)
    }

    func started(at now: Date = Date()) -> Stopwatch {
        isRunning ? self : Stopwatch(startedAt: now, elapsedBeforeStart: elapsedBeforeStart, laps: laps)
    }

    func paused(at now: Date = Date()) -> Stopwatch {
        Stopwatch(startedAt: nil, elapsedBeforeStart: elapsed(at: now), laps: laps)
    }

    func lapped(at now: Date = Date()) -> Stopwatch {
        var copy = self
        copy.laps.append(elapsed(at: now))
        return copy
    }

    /// Length of each lap (difference between consecutive lap totals), oldest first.
    var lapDurations: [TimeInterval] {
        zip(laps, [0] + laps).map { $0 - $1 }
    }

    /// "1:23.4" under an hour (tenths), "1:02:03" after.
    static func label(_ seconds: TimeInterval) -> String {
        let t = max(0, seconds)
        if t >= 3600 { return Countdown.clock(Int(t)) }
        let tenths = Int((t * 10).rounded(.down))
        return String(format: "%d:%02d.%d", tenths / 600, (tenths / 10) % 60, tenths % 10)
    }
}
