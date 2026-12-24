import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var viewModel: NotchViewModel
    let onResetPosition: () -> Void
    /// Tab shown first (0 Appearance, 1 Lyrics, 2 Behavior, 3 Timers, 4 About).
    @State var selectedTab = 0

    private static let surfacePresets: [(name: String, color: RGBColor)] = [
        ("Black", .black),
        ("Graphite", RGBColor(red: 0.16, green: 0.16, blue: 0.18)),
        ("Midnight", RGBColor(red: 0.05, green: 0.08, blue: 0.20)),
        ("Plum", RGBColor(red: 0.17, green: 0.06, blue: 0.22)),
        ("Forest", RGBColor(red: 0.04, green: 0.15, blue: 0.11))
    ]

    var body: some View {
        VStack(spacing: 0) {
            NotchPreview(viewModel: viewModel)
                .padding([.horizontal, .top], 20)

            TabView(selection: $selectedTab) {
                appearanceTab
                    .tabItem { Label("Appearance", systemImage: "paintbrush") }
                    .tag(0)
                lyricsTab
                    .tabItem { Label("Lyrics", systemImage: "quote.bubble") }
                    .tag(1)
                behaviorTab
                    .tabItem { Label("Behavior", systemImage: "cursorarrow.motionlines") }
                    .tag(2)
                timersTab
                    .tabItem { Label("Timers", systemImage: "timer") }
                    .tag(3)
                AboutForm(updater: viewModel.updater)
                    .tabItem { Label("About", systemImage: "info.circle") }
                    .tag(4)
            }
            .onChange(of: viewModel.settingsTabRequest) { tab in
                if let tab = tab { selectedTab = tab }
                viewModel.settingsTabRequest = nil
            }
            // Fixed height fits the longest tab, so switching tabs never clips or jumps.
            .frame(height: 470)
            .padding(20)

            HStack {
                Button("Dock to Top Center", action: onResetPosition)
                Spacer()
                Button("Quit LazyNotch") { NSApp.terminate(nil) }
            }
            .padding([.horizontal, .bottom], 20)
        }
        .frame(width: 500)
    }

    // MARK: - Tabs

    private var appearanceTab: some View {
        settingsForm {
            row("Size") {
                Slider(value: $viewModel.notchScale, in: NotchSizePreset.scaleRange, step: 0.01) {
                    Text("Size")
                } minimumValueLabel: {
                    Text(NotchSizePreset.percent(NotchSizePreset.scaleRange.lowerBound))
                } maximumValueLabel: {
                    Text(NotchSizePreset.percent(NotchSizePreset.scaleRange.upperBound))
                }
                .labelsHidden()
                .frame(width: 260)
                Text(NotchSizePreset.percent(viewModel.notchScale))
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .frame(width: 40, alignment: .trailing)
            }
            note("100% suits a 13-inch screen; go bigger on large displays. You can also drag the handle under the open notch; double-click it for \(NotchSizePreset.percent(NotchSizePreset.medium.scale)).")

            row("Notch color") {
                HStack(spacing: 8) {
                    ForEach(Self.surfacePresets, id: \.name) { preset in
                        swatch(preset.color, name: preset.name, isSelected: viewModel.surfaceColor == preset.color) {
                            viewModel.surfaceColor = preset.color
                        }
                    }
                    ColorPicker(
                        "Custom notch color",
                        selection: Binding(
                            get: { viewModel.surfaceColor.color },
                            set: { viewModel.surfaceColor = RGBColor($0) }
                        ),
                        supportsOpacity: false
                    )
                    .labelsHidden()
                    .help("Pick any color. Bright colors are darkened so white text stays readable.")
                }
            }

            row("Accent") {
                HStack(spacing: 8) {
                    Picker("Accent", selection: $viewModel.accentSource) {
                        ForEach(AccentSource.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 260)
                    if viewModel.accentSource == .custom {
                        ColorPicker(
                            "Custom accent",
                            selection: Binding(
                                get: { viewModel.customAccent.color },
                                set: { viewModel.customAccent = RGBColor($0) }
                            ),
                            supportsOpacity: false
                        )
                        .labelsHidden()
                    }
                }
            }
            note("Accent tints the visualizer and the record label when a song has no cover.")

            HStack {
                Spacer()
                Button("Restore Defaults") { viewModel.resetAppearance() }
            }
        }
    }

    private var lyricsTab: some View {
        settingsForm {
            Toggle("Show the current line in the collapsed notch", isOn: $viewModel.compactLyricsEnabled)
            note("Sing along while you work without opening anything.")

            row("Timing") {
                Stepper(value: $viewModel.globalLyricsOffset, in: -2...2, step: 0.05) {
                    Text(viewModel.globalLyricsOffset == 0 ? "On time" : String(format: "%+.2f s", viewModel.globalLyricsOffset))
                        .font(.system(size: 12).monospacedDigit())
                        .frame(width: 70, alignment: .leading)
                }
                Button("Reset") { viewModel.globalLyricsOffset = 0 }
                    .disabled(viewModel.globalLyricsOffset == 0)
            }
            note("For every song. If lyrics light up late, move it up (+). Fix a single song from the notch instead.")

            Toggle("Write Japanese, Korean and other scripts in Latin letters", isOn: $viewModel.romanizeLyrics)
            Toggle("Also show the original script above the line being sung", isOn: $viewModel.showOriginalScript)
                .disabled(!viewModel.romanizeLyrics)
                .padding(.leading, 18)
            note("あおい shows as aoi and 夜に駆ける as yoru ni kakeru. Lyrics are not translated.")

            row("Expanded view") {
                Picker("Expanded view", selection: $viewModel.lyricsMode) {
                    ForEach(LyricsDisplayMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 300)
            }
            note("Motion Graphic follows the song line by line. Standard shows the whole song as a scrolling list.")
        }
    }

    private var behaviorTab: some View {
        settingsForm {
            Toggle("Show the notch", isOn: Binding(get: { !viewModel.isNotchHidden }, set: { viewModel.isNotchHidden = !$0 }))
            note("Turned off, LazyNotch stays in the menu bar. Shortcuts, timers and Sing mode keep working.")
            Group {
                row("Sensitivity") {
                    Picker("Sensitivity", selection: $viewModel.hoverSensitivity) {
                        ForEach(HoverSensitivity.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 220)
                }
                note(sensitivityNote)
                Toggle("Open when the pointer rests on the notch", isOn: $viewModel.expandOnHover)
                Toggle("Shrink when idle", isOn: $viewModel.idleShrinkEnabled)
                Toggle("Sit below the menu bar on screens without a notch", isOn: $viewModel.dockBelowMenuBar)
                Toggle("Peek when the song changes", isOn: $viewModel.autoPeekEnabled)
                Toggle("Drop files on the notch to keep them on a shelf", isOn: $viewModel.dropShelfEnabled)
            }
            Group {
                Toggle("Open LazyNotch when you log in", isOn: $viewModel.openAtLogin)
                    .disabled(!LoginItem.canRegister)
                Toggle("Calm animations on battery", isOn: $viewModel.calmOnBattery)
                note("Stops the spinning record and dancing bars to save power. Always on when macOS Reduce motion is on.")
                Toggle("Keyboard shortcuts", isOn: $viewModel.globalShortcutsEnabled)
                note("⌃⌥Space play or pause, ⌃⌥← → previous or next, ⌃⌥N open the notch, ⌃⌥L Sing mode, ⌃⌥F focus timer, ⌃⌥H hide or show the notch.")
            }
        }
    }

    private var timersTab: some View {
        TimerSettingsForm(timers: viewModel.timers)
    }

    private var sensitivityNote: String {
        let delay = viewModel.hoverSensitivity.expandDelay
        let ms = Int((delay * 1000).rounded())
        switch viewModel.hoverSensitivity {
        case .low: return "Opens after resting \(ms) ms on the notch. Best if you click menu bar icons a lot."
        case .medium: return "Opens after resting \(ms) ms on the notch."
        case .high: return "Opens after \(ms) ms and reacts from further away, like the Dock."
        }
    }

    // MARK: - Building Blocks

    private func settingsForm<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12, content: content)
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func row<Control: View>(_ title: String, @ViewBuilder control: () -> Control) -> some View {
        HStack {
            Text(title)
                .frame(width: 100, alignment: .leading)
            control()
            Spacer(minLength: 0)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func swatch(_ color: RGBColor, name: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Circle()
                .fill(color.color)
                .frame(width: 20, height: 20)
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.2), lineWidth: 1))
                .padding(3)
                .overlay(Circle().strokeBorder(Color.accentColor, lineWidth: 2).opacity(isSelected ? 1 : 0))
        }
        .buttonStyle(.plain)
        .help(name)
        .accessibilityLabel(name)
    }
}

/// Live miniature of the collapsed notch hanging from a menu bar, so every change is visible at once.
private struct NotchPreview: View {
    @ObservedObject var viewModel: NotchViewModel

    private let sampleLine = "Floating softly above the screen"

    var body: some View {
        let scale = CGFloat(viewModel.notchScale)

        ZStack(alignment: .top) {
            LinearGradient(
                colors: [Color(red: 0.20, green: 0.24, blue: 0.33), Color(red: 0.36, green: 0.42, blue: 0.52)],
                startPoint: .top,
                endPoint: .bottom
            )
            Rectangle()
                .fill(Color.white.opacity(0.22))
                .frame(height: 22)
                .overlay(
                    HStack(spacing: 14) {
                        Image(systemName: "applelogo")
                        Text("Finder").fontWeight(.semibold)
                        Text("File")
                        Text("Edit")
                        Spacer()
                        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 14, height: 14)
                        Text("Tue 9:41")
                    }
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.9))
                    .padding(.horizontal, 10)
                )

            pill
                .scaleEffect(scale, anchor: .top)
                .padding(.top, viewModel.dockBelowMenuBar ? 22 : 0)
                .animation(NotchStyle.morph, value: scale)
        }
        .frame(height: 120)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.12)))
        .accessibilityLabel("Preview of the notch with your settings")
    }

    private var pill: some View {
        let shape = NotchShape(topEarRadius: 8, bottomCornerRadius: 14, detachProgress: 0)
        return HStack(spacing: 10) {
            VinylArtworkView(
                image: viewModel.albumImage,
                track: viewModel.track,
                labelColor: viewModel.palette.primary,
                size: 24
            )
            Text(sampleLine)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)
                .mask(NotchStyle.sweepMask(progress: 0.55, dimOpacity: 0.45))
                .frame(maxWidth: .infinity)
            SpectrumVisualizerView(
                isPlaying: true,
                primaryColor: viewModel.palette.primary,
                secondaryColor: viewModel.palette.accent,
                barCount: 4,
                maxHeight: 13,
                barWidth: 2.4
            )
        }
        .padding(.horizontal, 20)
        .frame(width: 380, height: 34)
        .background(shape.fill(viewModel.surfaceColor.color))
    }
}

/// Version and in-place updates. Separate view so it observes the updater directly.
private struct AboutForm: View {
    @ObservedObject var updater: Updater

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 2) {
                    Text("LazyNotch").font(.system(size: 17, weight: .bold))
                    Text("Version \(updater.currentVersion)")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
            }

            HStack(spacing: 10) {
                actionButton
                if updater.isBusy {
                    ProgressView().controlSize(.small)
                }
                Text(statusText)
                    .font(.system(size: 12))
                    .foregroundColor(isFailure ? .red : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Toggle("Check for updates automatically", isOn: $updater.automaticChecks)
            Text("Updates install over the current app and reopen it. Your settings stay. Every download is checked against its published SHA-256 before anything is replaced.")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private var actionButton: some View {
        switch updater.state {
        case let .available(version):
            Button("Update to \(version)") { updater.install() }
                .keyboardShortcut(.defaultAction)
        case .failed:
            Button("Try Again") { updater.check() }
            Button("Download Page") { updater.openDownloadPage() }
        default:
            Button("Check for Updates") { updater.check() }
                .disabled(updater.isBusy)
        }
    }

    private var isFailure: Bool {
        if case .failed = updater.state { return true }
        return false
    }

    private var statusText: String {
        switch updater.state {
        case .idle: return ""
        case .checking: return "Checking…"
        case .upToDate: return "You have the latest version."
        case let .available(version): return "LazyNotch \(version) is available."
        case let .working(step): return step
        case let .failed(message): return message
        }
    }
}

/// Pomodoro lengths and behavior. Separate view so it observes the timers model directly.
private struct TimerSettingsForm: View {
    @ObservedObject var timers: TimersModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Pomodoro")
                .font(.system(size: 13, weight: .semibold))
            stepper("Focus", value: $timers.focusMinutes, range: 1...180, unit: "min")
            stepper("Short break", value: $timers.shortBreakMinutes, range: 1...60, unit: "min")
            stepper("Long break", value: $timers.longBreakMinutes, range: 1...90, unit: "min")
            stepper("Long break after", value: $timers.roundsUntilLongBreak, range: 2...12, unit: "rounds")
            Toggle("Start breaks automatically", isOn: $timers.autoStartBreaks)
            Toggle("Start the next focus round automatically", isOn: $timers.autoStartFocus)
            Toggle("Play a sound when time is up", isOn: $timers.playSound)
            Text("Changes apply from the next phase. Open timers from the clock button in the notch, the menu bar, or ⌃⌥F to start or pause focus.")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func stepper(_ title: String, value: Binding<Int>, range: ClosedRange<Int>, unit: String) -> some View {
        HStack {
            Text(title).frame(width: 120, alignment: .leading)
            Stepper(value: value, in: range) {
                Text("\(value.wrappedValue) \(unit)")
                    .font(.system(size: 12).monospacedDigit())
                    .frame(width: 80, alignment: .leading)
            }
            Spacer(minLength: 0)
        }
    }
}
