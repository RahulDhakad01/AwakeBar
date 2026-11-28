import Cocoa

/// Headless checks run with `AwakeBar --selftest`. Exit code 0 = all passed.
enum SelfTest {
    static var failures = 0
    static func check(_ name: String, _ ok: @autoclosure () -> Bool, _ detail: String = "") {
        let r = ok()
        print((r ? "PASS" : "FAIL") + "  " + name + (r || detail.isEmpty ? "" : "  [\(detail)]"))
        if !r { failures += 1 }
    }
    /// Only this test process's own assertions — other running copies of AwakeBar must not affect the result.
    static func assertions() -> String {
        let mine = "pid \(ProcessInfo.processInfo.processIdentifier)("
        return Pmset.run(["-g", "assertions"]).split(separator: "\n").filter { $0.contains(mine) }.joined(separator: "\n")
    }

    static func run() -> Int32 {
        print("AwakeBar self-test · arch \(arch()) · macOS \(ProcessInfo.processInfo.operatingSystemVersionString)")
        let suite = "local.awakebar.selftest"
        UserDefaults().removePersistentDomain(forName: suite)
        let e = AwakeEngine(defaults: UserDefaults(suiteName: suite)!, startTimers: false)
        e.screenOffAction = {}                       // never actually sleep the display in tests
        e.battery = { nil }

        // Pure parsing
        check("pmset parser: SleepDisabled 1", Pmset.sleepDisabled(in: " SleepDisabled\t\t1\n sleep 1\n"))
        check("pmset parser: SleepDisabled 0", !Pmset.sleepDisabled(in: " SleepDisabled\t\t0\n"))
        check("pmset parser: absent", !Pmset.sleepDisabled(in: " sleep 1\n displaysleep 5\n"))
        check("remaining format", formatRemaining(90 * 60) == "1h 30m left" && formatRemaining(29 * 60 + 1) == "30m left")

        // Assertions
        check("starts off", !e.isAwake && e.mode == .normal)
        e.setAwake(true)
        var a = assertions()
        check("system assertion held when ON", a.contains(AwakeEngine.sysAssertName))
        check("display assertion held in Normal", a.contains(AwakeEngine.dispAssertName))
        e.setMode(.off)
        a = assertions()
        check("Screen Off keeps system assertion", a.contains(AwakeEngine.sysAssertName))
        check("Screen Off releases display assertion", !a.contains(AwakeEngine.dispAssertName))
        e.setMode(.normal)
        check("back to Normal re-holds display assertion", assertions().contains(AwakeEngine.dispAssertName))
        e.setAwake(false)
        a = assertions()
        check("all assertions released when OFF", !a.contains(AwakeEngine.sysAssertName) && !a.contains(AwakeEngine.dispAssertName))

        // Choosing a screen mode while off turns awake on
        e.setMode(.off)
        check("picking a screen mode while OFF turns ON", e.isAwake)
        e.setAwake(false)

        // Timer
        e.durationMinutes = 30
        e.setAwake(true)
        check("timer sets end date", e.endDate != nil && abs(e.endDate!.timeIntervalSinceNow - 1800) < 5)
        e.now = { Date().addingTimeInterval(29 * 60) }; e.tick()
        check("still awake before timer ends", e.isAwake)
        e.now = { Date().addingTimeInterval(31 * 60) }; e.tick()
        check("turns off after timer ends", !e.isAwake && e.message != nil)
        check("timer stop is logged with its reason", e.events.first?.text.contains("timer finished") == true)
        e.now = Date.init; e.message = nil
        e.durationMinutes = 0
        e.setAwake(true)
        check("duration ∞ has no end date", e.endDate == nil)
        e.setAwake(false)

        // Battery guard
        e.batteryThreshold = 20
        e.battery = { (10, true) }; e.setAwake(true); e.tick()
        check("battery guard stops at 10% on battery", !e.isAwake)
        check("battery stop is logged with its reason", e.events.first?.text.contains("battery") == true)
        e.battery = { (10, false) }; e.setAwake(true); e.tick()
        check("battery guard ignores charging", e.isAwake)
        e.batteryThreshold = 0; e.battery = { (3, true) }; e.tick()
        check("battery guard Off respected", e.isAwake)
        e.setAwake(false)

        // Black overlay
        e.setMode(.black)
        check("black cover on every screen", e.overlay.count == NSScreen.screens.count && e.overlay.count > 0,
              "windows=\(e.overlay.count) screens=\(NSScreen.screens.count)")
        e.setMode(.normal)
        check("black cover removed", e.overlay.count == 0)

        // Brightness round trip (real hardware, brief flicker)
        if e.hasBuiltinDisplay, let original = e.brightness.get() {
            e.setMode(.dim)
            let dimmed = e.brightness.get() ?? -1
            check("dim lowers brightness", dimmed < 0.2, "dimmed=\(dimmed)")
            e.setMode(.black)
            e.setMode(.normal)
            let back = e.brightness.get() ?? -1
            check("brightness restored after dim→black→normal", abs(back - original) < 0.03, "orig=\(original) back=\(back)")
        } else {
            print("SKIP  brightness (no built-in display / API unavailable)")
        }

        // Wake / unlock / sleep / heat scenarios
        var resleeps = 0
        e.screenOffAction = { resleeps += 1 }
        e.setAwake(true); e.setMode(.off); resleeps = 0
        e.idleSeconds = { 30 }; e.afterWakeCheck()
        check("Screen Off: display woken by a notification is sent back to sleep", resleeps == 1 && e.mode == .off && e.isAwake)
        e.idleSeconds = { 1 }; e.afterWakeCheck()
        check("Screen Off: you woke it yourself → Normal, still awake", e.mode == .normal && e.isAwake && resleeps == 1)
        e.setMode(.black)
        e.handleUnlock()
        check("unlocking leaves Black → Normal, still awake", e.mode == .normal && e.isAwake && e.overlay.count == 0)
        e.setMode(.black); e.handleDisplayWake()
        check("stray input right after a wake does not dismiss Black", !e.overlay.userInput() && e.mode == .black)
        e.overlay.ignoreUntil = .distantPast
        check("a real click later does dismiss Black", e.overlay.userInput() && e.mode == .normal && e.isAwake)
        e.setMode(.dim); e.handleDisplayWake()
        check("display wake never turns AwakeBar off", e.isAwake && e.mode == .dim)
        // Wake-alert behaviours (Peek / Stay visible / Stay hidden)
        e.idleSeconds = { 30 }; e.wakeBehavior = .peek; e.peekSeconds = 6
        e.setMode(.black); e.handleDisplayWake()
        check("Peek: screen shown normally right away", e.mode == .normal && e.isAwake)
        e.finishPeek(e.revertToken)
        check("Peek: untouched → back to Black", e.mode == .black && e.isAwake)
        e.handleDisplayWake()
        e.now = { Date().addingTimeInterval(6) }; e.idleSeconds = { 1 }
        e.finishPeek(e.revertToken)
        check("Peek: touched during peek → stays Normal", e.mode == .normal)
        e.now = Date.init; e.idleSeconds = { 30 }
        e.setMode(.dim); e.handleDisplayWake(); let t2 = e.revertToken; e.setMode(.black); e.finishPeek(t2)
        check("Peek: changing a setting during the peek cancels the revert", e.mode == .black)
        e.wakeBehavior = .visible; e.setMode(.off); e.handleDisplayWake()
        check("Stay visible: unattended wake → Normal", e.mode == .normal)
        e.wakeBehavior = .silent; e.setMode(.dim); e.handleDisplayWake()
        check("Stay hidden: mode unchanged", e.mode == .dim)
        e.idleSeconds = { 0.2 }; e.wakeBehavior = .peek; e.setMode(.off); e.handleDisplayWake()
        check("You woke the display yourself (any behaviour) → Normal", e.mode == .normal)
        e.wakeBehavior = .silent; e.idleSeconds = { 30 }
        check("Normal mode ignores wake behaviour", { e.handleDisplayWake(); return e.mode == .normal && e.isAwake }())
        e.setMode(.normal)
        e.handleWillSleep(); e.handleDidWake()
        check("sleep then wake keeps it ON and re-holds assertions", e.isAwake && assertions().contains(AwakeEngine.sysAssertName))
        check("sleep is recorded in the activity log", e.events.contains { $0.text.contains("went to sleep") })
        e.handleThermal(.serious)
        check("thermal 'serious' keeps it on", e.isAwake)
        e.handleThermal(.critical)
        check("thermal 'critical' turns it off with a message", !e.isAwake && e.message != nil && e.events.first?.text.contains("hot") == true)

        // Lid-closed toggle: failures must be visible, never silent
        func spin(_ s: Double) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }
        if !e.lidModeOn {
            e.adminRunner = { _ in (false, "execution error: User canceled. (-128)") }
            e.setLidMode(true); spin(0.6)
            check("lid toggle: cancelled password is reported and logged",
                  e.message?.contains("cancelled") == true && !e.lidBusy && e.events.first?.text.contains("cancelled") == true)
            e.adminRunner = { _ in (false, "boom") }; e.message = nil
            e.setLidMode(true); spin(0.6)
            check("lid toggle: other failures are logged with the reason", e.events.first?.text.contains("boom") == true && e.message != nil)
            e.adminRunner = { _ in (true, "") }; e.message = nil
            e.setLidMode(true); spin(0.6)
            check("lid toggle: 'success' that macOS didn't apply is detected", e.message?.contains("didn't apply") == true && !e.lidBusy)
        } else { print("SKIP  lid toggle tests (lid mode is currently on)") }

        // Shutdown cleanup
        e.setAwake(true)
        e.shutdown()
        a = assertions()
        check("shutdown releases assertions", !a.contains(AwakeEngine.sysAssertName) && !a.contains(AwakeEngine.dispAssertName))

        UserDefaults().removePersistentDomain(forName: suite)
        print(failures == 0 ? "\nALL PASSED" : "\n\(failures) FAILED")
        return failures == 0 ? 0 : 1
    }
    static func arch() -> String {
        #if arch(arm64)
        return "arm64"
        #else
        return "x86_64"
        #endif
    }
}
