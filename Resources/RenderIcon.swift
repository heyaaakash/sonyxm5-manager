import AppKit

let output = URL(fileURLWithPath: CommandLine.arguments[1])
let size = 1024
let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
                              bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                              colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
let tile = NSBezierPath(roundedRect: NSRect(x: 92, y: 92, width: 840, height: 840), xRadius: 192, yRadius: 192)
let background = NSGradient(starting: NSColor(srgbRed: 0.12, green: 0.12, blue: 0.11, alpha: 1),
                            ending: NSColor(srgbRed: 0.31, green: 0.27, blue: 0.22, alpha: 1))!
background.draw(in: tile, angle: 58)

NSColor(srgbRed: 0.90, green: 0.77, blue: 0.60, alpha: 1).set()
let headband = NSBezierPath()
headband.move(to: NSPoint(x: 300, y: 412))
headband.line(to: NSPoint(x: 300, y: 540))
headband.curve(to: NSPoint(x: 724, y: 540), controlPoint1: NSPoint(x: 300, y: 822),
               controlPoint2: NSPoint(x: 724, y: 822))
headband.line(to: NSPoint(x: 724, y: 412))
headband.lineWidth = 46
headband.lineCapStyle = .round
headband.stroke()
for x in [271, 665] {
    NSBezierPath(roundedRect: NSRect(x: x, y: 310, width: 88, height: 170), xRadius: 38, yRadius: 38).fill()
}
NSGraphicsContext.restoreGraphicsState()
try bitmap.representation(using: .png, properties: [:])!.write(to: output)
