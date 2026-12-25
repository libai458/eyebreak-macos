import AppKit
import CoreGraphics
import Foundation

// Usage: swift generate_icon.swift <output_iconset_dir> [optional_pwa_png_path]
let args = CommandLine.arguments
guard args.count >= 2 else {
    fputs("Usage: generate_icon.swift <output_iconset_dir> [pwa_icon_png]\n", stderr)
    exit(1)
}

let outputDir = URL(fileURLWithPath: args[1])
try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

func drawIcon(size: Int) -> Data? {
    let s = CGFloat(size)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // Soft rounded squircle background
    let pad = s * 0.08
    let cardRect = CGRect(x: pad, y: pad, width: s - pad * 2, height: s - pad * 2)
    let radius = cardRect.width * 0.225
    let cardPath = CGPath(roundedRect: cardRect, cornerWidth: radius, cornerHeight: radius, transform: nil)

    // Subtle drop shadow for depth
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.015), blur: s * 0.04, color: NSColor.black.withAlphaComponent(0.18).cgColor)
    ctx.addPath(cardPath)
    ctx.setFillColor(NSColor(calibratedRed: 0.94, green: 0.96, blue: 0.98, alpha: 1.0).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Gradient background fill clipped to card
    ctx.saveGState()
    ctx.addPath(cardPath)
    ctx.clip()

    let bgColors = [
        NSColor(calibratedRed: 0.96, green: 0.97, blue: 0.99, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.85, green: 0.89, blue: 0.94, alpha: 1.0).cgColor
    ] as CFArray
    if let bgGrad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            bgGrad,
            start: CGPoint(x: s * 0.5, y: s - pad),
            end: CGPoint(x: s * 0.5, y: pad),
            options: []
        )
    }

    // Subtle top inner sheen
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.75).cgColor)
    ctx.setLineWidth(max(1, s * 0.015))
    ctx.addPath(cardPath)
    ctx.strokePath()

    // Center vertical segmented meter housing (inspired by Eye Monitor icon)
    let meterW = s * 0.22
    let meterH = s * 0.58
    let meterRect = CGRect(x: (s - meterW) * 0.5, y: (s - meterH) * 0.5, width: meterW, height: meterH)
    let meterRadius = meterW * 0.22
    let meterPath = CGPath(roundedRect: meterRect, cornerWidth: meterRadius, cornerHeight: meterRadius, transform: nil)

    // Housing shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.012), blur: s * 0.03, color: NSColor.black.withAlphaComponent(0.22).cgColor)
    ctx.addPath(meterPath)
    ctx.setFillColor(NSColor(calibratedRed: 0.10, green: 0.12, blue: 0.16, alpha: 1.0).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Draw 8 segments inside housing (bottom 4 lit teal→cyan, top 4 dark slate)
    let segCount = 8
    let insetX = meterW * 0.16
    let insetY = meterH * 0.06
    let gap = meterH * 0.025
    let innerH = meterH - insetY * 2
    let segH = (innerH - gap * CGFloat(segCount - 1)) / CGFloat(segCount)
    let segW = meterW - insetX * 2

    for i in 0..<segCount {
        let y = meterRect.minY + insetY + CGFloat(i) * (segH + gap)
        let segRect = CGRect(x: meterRect.minX + insetX, y: y, width: segW, height: segH)
        let segPath = CGPath(roundedRect: segRect, cornerWidth: segH * 0.22, cornerHeight: segH * 0.22, transform: nil)

        ctx.addPath(segPath)
        if i < 4 {
            let t = CGFloat(i) / 3.0
            let r = 0.28 + 0.18 * t
            let g = 0.84 + 0.08 * t
            let b = 0.78 + 0.18 * t
            ctx.setFillColor(NSColor(calibratedRed: r, green: g, blue: b, alpha: 1.0).cgColor)
        } else {
            ctx.setFillColor(NSColor(calibratedRed: 0.22, green: 0.26, blue: 0.32, alpha: 1.0).cgColor)
        }
        ctx.fillPath()
    }

    // Subtle metallic border around meter
    ctx.addPath(meterPath)
    ctx.setStrokeColor(NSColor(calibratedRed: 0.04, green: 0.05, blue: 0.07, alpha: 1.0).cgColor)
    ctx.setLineWidth(max(1, s * 0.012))
    ctx.strokePath()

    ctx.restoreGState()

    guard let cgImage = ctx.makeImage() else { return nil }
    let rep = NSBitmapImageRep(cgImage: cgImage)
    return rep.representation(using: .png, properties: [:])
}

let sizes: [(name: String, px: Int)] = [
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

for item in sizes {
    if let data = drawIcon(size: item.px) {
        try data.write(to: outputDir.appendingPathComponent(item.name))
    }
}

if args.count >= 3 {
    let pwaURL = URL(fileURLWithPath: args[2])
    if let data = drawIcon(size: 512) {
        try FileManager.default.createDirectory(at: pwaURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: pwaURL)
    }
}
