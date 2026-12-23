import AppKit
import Foundation

/// Pomodoro, countdown timer and stopwatch. Settings persist; running timers live in memory.
/// End-of-timer events fire on the wall clock, so they stay correct if the Mac sleeps meanwhile.
final class TimersModel: ObservableObject {
    enum Mode: String, CaseIterable, Identifiable {
        case pomodoro, timer, stopwatch
        var id: String { rawValue }
        var title: String {
            switch self {
            case .pomodoro: return "Pomodoro"
            case .timer: return "Timer"
            case .stopwatch: return "Stopwatch"
            }
        }
    }

    enum Phase: String {
        case focus, shortBreak, longBreak
        var title: String {
            switch self {
            case .focus: return "Focus"
            case .shortBreak: return "Short break"
            case .longBreak: return "Long break"
            }
        }
        var isBreak: Bool { self != .focus }
    }

    /// What the collapsed notch shows while something is going.
    enum Badge: Equatable {
        case pomodoro(Countdown, Phase)
        case countdown(Countdown)
        case stopwatch(Stopwatch)
    }

    private enum Key {
        static let mode = "lazynotch.timers.mode"
        static let focus = "lazynotch.timers.focusMinutes"
        static let shortBreak = "lazynotch.timers.shortBreakMinutes"
        static let longBreak = "lazynotch.timers.longBreakMinutes"
        static let rounds = "lazynotch.timers.roundsUntilLongBreak"
        static let autoBreaks = "lazynotch.timers.autoStartBreaks"
        static let autoFocus = "lazynotch.timers.autoStartFocus"
        static let sound = "lazynotch.timers.playSound"
        static let timerSeconds = "lazynotch.timers.timerSeconds"
    }

    private let defaults: UserDefaults

    // MARK: Settings

    @Published var mode: Mode { didSet { defaults.set(mode.rawValue, forKey: Key.mode) } }
    @Published var focusMinutes: Int { didSet { if focusMinutes != Self.clamp(focusMinutes, 1...180) { focusMinutes = Self.clamp(focusMinutes, 1...180); return }; defaults.set(focusMinutes, forKey: Key.focus) } }
    @Published var shortBreakMinutes: Int { didSet { if shortBreakMinutes != Self.clamp(shortBreakMinutes, 1...60) { shortBreakMinutes = Self.clamp(shortBreakMinutes, 1...60); return }; defaults.set(shortBreakMinutes, forKey: Key.shortBreak) } }
    @Published var longBreakMinutes: Int { didSet { if longBreakMinutes != Self.clamp(longBreakMinutes, 1...90) { longBreakMinutes = Self.clamp(longBreakMinutes, 1...90); return }; defaults.set(longBreakMinutes, forKey: Key.longBreak) } }
    @Published var roundsUntilLongBreak: Int { didSet { if roundsUntilLongBreak != Self.clamp(roundsUntilLongBreak, 2...12) { roundsUntilLongBreak = Self.clamp(roundsUntilLongBreak, 2...12); return }; defaults.set(roundsUntilLongBreak, forKey: Key.rounds) } }
    @Published var autoStartBreaks: Bool { didSet { defaults.set(autoStartBreaks, forKey: Key.autoBreaks) } }
    @Published var autoStartFocus: Bool { didSet { defaults.set(autoStartFocus, forKey: Key.autoFocus) } }
    @Published var playSound: Bool { didSet { defaults.set(playSound, forKey: Key.sound) } }
    /// Length chosen for the plain timer, in seconds.
    @Published private(set) var timerSeconds: Int

    // MARK: State

    @Published private(set) var phase: Phase = .focus
    @Published private(set) var pomodoro: Countdown?
    /// Focus sessions finished in the current cycle (resets after a long break).
    @Published private(set) var completedRounds = 0
    @Published private(set) var countdown: Countdown?
    @Published private(set) var stopwatch = Stopwatch()

    /// (SF Symbol, message) for the notch's peek banner.
    var onEvent: ((String, String) -> Void)?
    /// Injected so tests can run without sound or haptics.
    var onAlert: (() -> Void)?

    private var pomodoroEnd: DispatchWorkItem?
    private var countdownEnd: DispatchWorkItem?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func int(_ key: String, _ fallback: Int) -> Int {
            (defaults.object(forKey: key) as? Int) ?? fallback
        }
        mode = defaults.string(forKey: Key.mode).flatMap(Mode.init(rawValue:)) ?? .pomodoro
        focusMinutes = int(Key.focus, 25)
        shortBreakMinutes = int(Key.shortBreak, 5)
        longBreakMinutes = int(Key.longBreak, 15)
        roundsUntilLongBreak = int(Key.rounds, 4)
        autoStartBreaks = defaults.object(forKey: Key.autoBreaks) as? Bool ?? true
        autoStartFocus = defaults.object(forKey: Key.autoFocus) as? Bool ?? false
        playSound = defaults.object(forKey: Key.sound) as? Bool ?? true
        timerSeconds = int(Key.timerSeconds, 5 * 60)
    }

    // @Published re-enters didSet when it assigns; only re-assign when the value actually changes.
    private static func clamp(_ value: Int, _ range: ClosedRange<Int>) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }

    // MARK: Badge

    /// The most relevant running or paused timer: Pomodoro, then the timer, then the stopwatch.
    var badge: Badge? {
        if let p = pomodoro, !p.isFresh || p.isRunning { return .pomodoro(p, phase) }
        if let c = countdown { return .countdown(c) }
        if !stopwatch.isZero { return .stopwatch(stopwatch) }
        return nil
    }

    // MARK: Pomodoro

    func minutes(for phase: Phase) -> Int {
        switch phase {
        case .focus: return focusMinutes
        case .shortBreak: return shortBreakMinutes
        case .longBreak: return longBreakMinutes
        }
    }

    /// Start, pause or resume the current phase.
    func togglePomodoro(at now: Date = Date()) {
        guard let current = pomodoro else {
            pomodoro = .running(TimeInterval(minutes(for: phase) * 60), at: now)
            if phase == .focus {
                onEvent?("timer", "Focus for \(focusMinutes) minutes. Round \(completedRounds + 1) of \(roundsUntilLongBreak).")
            }
            schedulePomodoroEnd(now: now)
            return
        }
        if current.isRunning {
            pomodoro = current.paused(at: now)
            pomodoroEnd?.cancel()
        } else {
            pomodoro = current.resumed(at: now)
            schedulePomodoroEnd(now: now)
        }
    }

    /// Ends the current phase now and moves on (a skipped focus session doesn't count as a round).
    func skipPhase(at now: Date = Date()) {
        advancePomodoro(completed: false, at: now)
    }

    func resetPomodoro() {
        pomodoroEnd?.cancel()
        pomodoro = nil
        phase = .focus
        completedRounds = 0
    }

    /// Phase after the current one. Pure, so the cycle rules are testable.
    static func nextPhase(after phase: Phase, completedRounds: Int, roundsUntilLongBreak: Int) -> (phase: Phase, completedRounds: Int) {
        switch phase {
        case .focus:
            let done = completedRounds + 1
            return (done % max(1, roundsUntilLongBreak) == 0 ? .longBreak : .shortBreak, done)
        case .shortBreak:
            return (.focus, completedRounds)
        case .longBreak:
            return (.focus, 0)
        }
    }

    private func advancePomodoro(completed: Bool, at now: Date) {
        pomodoroEnd?.cancel()
        let finished = phase
        let next: (phase: Phase, completedRounds: Int)
        if completed || finished.isBreak {
            next = Self.nextPhase(after: finished, completedRounds: completedRounds, roundsUntilLongBreak: roundsUntilLongBreak)
        } else {
            // Skipped focus: go to a short break without counting the round.
            next = (.shortBreak, completedRounds)
        }
        phase = next.phase
        completedRounds = next.completedRounds

        let autoStart = next.phase.isBreak ? autoStartBreaks : autoStartFocus
        let duration = TimeInterval(minutes(for: next.phase) * 60)
        pomodoro = autoStart ? .running(duration, at: now) : .ready(duration)
        if autoStart { schedulePomodoroEnd(now: now) }

        guard completed else { return }
        alert()
        switch next.phase {
        case .shortBreak:
            onEvent?("cup.and.saucer.fill", "Focus done. Take a \(shortBreakMinutes)-minute break.")
        case .longBreak:
            onEvent?("sparkles", "\(roundsUntilLongBreak) rounds done. Take a \(longBreakMinutes)-minute break.")
        case .focus:
            onEvent?("timer", autoStartFocus ? "Break's over. Focus round \(completedRounds + 1) started." : "Break's over. Start round \(completedRounds + 1) when you're ready.")
        }
    }

    private func schedulePomodoroEnd(now: Date) {
        pomodoroEnd?.cancel()
        guard let running = pomodoro, running.isRunning else { return }
        let item = DispatchWorkItem { [weak self] in self?.advancePomodoro(completed: true, at: Date()) }
        pomodoroEnd = item
        DispatchQueue.main.asyncAfter(wallDeadline: .now() + running.remaining(at: now), execute: item)
    }

    // MARK: Timer

    static let timerPresets = [1, 3, 5, 10, 15, 25, 45, 60]

    func setTimer(minutes: Int) {
        setTimer(seconds: minutes * 60)
    }

    func adjustTimer(bySeconds delta: Int) {
        setTimer(seconds: timerSeconds + delta)
    }

    private func setTimer(seconds: Int) {
        guard countdown == nil else { return } // length is fixed while a timer runs
        timerSeconds = min(max(seconds, 10), 24 * 3600)
        defaults.set(timerSeconds, forKey: Key.timerSeconds)
    }

    func toggleCountdown(at now: Date = Date()) {
        guard let current = countdown else {
            countdown = .running(TimeInterval(timerSeconds), at: now)
            scheduleCountdownEnd(now: now)
            return
        }
        if current.isRunning {
            countdown = current.paused(at: now)
            countdownEnd?.cancel()
        } else {
            countdown = current.resumed(at: now)
            scheduleCountdownEnd(now: now)
        }
    }

    func resetCountdown() {
        countdownEnd?.cancel()
        countdown = nil
    }

    private func scheduleCountdownEnd(now: Date) {
        countdownEnd?.cancel()
        guard let running = countdown, running.isRunning else { return }
        let item = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            self.countdown = nil
            self.alert()
            self.onEvent?("bell.fill", "Time's up: \(Countdown.clock(self.timerSeconds)) timer.")
        }
        countdownEnd = item
        DispatchQueue.main.asyncAfter(wallDeadline: .now() + running.remaining(at: now), execute: item)
    }

    // MARK: Stopwatch

    func toggleStopwatch(at now: Date = Date()) {
        stopwatch = stopwatch.isRunning ? stopwatch.paused(at: now) : stopwatch.started(at: now)
    }

    func lap(at now: Date = Date()) {
        guard stopwatch.isRunning else { return }
        stopwatch = stopwatch.lapped(at: now)
    }

    func resetStopwatch() {
        stopwatch = Stopwatch()
    }

    // MARK: Alerts

    private func alert() {
        if let onAlert = onAlert {
            onAlert()
            return
        }
        if playSound { NSSound(named: "Glass")?.play() }
        Haptics.tick()
    }

    func stopAll() {
        pomodoroEnd?.cancel()
        countdownEnd?.cancel()
    }
}
