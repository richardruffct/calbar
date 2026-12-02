// Draws the CalBar app icon and writes an .iconset folder.
// Usage: swift scripts/make-icon.swift <output.iconset>
// Then: iconutil -c icns <output.iconset> -o Resources/AppIcon.icns
// (`make icon` does both.)

import AppKit

let outDir = URL(fileURLWithPath: CommandLine.arguments.count > 1
                 ? CommandLine.arguments[1] : "AppIcon.iconset")

/// Draws the icon on a 1024×1024 canvas (y axis points up).
func drawIcon(in ctx: CGContext) {
    // macOS icon grid: the body is 824×824, inset 100pt, with a continuous-corner radius.
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let bodyPath = NSBezierPath(roundedRect: body, xRadius: 185, yRadius: 185)

    // Drop shadow under the body.
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
    shadow.shadowBlurRadius = 24
    shadow.shadowOffset = NSSize(width: 0, height: -10)
    shadow.set()
    NSColor.black.setFill()
    bodyPath.fill()
    NSGraphicsContext.restoreGraphicsState()

    // Charcoal background with a soft vertical gradient.
    NSGraphicsContext.saveGraphicsState()
    bodyPath.addClip()
    NSGradient(starting: NSColor(calibratedWhite: 0.22, alpha: 1),
               ending: NSColor(calibratedWhite: 0.11, alpha: 1))!
        .draw(in: body, angle: -90)

    // Accent header band.
    let accent = NSColor(calibratedRed: 0.16, green: 0.47, blue: 0.98, alpha: 1)
    let accentDark = NSColor(calibratedRed: 0.10, green: 0.34, blue: 0.85, alpha: 1)
    let header = CGRect(x: body.minX, y: body.maxY - 210, width: body.width, height: 210)
    NSGradient(starting: accent, ending: accentDark)!.draw(in: header, angle: -90)

    // Two "binder rings" on the header.
    NSColor.white.withAlphaComponent(0.9).setFill()
    for x in [body.minX + 230, body.maxX - 230] {
        NSBezierPath(roundedRect: CGRect(x: x - 22, y: header.midY - 10, width: 44, height: 84),
                     xRadius: 22, yRadius: 22).fill()
    }
    NSGraphicsContext.restoreGraphicsState()

    // Day grid: 7 columns × 5 rows of small rounded squares.
    let cols = 7, rows = 5
    let gridInset: CGFloat = 70
    let gridRect = CGRect(x: body.minX + gridInset,
                          y: body.minY + gridInset,
                          width: body.width - gridInset * 2,
                          height: header.minY - body.minY - gridInset * 1.6)
    let gap: CGFloat = 22
    let cellW = (gridRect.width - gap * CGFloat(cols - 1)) / CGFloat(cols)
    let cellH = (gridRect.height - gap * CGFloat(rows - 1)) / CGFloat(rows)
    let today = (row: 2, col: 3)

    for row in 0..<rows {
        for col in 0..<cols {
            let rect = CGRect(x: gridRect.minX + CGFloat(col) * (cellW + gap),
                              y: gridRect.maxY - CGFloat(row + 1) * cellH - CGFloat(row) * gap,
                              width: cellW, height: cellH)
            let path = NSBezierPath(roundedRect: rect, xRadius: 14, yRadius: 14)
            // First and last cells are greyed spill-over days.
            let spill = (row == 0 && col < 2) || (row == rows - 1 && col > 3)
            if row == today.row && col == today.col {
                accent.setFill()
                path.fill()
                NSColor.white.setStroke()
                let ring = NSBezierPath(roundedRect: rect.insetBy(dx: 9, dy: 9), xRadius: 8, yRadius: 8)
                ring.lineWidth = 7
                ring.stroke()
            } else {
                NSColor.white.withAlphaComponent(spill ? 0.12 : 0.38).setFill()
                path.fill()
            }
        }
    }
}

func render(size: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: size, height: size)
    NSGraphicsContext.saveGraphicsState()
    let gc = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = gc
    gc.imageInterpolation = .high
    let scale = CGFloat(size) / 1024
    gc.cgContext.scaleBy(x: scale, y: scale)
    drawIcon(in: gc.cgContext)
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        try render(size: base * scale).write(to: outDir.appendingPathComponent(name))
    }
}
print("Wrote \(outDir.path)")
