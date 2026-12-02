// Draws the DMG window background: scripts/dmg/background.tiff.
//
// Usage: swift scripts/dmg/make-background.swift
//
// The TIFF holds a 1x and a 2x image, so Finder stays sharp on Retina displays.
// The window size and icon positions here must match scripts/dmg/settings.py.
import AppKit

let width = 640.0, height = 400.0
let appCenter = CGPoint(x: 170, y: 190)   // Finder coordinates: origin top left
let appsCenter = CGPoint(x: 470, y: 190)

let here = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()

func render(scale: Double) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(width * scale), pixelsHigh: Int(height * scale),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: width, height: height)

    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = context
    context.imageInterpolation = .none
    context.shouldAntialias = false

    // Flip to Finder's top-left coordinates.
    let cg = context.cgContext
    cg.translateBy(x: 0, y: height)
    cg.scaleBy(x: 1, y: -1)

    NSColor(srgbRed: 0.965, green: 0.965, blue: 0.955, alpha: 1).setFill()
    NSRect(x: 0, y: 0, width: width, height: height).fill()

    // A pixel-art arrow on an 8pt grid, echoing the app icon's pixel paperclip.
    let px = 8.0
    NSColor(srgbRed: 0.62, green: 0.62, blue: 0.60, alpha: 1).setFill()
    let arrowLeft = appCenter.x + 88, arrowRight = appsCenter.x - 88
    let midY = appCenter.y - px / 2
    // Dashed shaft.
    var x = arrowLeft
    while x < arrowRight - 4 * px {
        NSRect(x: x, y: midY, width: px * 2, height: px).fill()
        x += px * 3
    }
    // Head: a stepped triangle pointing right.
    let tip = arrowRight
    for step in 0..<4 {
        let column = tip - Double(step + 1) * px
        let half = Double(step) * px
        NSRect(x: column, y: midY - half, width: px, height: px + half * 2).fill()
    }

    // Caption.
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    let caption = NSAttributedString(
        string: "Drag clipt into Applications to install",
        attributes: [
            .font: NSFont.systemFont(ofSize: 15, weight: .medium),
            .foregroundColor: NSColor(srgbRed: 0.45, green: 0.45, blue: 0.43, alpha: 1),
            .paragraphStyle: paragraph,
        ])
    context.shouldAntialias = true
    // Text draws upside down in a flipped context unless the context says it's flipped.
    let flipped = NSGraphicsContext(cgContext: cg, flipped: true)
    NSGraphicsContext.current = flipped
    caption.draw(in: NSRect(x: 0, y: 316, width: width, height: 24))

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let tiff = NSMutableData()
let destination = CGImageDestinationCreateWithData(tiff, "public.tiff" as CFString, 2, nil)!
for scale in [1.0, 2.0] {
    let image = render(scale: scale).cgImage!
    let dpi = 72 * scale
    CGImageDestinationAddImage(destination, image, [
        kCGImagePropertyDPIWidth: dpi, kCGImagePropertyDPIHeight: dpi,
        kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFCompression: 5],  // LZW
    ] as CFDictionary)
}
CGImageDestinationFinalize(destination)
let out = here.appendingPathComponent("background.tiff")
try! (tiff as Data).write(to: out)
print("wrote \(out.path)")
