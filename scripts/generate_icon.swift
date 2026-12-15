import AppKit
import CoreGraphics
import Foundation

// Renders a crisp macOS squircle AppIcon with dual glowing quota arcs (Antigravity + Codex)
func renderIcon(size: Int) -> NSImage {
    let s = CGFloat(size)
    let image = NSImage(size: NSSize(width: s, height: s))
    image.lockFocus()

    guard let ctx = NSGraphicsContext.current?.cgContext else {
        image.unlockFocus()
        return image
    }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    // macOS standard icon inset (~9.5% padding inside 1024 canvas for authentic dock sizing)
    let inset = s * 0.092
    let cardRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerRadius = cardRect.width * 0.225

    // Soft outer drop shadow
    ctx.saveGState()
    let bgPath = CGPath(roundedRect: cardRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.018), blur: s * 0.042, color: NSColor.black.withAlphaComponent(0.42).cgColor)
    ctx.addPath(bgPath)
    ctx.setFillColor(NSColor(calibratedRed: 0.07, green: 0.09, blue: 0.15, alpha: 1.0).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Clip to squircle
    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.clip()

    // Rich deep cosmic navy -> slate teal diagonal gradient
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bgColors = [
        NSColor(calibratedRed: 0.09, green: 0.12, blue: 0.24, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.06, green: 0.08, blue: 0.14, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.05, green: 0.14, blue: 0.17, alpha: 1.0).cgColor
    ] as CFArray
    if let bgGrad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawLinearGradient(
            bgGrad,
            start: CGPoint(x: cardRect.minX, y: cardRect.maxY),
            end: CGPoint(x: cardRect.maxX, y: cardRect.minY),
            options: []
        )
    }

    // Subtle ambient top-left radial glow (indigo) and bottom-right radial glow (emerald)
    let center = CGPoint(x: s / 2.0, y: s / 2.0)
    if let glow1 = CGGradient(
        colorsSpace: colorSpace,
        colors: [
            NSColor(calibratedRed: 0.36, green: 0.50, blue: 1.0, alpha: 0.26).cgColor,
            NSColor(calibratedRed: 0.36, green: 0.50, blue: 1.0, alpha: 0.0).cgColor
        ] as CFArray,
        locations: [0.0, 1.0]
    ) {
        ctx.drawRadialGradient(
            glow1,
            startCenter: CGPoint(x: cardRect.minX + cardRect.width * 0.28, y: cardRect.maxY - cardRect.height * 0.22),
            startRadius: 0,
            endCenter: CGPoint(x: cardRect.minX + cardRect.width * 0.28, y: cardRect.maxY - cardRect.height * 0.22),
            endRadius: cardRect.width * 0.65,
            options: []
        )
    }
    if let glow2 = CGGradient(
        colorsSpace: colorSpace,
        colors: [
            NSColor(calibratedRed: 0.14, green: 0.84, blue: 0.62, alpha: 0.22).cgColor,
            NSColor(calibratedRed: 0.14, green: 0.84, blue: 0.62, alpha: 0.0).cgColor
        ] as CFArray,
        locations: [0.0, 1.0]
    ) {
        ctx.drawRadialGradient(
            glow2,
            startCenter: CGPoint(x: cardRect.maxX - cardRect.width * 0.24, y: cardRect.minY + cardRect.height * 0.24),
            startRadius: 0,
            endCenter: CGPoint(x: cardRect.maxX - cardRect.width * 0.24, y: cardRect.minY + cardRect.height * 0.24),
            endRadius: cardRect.width * 0.58,
            options: []
        )
    }

    // Helper to draw a track + gradient progress ring
    func drawRing(radius: CGFloat, lineWidth: CGFloat, fraction: CGFloat, startColor: NSColor, endColor: NSColor) {
        // Track ring
        ctx.saveGState()
        ctx.setLineWidth(lineWidth)
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.11).cgColor)
        ctx.addArc(center: center, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
        ctx.strokePath()
        ctx.restoreGState()

        // Progress arc (starts at 12 o'clock, sweeps clockwise)
        let startAngle = CGFloat.pi / 2.0
        let endAngle = startAngle - (.pi * 2.0 * fraction)
        let arcPath = CGMutablePath()
        arcPath.addArc(center: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: true)
        let stroked = arcPath.copy(strokingWithWidth: lineWidth, lineCap: .round, lineJoin: .round, miterLimit: 10)

        // Subtle outer neon glow
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: lineWidth * 0.85, color: startColor.withAlphaComponent(0.55).cgColor)
        ctx.addPath(stroked)
        ctx.setFillColor(startColor.cgColor)
        ctx.fillPath()
        ctx.restoreGState()

        // Gradient fill inside stroked arc
        ctx.saveGState()
        ctx.addPath(stroked)
        ctx.clip()
        if let grad = CGGradient(
            colorsSpace: colorSpace,
            colors: [startColor.cgColor, endColor.cgColor] as CFArray,
            locations: [0.0, 1.0]
        ) {
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: center.x - radius, y: center.y + radius),
                end: CGPoint(x: center.x + radius, y: center.y - radius),
                options: []
            )
        }
        ctx.restoreGState()
    }

    // Outer Ring: Antigravity (Cyan -> Electric Indigo)
    drawRing(
        radius: cardRect.width * 0.34,
        lineWidth: cardRect.width * 0.088,
        fraction: 0.78,
        startColor: NSColor(calibratedRed: 0.28, green: 0.78, blue: 1.0, alpha: 1.0),
        endColor: NSColor(calibratedRed: 0.56, green: 0.38, blue: 1.0, alpha: 1.0)
    )

    // Inner Ring: Codex (Mint -> Emerald)
    drawRing(
        radius: cardRect.width * 0.215,
        lineWidth: cardRect.width * 0.082,
        fraction: 0.90,
        startColor: NSColor(calibratedRed: 0.22, green: 0.92, blue: 0.66, alpha: 1.0),
        endColor: NSColor(calibratedRed: 0.10, green: 0.72, blue: 0.74, alpha: 1.0)
    )

    // Crisp 4-point AI sparkle star in the center
    let starR = cardRect.width * 0.092
    let starInner = starR * 0.26
    let starPath = CGMutablePath()
    starPath.move(to: CGPoint(x: center.x, y: center.y + starR))
    starPath.addQuadCurve(to: CGPoint(x: center.x + starR, y: center.y), control: CGPoint(x: center.x + starInner, y: center.y + starInner))
    starPath.addQuadCurve(to: CGPoint(x: center.x, y: center.y - starR), control: CGPoint(x: center.x + starInner, y: center.y - starInner))
    starPath.addQuadCurve(to: CGPoint(x: center.x - starR, y: center.y), control: CGPoint(x: center.x - starInner, y: center.y - starInner))
    starPath.addQuadCurve(to: CGPoint(x: center.x, y: center.y + starR), control: CGPoint(x: center.x - starInner, y: center.y + starInner))
    starPath.closeSubpath()

    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: cardRect.width * 0.05, color: NSColor.white.withAlphaComponent(0.65).cgColor)
    ctx.addPath(starPath)
    ctx.setFillColor(NSColor.white.withAlphaComponent(0.95).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Inner glass specular rim border
    let rimInset = max(1.0, cardRect.width * 0.006)
    let rimRect = cardRect.insetBy(dx: rimInset, dy: rimInset)
    let rimPath = CGPath(roundedRect: rimRect, cornerWidth: cornerRadius - rimInset, cornerHeight: cornerRadius - rimInset, transform: nil)
    ctx.addPath(rimPath)
    ctx.setLineWidth(max(1.0, cardRect.width * 0.012))
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.22).cgColor)
    ctx.strokePath()

    ctx.restoreGState()
    image.unlockFocus()
    return image
}

func savePNG(_ image: NSImage, to url: URL, pixelSize: Int) throws {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        throw NSError(domain: "IconGen", code: 1)
    }
    rep.size = NSSize(width: pixelSize, height: pixelSize)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    image.draw(in: NSRect(x: 0, y: 0, width: pixelSize, height: pixelSize))
    NSGraphicsContext.restoreGraphicsState()
    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "IconGen", code: 2)
    }
    try data.write(to: url)
}

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate_icon <output.iconset>\n", stderr)
    exit(1)
}

let outDir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

let master = renderIcon(size: 1024)
for (name, px) in specs {
    try savePNG(master, to: outDir.appendingPathComponent(name), pixelSize: px)
}
print("Generated iconset at \(outDir.path)")
