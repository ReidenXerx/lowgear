// Draws the SF Symbols the preview mock needs into symbols/ (git-ignored: SF Symbols are Apple's and
// are not redistributed here). Run on a Mac: `swift symbols.swift`
import AppKit
let names = ["tortoise", "tortoise.fill", "hare", "wifi", "switch.2"]
let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "symbols", isDirectory: true)
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
for name in names {
    let config = NSImage.SymbolConfiguration(pointSize: 64, weight: .regular)
    guard let img = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config) else { print("missing \(name)"); continue }
    let size = img.size
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    img.draw(in: NSRect(origin: .zero, size: size))
    NSColor.white.set()
    NSRect(origin: .zero, size: size).fill(using: .sourceAtop)   // white template, tinted with CSS
    NSGraphicsContext.restoreGraphicsState()
    try rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent("\(name).png"))
    print("\(name) \(Int(size.width))×\(Int(size.height))")
}
