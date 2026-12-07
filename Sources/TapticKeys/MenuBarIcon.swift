import AppKit

/// Renders the Option 1 sculpted keycap + haptic waves emblem as a cached vector template `NSImage`.
@MainActor
enum MenuBarIcon {
    private static let activeImage: NSImage = makeImage(showWaves: true)
    private static let inactiveImage: NSImage = makeImage(showWaves: false)

    /// Returns a cached monochrome template image sized for the macOS menu bar.
    /// - Parameter showWaves: Includes the concentric haptic waves when `true` (active state).
    static func image(showWaves: Bool) -> NSImage {
        showWaves ? activeImage : inactiveImage
    }

    private static func makeImage(showWaves: Bool) -> NSImage {
        let size = NSSize(width: 22, height: 18)
        let image = NSImage(size: size, flipped: true) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }

            // Source artwork bounds inside the 1024x1024 SVG: x in [78, 946] (w=868), y in [250, 774] (h=524).
            let scale = min((rect.width - 2) / 868.0, (rect.height - 2) / 524.0)
            let offsetX = (rect.width - 1024.0 * scale) / 2.0
            let offsetY = (rect.height - 1024.0 * scale) / 2.0

            ctx.saveGState()
            ctx.translateBy(x: offsetX, y: offsetY)
            ctx.scaleBy(x: scale, y: scale)

            NSColor.black.setFill()
            NSColor.black.setStroke()

            // Outer sculpted keycap silhouette with recessed top cutout (even-odd fill).
            let keycapPath = CGMutablePath()
            keycapPath.addRoundedRect(
                in: CGRect(x: 286, y: 282, width: 452, height: 460),
                cornerWidth: 86,
                cornerHeight: 86
            )
            keycapPath.addRoundedRect(
                in: CGRect(x: 350, y: 344, width: 324, height: 300),
                cornerWidth: 54,
                cornerHeight: 54
            )
            ctx.addPath(keycapPath)
            ctx.fillPath(using: .evenOdd)

            // Center tactile keycap pad.
            let innerPad = CGPath(
                roundedRect: CGRect(x: 404, y: 394, width: 216, height: 200),
                cornerWidth: 34,
                cornerHeight: 34,
                transform: nil
            )
            ctx.addPath(innerPad)
            ctx.fillPath()

            if showWaves {
                ctx.setLineWidth(54)
                ctx.setLineCap(.round)

                let innerHalfAngle = atan2(118.0, 156.5)
                let outerHalfAngle = atan2(192.0, 225.28)

                // Left inner & outer arcs (bulging left around angle π).
                ctx.addArc(
                    center: CGPoint(x: 374.5, y: 512),
                    radius: 196,
                    startAngle: .pi - innerHalfAngle,
                    endAngle: .pi + innerHalfAngle,
                    clockwise: false
                )
                ctx.strokePath()

                ctx.addArc(
                    center: CGPoint(x: 359.28, y: 512),
                    radius: 296,
                    startAngle: .pi - outerHalfAngle,
                    endAngle: .pi + outerHalfAngle,
                    clockwise: false
                )
                ctx.strokePath()

                // Right inner & outer arcs (bulging right around angle 0).
                ctx.addArc(
                    center: CGPoint(x: 649.5, y: 512),
                    radius: 196,
                    startAngle: -innerHalfAngle,
                    endAngle: innerHalfAngle,
                    clockwise: false
                )
                ctx.strokePath()

                ctx.addArc(
                    center: CGPoint(x: 664.72, y: 512),
                    radius: 296,
                    startAngle: -outerHalfAngle,
                    endAngle: outerHalfAngle,
                    clockwise: false
                )
                ctx.strokePath()
            }

            ctx.restoreGState()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "TapticKeys"
        return image
    }
}
