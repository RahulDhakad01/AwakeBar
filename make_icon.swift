import Cocoa
// Draws the app icon: teal→blue rounded square with a white cup. Usage: swift make_icon.swift <out.iconset dir>
let out = CommandLine.arguments[1]
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
func render(_ px: Int) -> Data {
    let s = CGFloat(px)
    let img = NSImage(size: NSSize(width: s, height: s), flipped: false) { rect in
        let r = rect.insetBy(dx: s * 0.06, dy: s * 0.06)
        let path = NSBezierPath(roundedRect: r, xRadius: s * 0.22, yRadius: s * 0.22)
        NSGradient(colors: [NSColor(red: 0.10, green: 0.72, blue: 0.55, alpha: 1), NSColor(red: 0.16, green: 0.45, blue: 0.85, alpha: 1)])!.draw(in: path, angle: -45)
        let cfg = NSImage.SymbolConfiguration(pointSize: s * 0.5, weight: .semibold)
        if let sym = NSImage(systemSymbolName: "cup.and.saucer.fill", accessibilityDescription: nil)?.withSymbolConfiguration(cfg) {
            let tinted = NSImage(size: sym.size, flipped: false) { rr in
                sym.draw(in: rr); NSColor.white.set(); rr.fill(using: .sourceAtop); return true }
            let sz = tinted.size
            tinted.draw(in: NSRect(x: (s - sz.width) / 2, y: (s - sz.height) / 2, width: sz.width, height: sz.height))
        }
        return true
    }
    let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
    return rep.representation(using: .png, properties: [:])!
}
for (name, px) in [("16",16),("16@2x",32),("32",32),("32@2x",64),("128",128),("128@2x",256),("256",256),("256@2x",512),("512",512),("512@2x",1024)] {
    try! render(px).write(to: URL(fileURLWithPath: "\(out)/icon_\(name.replacingOccurrences(of: "@2x", with: "")).png".replacingOccurrences(of: "icon_\(name.replacingOccurrences(of: "@2x", with: "")).png", with: name.contains("@2x") ? "icon_\(name.replacingOccurrences(of: "@2x", with: ""))x\(name.replacingOccurrences(of: "@2x", with: ""))@2x.png" : "icon_\(name)x\(name).png")))
}
