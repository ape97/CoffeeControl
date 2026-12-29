import SwiftUI

/// Second page in the menu: four groups that open their own page, then updates, autostart and version.
/// New settings go into one of the groups, so this page stays short.
struct SettingsPage: View {
    enum Group: String { case awake, lid, monitor, timer }

    @Environment(AppModel.self) private var model
    let back: () -> Void
    @State private var launchAtLogin = LoginItem.isEnabled
    @State private var group = Runtime.value(after: "--group").flatMap(Group.init)

    var body: some View {
        if let group {
            SubPage(title: title(group), back: { open(nil) }) { content(group) }
                .transition(.move(edge: .trailing).combined(with: .opacity))
        } else {
            SubPage(title: "Settings", back: back) { overview }
                .transition(.move(edge: .leading).combined(with: .opacity))
        }
    }

    private func open(_ target: Group?) {
        withAnimation(.snappy(duration: 0.25)) { group = target }
    }

    private func title(_ group: Group) -> String {
        switch group {
        case .awake: "Awake Mode"
        case .lid: "Closed Lid"
        case .monitor: "External Monitor"
        case .timer: "Timer"
        }
    }

    @ViewBuilder private func content(_ group: Group) -> some View {
        switch group {
        case .awake: AwakeSettings()
        case .lid: LidSettings()
        case .monitor: MonitorSettings()
        case .timer: TimerSettings()
        }
    }

    // MARK: Overview

    @ViewBuilder private var overview: some View {
        Module(spacing: 10) {
            row(.awake, symbol: "cup.and.saucer.fill", tint: .brown, summary: awakeSummary)
            row(.lid, symbol: "laptopcomputer", tint: .indigo, summary: lidSummary, warning: !model.state.helperInstalled)
            row(.monitor, symbol: "display", tint: .teal, summary: monitorSummary)
            row(.timer, symbol: "timer", tint: .orange, summary: timerSummary)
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

    private func row(_ target: Group, symbol: String, tint: Color, summary: String, warning: Bool = false) -> some View {
        Button { open(target) } label: {
            HStack(spacing: 6) {
                SettingLabel(symbol: symbol, title: title(target), tint: tint)
                Spacer()
                Text(summary).font(.system(size: 10.5)).foregroundStyle(warning ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .demoTarget("group-\(target.rawValue)")
    }

    private var awakeSummary: String {
        (model.keepDisplayOn ? "Display on" : "Display may turn off") + (model.awakeOnBattery ? " · Battery too" : " · Plugged in only")
    }

    private var lidSummary: String {
        guard model.state.helperInstalled else { return "Needs setup" }
        return summary([(model.warnWhenClosed, "Warning"), (model.lowPowerWhenClosed, "Low Power")], none: "No extras")
    }

    private var monitorSummary: String {
        summary([(model.sleepWithMonitor, "Lid sleep"), (model.autoMode, "Auto mode")], none: "Off")
    }

    private var timerSummary: String {
        let count = model.timerChoices.count
        return model.showTimer ? "\(count) duration\(count == 1 ? "" : "s")" : "Hidden"
    }

    private func summary(_ parts: [(on: Bool, name: String)], none: String) -> String {
        let on = parts.filter(\.on).map(\.name)
        return on.isEmpty ? none : on.joined(separator: " · ")
    }
}

/// Header with the back button above a list that scrolls on small displays instead of running off the screen.
private struct SubPage<Content: View>: View {
    let title: String
    let back: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                RoundIconButton(symbol: "chevron.left", size: 24, help: "Back", action: back)
                    .demoTarget("back")
                Text(title).font(.system(size: 13, weight: .semibold))
                Spacer()
            }
            .padding(.horizontal, 2)

            ScrollView {
                VStack(spacing: 8) { content }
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
}

/// What "Awake" means: display and battery.
private struct AwakeSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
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
                        : "In Awake mode the display turns off as set in System Settings while the Mac keeps running.")
        }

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
                SettingLabel(symbol: AppModel.displayOffSymbol, title: "Turn Display Off Button", tint: .blue)
                Spacer()
                Toggle("Turn Display Off Button", isOn: Binding(get: { model.showDisplayButton }, set: { model.setShowDisplayButton($0) }))
                    .labelsHidden()
                    .toggleStyle(.setting)
                    .controlSize(.small)
            }
            SettingNote("Shows a button next to the gear that turns the display off right away, in any mode. Any key or mouse movement turns it back on.")
        }
    }
}

/// Everything about the closed lid, including the rule it needs.
private struct LidSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Module {
            HStack {
                SettingLabel(symbol: "speaker.wave.2.fill", title: "Warn When Closed", tint: .red)
                Spacer()
                Toggle("Warn When Closed", isOn: Binding(get: { model.warnWhenClosed }, set: { model.setWarnWhenClosed($0) }))
                    .labelsHidden()
                    .toggleStyle(.setting)
                    .controlSize(.small)
            }
            SettingNote("Plays a sound right when you close the lid if the Mac stays awake, on battery and without a monitor – in case you forgot.")
            HStack(spacing: 8) {
                Text("Volume").font(.system(size: 12))
                Slider(value: Binding(get: { model.warnVolume }, set: { model.setWarnVolume($0) }), in: WarningSound.volumeRange) { editing in
                    if !editing { model.playWarning() }
                }
                .controlSize(.small)
                .accessibilityLabel("Warning Volume")
                Text(percent(model.warnVolume))
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 36, alignment: .trailing)
            }
            .disabled(!model.warnWhenClosed)
            .opacity(model.warnWhenClosed ? 1 : 0.4)
            SettingNote("Always this loud from the built-in speakers, even if the Mac is muted or turned down. Your volume returns after the sound.")
            HStack {
                SettingLabel(symbol: "powerplug.fill", title: "Also on Charger", tint: .red)
                Spacer()
                Toggle("Also on Charger", isOn: Binding(get: { model.warnOnCharger }, set: { model.setWarnOnCharger($0) }))
                    .labelsHidden()
                    .toggleStyle(.setting)
                    .controlSize(.small)
            }
            .disabled(!model.warnWhenClosed)
            .opacity(model.warnWhenClosed ? 1 : 0.4)
            SettingNote("Plays the sound with the charger connected too.")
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
            SettingNote("Saves energy while the lid is closed and no external monitor is connected. Your own setting returns when you open it.")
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
    }
}

/// Everything about external monitors.
private struct MonitorSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Module {
            HStack {
                SettingLabel(symbol: "laptopcomputer", title: "Sleep When Lid Closes", tint: .indigo)
                Spacer()
                Toggle("Sleep When Lid Closes", isOn: Binding(get: { model.sleepWithMonitor }, set: { model.setSleepWithMonitor($0) }))
                    .labelsHidden()
                    .toggleStyle(.setting)
                    .controlSize(.small)
            }
            SettingNote("In Sleep mode, closing the lid sleeps the Mac even with a monitor connected. You can wake it and keep working with the lid closed.")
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
            SettingNote("Switches a few seconds after you connect or disconnect a monitor. A mode you pick by hand stays until then, and a running timer is never interrupted.")
        }
    }
}

private struct TimerSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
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
