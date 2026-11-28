// Draws the DMG window background: Runway on the left, Applications on the right, an arrow between.
// swift scripts/make-dmg-background.swift <out.png> <scale>
import AppKit

let out = CommandLine.arguments[1]
let scale = CGFloat(Double(CommandLine.arguments[2]) ?? 1)
let size = CGSize(width: 600, height: 380)

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = size
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

NSColor.white.setFill()
CGRect(origin: .zero, size: size).fill()

// Icon centers (make-dmg.sh places the icons there): y is measured from the top in Finder.
let arrowY = size.height - 170
let arrow = NSBezierPath()
arrow.move(to: CGPoint(x: 248, y: arrowY))
arrow.line(to: CGPoint(x: 352, y: arrowY))
arrow.move(to: CGPoint(x: 340, y: arrowY + 10))
arrow.line(to: CGPoint(x: 352, y: arrowY))
arrow.line(to: CGPoint(x: 340, y: arrowY - 10))
arrow.lineWidth = 2
arrow.lineCapStyle = .round
arrow.lineJoinStyle = .round
NSColor(white: 0.63, alpha: 1).setStroke()
arrow.stroke()

let caption = NSAttributedString(string: "Drag Runway to Applications", attributes: [
    .font: NSFont.systemFont(ofSize: 13),
    .foregroundColor: NSColor(white: 0.4, alpha: 1),
])
caption.draw(at: CGPoint(x: (size.width - caption.size().width) / 2, y: 64))

NSGraphicsContext.current = nil
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
