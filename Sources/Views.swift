import SwiftUI

let appVersion = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "dev"
let appBuild = (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "0"

// MARK: - Menu-bar panel, in the style of macOS's own Wi-Fi / Sound / Weather panels
struct HeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value += nextValue() }
}

struct PopoverRoot: View {
    @ObservedObject var engine: AwakeEngine
    var height: CGFloat = PopoverRoot.fittingHeight()
    /// Called with the height the content needs (never more than `height`).
    var onHeight: ((CGFloat) -> Void)? = nil
    var onAbout: () -> Void = {}
    @State private var fitted: CGFloat?

    static let width: CGFloat = 290
    static func fittingHeight() -> CGFloat {
        let avail = (NSScreen.screens.first?.visibleFrame.height ?? 700) - 24
        return max(320, min(640, avail))
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            MainView(engine: engine, onAbout: onAbout)
                .background(GeometryReader { g in Color.clear.preference(key: HeightKey.self, value: g.size.height) })
        }
        .frame(width: Self.width, height: fitted ?? height)
        .onPreferenceChange(HeightKey.self) { total in
            guard total > 0 else { return }
            let wanted = min(ceil(total), height)
            if fitted != wanted { fitted = wanted; onHeight?(wanted) }
        }
    }
}

/// A clickable line that highlights like a system menu item.
struct MenuLine<Content: View>: View {
    let action: () -> Void
    @ViewBuilder let content: () -> Content
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            content()
                .padding(.horizontal, 9).padding(.vertical, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.primary.opacity(hover ? 0.09 : 0)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .padding(.horizontal, 5)
    }
}

struct MainView: View {
    @ObservedObject var engine: AwakeEngine
    var onAbout: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            header
            if let msg = engine.message { notice(msg, dismiss: { engine.message = nil }) }
            if engine.lidModeOn && !engine.isAwake {
                notice("Lid-closed mode is still on, so your Mac won't sleep when closed.", dismiss: nil)
            }
            if engine.showWelcome { welcome }

            separator
            sectionTitle("Keep Awake For")
            Picker("Keep awake for", selection: $engine.durationMinutes) {
                Text("∞").tag(0); Text("30m").tag(30); Text("1h").tag(60); Text("2h").tag(120); Text("4h").tag(240); Text("8h").tag(480)
            }
            .pickerStyle(.segmented).labelsHidden().padding(.horizontal, 12)

            separator
            sectionTitle("Screen")
            ForEach(ScreenMode.allCases) { modeRow($0) }
            if !engine.hasBuiltinDisplay { caption("No built-in display found, so Dim has no effect.") }
            if engine.mode != .normal {
                line("If the Screen Wakes Itself", nil) {
                    Picker("When the screen wakes by itself", selection: $engine.wakeBehavior) {
                        ForEach(WakeBehavior.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden().controlSize(.small).fixedSize()
                }
                .padding(.top, 3)
            }

            separator
            line("Stay Awake with Lid Closed", engine.lidBusy ? "Waiting for your password…" : "Requires password") {
                toggle("Stay awake with lid closed", Binding(get: { engine.lidModeOn }, set: { engine.setLidMode($0) }))
                    .disabled(engine.lidBusy)
            }
            line("Battery Guard", nil) {
                Picker("Battery guard: stop when unplugged and below", selection: $engine.batteryThreshold) {
                    Text("Off").tag(0); Text("Below 10%").tag(10); Text("Below 20%").tag(20); Text("Below 30%").tag(30)
                }
                .labelsHidden().controlSize(.small).fixedSize()
            }
            line("Open at Login", nil) {
                toggle("Open at login", Binding(get: { engine.launchAtLogin }, set: { engine.setLaunchAtLogin($0) }))
            }

            separator
            MenuLine(action: onAbout) { Text("About AwakeBar…").font(.system(size: 13)) }
            MenuLine(action: { NSApp.terminate(nil) }) {
                HStack { Text("Quit AwakeBar"); Spacer(); Text("⌘Q").foregroundStyle(.secondary) }.font(.system(size: 13))
            }
            .keyboardShortcut("q")
        }
        .padding(.top, 10).padding(.bottom, 6)
        .frame(width: PopoverRoot.width)
    }

    var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text("AwakeBar").font(.system(size: 13, weight: .bold))
                TimelineView(.periodic(from: .now, by: 15)) { _ in
                    Text(engine.isAwake ? "Awake · " + (engine.remainingText ?? "until you turn it off") : "Off · Mac sleeps normally")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Toggle("Keep Mac awake", isOn: Binding(get: { engine.isAwake }, set: { engine.setAwake($0) }))
                .labelsHidden().toggleStyle(.switch)
        }
        .padding(.horizontal, 14)
    }

    func modeRow(_ m: ScreenMode) -> some View {
        let selected = engine.mode == m
        let note = ["", "Very low", "Click to exit", "Mac keeps running"][m.rawValue]
        return MenuLine(action: { engine.setMode(m) }) {
            HStack(spacing: 9) {
                Image(systemName: m.symbol).font(.system(size: 12, weight: .medium))
                    .foregroundStyle(selected ? Color.white : Color.primary)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(selected ? Color(nsColor: .systemBlue) : Color.primary.opacity(0.09)))
                Text(m.title).font(.system(size: 13))
                Spacer()
                Text(note).font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
        .help(m.blurb)
        .accessibilityLabel("Screen \(m.title)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    var welcome: some View {
        VStack(alignment: .leading, spacing: 3) {
            separator
            HStack {
                Text("Welcome").font(.system(size: 13, weight: .semibold))
                Spacer()
                Button("Got It") { engine.dismissWelcome() }.controlSize(.small)
            }
            .padding(.horizontal, 14)
            caption("No special permissions needed. Your password is asked only for lid-closed mode.")
        }
    }

    var separator: some View { Divider().padding(.horizontal, 14).padding(.vertical, 5) }

    func sectionTitle(_ t: String) -> some View {
        Text(t).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
            .padding(.horizontal, 14).padding(.bottom, 2).accessibilityAddTraits(.isHeader)
    }

    func caption(_ t: String) -> some View {
        Text(t).font(.system(size: 11)).foregroundStyle(.secondary).padding(.horizontal, 14).fixedSize(horizontal: false, vertical: true)
    }

    func toggle(_ label: String, _ value: Binding<Bool>) -> some View {
        Toggle(label, isOn: value).labelsHidden().toggleStyle(.switch).controlSize(.mini)
    }

    func line<T: View>(_ name: String, _ note: String?, @ViewBuilder trailing: () -> T) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.system(size: 13))
                if let note { Text(note).font(.system(size: 11)).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 4)
            trailing()
        }
        .padding(.horizontal, 14).padding(.vertical, 3)
    }

    func notice(_ text: String, dismiss: (() -> Void)?) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color(nsColor: .systemOrange))
            Text(text).font(.system(size: 11)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let dismiss { Button(action: dismiss) { Image(systemName: "xmark") }.buttonStyle(.plain).accessibilityLabel("Dismiss") }
        }
        .padding(.horizontal, 14).padding(.top, 6)
    }
}

/// Small drawn laptop for the About window (no image files needed).
struct LaptopArt: View {
    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.black)
                LinearGradient(colors: [Color(red: 0.10, green: 0.20, blue: 0.55), Color(red: 0.35, green: 0.55, blue: 0.95)],
                               startPoint: .top, endPoint: .bottom)
                    .clipShape(RoundedRectangle(cornerRadius: 3)).padding(4)
            }
            .frame(width: 112, height: 74)
            RoundedRectangle(cornerRadius: 3).fill(Color.gray).frame(width: 138, height: 7)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - About
struct AboutView: View {
    @ObservedObject var engine: AwakeEngine
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 5) {
                LaptopArt()
                Text("AwakeBar").font(.system(size: 20, weight: .bold)).padding(.top, 4)
                Text("Version \(appVersion) (build \(appBuild))").font(.system(size: 11)).foregroundStyle(.secondary)
                Text("Keeps your Mac awake and reachable — for example while an AI coding tool or another app works and you check in from your phone — and lets you dim or blacken the screen.")
                    .font(.system(size: 12)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)

            block("What each control does", [
                ("Keep Mac awake", "Stops idle sleep. Same mechanism as the built-in `caffeinate` command."),
                ("Duration", "Turns itself off after 30 min – 8 h, or never (∞)."),
                ("Screen · Normal", "Display stays on at your usual brightness."),
                ("Screen · Dim", "Built-in display drops to about 8% brightness."),
                ("Screen · Black", "Backlight to 0 and a black cover over every screen. Click or press any key to bring it back."),
                ("Screen · Off", "Screen sleeps immediately; the Mac keeps running. Moving the mouse wakes the screen."),
                ("Lid closed", "Runs `pmset disablesleep` so the Mac keeps running with the lid shut. Needs your admin password."),
                ("Battery guard", "Turns everything off if you're on battery below 10, 20 or 30%."),
                ("Open at login", "Starts AwakeBar when you sign in. Off by default."),
            ])
            block("When your Mac wakes, locks or gets hot", [
                ("Screen wakes by itself", "For example when a “task done” notification arrives. In Dim, Black or Off you choose: Stay hidden (re-apply right away; Off sleeps again in ~3 s), Peek 6 s (show it normally, then return if you haven't touched the Mac or changed a setting), or Stay visible (switch to Normal)."),
                ("What it can't know", "AwakeBar can't tell which app caused the wake — any unattended screen wake is treated the same."),
                ("You unlock the Mac", "Dim or Black return to Normal so you can see your screen."),
                ("Never switches off silently", "It turns itself off only for: your timer, the battery guard, or a critically hot Mac — always shown in Recent activity below."),
                ("Mac slept anyway", "Closing the lid or choosing Sleep still sleeps the Mac unless lid-closed mode is on. AwakeBar logs it and keeps working after wake."),
            ])
            block("Using it from your phone", [
                ("1", "Plug in the charger and join a stable Wi-Fi network."),
                ("2", "Turn on Keep Mac awake. Choose Black or Off to save the screen."),
                ("3", "If you'll close the lid, also enable lid-closed mode."),
                ("4", "Open your remote tool on the phone. The Mac must stay online."),
            ])
            block("Permissions", [
                ("None needed", "No Accessibility, Screen Recording, Full Disk Access or notifications."),
                ("One password prompt", "Only if you enable lid-closed mode, and only to run one `pmset` setting."),
                ("Open at login", "macOS may ask you to switch AwakeBar on once in System Settings → General → Login Items."),
            ])
            block("Privacy & security", [
                ("No network", "AwakeBar never connects to the internet and collects no data."),
                ("Stored locally", "Only your duration, battery and brightness settings."),
                ("Password", "Only the lid-closed option asks for it, via the standard macOS dialog. AwakeBar never sees or stores it."),
                ("Cleans up", "On quit it restores brightness and turns lid-closed mode back off."),
            ])
            block("Limits & safety", [
                ("Heat", "A running Mac in a closed bag or case can overheat. Use lid-closed mode in open air."),
                ("Power", "Staying awake uses battery. Prefer charging."),
                ("Dim", "Controls the built-in display only; external monitors are covered by Black."),
                ("Brightness API", "Uses an undocumented macOS interface that Apple may change. Other features keep working if it does."),
                ("Not covered", "Sleep forced by overheating, a dead battery, or a shutdown."),
            ])
            block("Troubleshooting", [
                ("Brightness stuck low", "Choose Normal, or reopen AwakeBar — it restores your saved level."),
                ("Mac won't sleep", "Run `pmset -g assertions` in Terminal to see what holds it awake."),
                ("Lid mode stuck on", "Toggle it off here, or run `sudo pmset -a disablesleep 0`."),
                ("Blocked or “damaged” on first open", "This free app isn't notarized by Apple. Run `xattr -dr com.apple.quarantine /Applications/AwakeBar.app` in Terminal, or use System Settings → Privacy & Security → Open Anyway."),
                ("Uninstall", "Quit AwakeBar, delete it from Applications. If lid mode was on, run `sudo pmset -a disablesleep 0`."),
            ])
            block("Recent activity", engine.events.isEmpty
                  ? [("—", "Nothing yet. AwakeBar records when and why it changes state.")]
                  : engine.events.prefix(12).map { (AwakeEngine.clock($0.date), $0.text) })
            Text("Runs on macOS 13 or later, on Apple Silicon (M1–M5) and Intel Macs. Provided as is, without warranty.")
                .font(.system(size: 10)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    func symbol(for name: String, in section: String) -> String {
        let known = ["Keep Mac awake": "bolt.fill", "Duration": "clock.fill", "Screen · Normal": "sun.max.fill", "Screen · Dim": "sun.min.fill",
                     "Screen · Black": "moon.fill", "Screen · Off": "display", "Lid closed": "laptopcomputer", "Battery guard": "battery.100.bolt",
                     "Open at login": "power", "None needed": "checkmark.shield.fill", "One password prompt": "key.fill", "No network": "wifi.slash",
                     "Stored locally": "internaldrive.fill", "Password": "lock.fill", "Cleans up": "arrow.uturn.backward", "Heat": "thermometer.medium",
                     "Power": "powerplug.fill", "Dim": "sun.min.fill"]
        if let s = known[name] { return s }
        if section.hasPrefix("When") { return "bell.fill" }
        if section == "Using it from your phone" { return "\(name).circle.fill" }
        if section == "Recent activity" { return "clock.arrow.circlepath" }
        return "questionmark.circle.fill"
    }

    func tileColor(_ name: String) -> Color {
        let colours: [NSColor] = [.systemBlue, .systemIndigo, .systemOrange, .systemPurple, .systemTeal, .systemPink, .systemGreen]
        return Color(nsColor: colours[name.unicodeScalars.reduce(0) { $0 + Int($1.value) } % colours.count])
    }

    func block(_ title: String, _ rows: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 13, weight: .semibold)).fixedSize(horizontal: false, vertical: true).padding(.leading, 4).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(rows.indices, id: \.self) { i in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: symbol(for: rows[i].0, in: title))
                            .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
                            .frame(width: 22, height: 22)
                            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(tileColor(rows[i].0)))
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) {
                            if title != "Using it from your phone" { Text(rows[i].0).font(.system(size: 13)).fixedSize(horizontal: false, vertical: true) }
                            Text(.init(rows[i].1)).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 7).padding(.horizontal, 10)
                    if i < rows.count - 1 { Divider().padding(.leading, 42) }
                }
            }
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.045)))
        }
    }
}
