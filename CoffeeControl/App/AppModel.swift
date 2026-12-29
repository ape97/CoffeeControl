import AppKit
import Observation
import os

/// Central app state.
///
/// Performance pattern: if the app needs a tick, use exactly one `Timer` (with `tolerance`, run-loop mode `.common`).
/// Sampled values go into `@ObservationIgnored` buffers and are handed to observed properties only while the menu is
/// open – otherwise SwiftUI re-evaluates the invisible menu on every tick.
@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    /// SF Symbols in the menu bar (and in the app icon): steaming cup = awake, empty cup = normal,
    /// crossed-out cup = force sleep (no moon: macOS itself uses that for Focus/night mode).
    static let menuBarSymbol = "cup.and.heat.waves.fill"
    static let menuBarSymbolOff = "cup.and.saucer"
    static let displayOffSymbol = "tv.slash"

    /// Actual state (assertions, kernel value, helper rule, lid) – reported by `KeepAwake`, not assumed.
    private(set) var state = KeepAwake.State()
    private(set) var lowPowerWhenClosed: Bool
    private(set) var awakeOnBattery: Bool
    private(set) var keepDisplayOn: Bool
    private(set) var sleepWithMonitor: Bool
    private(set) var warnWhenClosed: Bool
    private(set) var warnOnCharger: Bool
    private(set) var warnVolume: Double
    private(set) var autoMode: Bool
    private(set) var modeWithMonitor: KeepAwake.Mode
    private(set) var modeWithoutMonitor: KeepAwake.Mode
    private(set) var showTimer: Bool
    private(set) var showDisplayButton: Bool
    /// Password dialog in progress (setting up/removing the helper rule).
    private(set) var isBusy = false
    private(set) var setupError: String?

    /// Timer: the chosen duration in minutes (nil = off) and the preferred follow-up mode. Not stored – quitting
    /// or switching the mode by hand cancels it.
    private(set) var timerMinutes: Int?
    /// Set while the timer runs until a time of day instead of for a duration.
    private(set) var timerUntil: Date?
    /// Time of day offered in the menu (only hour and minute count).
    private(set) var untilTime = Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: Date()) ?? Date()
    private(set) var timerThen: KeepAwake.Mode = .normal
    /// Whole minutes left, rounded up – changes once a minute and drives the menu bar title.
    private(set) var minutesLeft: Int?
    /// Durations offered in the menu; set in Settings.
    private(set) var timerChoices: [Int]

    /// The mode that follows the timer: never the one that is already on.
    var timerTarget: KeepAwake.Mode { CoffeeTimer.target(timerThen, current: state.mode) }

    /// Which cup is shown: awake without a real assertion counts as normal.
    var iconMode: KeepAwake.Mode { state.mode == .awake && !state.active ? .normal : state.mode }

    /// Snapshots and self-test work on their own storage and with stand-ins, never on the real system.
    @ObservationIgnored private let keepAwake: KeepAwake
    @ObservationIgnored private let queue = DispatchQueue(label: "io.github.ape97.coffeecontrol.keepawake", qos: .userInitiated)
    @ObservationIgnored private var lidMonitor: LidMonitor?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var timerEnd: Date?
    @ObservationIgnored private var countdown: Timer?
    @ObservationIgnored private var monitorCheck: Timer?
    /// Monitors vanish for a moment on waking and when the lid closes: switch only once things have settled.
    static let monitorSettle: TimeInterval = 5
    @ObservationIgnored private var bagWarning: Timer?

    /// Incremented once the menu window has closed (resets sub-pages and lists).
    private(set) var menuGeneration = 0
    private(set) var isMenuOpen = false

    @ObservationIgnored private var closeChecks: Set<ObjectIdentifier> = []
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    private init() {
        keepAwake = Runtime.headless ? KeepAwake(defaults: AppModel.scratchDefaults(), backend: .inert) : KeepAwake(defaults: .standard)
        lowPowerWhenClosed = keepAwake.lowPowerWhenClosed
        awakeOnBattery = keepAwake.awakeOnBattery
        keepDisplayOn = keepAwake.keepDisplayOn
        sleepWithMonitor = keepAwake.sleepWithMonitor
        warnWhenClosed = keepAwake.warnWhenClosed
        warnOnCharger = keepAwake.warnOnCharger
        warnVolume = keepAwake.warnVolume
        autoMode = keepAwake.autoMode
        modeWithMonitor = keepAwake.autoMode(monitor: true)
        modeWithoutMonitor = keepAwake.autoMode(monitor: false)
        showTimer = keepAwake.showTimer
        showDisplayButton = keepAwake.showDisplayButton
        timerChoices = keepAwake.timerChoices
        guard !Runtime.headless else { return }
        observeMenu()
        // On launch (also after a crash): bring reality in line with the stored switch.
        perform { $0.enforce() }
        lidMonitor = LidMonitor(queue: queue) { [keepAwake] in
            let state = keepAwake.enforce()
            DispatchQueue.main.async { MainActor.assumeIsolated { AppModel.shared.apply(state) } }
        }
        // On a clean quit: restore normal sleep behavior (synchronous – nothing runs afterwards).
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [keepAwake, queue] _ in
            MainActor.assumeIsolated { WarningSound.shared.stop() }
            queue.sync { keepAwake.releaseAll() }
        })
        // Run-loop timers stand still while the Mac sleeps: after waking, catch up with the wall clock.
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                AppModel.shared.scheduleCountdown()
                AppModel.shared.scheduleMonitorCheck()
            }
        })
        // A monitor missing while the displays were off is judged only now (see `KeepAwake.settledMonitor`).
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { AppModel.shared.scheduleMonitorCheck() }
        })
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { AppModel.shared.scheduleMonitorCheck() }
        })
        scheduleMonitorCheck()
    }

    static func scratchDefaults() -> UserDefaults {
        let name = "io.github.ape97.coffeecontrol." + (Runtime.isDemo ? "demo" : "test")
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    // MARK: Keep awake

    /// Switching by hand cancels a running timer.
    func setMode(_ mode: KeepAwake.Mode) {
        setTimer(nil)
        switchMode(mode)
    }

    private func switchMode(_ mode: KeepAwake.Mode) {
        state.mode = mode   // the switch follows immediately, the rest after the report
        perform { $0.set(mode: mode) }
    }

    func setLowPowerWhenClosed(_ value: Bool) {
        lowPowerWhenClosed = value
        perform { $0.set(lowPowerWhenClosed: value) }
    }

    func setAwakeOnBattery(_ value: Bool) {
        awakeOnBattery = value
        perform { $0.set(awakeOnBattery: value) }
    }

    func setKeepDisplayOn(_ value: Bool) {
        keepDisplayOn = value
        perform { $0.set(keepDisplayOn: value) }
    }

    /// After a second, so letting go of the mouse or trackpad doesn't turn the display straight back on.
    func turnDisplayOff() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            MainActor.assumeIsolated { AppModel.shared.perform { $0.turnDisplayOff() } }
        }
    }

    func setSleepWithMonitor(_ value: Bool) {
        sleepWithMonitor = value
        perform { $0.set(sleepWithMonitor: value) }
    }

    func setWarnWhenClosed(_ value: Bool) {
        warnWhenClosed = value
        keepAwake.warnWhenClosed = value
    }

    func setWarnOnCharger(_ value: Bool) {
        warnOnCharger = value
        keepAwake.warnOnCharger = value
    }

    func setWarnVolume(_ value: Double) {
        warnVolume = value
        keepAwake.warnVolume = value
    }

    /// The warning itself, and after moving the slider to hear how loud it will be.
    func playWarning() {
        if !Runtime.headless { WarningSound.shared.play(volume: warnVolume) }
    }

    // MARK: Mode by monitor

    /// Switching it on applies the matching mode right away.
    func setAutoMode(_ value: Bool) {
        autoMode = value
        keepAwake.autoMode = value
        applyAutoMode()
    }

    func setAutoMode(_ mode: KeepAwake.Mode, monitor: Bool) {
        if monitor { modeWithMonitor = mode } else { modeWithoutMonitor = mode }
        keepAwake.setAutoMode(mode, monitor: monitor)
        if monitor == keepAwake.monitorConnected { applyAutoMode() }
    }

    private func applyAutoMode() {
        keepAwake.lastMonitor = nil
        monitorSettled(connected: keepAwake.monitorConnected)
    }

    private func scheduleMonitorCheck() {
        monitorCheck?.invalidate()
        monitorCheck = nil
        guard autoMode else { return }
        let t = Timer(timeInterval: Self.monitorSettle, repeats: false) { _ in
            MainActor.assumeIsolated {
                guard let connected = AppModel.shared.keepAwake.settledMonitor else { return }
                AppModel.shared.monitorSettled(connected: connected)
            }
        }
        RunLoop.main.add(t, forMode: .common)
        monitorCheck = t
    }

    /// Only a change switches. A running timer was started by hand and wins: the change is noted but doesn't switch.
    func monitorSettled(connected: Bool) {
        guard autoMode, connected != keepAwake.lastMonitor else { return }
        keepAwake.lastMonitor = connected
        let mode = connected ? modeWithMonitor : modeWithoutMonitor
        guard timerEnd == nil, mode != state.mode else { return }
        switchMode(mode)
    }

    func setShowDisplayButton(_ value: Bool) {
        showDisplayButton = value
        keepAwake.showDisplayButton = value
    }

    /// Hiding the timer section also cancels a running timer – nothing should count down out of sight.
    func setShowTimer(_ value: Bool) {
        showTimer = value
        keepAwake.showTimer = value
        if !value { setTimer(nil) }
    }

    /// Adds a typed duration ("45m", "8h", "1h 30m"); false if it can't be read. A running timer keeps going.
    @discardableResult
    func addTimerChoice(_ text: String) -> Bool {
        guard let minutes = CoffeeTimer.parse(text) else { return false }
        if timerChoices.count < CoffeeTimer.maxChoices { setTimerChoices(timerChoices + [minutes]) }
        return true
    }

    /// The last duration stays: the menu always offers at least one.
    func removeTimerChoice(_ minutes: Int) {
        guard timerChoices.count > 1 else { return }
        setTimerChoices(timerChoices.filter { $0 != minutes })
    }

    private func setTimerChoices(_ choices: [Int]) {
        timerChoices = CoffeeTimer.sanitized(choices)
        keepAwake.timerChoices = timerChoices
    }

    /// Set up the helper rule once via a password dialog; it takes effect immediately.
    func installHelper() {
        guard let user = SleepHelper.userName else { setupError = "Unsupported user name."; return }
        admin(SleepHelper.installCommand(user: user), prompt: "Coffee Control wants to keep your Mac awake with the lid closed.") { _ in }
    }

    /// First undo everything that was set with the rule, then remove the rule.
    func removeHelper() {
        admin(SleepHelper.removeCommand, prompt: "Coffee Control wants to remove its sleep rule.") { $0.releaseAll() }
    }

    private func admin(_ command: String, prompt: String, before: @escaping @Sendable (KeepAwake) -> Void) {
        guard !isBusy else { return }
        isBusy = true
        setupError = nil
        queue.async { [keepAwake] in
            before(keepAwake)
            let error = SleepHelper.runAsAdmin(command, prompt: prompt)
            let state = keepAwake.enforce()
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let model = AppModel.shared
                    model.isBusy = false
                    model.setupError = error
                    model.apply(state)
                }
            }
        }
    }

    private func perform(_ work: @escaping @Sendable (KeepAwake) -> KeepAwake.State) {
        queue.async { [keepAwake] in
            let state = work(keepAwake)
            DispatchQueue.main.async { MainActor.assumeIsolated { AppModel.shared.apply(state) } }
        }
    }

    private func apply(_ new: KeepAwake.State) {
        let bagChanged = new.awakeInBag != state.awakeInBag, lidChanged = new.lidClosed != state.lidClosed
        let hadMonitor = state.monitor, warn = new.startsWarning(after: state, onCharger: warnOnCharger)
        if new != state { state = new }
        if bagChanged || lidChanged { warnClosed(warn, hadMonitor: hadMonitor) }
        if lidChanged { scheduleMonitorCheck() }   // closed: a monitor missing since standby now counts as unplugged
        updateTimer()
    }

    /// A sound, because nothing can be seen with the lid closed: right away, once per closing or unplugging. Only if a
    /// monitor was connected a moment ago it waits for `monitorSettle` – monitors vanish briefly on lid close.
    private func warnClosed(_ warn: Bool, hadMonitor: Bool) {
        bagWarning?.invalidate()
        bagWarning = nil
        guard warn else { return }
        guard hadMonitor else { return playBagWarning() }
        let t = Timer(timeInterval: Self.monitorSettle, repeats: false) { _ in
            MainActor.assumeIsolated { AppModel.shared.playBagWarning() }
        }
        RunLoop.main.add(t, forMode: .common)
        bagWarning = t
    }

    private func playBagWarning() {
        if warnWhenClosed, state.awakeInBag || (warnOnCharger && state.awakeClosed) { playWarning() }
    }

    /// Awake: every 2 s check whether someone allowed idle sleep again (e.g. `pmset disablesleep 0`) and revert it –
    /// so at most a window of a little over 2 s remains. Force sleep: every 5 s check foreign assertions and
    /// idle time (sleep timeouts are minutes). Checking costs only registry and assertion queries (microseconds);
    /// `pmset` runs only on a mismatch. Normal: no tick. Closing the lid and power source changes report immediately as well.
    private func updateTimer() {
        let interval: TimeInterval? = switch state.mode {
        case .awake: 2
        case .sleep: 5
        case .normal: nil
        }
        guard interval != timer?.timeInterval else { return }
        timer?.invalidate()
        timer = nil
        guard let interval else { return }
        let t = Timer(timeInterval: interval, repeats: true) { _ in
            MainActor.assumeIsolated { AppModel.shared.perform { $0.enforce() } }
        }
        t.tolerance = interval / 4
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    // MARK: Timer

    func setTimer(_ minutes: Int?) {
        timerMinutes = minutes
        timerUntil = nil
        timerEnd = minutes.map { Date().addingTimeInterval(TimeInterval($0 * 60)) }
        scheduleCountdown()
    }

    /// Runs until the next time the clock shows `untilTime` – tomorrow if it has already passed today.
    func startTimerUntil(now: Date = Date()) {
        guard let end = CoffeeTimer.next(untilTime, after: now) else { return }
        timerMinutes = CoffeeTimer.minutesLeft(until: end, now: now)
        timerUntil = end
        timerEnd = end
        scheduleCountdown()
    }

    /// Changing the time while it runs moves the end.
    func setUntilTime(_ time: Date) {
        untilTime = time
        if timerUntil != nil { startTimerUntil() }
    }

    func setTimerThen(_ mode: KeepAwake.Mode) {
        timerThen = mode
    }

    /// No tick: a one-shot timer fires exactly when the shown minute changes (or the time is up) and plans the next one.
    private func scheduleCountdown(now: Date = Date()) {
        countdown?.invalidate()
        countdown = nil
        guard let end = timerEnd else {
            if minutesLeft != nil { minutesLeft = nil }
            return
        }
        guard end > now else {
            let target = timerTarget
            setTimer(nil)
            switchMode(target)
            return
        }
        let left = CoffeeTimer.minutesLeft(until: end, now: now)
        if left != minutesLeft { minutesLeft = left }
        let t = Timer(fire: CoffeeTimer.nextChange(end: end, now: now), interval: 0, repeats: false) { _ in
            MainActor.assumeIsolated { AppModel.shared.scheduleCountdown() }
        }
        t.tolerance = 1
        RunLoop.main.add(t, forMode: .common)
        countdown = t
    }

    // MARK: Menu open / closed

    private func menuOpened() {
        guard !isMenuOpen else { return }
        isMenuOpen = true
    }

    private func menuClosed() {
        isMenuOpen = false
        menuGeneration += 1
    }

    /// Opened = the menu window becomes key; closed = the window is no longer visible
    /// (a mere loss of focus from a context menu or tooltip does not count).
    private func observeMenu() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { AppModel.shared.menuOpened() }
        })
        observers.append(center.addObserver(forName: NSWindow.didResignKeyNotification, object: nil, queue: .main) { note in
            guard let window = note.object as? NSWindow else { return }
            MainActor.assumeIsolated { AppModel.shared.awaitClose(window) }
        })
    }

    private func awaitClose(_ window: NSWindow) {
        guard closeChecks.insert(ObjectIdentifier(window)).inserted else { return }
        func check() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak window] in
                MainActor.assumeIsolated {
                    let model = AppModel.shared
                    guard let window, !window.isKeyWindow else {
                        if let window { model.closeChecks.remove(ObjectIdentifier(window)) }
                        return
                    }
                    if window.isVisible { return check() }
                    model.closeChecks.remove(ObjectIdentifier(window))
                    // Measuring aid: scripts/measure-menu.sh ends on this line.
                    Logger(subsystem: "io.github.ape97.coffeecontrol", category: "menu").notice("Menu closed")
                    model.menuClosed()
                }
            }
        }
        check()
    }

    // MARK: Testing

    /// For snapshots and the performance check: set up state as if the menu had been open for a few seconds.
    func prepareSnapshot() {
        let args = Runtime.arguments
        let helper = !args.contains("--nohelper")
        let mode: KeepAwake.Mode = args.contains("--sleep") ? .sleep : args.contains("--off") ? .normal : .awake
        let on = mode == .awake
        let paused = on && args.contains("--battery")
        state = KeepAwake.State(mode: mode, assertionsHeld: on && !paused, sleepDisabled: on && helper && !paused, helperInstalled: helper,
                                lidClosed: args.contains("--closed"), lowPowerActive: on && args.contains("--closed"), pausedOnBattery: paused,
                                blockersOverridden: args.contains("--blocked"))
        if paused { awakeOnBattery = false }
        if args.contains("--display-off") { keepDisplayOn = false }
        if args.contains("--warn") { warnWhenClosed = true }
        if args.contains("--no-display-button") { showDisplayButton = false }
        autoMode = args.contains("--auto-mode")
        // Snapshots show the configured app: timer section on.
        showTimer = !args.contains("--no-timer")
        if let list = Runtime.value(after: "--times") {
            timerChoices = CoffeeTimer.sanitized(list.split(separator: ",").compactMap { Int($0) })
        }
        setupError = args.contains("--error") ? "visudo: syntax error" : nil
        if args.contains("--until") {
            startTimerUntil()
            if Runtime.isDemo { minutesLeft = 8 * 60 + 19 }   // matches the 9:41 clock in the README images
        }
        // Performance check: the countdown runs from the start, `testStep` only moves it on.
        if Runtime.isStructureTest { setTimer(240) }
        if let minutes = Runtime.value(after: "--timer").flatMap(Int.init) {
            if args.contains("--then-sleep") { timerThen = .sleep }
            setTimer(minutes)
            // Shown minutes left: a little under the full duration, as a few seconds after starting.
            advanceTimer(by: TimeInterval((minutes - (Runtime.value(after: "--left").flatMap(Int.init) ?? minutes)) * 60) + 5)
        }
    }

    /// Self-test and snapshots: let the timer run ahead without waiting.
    func advanceTimer(by seconds: TimeInterval) {
        timerEnd = timerEnd?.addingTimeInterval(-seconds)
        scheduleCountdown()
    }

    /// Performance check: exactly one update as with the menu open – the countdown moves on by one minute.
    func testStep() {
        advanceTimer(by: 60)
    }
}

/// Countdown arithmetic, kept pure for the self-test.
enum CoffeeTimer {
    /// Whole minutes, rounded up: a 30-minute timer shows 30 for its first minute and 1 for its last.
    static func minutesLeft(until end: Date, now: Date) -> Int {
        max(0, Int((end.timeIntervalSince(now) / 60).rounded(.up)))
    }

    /// The moment the shown number drops next (the end itself for the last minute).
    static func nextChange(end: Date, now: Date) -> Date {
        end.addingTimeInterval(-TimeInterval(max(minutesLeft(until: end, now: now) - 1, 0) * 60))
    }

    /// The next moment the clock shows the hour and minute of `time`.
    static func next(_ time: Date, after now: Date, calendar: Calendar = .current) -> Date? {
        calendar.nextDate(after: now, matching: calendar.dateComponents([.hour, .minute], from: time), matchingPolicy: .nextTime)
    }

    static let defaultChoices = [15, 30, 60, 120, 240]
    /// Off plus six durations still fit the segmented row in the menu.
    static let maxChoices = 6
    static let maxMinutes = 99 * 60

    /// Sorted, without duplicates, within 1 minute and 99 hours, at most `maxChoices`.
    static func sanitized(_ choices: [Int]) -> [Int] {
        Array(Set(choices.filter { (1...maxMinutes).contains($0) }).sorted().prefix(maxChoices))
    }

    /// Typed durations: "45" and "45m" are minutes; "8h", "1.5h", "1h 30m" and "1:30" are hours.
    static func parse(_ text: String) -> Int? {
        let s = text.lowercased().filter { !$0.isWhitespace }.replacingOccurrences(of: ",", with: ".")
        func plainMinutes(_ part: Substring) -> Int? {
            var part = part
            if part.hasSuffix("min") { part = part.dropLast(3) } else if part.hasSuffix("m") { part = part.dropLast() }
            return part.isEmpty ? 0 : Int(part)
        }
        var minutes: Double?
        if let colon = s.firstIndex(of: ":") {
            if let h = Int(s[..<colon]), let m = Int(s[s.index(after: colon)...]), m < 60 { minutes = Double(h * 60 + m) }
        } else if let h = s.firstIndex(of: "h") {
            if let hours = Double(s[..<h]), let m = plainMinutes(s[s.index(after: h)...]) { minutes = hours * 60 + Double(m) }
        } else if !s.isEmpty, let m = plainMinutes(s[...]) {
            minutes = Double(m)
        }
        guard let minutes, minutes.isFinite else { return nil }
        let whole = Int(minutes.rounded())
        return (1...maxMinutes).contains(whole) ? whole : nil
    }

    /// "15m", "1h", "1h 5m" – segments and menu bar alike.
    static func short(_ minutes: Int) -> String {
        if minutes < 60 { return "\(minutes)m" }
        return minutes % 60 == 0 ? "\(minutes / 60)h" : "\(minutes / 60)h \(minutes % 60)m"
    }

    static func target(_ preferred: KeepAwake.Mode, current: KeepAwake.Mode) -> KeepAwake.Mode {
        preferred != current ? preferred : current == .sleep ? .normal : .sleep
    }
}

/// Cup symbols as template images. SF Symbols has no crossed-out cup, so the slash is drawn by hand
/// (with a gap like Apple's `.slash` variants). Created once per size: same instance = no resetting.
@MainActor
enum CoffeeIcon {
    private static var cache: [String: NSImage] = [:]

    static func image(_ mode: KeepAwake.Mode, pointSize: CGFloat, weight: NSFont.Weight) -> NSImage {
        let key = "\(mode.rawValue)-\(pointSize)-\(weight.rawValue)"
        if let image = cache[key] { return image }
        let name = mode == .awake ? AppModel.menuBarSymbol : AppModel.menuBarSymbolOff
        let base = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)) ?? NSImage()
        var image = base
        if mode == .sleep {
            let line = pointSize * (weight == .regular ? 0.09 : 0.11)
            image = NSImage(size: base.size, flipped: false) { rect in
                base.draw(in: rect)
                guard let context = NSGraphicsContext.current?.cgContext else { return true }
                let inset = rect.width * 0.08
                context.move(to: CGPoint(x: rect.minX + inset, y: rect.maxY - inset * 0.4))
                context.addLine(to: CGPoint(x: rect.maxX - inset, y: rect.minY + inset * 0.4))
                context.setLineCap(.round)
                context.setBlendMode(.clear)
                context.setLineWidth(line * 3)
                context.strokePath()
                context.move(to: CGPoint(x: rect.minX + inset, y: rect.maxY - inset * 0.4))
                context.addLine(to: CGPoint(x: rect.maxX - inset, y: rect.minY + inset * 0.4))
                context.setBlendMode(.normal)
                context.setStrokeColor(NSColor.black.cgColor)
                context.setLineWidth(line)
                context.strokePath()
                return true
            }
        }
        image.isTemplate = true
        image.accessibilityDescription = switch mode {
        case .awake: "Coffee Control: awake"
        case .normal: "Coffee Control: normal"
        case .sleep: "Coffee Control: force sleep"
        }
        cache[key] = image
        return image
    }

    private static var titled: (key: String, image: NSImage)?

    /// Menu bar: the cup, with a running timer followed by the minutes left in the menu bar font.
    /// Only the latest combination is kept – it changes at most once a minute.
    static func menuBar(_ mode: KeepAwake.Mode, minutesLeft: Int?) -> NSImage {
        let icon = image(mode, pointSize: 14, weight: .regular)
        guard let minutesLeft else { return icon }
        let key = "\(mode.rawValue)-\(minutesLeft)"
        if let titled, titled.key == key { return titled.image }
        let font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.menuBarFont(ofSize: 0).pointSize, weight: .regular)
        let text = NSAttributedString(string: CoffeeTimer.short(minutesLeft), attributes: [.font: font, .foregroundColor: NSColor.black])
        let textSize = text.size()
        let gap: CGFloat = 4
        let size = NSSize(width: ceil(icon.size.width + gap + textSize.width), height: max(icon.size.height, ceil(textSize.height)))
        let result = NSImage(size: size, flipped: false) { rect in
            icon.draw(in: NSRect(x: 0, y: (rect.height - icon.size.height) / 2, width: icon.size.width, height: icon.size.height))
            text.draw(at: NSPoint(x: icon.size.width + gap, y: (rect.height - textSize.height) / 2))
            return true
        }
        result.isTemplate = true
        result.accessibilityDescription = (icon.accessibilityDescription ?? "") + ", \(CoffeeTimer.short(minutesLeft)) left"
        titled = (key, result)
        return result
    }
}
