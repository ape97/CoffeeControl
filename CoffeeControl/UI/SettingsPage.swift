import SwiftUI

/// Second page in the menu: battery operation, display, low power mode on lid close, closed-lid warning, external monitor (own page), timer, helper rule, autostart and version.
struct SettingsPage: View {
    @Environment(AppModel.self) private var model
    let back: () -> Void
    @State private var launchAtLogin = LoginItem.isEnabled
    @State private var showMonitor = Runtime.arguments.contains("--monitor")

    var body: some View {
        if showMonitor {
            MonitorPage { withAnimation(.snappy(duration: 0.25)) { showMonitor = false } }
        } else {
            page
        }
    }

    /// What is switched on behind the "External Monitor" row.
    private var monitorSummary: String {
        let on = [model.sleepWithMonitor ? "Lid sleeps" : nil, model.autoMode ? "Auto mode" : nil].compactMap(\.self)
        return on.isEmpty ? "Off" : on.joined(separator: " · ")
    }

    private var page: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                RoundIconButton(symbol: "chevron.left", size: 24, help: "Back", action: back)
                    .demoTarget("back")
                Text("Settings").font(.system(size: 13, weight: .semibold))
                Spacer()
            }
            .padding(.horizontal, 2)

            // The list is taller than a small MacBook display: scroll there instead of running off the screen.
            ScrollView {
                VStack(spacing: 8) { settings }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: maxHeight)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Room for the menu bar, the header and the footer; snapshots show the whole page.
    private var maxHeight: CGFloat {
        if let height = Runtime.value(after: "--max-height").flatMap(Double.init) { return height }
        return Runtime.isSnapshot ? .infinity : (NSScreen.main?.visibleFrame.height ?? 800) - 110
    }

    @ViewBuilder private var settings: some View {
            Module {
                HStack {
                    SettingLabel(symbol: "battery.75percent", title: "Also on Battery", tint: .green)
                    Spacer()
                    Toggle("Also on Battery", isOn: Binding(get: { model.awakeOnBattery }, set: { model.setAwakeOnBattery($0) }))
                        .labelsHidden()
                        .toggleStyle(.setting)
                        .controlSize(.small)
                }
                SettingNote(model.awakeOnBattery ? "Stays awake on battery too, until the battery runs low."
                            : "On battery the Mac sleeps normally until you plug it in.")
            }

            Module {
                HStack {
                    SettingLabel(symbol: "sun.max.fill", title: "Keep Display On", tint: .orange)
                    Spacer()
                    Toggle("Keep Display On", isOn: Binding(get: { model.keepDisplayOn }, set: { model.setKeepDisplayOn($0) }))
                        .labelsHidden()
                        .toggleStyle(.setting)
                        .controlSize(.small)
                }
                SettingNote(model.keepDisplayOn ? "In Awake mode the display stays on too."
                            : "In Awake mode the display turns off as set in System Settings; the Mac keeps running, on battery and charger.")
            }

            Module {
                HStack {
                    SettingLabel(symbol: "leaf.fill", title: "Low Power Mode When Closed", tint: .yellow)
                    Spacer()
                    Toggle("Low Power Mode When Closed", isOn: Binding(get: { model.lowPowerWhenClosed }, set: { model.setLowPowerWhenClosed($0) }))
                        .labelsHidden()
                        .toggleStyle(.setting)
                        .controlSize(.small)
                }
                SettingNote("Saves energy while the lid is closed without an external monitor; your setting returns when you open it.")
                HStack {
                    SettingLabel(symbol: "speaker.wave.2.fill", title: "Warn When Closed on Battery", tint: .red)
                    Spacer()
                    Toggle("Warn When Closed on Battery", isOn: Binding(get: { model.warnWhenClosed }, set: { model.setWarnWhenClosed($0) }))
                        .labelsHidden()
                        .toggleStyle(.setting)
                        .controlSize(.small)
                }
                SettingNote("Plays a sound if the Mac stays awake with the lid closed on battery, before it gets warm in a bag.")
            }

            Module {
                Button { withAnimation(.snappy(duration: 0.25)) { showMonitor = true } } label: {
                    HStack {
                        SettingLabel(symbol: "display", title: "External Monitor", tint: .indigo)
                        Spacer()
                        Text(monitorSummary).font(.system(size: 10.5)).foregroundStyle(.secondary)
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            Module {
                HStack {
                    SettingLabel(symbol: "timer", title: "Timer", tint: .orange)
                    Spacer()
                    Toggle("Timer", isOn: Binding(get: { model.showTimer }, set: { model.setShowTimer($0) }))
                        .labelsHidden()
                        .toggleStyle(.setting)
                        .controlSize(.small)
                }
                SettingNote("Shows a timer in the menu: keep a mode for a while, then switch to Normal or Sleep.")
                if model.showTimer { TimerChoicesEditor() }
            }

            Module {
                HStack {
                    SettingLabel(symbol: "lock.shield", title: "Sleep Rule", tint: .blue)
                    Spacer()
                    Text(model.state.helperInstalled ? "Installed" : "Not installed")
                        .font(.system(size: 10.5))
                        .foregroundStyle(model.state.helperInstalled ? .green : .orange)
                    Button(model.isBusy ? "Waiting…" : (model.state.helperInstalled ? "Remove…" : "Install…")) {
                        if model.state.helperInstalled { model.removeHelper() } else { model.installHelper() }
                    }
                    .controlSize(.small)
                    .disabled(model.isBusy)
                }
                SettingNote("Lets Coffee Control turn off sleep (pmset) without asking for your password – also with the lid closed.")
                if let error = model.setupError {
                    SettingNote(error, tint: .red)
                }
            }

            UpdateSettings()

            Module {
                HStack {
                    SettingLabel(symbol: "power", title: "Open at Login", tint: .green)
                    Spacer()
                    Toggle("Open at Login", isOn: Binding(get: { launchAtLogin }, set: { LoginItem.set($0); launchAtLogin = LoginItem.isEnabled }))
                        .labelsHidden()
                        .toggleStyle(.setting)
                        .controlSize(.small)
                }
                SettingNote("Starts Coffee Control automatically when you log in.")
            }

            HStack {
                Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–")")
                Spacer()
            }
            .font(.system(size: 10.5))
            .foregroundStyle(.tertiary)
            .padding(.horizontal, 4)
    }
}

/// Everything about external monitors, one level below the settings.
private struct MonitorPage: View {
    @Environment(AppModel.self) private var model
    let back: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                RoundIconButton(symbol: "chevron.left", size: 24, help: "Back", action: back)
                Text("External Monitor").font(.system(size: 13, weight: .semibold))
                Spacer()
            }
            .padding(.horizontal, 2)

            Module {
                HStack {
                    SettingLabel(symbol: "laptopcomputer", title: "Sleep When Lid Closes", tint: .indigo)
                    Spacer()
                    Toggle("Sleep When Lid Closes", isOn: Binding(get: { model.sleepWithMonitor }, set: { model.setSleepWithMonitor($0) }))
                        .labelsHidden()
                        .toggleStyle(.setting)
                        .controlSize(.small)
                }
                SettingNote("In Sleep mode, closing the lid sleeps the Mac even with an external monitor connected.")
            }

            Module {
                HStack {
                    SettingLabel(symbol: "arrow.triangle.2.circlepath", title: "Switch Mode Automatically", tint: .teal)
                    Spacer()
                    Toggle("Switch Mode Automatically", isOn: Binding(get: { model.autoMode }, set: { model.setAutoMode($0) }))
                        .labelsHidden()
                        .toggleStyle(.setting)
                        .controlSize(.small)
                }
                if model.autoMode {
                    AutoModeRow(title: "With monitor", monitor: true, mode: model.modeWithMonitor)
                    AutoModeRow(title: "Without monitor", monitor: false, mode: model.modeWithoutMonitor)
                }
                SettingNote("Switches when you connect or disconnect an external monitor. A mode you pick by hand stays until then; a running timer is not interrupted.")
            }
        }
    }
}

private struct AutoModeRow: View {
    @Environment(AppModel.self) private var model
    let title: String
    let monitor: Bool
    let mode: KeepAwake.Mode

    var body: some View {
        HStack {
            Text(title).font(.system(size: 11))
            Spacer()
            Picker(title, selection: Binding(get: { mode }, set: { model.setAutoMode($0, monitor: monitor) })) {
                Text("Awake").tag(KeepAwake.Mode.awake)
                Text("Normal").tag(KeepAwake.Mode.normal)
                Text("Sleep").tag(KeepAwake.Mode.sleep)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)
            .fixedSize()
        }
    }
}

/// The timer's durations: click one to remove it, type a new one in minutes or hours to add it.
private struct TimerChoicesEditor: View {
    @Environment(AppModel.self) private var model
    @State private var draft = Runtime.value(after: "--draft") ?? ""   // snapshots: a typed duration
    @State private var invalid = false

    private var full: Bool { model.timerChoices.count >= CoffeeTimer.maxChoices }

    var body: some View {
        FlowRow(spacing: 6) {
            ForEach(model.timerChoices, id: \.self) { minutes in
                Button { model.removeTimerChoice(minutes) } label: {
                    HStack(spacing: 4) {
                        Text(CoffeeTimer.short(minutes)).font(.system(size: 11).monospacedDigit())
                        Image(systemName: "xmark").font(.system(size: 7, weight: .bold)).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.orange.opacity(0.16), in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(model.timerChoices.count == 1)
                .help("Remove \(CoffeeTimer.short(minutes))")
            }
        }
        HStack(spacing: 6) {
            TextField("Duration", text: $draft, prompt: Text("e.g. 45m or 8h"))
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
                .onSubmit(add)
                .onChange(of: draft) { invalid = false }
                .demoTarget("duration")
            Button("Add", action: add)
                .controlSize(.small)
                .demoTarget("add")
                .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .disabled(full)
        SettingNote(invalid ? "Type minutes or hours, e.g. 45m, 8h or 1h 30m."
                    : full ? "Up to \(CoffeeTimer.maxChoices) durations – remove one to add another."
                    : "Durations in the menu. Click one to remove it.",
                    tint: invalid ? .red : nil)
    }

    private func add() {
        guard !full else { return }
        if model.addTimerChoice(draft) { draft = "" } else { invalid = true }
    }
}
