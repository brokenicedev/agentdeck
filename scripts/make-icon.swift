// Generates Resources/AppIcon.icns: a "deck" of cards in the tools' colors.
// Usage: swift scripts/make-icon.swift
import AppKit

let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
let iconset = root.appending(path: "Resources/AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func color(_ hex: UInt32) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
}

func render(size: Int) -> Data {
    let s = CGFloat(size)
    let image = NSImage(size: NSSize(width: s, height: s))
    image.lockFocus()
    let inset = s * 0.09
    let base = NSRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let background = NSBezierPath(roundedRect: base, xRadius: s * 0.2, yRadius: s * 0.2)
    NSGradient(starting: color(0x123A6B), ending: color(0x0B1E3A))!.draw(in: background, angle: -90)

    // Three staggered cards: Claude, Cursor, Codex.
    let cards: [(UInt32, CGFloat)] = [(0x10A37F, -14), (0x5B6170, 0), (0xD97757, 14)]
    for (index, card) in cards.enumerated() {
        let width = s * 0.42, height = s * 0.54
        let center = NSPoint(x: s / 2 + CGFloat(index - 1) * s * 0.1, y: s / 2 - s * 0.02)
        let transform = NSAffineTransform()
        transform.translateX(by: center.x, yBy: center.y)
        transform.rotate(byDegrees: card.1)
        let rect = NSRect(x: -width / 2, y: -height / 2, width: width, height: height)
        let path = NSBezierPath(roundedRect: rect, xRadius: s * 0.05, yRadius: s * 0.05)
        path.transform(using: transform as AffineTransform)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowBlurRadius = s * 0.03
        shadow.shadowOffset = NSSize(width: 0, height: -s * 0.012)
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        shadow.set()
        color(card.0).setFill()
        path.fill()
        path.lineWidth = max(1, s * 0.008)
        NSColor.white.withAlphaComponent(0.14).setStroke()
        path.stroke()
        NSGraphicsContext.restoreGraphicsState()
    }
    // Light blue accent (shared “assistant” marker).
    let dot = NSRect(x: s * 0.62, y: s * 0.62, width: s * 0.16, height: s * 0.16)
    color(0x3BA7FF).setFill()
    NSBezierPath(ovalIn: dot).fill()
    image.unlockFocus()

    let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
    return rep.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    try render(size: base).write(to: iconset.appending(path: "icon_\(base)x\(base).png"))
    try render(size: base * 2).write(to: iconset.appending(path: "icon_\(base)x\(base)@2x.png"))
}
print(iconset.path)
