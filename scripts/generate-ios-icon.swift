import AppKit
import Foundation

guard CommandLine.arguments.count == 2 else {
    fputs("Usage: generate-ios-icon.swift OUTPUT.png\n", stderr)
    exit(2)
}

let outputURL = URL(fileURLWithPath: CommandLine.arguments[1])
let pixelSize = 1024
let size = CGFloat(pixelSize)
let canvas = NSRect(x: 0, y: 0, width: size, height: size)
guard let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: pixelSize,
    pixelsHigh: pixelSize,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: false,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
), let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
    fputs("Could not create 1024x1024 icon bitmap.\n", stderr)
    exit(1)
}

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = context
context.imageInterpolation = .high

let background = NSGradient(colors: [
    NSColor(calibratedRed: 0.015, green: 0.045, blue: 0.20, alpha: 1),
    NSColor(calibratedRed: 0.015, green: 0.30, blue: 0.78, alpha: 1),
    NSColor(calibratedRed: 0.00, green: 0.70, blue: 0.95, alpha: 1)
])!
background.draw(in: canvas, angle: 90)

// Electric speed trails.
for index in 0..<15 {
    let y = CGFloat(80 + index * 66)
    let path = NSBezierPath()
    path.lineWidth = CGFloat(index % 3 == 0 ? 12 : 5)
    path.move(to: NSPoint(x: -80, y: y))
    path.line(to: NSPoint(x: CGFloat(350 + (index % 4) * 90), y: y + 180))
    NSColor(calibratedRed: 0.45, green: 0.90, blue: 1.0, alpha: 0.20).setStroke()
    path.stroke()
}

// Large golden ring in the upper-right corner.
let ring = NSBezierPath(ovalIn: NSRect(x: 720, y: 680, width: 205, height: 205))
ring.lineWidth = 38
NSColor(calibratedRed: 1.0, green: 0.78, blue: 0.10, alpha: 0.98).setStroke()
ring.stroke()
let ringHighlight = NSBezierPath(ovalIn: NSRect(x: 744, y: 704, width: 157, height: 157))
ringHighlight.lineWidth = 7
NSColor(calibratedRed: 1.0, green: 0.96, blue: 0.60, alpha: 0.95).setStroke()
ringHighlight.stroke()

// Central monogram with a dark outline and bright gold face.
let titleFont = NSFont(name: "AvenirNext-HeavyItalic", size: 430) ?? NSFont.systemFont(ofSize: 430, weight: .black)
let titleShadow = NSShadow()
titleShadow.shadowColor = NSColor(calibratedWhite: 0, alpha: 0.55)
titleShadow.shadowBlurRadius = 28
titleShadow.shadowOffset = NSSize(width: 0, height: -18)
let titleAttributes: [NSAttributedString.Key: Any] = [
    .font: titleFont,
    .foregroundColor: NSColor(calibratedRed: 1.0, green: 0.82, blue: 0.20, alpha: 1),
    .strokeColor: NSColor(calibratedRed: 0.015, green: 0.07, blue: 0.30, alpha: 1),
    .strokeWidth: -7.0,
    .shadow: titleShadow
]
let monogram = NSAttributedString(string: "S2", attributes: titleAttributes)
let monogramSize = monogram.size()
monogram.draw(at: NSPoint(x: (size - monogramSize.width) / 2 - 10, y: 300))

func drawLabel(_ text: String, fontSize: CGFloat, y: CGFloat, color: NSColor) {
    let font = NSFont(name: "AvenirNext-Heavy", size: fontSize) ?? NSFont.systemFont(ofSize: fontSize, weight: .heavy)
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: color,
        .strokeColor: NSColor(calibratedRed: 0.015, green: 0.04, blue: 0.18, alpha: 1),
        .strokeWidth: -3.5
    ]
    let value = NSAttributedString(string: text, attributes: attrs)
    let measured = value.size()
    value.draw(at: NSPoint(x: (1024 - measured.width) / 2, y: y))
}

drawLabel("SONIC 2", fontSize: 112, y: 188, color: NSColor.white)
drawLabel("ABSOLUTE", fontSize: 76, y: 92, color: NSColor(calibratedRed: 1, green: 0.91, blue: 0.50, alpha: 1))

// Finish with a subtle blue edge highlight.
let border = NSBezierPath(roundedRect: NSRect(x: 16, y: 16, width: 992, height: 992), xRadius: 90, yRadius: 90)
border.lineWidth = 18
NSColor(calibratedRed: 0.35, green: 0.88, blue: 1, alpha: 0.55).setStroke()
border.stroke()

NSGraphicsContext.restoreGraphicsState()
guard let png = bitmap.representation(using: .png, properties: [:]) else {
    fputs("Could not encode app icon PNG.\n", stderr)
    exit(1)
}
try FileManager.default.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
try png.write(to: outputURL, options: .atomic)
print("Generated 1024x1024 Sonic 2 Absolute app icon at \(outputURL.path)")
