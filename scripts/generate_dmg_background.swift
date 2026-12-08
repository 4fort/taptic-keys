#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

/// Generates minimal 1x (660x400) and 2x (1320x800) DMG Finder background PNGs.
/// Usage: swift generate_dmg_background.swift <output-1x.png> <output-2x.png> [version]

let args = CommandLine.arguments
guard args.count >= 3 else {
    fputs("Usage: generate_dmg_background.swift <out-1x.png> <out-2x.png> [version]\n", stderr)
    exit(1)
}

let out1x = args[1]
let out2x = args[2]
let version = args.count >= 4 ? args[3] : ""

func renderBackground(scale: CGFloat, to path: String) throws {
    let logicalWidth: CGFloat = 660
    let logicalHeight: CGFloat = 400
    let pixelWidth = Int(logicalWidth * scale)
    let pixelHeight = Int(logicalHeight * scale)

    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelWidth,
        pixelsHigh: pixelHeight,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .calibratedRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        throw NSError(domain: "DMGBackground", code: 1)
    }

    rep.size = NSSize(width: logicalWidth, height: logicalHeight)

    guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else {
        throw NSError(domain: "DMGBackground", code: 2)
    }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx
    let ctx = nsCtx.cgContext
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // 1. Subtle studio light aluminum-white vertical gradient
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bgColors = [
        CGColor(red: 0.985, green: 0.985, blue: 0.988, alpha: 1.0),
        CGColor(red: 0.953, green: 0.953, blue: 0.961, alpha: 1.0),
    ] as CFArray
    if let gradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: 0, y: logicalHeight),
            end: CGPoint(x: 0, y: 0),
            options: []
        )
    }

    // 2. Subtle top header ("TapticKeys" + optional version)
    let titleStyle = NSMutableParagraphStyle()
    titleStyle.alignment = .center

    let titleAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 18, weight: .semibold),
        .foregroundColor: NSColor(calibratedRed: 0.08, green: 0.08, blue: 0.09, alpha: 1.0),
        .kern: -0.4,
        .paragraphStyle: titleStyle,
    ]
    let title = version.isEmpty ? "TapticKeys" : "TapticKeys \(version)"
    (title as NSString).draw(
        in: CGRect(x: 0, y: logicalHeight - 66, width: logicalWidth, height: 26),
        withAttributes: titleAttrs
    )

    // 3. Soft dashed destination ring around Applications drop target (x=475, Finder y=195 -> AppKit y=205)
    let dropCenter = CGPoint(x: 475, y: logicalHeight - 195)
    let ringRect = CGRect(x: dropCenter.x - 66, y: dropCenter.y - 66, width: 132, height: 132)
    let ringPath = CGPath(roundedRect: ringRect, cornerWidth: 28, cornerHeight: 28, transform: nil)
    ctx.saveGState()
    ctx.setStrokeColor(CGColor(red: 0.07, green: 0.07, blue: 0.08, alpha: 0.09))
    ctx.setLineWidth(1.5)
    ctx.setLineDash(phase: 0, lengths: [5, 5])
    ctx.addPath(ringPath)
    ctx.strokePath()
    ctx.restoreGState()

    // 4. Clean centered drag arrow between TapticKeys.app (x=185) and Applications (x=475)
    let arrowY = logicalHeight - 195
    let arrowStartX: CGFloat = 290
    let arrowEndX: CGFloat = 370

    ctx.saveGState()
    ctx.setStrokeColor(CGColor(red: 0.07, green: 0.07, blue: 0.08, alpha: 0.28))
    ctx.setLineWidth(2.2)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)

    ctx.beginPath()
    ctx.move(to: CGPoint(x: arrowStartX, y: arrowY))
    ctx.addLine(to: CGPoint(x: arrowEndX, y: arrowY))
    ctx.strokePath()

    ctx.beginPath()
    ctx.move(to: CGPoint(x: arrowEndX - 10, y: arrowY + 10))
    ctx.addLine(to: CGPoint(x: arrowEndX, y: arrowY))
    ctx.addLine(to: CGPoint(x: arrowEndX - 10, y: arrowY - 10))
    ctx.strokePath()
    ctx.restoreGState()

    // 5. Minimal instruction caption along the bottom
    let captionAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 12.5, weight: .medium),
        .foregroundColor: NSColor(calibratedRed: 0.38, green: 0.38, blue: 0.41, alpha: 1.0),
        .paragraphStyle: titleStyle,
    ]
    ("Drag TapticKeys into Applications to install" as NSString).draw(
        in: CGRect(x: 0, y: 34, width: logicalWidth, height: 22),
        withAttributes: captionAttrs
    )

    NSGraphicsContext.restoreGraphicsState()

    guard let pngData = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "DMGBackground", code: 3)
    }
    try pngData.write(to: URL(fileURLWithPath: path))
}

try renderBackground(scale: 1.0, to: out1x)
try renderBackground(scale: 2.0, to: out2x)
