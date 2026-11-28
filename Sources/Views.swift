import SwiftUI

let appVersion = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "dev"
let appBuild = (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "0"

enum Palette {
    static let on = LinearGradient(colors: [Color(red: 0.10, green: 0.70, blue: 0.56), Color(red: 0.15, green: 0.47, blue: 0.88)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
}

extension View {
    func card(_ radius: CGFloat = 12) -> some View {
        background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Color.primary.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.5))
    }
}

/// Pill / tile button used for duration and screen choices.
struct Chip: View {
    let title: String
    var symbol: String? = nil
    var a11y: String? = nil
    let selected: Bool
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            Group {
                if let symbol {
                    VStack(spacing: 3) {
                        Image(systemName: symbol).font(.system(size: 15, weight: .medium))
                        Text(title).font(.system(size: 11, weight: .medium))
                    }
                } else {
                    Text(title).font(.system(size: 12, weight: .semibold))
                }
            }
            .frame(maxWidth: .infinity, minHeight: symbol == nil ? 27 : 42)
            .foregroundColor(selected ? .white : .primary)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(selected ? AnyShapeStyle(Palette.on) : AnyShapeStyle(Color.primary.opacity(hover ? 0.13 : 0.06))))
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.12), value: selected)
        .accessibilityLabel(a11y ?? title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

enum Tab: String, CaseIterable, Identifiable { case controls = "Controls", about = "About & Help"; var id: String { rawValue } }

struct PopoverRoot: View {
    @ObservedObject var engine: AwakeEngine
    @State private var tab: Tab = .controls
    var height: CGFloat = PopoverRoot.fittingHeight()
    var startTab: Tab? = nil

    /// Compact by design, and never taller than the space under the menu bar.
    static func fittingHeight() -> CGFloat {
        let avail = (NSScreen.screens.first?.visibleFrame.height ?? 700) - 24
        return max(340, min(480, avail))
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Divider()
            ScrollView {
                Group { if tab == .controls { MainView(engine: engine) } else { AboutView(engine: engine) } }
                    .padding(12)
            }
            Divider()
            footer
        }
        .frame(width: 300, height: height)
        .onAppear { if let t = startTab { tab = t } }
    }

    var topBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Palette.on).frame(width: 22, height: 22)
                    Image(systemName: "cup.and.saucer.fill").foregroundColor(.white).font(.system(size: 10.5, weight: .semibold))
                }
                Text("AwakeBar").font(.system(size: 13, weight: .semibold))
                Spacer()
                HStack(spacing: 5) {
                    Circle().fill(engine.isAwake ? Color.green : Color.secondary.opacity(0.7)).frame(width: 7, height: 7)
                    Text(engine.isAwake ? "Awake" : "Sleep allowed").font(.system(size: 11)).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
            Picker("View", selection: $tab) { ForEach(Tab.allCases) { Text($0.rawValue).tag($0) } }
                .pickerStyle(.segmented).labelsHidden().controlSize(.small)
        }
        .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 8)
    }

    var footer: some View {
        HStack {
            Text("v\(appVersion)").font(.system(size: 11)).foregroundStyle(.secondary)
            Spacer()
            Button("Quit AwakeBar") { NSApp.terminate(nil) }
                .keyboardShortcut("q").buttonStyle(.plain)
                .font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
    }
}

struct MainView: View {
    @ObservedObject var engine: AwakeEngine
    private let durations: [(String, Int, String)] = [("∞", 0, "No time limit"), ("30m", 30, "30 minutes"), ("1h", 60, "1 hour"),
                                                      ("2h", 120, "2 hours"), ("4h", 240, "4 hours"), ("8h", 480, "8 hours")]

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if let msg = engine.message { banner(msg, color: .orange, dismiss: { engine.message = nil }) }
            if engine.lidModeOn && !engine.isAwake {
                banner("Lid-closed mode is still ON, so your Mac won't sleep when closed.", color: .red, dismiss: nil)
            }
            if engine.showWelcome { welcome }
            hero
            label("Keep awake for")
            HStack(spacing: 5) {
                ForEach(durations, id: \.1) { t, m, a in
                    Chip(title: t, a11y: a, selected: engine.durationMinutes == m) { engine.durationMinutes = m }
                }
            }
            label("Screen")
            HStack(spacing: 5) {
                ForEach(ScreenMode.allCases) { m in
                    Chip(title: m.title, symbol: m.symbol, a11y: "Screen \(m.title)", selected: engine.mode == m) { engine.setMode(m) }
                }
            }
            Text(engine.hasBuiltinDisplay ? engine.mode.blurb : "No built-in display found, so Dim has no effect. Black still works.")
                .font(.system(size: 11)).foregroundStyle(engine.hasBuiltinDisplay ? Color.secondary : Color.orange)
                .fixedSize(horizontal: false, vertical: true)
            if engine.mode != .normal {
                HStack {
                    Text("If the screen wakes itself").font(.system(size: 11.5)).foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    Picker("When the screen wakes by itself, for example from a notification", selection: $engine.wakeBehavior) {
                        ForEach(WakeBehavior.allCases) { Text($0.title).tag($0) }
                    }.labelsHidden().fixedSize().controlSize(.small)
                }
            }
            VStack(spacing: 0) {
                row("Stay awake with lid closed", engine.lidBusy ? "Waiting for your password…" : "Asks for your password") {
                    Toggle("Stay awake with lid closed", isOn: Binding(get: { engine.lidModeOn }, set: { engine.setLidMode($0) }))
                        .labelsHidden().toggleStyle(.switch).controlSize(.small).disabled(engine.lidBusy)
                }
                Divider().padding(.leading, 12)
                row("Battery guard", nil) {
                    Picker("Battery guard: stop when unplugged and below", selection: $engine.batteryThreshold) {
                        Text("Off").tag(0); Text("Below 10%").tag(10); Text("Below 20%").tag(20); Text("Below 30%").tag(30)
                    }.labelsHidden().fixedSize().controlSize(.small)
                }
                Divider().padding(.leading, 12)
                row("Open at login", nil) {
                    Toggle("Open at login", isOn: Binding(get: { engine.launchAtLogin }, set: { engine.setLaunchAtLogin($0) }))
                        .labelsHidden().toggleStyle(.switch).controlSize(.small)
                }
            }
            .card()
        }
    }

    var welcome: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("Welcome to AwakeBar", systemImage: "hand.wave.fill").font(.system(size: 12.5, weight: .semibold))
                Spacer()
                Button("Got it") { engine.dismissWelcome() }.buttonStyle(.plain)
                    .font(.system(size: 11.5, weight: .semibold)).foregroundColor(Color(red: 0.15, green: 0.47, blue: 0.88))
            }
            Text("It needs no special permissions. macOS asks for your password only if you turn on “Stay awake with lid closed”. Flip the big switch to start — AwakeBar lives in your menu bar.")
                .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(10).card(10)
    }

    var hero: some View {
        let on = engine.isAwake
        return HStack(spacing: 10) {
            ZStack {
                Circle().fill(on ? Color.white.opacity(0.22) : Color.primary.opacity(0.08)).frame(width: 34, height: 34)
                Image(systemName: on ? "cup.and.saucer.fill" : "cup.and.saucer")
                    .font(.system(size: 15, weight: .semibold)).foregroundColor(on ? .white : .secondary)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(on ? "Staying awake" : "Keep Mac awake").font(.system(size: 14, weight: .semibold))
                    .foregroundColor(on ? .white : .primary)
                TimelineView(.periodic(from: .now, by: 15)) { _ in
                    Text(on ? (engine.remainingText ?? "Until you turn it off") : "Off — sleeps normally")
                        .font(.system(size: 11)).foregroundColor(on ? Color.white.opacity(0.9) : Color.secondary)
                }
            }
            Spacer(minLength: 4)
            Toggle("Keep Mac awake", isOn: Binding(get: { engine.isAwake }, set: { engine.setAwake($0) }))
                .labelsHidden().toggleStyle(.switch)
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(on ? AnyShapeStyle(Palette.on) : AnyShapeStyle(Color.primary.opacity(0.06))))
        .shadow(color: on ? Color(red: 0.15, green: 0.47, blue: 0.88).opacity(0.28) : .clear, radius: 8, y: 3)
        .animation(.easeOut(duration: 0.18), value: on)
    }

    func row<T: View>(_ title: String, _ caption: String?, @ViewBuilder trailing: () -> T) -> some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 12.5))
                if let caption { Text(caption).font(.system(size: 10.5)).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 4)
            trailing()
        }
        .padding(.vertical, 6).padding(.horizontal, 12)
    }

    func label(_ t: String) -> some View {
        Text(t.uppercased()).font(.system(size: 10, weight: .semibold)).tracking(0.6).foregroundStyle(.secondary)
            .padding(.leading, 2).padding(.bottom, -4).accessibilityAddTraits(.isHeader)
    }

    func banner(_ text: String, color: Color, dismiss: (() -> Void)?) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(color)
            Text(text).font(.system(size: 11)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let dismiss { Button(action: dismiss) { Image(systemName: "xmark") }.buttonStyle(.plain).font(.caption).accessibilityLabel("Dismiss") }
        }
        .padding(9)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(color.opacity(0.14)))
    }
}

// MARK: - About
struct AboutView: View {
    @ObservedObject var engine: AwakeEngine
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.on).frame(width: 46, height: 46)
                    Image(systemName: "cup.and.saucer.fill").font(.system(size: 21)).foregroundColor(.white)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("AwakeBar").font(.title3.weight(.semibold))
                    Text("Version \(appVersion) (build \(appBuild))").font(.caption).foregroundStyle(.secondary)
                }
            }
            Text("Keeps your MacBook awake and reachable — for example so you can use an AI coding tool or another app from your phone while the Mac sits on a desk — and lets you dim or blacken the screen to save power.")
                .font(.callout).fixedSize(horizontal: false, vertical: true)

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
                .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    func block(_ title: String, _ rows: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.leading, 4)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(rows.indices, id: \.self) { i in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(rows[i].0).font(.system(size: 12, weight: .semibold))
                        Text(.init(rows[i].1)).font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 6).padding(.horizontal, 11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if i < rows.count - 1 { Divider().padding(.leading, 12) }
                }
            }
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))
        }
    }
}
