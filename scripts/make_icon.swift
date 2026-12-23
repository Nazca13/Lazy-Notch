#!/usr/bin/env swift
// Generates Resources/AppIcon.icns from Resources/Branding/Logo.png.
// Usage: swift scripts/make_icon.swift   (then commit Resources/AppIcon.icns)
// Finds the light rounded-square body of the logo, re-centres it on a 1024 canvas
// at Apple's macOS icon grid (824pt body, 100pt margin) so it sits like system icons.
import AppKit

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let source = root.appendingPathComponent("Resources/Branding/Logo.png")
let iconset = root.appendingPathComponent("build/AppIcon.iconset")
let output = root.appendingPathComponent("Resources/AppIcon.icns")

guard let data = try? Data(contentsOf: source),
      let rep = NSBitmapImageRep(data: data) else {
    fatalError("Cannot read \(source.path)")
}

// Bounding box of opaque, bright pixels (the grey icon body), ignoring the soft shadow.
var minX = rep.pixelsWide, minY = rep.pixelsHigh, maxX = 0, maxY = 0
for y in 0..<rep.pixelsHigh {
    for x in 0..<rep.pixelsWide {
        guard let c = rep.colorAt(x: x, y: y), c.alphaComponent > 0.9 else { continue }
        let rgb = c.usingColorSpace(.deviceRGB) ?? c
        if (rgb.redComponent + rgb.greenComponent + rgb.blueComponent) / 3 > 0.78 {
            minX = min(minX, x); maxX = max(maxX, x)
            minY = min(minY, y); maxY = max(maxY, y)
        }
    }
}
guard maxX > minX, maxY > minY else { fatalError("Icon body not found") }
let body = CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
print("Icon body (pixels, top-left origin): \(body)")

let canvas: CGFloat = 1024
let bodyTarget: CGFloat = 824
let scale = bodyTarget / max(body.width, body.height)

func render(size: Int) -> Data {
    let out = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    out.size = NSSize(width: size, height: size)
    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: out)!
    ctx.imageInterpolation = .high
    NSGraphicsContext.current = ctx
    let k = CGFloat(size) / canvas
    let drawW = CGFloat(rep.pixelsWide) * scale * k
    let drawH = CGFloat(rep.pixelsHigh) * scale * k
    // Place body centre at canvas centre (convert top-left pixel coords to bottom-left).
    let bodyMidX = body.midX * scale * k
    let bodyMidYFromBottom = (CGFloat(rep.pixelsHigh) - body.midY) * scale * k
    let origin = CGPoint(x: CGFloat(size) / 2 - bodyMidX, y: CGFloat(size) / 2 - bodyMidYFromBottom)
    rep.draw(in: CGRect(origin: origin, size: CGSize(width: drawW, height: drawH)),
             from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: false, hints: nil)
    NSGraphicsContext.restoreGraphicsState()
    return out.representation(using: .png, properties: [:])!
}

try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try render(size: base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try render(size: base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}

let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", iconset.path, "-o", output.path]
try task.run()
task.waitUntilExit()
guard task.terminationStatus == 0 else { fatalError("iconutil failed") }
print("Wrote \(output.path)")
