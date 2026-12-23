import SwiftUI

/// Pomodoro, timer and stopwatch, opened from the clock button in the expanded notch.
struct TimersPanelView: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject var timers: TimersModel

    init(viewModel: NotchViewModel) {
        self.viewModel = viewModel
        self.timers = viewModel.timers
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            switch timers.mode {
            case .pomodoro: pomodoro
            case .timer: countdown
            case .stopwatch: stopwatch
            }
        }
        .padding(.horizontal, NotchStyle.horizontalPadding)
        .padding(.top, 12)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 4) {
            ForEach(TimersModel.Mode.allCases) { mode in
                Button(action: { withAnimation(.easeOut(duration: 0.15)) { timers.mode = mode } }) {
                    Text(mode.title)
                        .font(NotchStyle.label)
                        .foregroundColor(timers.mode == mode ? .black : NotchStyle.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(timers.mode == mode ? Color.white : Color.clear))
                        .contentShape(Capsule())
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityAddTraits(timers.mode == mode ? .isSelected : [])
            }
            Spacer()
            NotchIconButton(systemName: "gearshape", label: "Timer settings", glyphSize: 11, diameter: 24) {
                viewModel.openTimerSettings()
            }
            NotchIconButton(systemName: "xmark", label: "Back to the player", glyphSize: 10, diameter: 24) {
                viewModel.toggleTimersPanel()
            }
        }
    }

    // MARK: - Pomodoro

    private var pomodoro: some View {
        let countdown = timers.pomodoro ?? .ready(TimeInterval(timers.minutes(for: timers.phase) * 60))
        let tint = timers.phase.isBreak ? Color.green : viewModel.palette.accent
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                LiveClock(countdown: countdown)
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text(timers.phase.title)
                        .font(NotchStyle.title)
                        .foregroundColor(tint)
                    roundDots(tint: tint)
                }
            }
            LiveProgress(countdown: countdown, tint: tint)
            HStack(spacing: 8) {
                primaryButton(
                    title: timers.pomodoro?.isRunning == true ? "Pause" : (timers.pomodoro == nil || countdown.isFresh ? "Start" : "Resume"),
                    systemImage: timers.pomodoro?.isRunning == true ? "pause.fill" : "play.fill"
                ) { timers.togglePomodoro() }
                secondaryButton("Skip", systemImage: "forward.end.fill", enabled: timers.pomodoro != nil) { timers.skipPhase() }
                secondaryButton("Reset", systemImage: "arrow.counterclockwise", enabled: timers.pomodoro != nil || timers.completedRounds > 0) {
                    timers.resetPomodoro()
                }
                Spacer()
                Text("\(timers.focusMinutes) / \(timers.shortBreakMinutes) / \(timers.longBreakMinutes) min")
                    .font(NotchStyle.caption)
                    .foregroundColor(NotchStyle.textTertiary)
                    .help("Focus / short break / long break. Change them with the gear button.")
            }
        }
    }

    /// One dot per focus round in the cycle; filled for rounds already done.
    private func roundDots(tint: Color) -> some View {
        HStack(spacing: 4) {
            ForEach(0..<timers.roundsUntilLongBreak, id: \.self) { index in
                Circle()
                    .fill(index < timers.completedRounds ? tint : Color.white.opacity(0.2))
                    .frame(width: 6, height: 6)
            }
        }
        .help("Round \(min(timers.completedRounds + 1, timers.roundsUntilLongBreak)) of \(timers.roundsUntilLongBreak) before a long break")
    }

    // MARK: - Timer

    private var countdown: some View {
        let running = timers.countdown
        let shown = running ?? .ready(TimeInterval(timers.timerSeconds))
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                LiveClock(countdown: shown)
                Spacer()
                if running == nil {
                    HStack(spacing: 2) {
                        NotchIconButton(systemName: "minus", label: "One minute less", glyphSize: 10, diameter: 24) {
                            timers.adjustTimer(bySeconds: -60)
                        }
                        NotchIconButton(systemName: "plus", label: "One minute more", glyphSize: 10, diameter: 24) {
                            timers.adjustTimer(bySeconds: 60)
                        }
                    }
                }
            }
            if running == nil {
                HStack(spacing: 4) {
                    ForEach(TimersModel.timerPresets, id: \.self) { minutes in
                        Button(action: { timers.setTimer(minutes: minutes) }) {
                            Text("\(minutes)m")
                                .font(.system(size: 11, weight: .medium).monospacedDigit())
                                .foregroundColor(timers.timerSeconds == minutes * 60 ? .black : NotchStyle.textSecondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(timers.timerSeconds == minutes * 60 ? Color.white : NotchStyle.controlFill))
                        }
                        .buttonStyle(PressableButtonStyle())
                    }
                }
            } else {
                LiveProgress(countdown: shown, tint: viewModel.palette.accent)
            }
            HStack(spacing: 8) {
                primaryButton(
                    title: running?.isRunning == true ? "Pause" : (running == nil ? "Start" : "Resume"),
                    systemImage: running?.isRunning == true ? "pause.fill" : "play.fill"
                ) { timers.toggleCountdown() }
                secondaryButton("Reset", systemImage: "arrow.counterclockwise", enabled: running != nil) { timers.resetCountdown() }
                Spacer()
            }
        }
    }

    // MARK: - Stopwatch

    private var stopwatch: some View {
        let watch = timers.stopwatch
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                StopwatchClock(stopwatch: watch)
                Spacer()
                lapList(watch)
            }
            HStack(spacing: 8) {
                primaryButton(
                    title: watch.isRunning ? "Pause" : (watch.isZero ? "Start" : "Resume"),
                    systemImage: watch.isRunning ? "pause.fill" : "play.fill"
                ) { timers.toggleStopwatch() }
                if watch.isRunning {
                    secondaryButton("Lap", systemImage: "flag.fill", enabled: true) { timers.lap() }
                } else {
                    secondaryButton("Reset", systemImage: "arrow.counterclockwise", enabled: !watch.isZero) { timers.resetStopwatch() }
                }
                Spacer()
            }
        }
    }

    /// Latest three laps, newest on top.
    private func lapList(_ watch: Stopwatch) -> some View {
        let durations = watch.lapDurations
        return VStack(alignment: .trailing, spacing: 2) {
            ForEach(Array(durations.enumerated().reversed().prefix(3)), id: \.offset) { item in
                HStack(spacing: 8) {
                    Text("Lap \(item.offset + 1)")
                        .foregroundColor(NotchStyle.textTertiary)
                    Text(Stopwatch.label(item.element))
                        .foregroundColor(NotchStyle.textSecondary)
                }
                .font(NotchStyle.caption)
            }
        }
    }

    // MARK: - Buttons

    private func primaryButton(title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(NotchStyle.label)
                .foregroundColor(.black)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.white))
        }
        .buttonStyle(PressableButtonStyle())
    }

    private func secondaryButton(_ title: String, systemImage: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(NotchStyle.label)
                .foregroundColor(.white.opacity(enabled ? 0.9 : 0.35))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(NotchStyle.controlFill))
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(!enabled)
    }
}

/// Big remaining time; ticks once a second only while running.
private struct LiveClock: View {
    let countdown: Countdown

    var body: some View {
        Group {
            if countdown.isRunning {
                TimelineView(.periodic(from: Date(), by: 1)) { context in label(at: context.date) }
            } else {
                label(at: Date())
            }
        }
    }

    private func label(at date: Date) -> some View {
        Text(countdown.clockLabel(at: date))
            .font(.system(size: 34, weight: .semibold).monospacedDigit())
            .foregroundColor(.white)
    }
}

private struct LiveProgress: View {
    let countdown: Countdown
    let tint: Color

    var body: some View {
        Group {
            if countdown.isRunning {
                TimelineView(.periodic(from: Date(), by: 1)) { context in bar(countdown.progress(at: context.date)) }
            } else {
                bar(countdown.progress())
            }
        }
        .frame(height: 4)
    }

    private func bar(_ progress: Double) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(NotchStyle.track)
                Capsule().fill(tint).frame(width: max(4, geo.size.width * CGFloat(progress)))
            }
        }
    }
}

/// Stopwatch in tenths. Its 10 Hz updates stay inside an isolated host so the notch isn't re-laid out.
private struct StopwatchClock: View {
    let stopwatch: Stopwatch

    var body: some View {
        IsolatedHost(content: StopwatchText(stopwatch: stopwatch))
            .frame(width: 170, height: 42, alignment: .leading)
    }
}

private struct StopwatchText: View {
    let stopwatch: Stopwatch

    var body: some View {
        Group {
            if stopwatch.isRunning {
                TimelineView(.periodic(from: Date(), by: 0.1)) { context in label(at: context.date) }
            } else {
                label(at: Date())
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func label(at date: Date) -> some View {
        Text(Stopwatch.label(stopwatch.elapsed(at: date)))
            .font(.system(size: 34, weight: .semibold).monospacedDigit())
            .foregroundColor(.white)
    }
}

/// What the collapsed notch shows for a running timer: a ring with minutes left, or the stopwatch.
struct TimerBadgeView: View {
    @ObservedObject var timers: TimersModel
    let tint: Color
    let size: CGFloat

    var body: some View {
        if let badge = timers.badge {
            // Paused timers don't change; only a running one needs the once-a-second tick.
            if Self.isRunning(badge) {
                TimelineView(.periodic(from: Date(), by: 1)) { context in
                    content(badge, at: context.date)
                }
            } else {
                content(badge, at: Date())
            }
        }
    }

    private static func isRunning(_ badge: TimersModel.Badge) -> Bool {
        switch badge {
        case let .pomodoro(countdown, _), let .countdown(countdown): return countdown.isRunning
        case let .stopwatch(watch): return watch.isRunning
        }
    }

    @ViewBuilder
    private func content(_ badge: TimersModel.Badge, at date: Date) -> some View {
        switch badge {
        case let .pomodoro(countdown, phase):
            ring(countdown, at: date, tint: phase.isBreak ? .green : tint, label: countdown.shortLabel(at: date))
                .help("\(phase.title): \(countdown.clockLabel(at: date)) left\(countdown.isRunning ? "" : " (paused)")")
        case let .countdown(countdown):
            ring(countdown, at: date, tint: tint, label: countdown.shortLabel(at: date))
                .help("Timer: \(countdown.clockLabel(at: date)) left")
        case let .stopwatch(watch):
            HStack(spacing: 3) {
                Image(systemName: "stopwatch")
                    .font(.system(size: 9, weight: .semibold))
                Text(Countdown.clock(Int(watch.elapsed(at: date))))
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
            }
            .foregroundColor(.white.opacity(watch.isRunning ? 0.85 : 0.5))
            .help("Stopwatch")
        }
    }

    private func ring(_ countdown: Countdown, at date: Date, tint: Color, label: String) -> some View {
        HStack(spacing: 4) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.18), lineWidth: 2)
                Circle()
                    .trim(from: 0, to: CGFloat(countdown.progress(at: date)))
                    .stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: size, height: size)
            Text(label)
                .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                .foregroundColor(.white.opacity(countdown.isRunning ? 0.85 : 0.5))
        }
    }
}
