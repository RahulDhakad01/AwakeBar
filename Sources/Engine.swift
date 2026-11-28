import Cocoa
import IOKit.pwr_mgt
import IOKit.ps
import ServiceManagement

// MARK: - Screen modes
enum ScreenMode: Int, CaseIterable, Identifiable {
    case normal, dim, black, off
    var id: Int { rawValue }
    var title: String { ["Normal", "Dim", "Black", "Off"][rawValue] }
    var symbol: String { ["sun.max.fill", "sun.min.fill", "moon.fill", "display"][rawValue] }
    var blurb: String {
        ["Screen stays on at your usual brightness.",
         "Built-in screen at very low brightness.",
         "Backlight off + black cover. Click to exit.",
         "Screen sleeps; the Mac keeps running."][rawValue]
    }
}

/// What AwakeBar does when the screen lights up by itself (e.g. a notification) while Dim / Black / Off is active.
enum WakeBehavior: Int, CaseIterable, Identifiable {
    case silent, peek, visible
    var id: Int { rawValue }
    var title: String { ["Stay hidden", "Peek 6 s", "Stay visible"][rawValue] }
}

// MARK: - Brightness
protocol BrightnessControl {
    var available: Bool { get }
    func get() -> Float?
    func set(_ value: Float)
}

final class SystemBrightness: BrightnessControl {
    private typealias GetB = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetB = @convention(c) (UInt32, Float) -> Int32
    private let getB: GetB?
    private let setB: SetB?

    init() {
        let h = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
        getB = h.flatMap { dlsym($0, "DisplayServicesGetBrightness") }.map { unsafeBitCast($0, to: GetB.self) }
        setB = h.flatMap { dlsym($0, "DisplayServicesSetBrightness") }.map { unsafeBitCast($0, to: SetB.self) }
    }
    private func builtin() -> UInt32? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var n: UInt32 = 0
        CGGetOnlineDisplayList(16, &ids, &n)
        return ids.prefix(Int(n)).first { CGDisplayIsBuiltin($0) != 0 }
    }
    var available: Bool { builtin() != nil && getB != nil && setB != nil }
    func get() -> Float? {
        guard let d = builtin(), let g = getB else { return nil }
        var v: Float = 0
        return g(d, &v) == 0 ? v : nil
    }
    func set(_ value: Float) {
        guard let d = builtin(), let s = setB else { return }
        _ = s(d, max(0, min(1, value)))
    }
}

// MARK: - Black cover
final class BlackWindow: NSWindow {
    var onInput: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override func mouseDown(with e: NSEvent) { onInput?() }
    override func rightMouseDown(with e: NSEvent) { onInput?() }
    override func keyDown(with e: NSEvent) { onInput?() }
}

final class OverlayController {
    private(set) var windows: [BlackWindow] = []
    var onDismiss: (() -> Void)?
    /// Input before this time is ignored (stray events right after a wake or right after the cover appears).
    var ignoreUntil = Date.distantPast
    var now: () -> Date = Date.init
    var count: Int { windows.count }
    /// Returns true when the input dismissed the cover.
    @discardableResult func userInput() -> Bool {
        guard now() >= ignoreUntil else { return false }
        onDismiss?(); return true
    }
    func show() {
        hide()
        ignoreUntil = now().addingTimeInterval(0.8)
        for s in NSScreen.screens {
            let w = BlackWindow(contentRect: s.frame, styleMask: .borderless, backing: .buffered, defer: false, screen: s)
            w.level = .screenSaver
            w.backgroundColor = .black
            w.isOpaque = true
            w.hasShadow = false
            w.isReleasedWhenClosed = false
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            w.onInput = { [weak self] in self?.userInput() }
            w.makeKeyAndOrderFront(nil)
            windows.append(w)
        }
        NSApp.activate(ignoringOtherApps: true)
    }
    func hide() { windows.forEach { $0.orderOut(nil) }; windows.removeAll() }
}

// MARK: - Pure helpers (unit-tested)
enum Pmset {
    /// True when `pmset -g` output shows SleepDisabled = 1.
    static func sleepDisabled(in output: String) -> Bool {
        output.range(of: #"(?m)^\s*SleepDisabled\s+1\s*$"#, options: .regularExpression) != nil
    }
    static func run(_ args: [String]) -> String {
        let p = Process(), pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        p.arguments = args; p.standardOutput = pipe; p.standardError = Pipe()
        do { try p.run() } catch { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(data: data, encoding: .utf8) ?? ""
    }
}

func formatRemaining(_ seconds: TimeInterval) -> String {
    let m = max(0, Int((seconds / 60).rounded(.up)))
    if m >= 60 { return "\(m / 60)h \(m % 60)m left" }
    return "\(m)m left"
}

// MARK: - Activity log
struct LogEntry: Identifiable {
    let id = UUID()
    let date: Date
    let text: String
}

// MARK: - Engine
final class AwakeEngine: ObservableObject {
    static let sysAssertName = "AwakeBar: keep Mac awake"
    static let dispAssertName = "AwakeBar: keep display on"
    static let dimLevel: Float = 0.08

    @Published private(set) var isAwake = false
    @Published private(set) var mode: ScreenMode = .normal
    @Published private(set) var endDate: Date?
    @Published var durationMinutes: Int { didSet { defaults.set(durationMinutes, forKey: "durationMinutes"); rescheduleEnd() } }
    @Published var batteryThreshold: Int { didSet { defaults.set(batteryThreshold, forKey: "batteryThreshold") } }
    @Published var wakeBehavior: WakeBehavior { didSet { defaults.set(wakeBehavior.rawValue, forKey: "wakeBehavior") } }
    @Published private(set) var lidModeOn = false
    @Published private(set) var lidBusy = false
    @Published private(set) var launchAtLogin = false
    @Published private(set) var events: [LogEntry] = []
    @Published var message: String?
    @Published var showWelcome = false

    // Injection points for tests
    var now: () -> Date = Date.init { didSet { overlay.now = now } }
    var battery: () -> (percent: Int, onBattery: Bool)? = AwakeEngine.readBattery
    var screenOffAction: () -> Void = { _ = Pmset.run(["displaysleepnow"]) }
    var idleSeconds: () -> Double = AwakeEngine.systemIdleSeconds
    var peekSeconds: Double = 6
    private(set) var revertToken = 0
    private var peekPrevious: ScreenMode?
    private var peekStart = Date()
    var brightness: BrightnessControl = SystemBrightness()

    let overlay = OverlayController()
    private let defaults: UserDefaults
    private var sysAssert: IOPMAssertionID = 0
    private var dispAssert: IOPMAssertionID = 0
    private var ticker: Timer?
    private var observers: [NSObjectProtocol] = []

    var hasBuiltinDisplay: Bool { brightness.available }

    init(defaults: UserDefaults = .standard, startTimers: Bool = true) {
        self.defaults = defaults
        durationMinutes = defaults.object(forKey: "durationMinutes") as? Int ?? 0
        batteryThreshold = defaults.object(forKey: "batteryThreshold") as? Int ?? 20
        wakeBehavior = WakeBehavior(rawValue: defaults.integer(forKey: "wakeBehavior")) ?? .silent
        restoreBrightness()          // crash recovery: undo a dim left by a previous run
        refreshLid()
        refreshLogin()
        loadEvents()
        showWelcome = !defaults.bool(forKey: "seenWelcome")
        overlay.onDismiss = { [weak self] in self?.setMode(.normal, because: "You clicked the black cover — screen back to Normal") }
        guard startTimers else { return }
        ticker = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in self?.tick() }
        let ws = NSWorkspace.shared.notificationCenter
        let dn = DistributedNotificationCenter.default()
        observers += [
            NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
                guard let self, self.mode == .black else { return }
                self.overlay.show()
            },
            ws.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in self?.handleWillSleep() },
            ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in self?.handleDidWake() },
            ws.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in self?.handleDisplayWake() },
            ws.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in self?.handleDisplaySleep() },
            dn.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in self?.handleUnlock() },
            dn.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
                if self?.isAwake == true { self?.log("Screen locked (AwakeBar keeps the Mac running)") } },
            NotificationCenter.default.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                self?.handleThermal(ProcessInfo.processInfo.thermalState) },
        ]
    }

    // MARK: Activity log (why and when AwakeBar changed state)
    func log(_ text: String) {
        events.insert(LogEntry(date: now(), text: text), at: 0)
        if events.count > 30 { events.removeLast(events.count - 30) }
        defaults.set(events.map { "\(Int($0.date.timeIntervalSince1970))|\($0.text)" }, forKey: "events")
    }
    private func loadEvents() {
        let raw = defaults.stringArray(forKey: "events") ?? []
        events = raw.compactMap { line in
            guard let bar = line.firstIndex(of: "|"), let t = TimeInterval(line[..<bar]) else { return nil }
            return LogEntry(date: Date(timeIntervalSince1970: t), text: String(line[line.index(after: bar)...]))
        }
    }

    // MARK: Awake on/off
    /// `reason` is only for automatic switch-offs; a nil reason means the user did it.
    func setAwake(_ on: Bool, reason: String? = nil) {
        let was = isAwake
        if on {
            isAwake = true
            rescheduleEnd()
            if !was { log("Keep awake ON" + (endDate.map { " until " + Self.clock($0) } ?? " (no time limit)")) }
        } else {
            isAwake = false
            endDate = nil
            if was { log(reason ?? "Keep awake OFF — you turned it off") }
            setMode(.normal, silent: true)
        }
        applyAssertions()
    }
    static func clock(_ d: Date) -> String {
        let f = DateFormatter(); f.timeStyle = .short; f.dateStyle = .none; return f.string(from: d)
    }

    private func rescheduleEnd() {
        guard isAwake else { return }
        endDate = durationMinutes > 0 ? now().addingTimeInterval(Double(durationMinutes) * 60) : nil
    }

    func setMode(_ m: ScreenMode, because: String? = nil, silent: Bool = false, auto: Bool = false) {
        if !auto { revertToken += 1; peekPrevious = nil }      // any manual change cancels a pending "peek" revert
        if m != .normal && !isAwake { isAwake = true; rescheduleEnd(); log("Keep awake ON (started by choosing Screen · \(m.title))") }
        if (m == .dim || m == .black), defaults.object(forKey: "savedBrightness") == nil, let b = brightness.get() {
            defaults.set(b, forKey: "savedBrightness")
        }
        let changed = (mode != m)
        mode = m
        overlay.hide()
        switch m {
        case .normal: restoreBrightness()
        case .dim: brightness.set(Self.dimLevel)
        case .black: brightness.set(0); overlay.show()
        case .off: restoreBrightness()
        }
        applyAssertions()
        if m == .off { screenOffAction() }
        if !silent && (changed || because != nil) { log(because ?? "Screen: \(m.title)") }
    }

    private func reapplyBrightness() {
        if mode == .dim { brightness.set(Self.dimLevel) }
        if mode == .black { brightness.set(0) }
    }
    func restoreBrightness() {
        if let saved = defaults.object(forKey: "savedBrightness") as? Float {
            brightness.set(saved)
            defaults.removeObject(forKey: "savedBrightness")
        }
    }

    // MARK: Assertions
    private func release(_ id: inout IOPMAssertionID) { if id != 0 { IOPMAssertionRelease(id); id = 0 } }
    private func applyAssertions() {
        release(&sysAssert); release(&dispAssert)
        guard isAwake else { return }
        IOPMAssertionCreateWithName("PreventUserIdleSystemSleep" as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                    Self.sysAssertName as CFString, &sysAssert)
        if mode != .off {
            IOPMAssertionCreateWithName("PreventUserIdleDisplaySleep" as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                        Self.dispAssertName as CFString, &dispAssert)
        }
    }

    // MARK: Sleep / wake / lock / heat scenarios
    func handleWillSleep() {
        if isAwake { log("Mac went to sleep while AwakeBar was on (lid closed, Apple menu → Sleep, or very low battery)") }
    }
    func handleDidWake() {
        if isAwake { log("Mac woke up") }
        applyAssertions()            // make sure our hold is in place again
        handleDisplayWake()
    }
    /// Fires when the display lights up — including when a notification (e.g. “task finished”) wakes it.
    func handleDisplayWake() {
        overlay.ignoreUntil = now().addingTimeInterval(2.5)      // stray wake events must not dismiss Black
        guard isAwake, mode != .normal, peekPrevious == nil else { return }
        if idleSeconds() < 1.5 {                                  // you touched the Mac: you're here
            if mode == .off { setMode(.normal, because: "You woke the display — screen back to Normal") }
            else {
                log("Display woke up — re-applying “\(mode.title)”")
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.reapplyBrightness() }
            }
            return
        }
        switch wakeBehavior {                                     // woke by itself (notification etc.)
        case .silent:
            log("Screen woke by itself (a notification?) — staying “\(mode.title)”")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.reapplyBrightness() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.afterWakeCheck() }
        case .peek: startPeek()
        case .visible: setMode(.normal, because: "Screen woke by itself — kept visible (your setting)")
        }
    }
    func startPeek() {
        let previous = mode
        setMode(.normal, because: "Screen woke by itself — showing it for \(Int(peekSeconds)) s", auto: true)
        peekPrevious = previous
        peekStart = now()
        let token = revertToken
        DispatchQueue.main.asyncAfter(deadline: .now() + peekSeconds) { [weak self] in self?.finishPeek(token) }
    }
    func finishPeek(_ token: Int) {
        guard token == revertToken, let previous = peekPrevious, isAwake else { return }
        peekPrevious = nil
        let elapsed = now().timeIntervalSince(peekStart)
        if idleSeconds() < elapsed - 0.3 { log("You touched the Mac during the peek — staying Normal"); return }
        setMode(previous, because: "No change in \(Int(peekSeconds)) s — back to “\(previous.title)”", auto: true)
    }
    func afterWakeCheck() {
        guard isAwake else { return }
        switch mode {
        case .off:
            if idleSeconds() >= 6 { log("Display woke on its own (a notification?) — sent back to sleep"); screenOffAction() }
            else { setMode(.normal, because: "You woke the display — screen back to Normal") }
        case .dim, .black: reapplyBrightness()
        case .normal: break
        }
    }
    func handleDisplaySleep() {
        if isAwake && mode != .off { log("Display went to sleep (Mac stays awake)") }
    }
    func handleUnlock() {
        guard isAwake, mode == .black || mode == .dim else { return }
        setMode(.normal, because: "You unlocked the Mac — screen back to Normal")
    }
    func handleThermal(_ s: ProcessInfo.ThermalState) {
        guard isAwake else { return }
        if s == .critical {
            setAwake(false, reason: "Keep awake OFF — Mac is critically hot, stopped to protect it")
            message = "Stopped because your Mac is very hot. Let it cool, then turn it on again."
        } else if s == .serious { log("Mac is running hot (thermal state: serious)") }
    }

    // MARK: Periodic checks
    func tick() {
        guard isAwake else { return }
        if let e = endDate, now() >= e {
            setAwake(false, reason: "Keep awake OFF — timer finished")
            message = "Timer finished — your Mac can sleep again."; return
        }
        if batteryThreshold > 0, let b = battery(), b.onBattery, b.percent < batteryThreshold {
            setAwake(false, reason: "Keep awake OFF — on battery at \(b.percent)% (guard: below \(batteryThreshold)%)")
            message = "Stopped: battery below \(batteryThreshold)%."
        }
        objectWillChange.send()
    }
    static func systemIdleSeconds() -> Double {
        let types: [CGEventType] = [.mouseMoved, .keyDown, .leftMouseDown, .scrollWheel]
        return types.map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }.min() ?? 999
    }
    static func readBattery() -> (percent: Int, onBattery: Bool)? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any],
                  let cap = d[kIOPSCurrentCapacityKey] as? Int,
                  let st = d[kIOPSPowerSourceStateKey] as? String else { continue }
            return (cap, st == kIOPSBatteryPowerValue)
        }
        return nil
    }
    var remainingText: String? { endDate.map { formatRemaining($0.timeIntervalSince(now())) } }

    // MARK: Lid-closed mode (admin rights are requested by macOS itself)
    func refreshLid() { lidModeOn = Pmset.sleepDisabled(in: Pmset.run(["-g"])) }
    /// Runs `pmset disablesleep` through the standard macOS password dialog. Injectable for tests.
    var adminRunner: (Bool) -> (ok: Bool, err: String) = AwakeEngine.runAdmin
    static func runAdmin(_ on: Bool) -> (ok: Bool, err: String) {
        let p = Process(), errPipe = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", "do shell script \"/usr/bin/pmset -a disablesleep \(on ? 1 : 0)\" with administrator privileges"]
        p.standardOutput = Pipe(); p.standardError = errPipe
        do { try p.run() } catch { return (false, "could not start osascript: \(error.localizedDescription)") }
        let data = errPipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus == 0, String(data: data, encoding: .utf8) ?? "")
    }

    func setLidMode(_ on: Bool) {
        guard !lidBusy else { return }
        lidBusy = true
        message = nil
        log("Lid-closed mode: asking macOS for permission to turn it \(on ? "ON" : "OFF")…")
        NSApp.activate(ignoringOtherApps: true)          // so the password dialog comes to the front
        let runner = adminRunner
        DispatchQueue.global().async {
            let r = runner(on)
            DispatchQueue.main.async {
                self.lidBusy = false
                self.refreshLid()
                if r.ok && self.lidModeOn == on {
                    self.log("Lid-closed mode \(on ? "ON" : "OFF")")
                } else if r.ok {
                    self.log("Lid-closed command ran, but macOS still reports it \(self.lidModeOn ? "ON" : "OFF")")
                    self.message = "macOS didn't apply the lid-closed setting. Please try again."
                } else {
                    let cancelled = r.err.contains("-128") || r.err.lowercased().contains("cancel")
                    let why = cancelled ? "password prompt cancelled" : String(r.err.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120))
                    self.log("Lid-closed mode change failed — \(why)")
                    self.message = cancelled ? "Lid-closed mode wasn't changed — the password prompt was cancelled."
                                             : "Lid-closed mode couldn't be changed. Details are in Recent activity (About & Help)."
                }
            }
        }
    }
    /// Synchronous variant used at quit so we never leave lid mode on by accident.
    private func setLidModeBlocking(_ on: Bool) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", "do shell script \"/usr/bin/pmset -a disablesleep \(on ? 1 : 0)\" with administrator privileges"]
        p.standardOutput = Pipe(); p.standardError = Pipe()
        if (try? p.run()) != nil { p.waitUntilExit() }
        refreshLid()
    }

    // MARK: Login item
    func refreshLogin() { launchAtLogin = SMAppService.mainApp.status == .enabled }
    func setLaunchAtLogin(_ on: Bool) {
        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
        catch { message = "Couldn't change the login item: \(error.localizedDescription)" }
        refreshLogin()
        if on && SMAppService.mainApp.status == .requiresApproval {
            message = "Almost done — switch AwakeBar on in System Settings → General → Login Items."
            SMAppService.openSystemSettingsLoginItems()
        }
    }
    func dismissWelcome() { defaults.set(true, forKey: "seenWelcome"); showWelcome = false }

    // MARK: Shutdown
    func shutdown() {
        overlay.hide()
        restoreBrightness()
        release(&sysAssert); release(&dispAssert)
        isAwake = false
        ticker?.invalidate()
        if lidModeOn { setLidModeBlocking(false) }
    }
}
