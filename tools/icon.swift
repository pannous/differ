// Draws the differ app icon (a stylised green/red diff) as a 1024×1024 PNG at the path given as argument.
import AppKit

let canvas: CGFloat = 1024
let tileInset: CGFloat = 100            // macOS icon grid: 824 pt tile on a 1024 canvas
let tileCornerRadius: CGFloat = 185
let tileTop = NSColor(red: 0.17, green: 0.20, blue: 0.26, alpha: 1)
let tileBottom = NSColor(red: 0.09, green: 0.11, blue: 0.15, alpha: 1)
let contextColor = NSColor(white: 1, alpha: 0.22)
let removedColor = NSColor(red: 0.93, green: 0.33, blue: 0.33, alpha: 1)
let addedColor = NSColor(red: 0.30, green: 0.80, blue: 0.45, alpha: 1)
let rowHeight: CGFloat = 78
let rowGap: CGFloat = 34
let rowInset: CGFloat = 92              // from the tile's sides
let signWidth: CGFloat = 46
let stroke: CGFloat = 15

enum Row { case context(CGFloat), removed(CGFloat), added(CGFloat) }   // width as a fraction
let rows: [Row] = [.context(0.62), .removed(1), .added(1), .added(0.78), .context(0.48)]

let image = NSImage(size: NSSize(width: canvas, height: canvas), flipped: true) { _ in
    let tile = NSRect(x: tileInset, y: tileInset, width: canvas - 2 * tileInset, height: canvas - 2 * tileInset)
    let tilePath = NSBezierPath(roundedRect: tile, xRadius: tileCornerRadius, yRadius: tileCornerRadius)
    NSGradient(starting: tileTop, ending: tileBottom)!.draw(in: tilePath, angle: 90)

    let fullWidth = tile.width - 2 * rowInset
    let totalHeight = CGFloat(rows.count) * rowHeight + CGFloat(rows.count - 1) * rowGap
    var y = tile.midY - totalHeight / 2
    for row in rows {
        let (fraction, color, sign): (CGFloat, NSColor, String?) = switch row {
        case .context(let f): (f, contextColor, nil)
        case .removed(let f): (f, removedColor, "−")
        case .added(let f): (f, addedColor, "+")
        }
        let bar = NSRect(x: tile.minX + rowInset, y: y, width: fullWidth * fraction, height: rowHeight)
        color.withAlphaComponent(sign == nil ? color.alphaComponent : 0.9).setFill()
        NSBezierPath(roundedRect: bar, xRadius: rowHeight / 2, yRadius: rowHeight / 2).fill()
        if sign != nil { drawSign(sign!, in: bar) }
        y += rowHeight + rowGap
    }
    return true
}

func drawSign(_ sign: String, in bar: NSRect) {
    NSColor.white.setFill()
    let center = NSPoint(x: bar.minX + bar.height / 2 + 12, y: bar.midY)
    NSBezierPath(roundedRect: NSRect(x: center.x - signWidth / 2, y: center.y - stroke / 2, width: signWidth, height: stroke),
                 xRadius: stroke / 2, yRadius: stroke / 2).fill()
    if sign == "+" {
        NSBezierPath(roundedRect: NSRect(x: center.x - stroke / 2, y: center.y - signWidth / 2, width: stroke, height: signWidth),
                     xRadius: stroke / 2, yRadius: stroke / 2).fill()
    }
}

let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(canvas), pixelsHigh: Int(canvas), bitsPerSample: 8,
                              samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                              bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
image.draw(in: NSRect(x: 0, y: 0, width: canvas, height: canvas))
NSGraphicsContext.restoreGraphicsState()
try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
