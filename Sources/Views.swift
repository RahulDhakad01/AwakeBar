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
    static let bg = Color.dyn(0xF2F2F7, 0x1C1C1E)           // Apple grouped background
    static let card = Color.dyn(0xFFFFFF, 0x2C2C2E)         // secondary grouped background
    static let fill = Color.dyn(0xE9E9EE, 0x3A3A3C)         // unselected pill
    static let text = Color(nsColor: .labelColor)
    static let muted = Color(nsColor: .secondaryLabelColor)
    static let separator = Color(nsColor: .separatorColor)
    static let accent = Color(nsColor: .systemBlue)
    static let onAccent = Color.white
}

extension Font {
    static func ui(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight, design: .rounded) }
}

/// Pastel pill / tile; the selected one turns solid ink.
struct Pill: View {
    let title: String
    var sub: String? = nil
    var symbol: String? = nil
    var tint: Color = Theme.text
    var fill: Color = Theme.fill
    var height: CGFloat = 46
    var a11y: String? = nil
    let selected: Bool
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                if let symbol { Image(systemName: symbol).font(.system(size: 16, weight: .semibold)).foregroundColor(selected ? Theme.onAccent : tint) }
                Text(title).font(.ui(symbol == nil && sub != nil ? 15 : 11.5, .bold)).lineLimit(1).minimumScaleFactor(0.75)
                if let sub { Text(sub).font(.ui(9.5, .medium)) }
            }
            .frame(maxWidth: .infinity, minHeight: height)
            .foregroundColor(selected ? Theme.onAccent : Theme.text)
            .background(RoundedRectangle(cornerRadius: min(10, height / 2), style: .continuous).fill(selected ? Theme.accent : fill))
            .overlay(RoundedRectangle(cornerRadius: min(10, height / 2), style: .continuous)
                .strokeBorder(Theme.text.opacity(hover && !selected ? 0.3 : 0), lineWidth: 1))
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
    var size: CGFloat = 28
    var color: Color = Color(nsColor: .systemBlue)
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.47, weight: .semibold))
            .foregroundColor(.white)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous).fill(color))
            .accessibilityHidden(true)
    }
}

extension View {
    func card(_ radius: CGFloat = 12) -> some View {
        background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Theme.card))
    }
}

struct HeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value += nextValue() }
}
extension View {
    func measureHeight() -> some View {
        background(GeometryReader { g in Color.clear.preference(key: HeightKey.self, value: g.size.height) })
    }
}

enum Tab: String, CaseIterable, Identifiable { case controls = "Home", about = "About"; var id: String { rawValue } }

struct PopoverRoot: View {
    @ObservedObject var engine: AwakeEngine
    @State private var tab: Tab = .controls
    var height: CGFloat = PopoverRoot.fittingHeight()
    var startTab: Tab? = nil
    /// Called with the height the content needs (never more than `height`).
    var onHeight: ((CGFloat) -> Void)? = nil
    @State private var fitted: CGFloat?

    static let width: CGFloat = 300
    static func fittingHeight() -> CGFloat {
        let avail = (NSScreen.screens.first?.visibleFrame.height ?? 700) - 24
        return max(360, min(612, avail))
    }

    var body: some View {
        VStack(spacing: 0) {
            header.measureHeight()
            ScrollView(.vertical, showsIndicators: false) {
                Group { if tab == .controls { MainView(engine: engine) } else { AboutView(engine: engine) } }
                    .padding(.horizontal, 14).padding(.bottom, 2)
                    .measureHeight()
            }
            navBar.measureHeight()
        }
        .frame(width: Self.width, height: fitted ?? height)
        .onPreferenceChange(HeightKey.self) { total in
            guard total > 0 else { return }
            let wanted = min(ceil(total), height)
            if fitted != wanted { fitted = wanted; onHeight?(wanted) }
        }
        .foregroundColor(Theme.text)
        .background(Theme.bg)
        .onAppear { if let t = startTab { tab = t } }
    }

    var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "cup.and.saucer.fill").font(.system(size: 16, weight: .semibold)).foregroundColor(.white)
                .frame(width: 34, height: 34).background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.accent)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("AwakeBar").font(.ui(16, .bold))
                HStack(spacing: 5) {
                    Circle().fill(engine.isAwake ? Color(nsColor: .systemGreen) : Color(nsColor: .systemGray)).frame(width: 7, height: 7)
                    Text(engine.isAwake ? "Awake" : "Sleep allowed").font(.ui(11, .medium)).foregroundColor(Theme.muted)
                }
                .accessibilityElement(children: .combine)
            }
            Spacer()
            Button { NSApp.terminate(nil) } label: {
                Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundColor(Theme.muted)
                    .frame(width: 26, height: 26).background(Circle().fill(Theme.fill))
            }
            .buttonStyle(.plain).keyboardShortcut("q").help("Quit AwakeBar").accessibilityLabel("Quit AwakeBar")
        }
        .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 10)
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
                    .padding(.horizontal, 18).padding(.vertical, 6)
                    .foregroundColor(tab == t ? Theme.onAccent : Theme.text)
                    .background(Capsule().fill(tab == t ? Theme.accent : Color.clear))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(tab == t ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule().fill(Theme.card))
        .shadow(color: .black.opacity(0.10), radius: 5, y: 1)
        .padding(.top, 10).padding(.bottom, 10)
    }
}

struct MainView: View {
    @ObservedObject var engine: AwakeEngine
    private let durations: [(String, String, Int, String)] = [
        ("∞", "always", 0, "No time limit"), ("30", "min", 30, "30 minutes"), ("1", "hour", 60, "1 hour"),
        ("2", "hours", 120, "2 hours"), ("4", "hours", 240, "4 hours"), ("8", "hours", 480, "8 hours")]
    private let modeTints: [Color] = [Color(nsColor: .systemOrange), Color(nsColor: .systemBlue), Color(nsColor: .systemIndigo), Color(nsColor: .systemTeal)]

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if let msg = engine.message { banner(msg, dismiss: { engine.message = nil }) }
            if engine.lidModeOn && !engine.isAwake {
                banner("Lid-closed mode is still ON, so your Mac won't sleep when closed.", dismiss: nil)
            }
            if engine.showWelcome { welcome }
            hero
            title("Keep awake for")
            HStack(spacing: 5) {
                ForEach(durations, id: \.2) { big, small, minutes, name in
                    Pill(title: big, sub: small, fill: Theme.card, height: 44, a11y: name, selected: engine.durationMinutes == minutes) {
                        engine.durationMinutes = minutes
                    }
                }
            }
            title("Screen")
            HStack(spacing: 6) {
                ForEach(ScreenMode.allCases) { m in
                    Pill(title: m.title, symbol: m.symbol, tint: modeTints[m.rawValue], fill: Theme.card, height: 50, a11y: "Screen \(m.title)", selected: engine.mode == m) {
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
                        Pill(title: b.title, fill: Theme.card, height: 28, selected: engine.wakeBehavior == b) { engine.wakeBehavior = b }
                    }
                }
            }
            VStack(spacing: 0) {
                row("laptopcomputer", .systemIndigo, "Lid closed", engine.lidBusy ? "Waiting for your password…" : "Asks password") {
                    toggle("Stay awake with lid closed", Binding(get: { engine.lidModeOn }, set: { engine.setLidMode($0) }))
                        .disabled(engine.lidBusy)
                }
                Divider().padding(.leading, 48)
                row("battery.100.bolt", .systemGreen, "Battery guard", nil) {
                    HStack(spacing: 3) {
                        ForEach([0, 10, 20, 30], id: \.self) { level in
                            Pill(title: level == 0 ? "Off" : "\(level)%", height: 24,
                                 a11y: level == 0 ? "Battery guard off" : "Stop below \(level) percent", selected: engine.batteryThreshold == level) {
                                engine.batteryThreshold = level
                            }
                        }
                    }
                    .frame(width: 122)
                }
                Divider().padding(.leading, 48)
                row("arrow.right.circle.fill", .systemGray, "Open at login", nil) {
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
                Text(on ? "Staying\nawake" : "Keep your\nMac awake").font(.ui(18, .bold)).fixedSize(horizontal: false, vertical: true)
                TimelineView(.periodic(from: .now, by: 15)) { _ in
                    Text(on ? (engine.remainingText ?? "Until you turn it off") : "Off — sleeps normally").font(.ui(11.5, .medium))
                }
            }
            .foregroundColor(Theme.text)
            Spacer(minLength: 4)
            Button { engine.setAwake(!on) } label: {
                Image(systemName: "power").font(.system(size: 21, weight: .bold))
                    .foregroundColor(on ? .white : Theme.muted)
                    .frame(width: 50, height: 50)
                    .background(Circle().fill(on ? Color(nsColor: .systemGreen) : Theme.fill))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(on ? "Turn keep awake off" : "Turn keep awake on")
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .card(14)
        .animation(.easeOut(duration: 0.18), value: on)
    }

    var welcome: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("Welcome 👋").font(.ui(13, .bold))
                Spacer()
                Button("Got it") { engine.dismissWelcome() }.buttonStyle(.plain).font(.ui(12, .bold)).foregroundColor(Theme.accent)
            }
            Text("No special permissions needed. Your password is asked only for lid-closed mode. Tap the round button to start.")
                .font(.ui(11)).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true)
        }
        .padding(12).card()
    }

    func toggle(_ label: String, _ value: Binding<Bool>) -> some View {
        Toggle(label, isOn: value).labelsHidden().toggleStyle(.switch).controlSize(.small).tint(Color(nsColor: .systemGreen))
    }

    func row<T: View>(_ symbol: String, _ color: NSColor, _ name: String, _ caption: String?, @ViewBuilder trailing: () -> T) -> some View {
        HStack(spacing: 10) {
            IconTile(symbol: symbol, color: Color(nsColor: color))
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.ui(12.5, .semibold)).lineLimit(1).fixedSize()
                if let caption { Text(caption).font(.ui(10)).foregroundColor(Theme.muted).lineLimit(1) }
            }
            Spacer(minLength: 4)
            trailing()
        }
        .padding(.vertical, 8).padding(.horizontal, 10)
    }

    func title(_ t: String) -> some View {
        Text(t).font(.ui(13, .bold)).padding(.leading, 2).padding(.top, 4).padding(.bottom, -2).accessibilityAddTraits(.isHeader)
    }

    func banner(_ text: String, dismiss: (() -> Void)?) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
            Text(text).font(.ui(11, .medium)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let dismiss { Button(action: dismiss) { Image(systemName: "xmark") }.buttonStyle(.plain).accessibilityLabel("Dismiss") }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(nsColor: .systemOrange).opacity(0.18)))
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

    func tileColor(_ name: String) -> Color {
        let colours: [NSColor] = [.systemBlue, .systemIndigo, .systemOrange, .systemPurple, .systemTeal, .systemPink, .systemGreen]
        return Color(nsColor: colours[name.unicodeScalars.reduce(0) { $0 + Int($1.value) } % colours.count])
    }

    func block(_ title: String, _ rows: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.ui(14, .bold)).padding(.leading, 2).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(rows.indices, id: \.self) { i in
                    HStack(alignment: .top, spacing: 10) {
                        IconTile(symbol: symbol(for: rows[i].0, in: title), color: tileColor(rows[i].0))
                        VStack(alignment: .leading, spacing: 1) {
                            if title != "Using it from your phone" { Text(rows[i].0).font(.ui(12, .bold)) }
                            Text(.init(rows[i].1)).font(.ui(11)).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 8).padding(.horizontal, 12)
                    if i < rows.count - 1 { Divider().padding(.leading, 48) }
                }
            }
            .card()
        }
    }
}
