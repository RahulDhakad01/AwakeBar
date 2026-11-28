import SwiftUI

let appVersion = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "dev"
let appBuild = (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "0"

// MARK: - Design tokens (soft lavender, pastel tiles, ink selection) for light and dark
extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
extension Color {
    static func dyn(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { a in NSColor(hex: a.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light) })
    }
}
enum Theme {
    static let bg = Color.dyn(0xF1ECFC, 0x15121D)
    static let card = Color.dyn(0xFFFFFF, 0x221D2F)
    static let text = Color.dyn(0x17131F, 0xF5F3FB)
    static let muted = Color.dyn(0x58516B, 0xBEB7D1)
    static let ink = Color.dyn(0x17131F, 0xF5F3FB)          // selected pills and primary button
    static let onInk = Color.dyn(0xFFFFFF, 0x17131F)
    static let hero = Color.dyn(0xD8C3F7, 0xCDB5F5)
    static let onHero = Color(nsColor: NSColor(hex: 0x17131F))
    static let iconTile = Color.dyn(0xECE6FD, 0x342A52)
    static let icon = Color.dyn(0x4B32C3, 0xCBBBFF)
    static let yellow = Color.dyn(0xFDEBB0, 0x473D1E)
    static let peach = Color.dyn(0xFBD8C8, 0x4B3025)
    static let mint = Color.dyn(0xCBEBE1, 0x1E423A)
    static let blue = Color.dyn(0xD4E7FC, 0x203553)
    static let pink = Color.dyn(0xF3D5E4, 0x48273B)
    static let lilac = Color.dyn(0xE3D6FA, 0x372A55)
}
extension Font {
    static func ui(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight, design: .rounded) }
}

/// Pastel pill / tile; the selected one turns solid ink.
struct Pill: View {
    let title: String
    var sub: String? = nil
    var symbol: String? = nil
    let tint: Color
    var height: CGFloat = 46
    var a11y: String? = nil
    let selected: Bool
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                if let symbol { Image(systemName: symbol).font(.system(size: 16, weight: .semibold)) }
                Text(title).font(.ui(symbol == nil && sub != nil ? 15 : 11.5, .bold)).lineLimit(1).minimumScaleFactor(0.75)
                if let sub { Text(sub).font(.ui(9.5, .medium)) }
            }
            .frame(maxWidth: .infinity, minHeight: height)
            .foregroundColor(selected ? Theme.onInk : Theme.text)
            .background(RoundedRectangle(cornerRadius: min(16, height / 2), style: .continuous).fill(selected ? Theme.ink : tint))
            .overlay(RoundedRectangle(cornerRadius: min(16, height / 2), style: .continuous)
                .strokeBorder(Theme.text.opacity(hover && !selected ? 0.45 : 0.08), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.14), value: selected)
        .accessibilityLabel(a11y ?? title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct IconTile: View {
    let symbol: String
    var size: CGFloat = 30
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.47, weight: .semibold))
            .foregroundColor(Theme.icon)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.32, style: .continuous).fill(Theme.iconTile))
            .accessibilityHidden(true)
    }
}

extension View {
    func card(_ radius: CGFloat = 20) -> some View {
        background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Theme.card))
    }
}

enum Tab: String, CaseIterable, Identifiable { case controls = "Home", about = "About"; var id: String { rawValue } }

struct PopoverRoot: View {
    @ObservedObject var engine: AwakeEngine
    @State private var tab: Tab = .controls
    var height: CGFloat = PopoverRoot.fittingHeight()
    var startTab: Tab? = nil

    static let width: CGFloat = 300
    static func fittingHeight() -> CGFloat {
        let avail = (NSScreen.screens.first?.visibleFrame.height ?? 700) - 24
        return max(360, min(612, avail))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView(.vertical, showsIndicators: false) {
                Group { if tab == .controls { MainView(engine: engine) } else { AboutView(engine: engine) } }
                    .padding(.horizontal, 14).padding(.bottom, 10)
            }
            navBar
        }
        .frame(width: Self.width, height: height)
        .foregroundColor(Theme.text)
        .background(Theme.bg)
        .onAppear { if let t = startTab { tab = t } }
    }

    var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "cup.and.saucer.fill").font(.system(size: 16, weight: .semibold)).foregroundColor(Theme.onHero)
                .frame(width: 38, height: 38).background(Circle().fill(Theme.hero)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("AwakeBar").font(.ui(16, .bold))
                HStack(spacing: 5) {
                    Circle().fill(engine.isAwake ? Color.dyn(0x137A52, 0x5CE0A5) : Theme.muted).frame(width: 7, height: 7)
                    Text(engine.isAwake ? "Awake" : "Sleep allowed").font(.ui(11, .medium)).foregroundColor(Theme.muted)
                }
                .accessibilityElement(children: .combine)
            }
            Spacer()
            Button { NSApp.terminate(nil) } label: {
                Image(systemName: "power").font(.system(size: 13, weight: .bold))
                    .frame(width: 34, height: 34).background(Circle().fill(Theme.card))
            }
            .buttonStyle(.plain).keyboardShortcut("q").help("Quit AwakeBar").accessibilityLabel("Quit AwakeBar")
        }
        .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 8)
    }

    var navBar: some View {
        HStack(spacing: 4) {
            ForEach(Tab.allCases) { t in
                Button { tab = t } label: {
                    HStack(spacing: 6) {
                        Image(systemName: t == .controls ? "house.fill" : "info.circle.fill")
                        Text(t.rawValue)
                    }
                    .font(.ui(12, .bold))
                    .padding(.horizontal, 18).padding(.vertical, 8)
                    .foregroundColor(tab == t ? Theme.onInk : Theme.text)
                    .background(Capsule().fill(tab == t ? Theme.ink : Color.clear))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(tab == t ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Capsule().fill(Theme.card))
        .shadow(color: .black.opacity(0.14), radius: 8, y: 2)
        .padding(.vertical, 8)
    }
}

struct MainView: View {
    @ObservedObject var engine: AwakeEngine
    private let durations: [(String, String, Int, Color, String)] = [
        ("∞", "always", 0, Theme.lilac, "No time limit"), ("30", "min", 30, Theme.pink, "30 minutes"), ("1", "hour", 60, Theme.yellow, "1 hour"),
        ("2", "hours", 120, Theme.mint, "2 hours"), ("4", "hours", 240, Theme.blue, "4 hours"), ("8", "hours", 480, Theme.peach, "8 hours")]
    private let modeTints: [Color] = [Theme.yellow, Theme.blue, Theme.lilac, Theme.mint]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let msg = engine.message { banner(msg, dismiss: { engine.message = nil }) }
            if engine.lidModeOn && !engine.isAwake {
                banner("Lid-closed mode is still ON, so your Mac won't sleep when closed.", dismiss: nil)
            }
            if engine.showWelcome { welcome }
            hero
            title("Keep awake for")
            HStack(spacing: 5) {
                ForEach(durations, id: \.2) { big, small, minutes, tint, name in
                    Pill(title: big, sub: small, tint: tint, height: 46, a11y: name, selected: engine.durationMinutes == minutes) {
                        engine.durationMinutes = minutes
                    }
                }
            }
            title("Screen")
            HStack(spacing: 6) {
                ForEach(ScreenMode.allCases) { m in
                    Pill(title: m.title, symbol: m.symbol, tint: modeTints[m.rawValue], height: 52, a11y: "Screen \(m.title)", selected: engine.mode == m) {
                        engine.setMode(m)
                    }
                }
            }
            Text(engine.hasBuiltinDisplay ? engine.mode.blurb : "No built-in display found, so Dim has no effect. Black still works.")
                .font(.ui(11)).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true)
            if engine.mode != .normal {
                Text("If the screen wakes itself").font(.ui(11, .semibold))
                HStack(spacing: 5) {
                    ForEach(WakeBehavior.allCases) { b in
                        Pill(title: b.title, tint: Theme.card, height: 28, selected: engine.wakeBehavior == b) { engine.wakeBehavior = b }
                    }
                }
            }
            VStack(spacing: 0) {
                row("laptopcomputer", "Lid closed", engine.lidBusy ? "Waiting for your password…" : "Asks password") {
                    toggle("Stay awake with lid closed", Binding(get: { engine.lidModeOn }, set: { engine.setLidMode($0) }))
                        .disabled(engine.lidBusy)
                }
                Divider().padding(.leading, 52)
                row("battery.100.bolt", "Battery guard", nil) {
                    HStack(spacing: 3) {
                        ForEach([0, 10, 20, 30], id: \.self) { level in
                            Pill(title: level == 0 ? "Off" : "\(level)%", tint: Theme.iconTile, height: 24,
                                 a11y: level == 0 ? "Battery guard off" : "Stop below \(level) percent", selected: engine.batteryThreshold == level) {
                                engine.batteryThreshold = level
                            }
                        }
                    }
                    .frame(width: 122)
                }
                Divider().padding(.leading, 52)
                row("power", "Open at login", nil) {
                    toggle("Open at login", Binding(get: { engine.launchAtLogin }, set: { engine.setLaunchAtLogin($0) }))
                }
            }
            .card()
        }
    }

    var hero: some View {
        let on = engine.isAwake
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(on ? "Staying\nawake" : "Keep your\nMac awake").font(.ui(19, .bold)).fixedSize(horizontal: false, vertical: true)
                TimelineView(.periodic(from: .now, by: 15)) { _ in
                    Text(on ? (engine.remainingText ?? "Until you turn it off") : "Off — sleeps normally").font(.ui(11.5, .medium))
                }
            }
            .foregroundColor(on ? Theme.onHero : Theme.text)
            Spacer(minLength: 4)
            Button { engine.setAwake(!on) } label: {
                Image(systemName: "power").font(.system(size: 21, weight: .bold))
                    .foregroundColor(on ? .white : Theme.onInk)
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(on ? Color(nsColor: NSColor(hex: 0x17131F)) : Theme.ink))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(on ? "Turn keep awake off" : "Turn keep awake on")
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(on ? Theme.hero : Theme.card))
        .animation(.easeOut(duration: 0.18), value: on)
    }

    var welcome: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("Welcome 👋").font(.ui(13, .bold))
                Spacer()
                Button("Got it") { engine.dismissWelcome() }.buttonStyle(.plain).font(.ui(12, .bold)).foregroundColor(Theme.icon)
            }
            Text("No special permissions needed. Your password is asked only for lid-closed mode. Tap the round button to start.")
                .font(.ui(11)).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true)
        }
        .padding(12).card(16)
    }

    func toggle(_ label: String, _ value: Binding<Bool>) -> some View {
        Toggle(label, isOn: value).labelsHidden().toggleStyle(.switch).controlSize(.small).tint(Color.dyn(0x4B32C3, 0x9C82FF))
    }

    func row<T: View>(_ symbol: String, _ name: String, _ caption: String?, @ViewBuilder trailing: () -> T) -> some View {
        HStack(spacing: 10) {
            IconTile(symbol: symbol)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.ui(12.5, .semibold)).lineLimit(1).fixedSize()
                if let caption { Text(caption).font(.ui(10)).foregroundColor(Theme.muted).lineLimit(1) }
            }
            Spacer(minLength: 4)
            trailing()
        }
        .padding(.vertical, 6).padding(.horizontal, 10)
    }

    func title(_ t: String) -> some View {
        Text(t).font(.ui(13, .bold)).padding(.leading, 2).padding(.bottom, -3).accessibilityAddTraits(.isHeader)
    }

    func banner(_ text: String, dismiss: (() -> Void)?) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
            Text(text).font(.ui(11, .medium)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let dismiss { Button(action: dismiss) { Image(systemName: "xmark") }.buttonStyle(.plain).accessibilityLabel("Dismiss") }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.peach))
    }
}

/// Small drawn laptop for the About card (no image files needed).
struct LaptopArt: View {
    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color(nsColor: NSColor(hex: 0x17131F)))
                ZStack {
                    LinearGradient(colors: [Color(nsColor: NSColor(hex: 0x2A1459)), Color(nsColor: NSColor(hex: 0x6C3FD1))], startPoint: .top, endPoint: .bottom)
                    Path { p in
                        p.move(to: CGPoint(x: -4, y: 38))
                        p.addCurve(to: CGPoint(x: 84, y: 16), control1: CGPoint(x: 28, y: 6), control2: CGPoint(x: 46, y: 48))
                    }
                    .stroke(Color(nsColor: NSColor(hex: 0xCDB5F5)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                }
                .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous)).padding(3)
            }
            .frame(width: 82, height: 54)
            RoundedRectangle(cornerRadius: 3).fill(Color.dyn(0x9A93AD, 0xA79FBC)).frame(width: 100, height: 6)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - About
struct AboutView: View {
    @ObservedObject var engine: AwakeEngine
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 10) {
                LaptopArt()
                Text("What is AwakeBar?").font(.ui(16, .bold))
                Text("Keeps your MacBook awake and reachable — so you can use an AI coding tool or another app from your phone while the Mac sits on a desk — and lets you dim or blacken the screen to save power.")
                    .font(.ui(11.5)).foregroundColor(Theme.muted).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                Text("Version \(appVersion) (build \(appBuild))").font(.ui(10, .medium)).foregroundColor(Theme.muted)
            }
            .frame(maxWidth: .infinity).padding(14).card()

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
                .font(.ui(10)).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true)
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

    func block(_ title: String, _ rows: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.ui(14, .bold)).padding(.leading, 2).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(rows.indices, id: \.self) { i in
                    HStack(alignment: .top, spacing: 10) {
                        IconTile(symbol: symbol(for: rows[i].0, in: title))
                        VStack(alignment: .leading, spacing: 1) {
                            if title != "Using it from your phone" { Text(rows[i].0).font(.ui(12, .bold)) }
                            Text(.init(rows[i].1)).font(.ui(11)).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 8).padding(.horizontal, 12)
                    if i < rows.count - 1 { Divider().padding(.leading, 52) }
                }
            }
            .card()
        }
    }
}
