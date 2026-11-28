import Cocoa
import SwiftUI
import Combine

struct MainWrap {
    let engine: AwakeEngine
    @MainActor func fittingNatural() -> CGFloat {
        NSHostingView(rootView: MainView(engine: engine)).fittingSize.height
    }
}

/// Borderless panel that can take keyboard focus and closes on Esc.
final class PopupPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { orderOut(nil) }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let engine = AwakeEngine.shared
    let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let panel = PopupPanel(contentRect: NSRect(x: 0, y: 0, width: 290, height: 400),
                           styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    let host = NSHostingView(rootView: AnyView(EmptyView()))
    var cancellable: AnyCancellable?
    var titleTimer: Timer?
    var outsideClick: Any?
    var aboutWindow: NSWindow?

    func showAbout() {
        hidePanel()
        if aboutWindow == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 600), styleMask: [.titled, .closable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = "About AwakeBar"
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: ScrollView { AboutView(engine: engine).padding(18).padding(.top, 8) }
                .frame(width: 360, height: 600))
            w.center()
            aboutWindow = w
        }
        NSApp.activate(ignoringOtherApps: true)
        aboutWindow?.makeKeyAndOrderFront(nil)
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        // Only one copy at a time.
        let me = Bundle.main.bundleIdentifier ?? "local.awakebar"
        if NSRunningApplication.runningApplications(withBundleIdentifier: me).count > 1 { NSApp.terminate(nil); return }

        // Popup: a plain panel placed by us, so its position can never drift (unlike NSPopover, which re-anchors on resize).
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        let fx = NSVisualEffectView()
        fx.material = .popover; fx.state = .active; fx.blendingMode = .behindWindow
        fx.wantsLayer = true
        fx.layer?.cornerRadius = 18; fx.layer?.masksToBounds = true
        fx.layer?.borderWidth = 0.5; fx.layer?.borderColor = NSColor.separatorColor.cgColor
        host.translatesAutoresizingMaskIntoConstraints = false
        fx.addSubview(host)
        NSLayoutConstraint.activate([
            host.leadingAnchor.constraint(equalTo: fx.leadingAnchor), host.trailingAnchor.constraint(equalTo: fx.trailingAnchor),
            host.topAnchor.constraint(equalTo: fx.topAnchor), host.bottomAnchor.constraint(equalTo: fx.bottomAnchor),
        ])
        panel.contentView = fx

        status.button?.action = #selector(toggle)
        status.button?.target = self
        cancellable = engine.objectWillChange.sink { [weak self] _ in DispatchQueue.main.async { self?.refresh() } }
        titleTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in self?.refresh() }
        refresh()
    }

    @objc func toggle() { panel.isVisible ? hidePanel() : showPanel() }

    func showPanel() {
        guard let bw = status.button?.window else { return }
        engine.refreshLid(); engine.refreshLogin()
        let screen = bw.screen ?? NSScreen.screens.first ?? NSScreen.main!
        let vf = screen.visibleFrame
        let width = PopoverRoot.width
        let top = min(bw.frame.minY - 4, vf.maxY)                       // just under the menu-bar icon
        let height = max(300, min(640, top - vf.minY - 12))             // never taller than the space below it
        var x = bw.frame.midX - width / 2
        x = min(max(x, vf.minX + 8), vf.maxX - width - 8)               // never off the left/right edge
        // The panel shrinks or grows to fit its content; its top edge stays under the menu-bar icon.
        host.rootView = AnyView(PopoverRoot(engine: engine, height: height, onHeight: { [weak self] fitted in
            DispatchQueue.main.async {
                self?.panel.setFrame(NSRect(x: x, y: top - fitted, width: width, height: fitted), display: true)
                self?.panel.invalidateShadow()
            }
        }, onAbout: { [weak self] in self?.showAbout() }))
        panel.setFrame(NSRect(x: x, y: top - height, width: width, height: height), display: true)
        panel.alphaValue = 0
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(nil)                       // no focus ring on the first button
        NSAnimationContext.runAnimationGroup { $0.duration = 0.12; panel.animator().alphaValue = 1 }
        outsideClick = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in self?.hidePanel() }
    }

    func hidePanel() {
        panel.orderOut(nil)
        if let o = outsideClick { NSEvent.removeMonitor(o); outsideClick = nil }
    }

    func refresh() {
        let name = !engine.isAwake ? "cup.and.saucer" : (engine.mode == .normal ? "cup.and.saucer.fill" : "moon.fill")
        let img = NSImage(systemSymbolName: name, accessibilityDescription: "AwakeBar")
        img?.isTemplate = true
        status.button?.image = img
        status.button?.title = engine.isAwake ? (engine.remainingText.map { " " + $0.replacingOccurrences(of: " left", with: "") } ?? "") : ""
        status.button?.toolTip = engine.isAwake ? "AwakeBar — Mac is being kept awake" : "AwakeBar — off"
    }

    /// Opening the app again (Spotlight, Dock, double-click) shows the panel — handy if the menu-bar icon is hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !panel.isVisible { showPanel() }
        return true
    }

    func applicationWillTerminate(_ n: Notification) { engine.shutdown() }
}

extension AwakeEngine { static let shared = AwakeEngine() }

if CommandLine.arguments.contains("--selftest") {
    _ = NSApplication.shared
    NSApp.setActivationPolicy(.accessory)
    exit(SelfTest.run())
}

if let i = CommandLine.arguments.firstIndex(of: "--render"), i + 1 < CommandLine.arguments.count {
    // Dev helper: render UI screenshots to PNG files in the given directory.
    _ = NSApplication.shared
    let dir = CommandLine.arguments[i + 1]
    let e = AwakeEngine(defaults: UserDefaults(suiteName: "local.awakebar.render")!, startTimers: false)
    @MainActor func png(_ v: some View, _ name: String, dark: Bool, height: CGFloat) {
        let host = NSHostingView(rootView: v.background(Color(nsColor: .windowBackgroundColor)))
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 290, height: height), styleMask: [.borderless], backing: .buffered, defer: false)
        win.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        win.contentView = host
        win.orderFrontRegardless()
        for _ in 0..<6 { RunLoop.current.run(until: Date().addingTimeInterval(0.15)) }
        let fit = host.fittingSize.height
        if fit > 100 && fit < height { win.setContentSize(NSSize(width: 290, height: fit)); for _ in 0..<3 { RunLoop.current.run(until: Date().addingTimeInterval(0.1)) } }
        host.layoutSubtreeIfNeeded()
        if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
            host.cacheDisplay(in: host.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
        }
        win.orderOut(nil)
    }
    let h = PopoverRoot.fittingHeight()
    let natural = MainActor.assumeIsolated { MainWrap(engine: e).fittingNatural() }
    print("controls natural content height:", natural)
    print("popover height:", h, " screen visible height:", NSScreen.screens.first?.visibleFrame.height ?? 0)
    MainActor.assumeIsolated { for dark in [false, true] {
        let t = dark ? "dark" : "light"
        e.setAwake(false); png(PopoverRoot(engine: e, height: h), "main-off-\(t)", dark: dark, height: h)
        e.durationMinutes = 120; e.setAwake(true); png(PopoverRoot(engine: e, height: h), "main-on-\(t)", dark: dark, height: h)
        e.dismissWelcome(); e.screenOffAction = {}; e.setMode(.off)
        png(PopoverRoot(engine: e, height: h), "main-screenoff-\(t)", dark: dark, height: h)
        e.setMode(.normal)
        png(AboutView(engine: e).padding(18).frame(width: 290), "about-\(t)", dark: dark, height: 1400)
    } }
    e.shutdown(); exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
