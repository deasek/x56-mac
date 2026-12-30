// Draws Resources/X56.icns and docs/icon.png. Run it with scripts/make-icon.sh; the outline of the stick is in Sources/X56App/StickShape.swift.
import AppKit

@main enum MakeIcon {
    static let space = CGColorSpace(name: CGColorSpace.sRGB)!
    static func colour(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(colorSpace: space, components: [CGFloat(hex >> 16 & 255) / 255, CGFloat(hex >> 8 & 255) / 255, CGFloat(hex & 255) / 255, alpha])!
    }

    static func draw(_ c: CGContext) {
        func gradient(_ colours: [CGColor], _ a: CGPoint, _ b: CGPoint) {
            c.drawLinearGradient(CGGradient(colorsSpace: space, colors: colours as CFArray, locations: nil)!, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        func glow(_ at: CGPoint, _ radius: CGFloat, _ tint: CGColor) {
            c.drawRadialGradient(CGGradient(colorsSpace: space, colors: [tint, tint.copy(alpha: 0)!] as CFArray, locations: nil)!, startCenter: at, startRadius: 0, endCenter: at, endRadius: radius, options: [])
        }
        // Shadows do not follow the scale of the context, so a small icon would get the shadow of a big one.
        let scale = abs(c.ctm.a)
        func shadow(_ down: CGFloat, _ blur: CGFloat, _ tint: CGColor) { c.setShadow(offset: CGSize(width: 0, height: -down * scale), blur: blur * scale, color: tint) }
        func inside(_ path: CGPath, _ body: () -> Void) { c.saveGState(); c.addPath(path); c.clip(); body(); c.restoreGState() }
        /// A solid part: shadow, gradient from the light side to the dark side, a thin bright edge.
        func solid(_ path: CGPath, _ colours: [CGColor], edge: CGFloat = 0.5) {
            let box = path.boundingBox
            c.saveGState(); shadow(14, 30, colour(0x020A24, 0.55)); c.addPath(path); c.setFillColor(colours.last!); c.fillPath(); c.restoreGState()
            inside(path) {
                gradient(colours, CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.maxY))
                c.addPath(path); c.setStrokeColor(colour(0xFFFFFF, edge)); c.setLineWidth(7); c.strokePath()
            }
        }

        let middle = CGPoint(x: 534, y: 440)
        // The plate has the size and the corners of Apple's grid for icons.
        let plate = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
        c.saveGState(); shadow(10, 22, colour(0x000000, 0.35)); c.addPath(plate); c.setFillColor(colour(0x0B1B52)); c.fillPath(); c.restoreGState()
        inside(plate) {
            gradient([colour(0x3E8BFF), colour(0x1C45C8), colour(0x0B1650)], CGPoint(x: 512, y: 100), CGPoint(x: 512, y: 924))
            glow(CGPoint(x: 400, y: 200), 460, colour(0x9AD4FF, 0.45))
            // The way of the stick, like the field in the live view.
            c.setStrokeColor(colour(0xFFFFFF, 0.13)); c.setLineWidth(5)
            for r in [190.0, 300, 410] { c.strokeEllipse(in: CGRect(x: middle.x - r, y: middle.y - r, width: 2 * r, height: 2 * r)) }
            // Light under the base, as on the device.
            c.saveGState(); c.translateBy(x: 512, y: 836); c.scaleBy(x: 1, y: 0.34); glow(.zero, 380, colour(0x4FF0FF, 0.95)); c.restoreGState()
            c.addPath(plate); c.setStrokeColor(colour(0xFFFFFF, 0.22)); c.setLineWidth(8); c.strokePath()
        }
        c.translateBy(x: -22, y: 0)
        let dark = [colour(0x4A5878), colour(0x1B2440)], light = [colour(0xFFFFFF), colour(0xDCE6F7), colour(0x93A7CC)]
        solid(StickShape.base, dark, edge: 0.28)
        solid(StickShape.column, dark, edge: 0.1)
        solid(StickShape.boot, [colour(0x36435F), colour(0x141B31)], edge: 0.2)
        c.saveGState(); shadow(0, 26, colour(0x4FF0FF)); c.setStrokeColor(colour(0x8BF6FF)); c.setLineWidth(13); c.setLineCap(.round)
        c.move(to: CGPoint(x: 330, y: 794)); c.addLine(to: CGPoint(x: 738, y: 794)); c.strokePath(); c.restoreGState()
        solid(StickShape.hat, dark, edge: 0.35)
        solid(StickShape.button, [colour(0xFF7A66), colour(0xD9261C)], edge: 0.45)
        solid(StickShape.trigger, [colour(0xFFB13D), colour(0xF2600C)], edge: 0.45)
        solid(StickShape.grip, light, edge: 0.9)
        solid(StickShape.rest, dark, edge: 0.35)
        // Grooves where the fingers lie, and the seam between the head and the handle.
        inside(StickShape.grip) {
            c.concatenate(StickShape.lean)
            c.setLineCap(.round); c.setStrokeColor(colour(0x5D7099, 0.5)); c.setLineWidth(12)
            for y in [452.0, 500, 548] { c.move(to: CGPoint(x: 440, y: y)); c.addLine(to: CGPoint(x: 526, y: y + 10)); c.strokePath() }
            c.setStrokeColor(colour(0x5D7099, 0.35)); c.setLineWidth(8)
            c.move(to: CGPoint(x: 400, y: 330)); c.addCurve(to: CGPoint(x: 660, y: 318), control1: CGPoint(x: 480, y: 366), control2: CGPoint(x: 580, y: 360)); c.strokePath()
        }
    }

    static func png(_ pixels: Int) -> Data {
        let c = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.interpolationQuality = .high
        c.translateBy(x: 0, y: CGFloat(pixels)); c.scaleBy(x: CGFloat(pixels) / 1024, y: -CGFloat(pixels) / 1024)
        draw(c)
        return NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
    }

    /// Arguments: the folder for the icon set, and the file for the picture in the README.
    static func main() throws {
        let set = URL(filePath: CommandLine.arguments[1])
        try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
        for size in [16, 32, 128, 256, 512] {
            try png(size).write(to: set.appending(path: "icon_\(size)x\(size).png"))
            try png(size * 2).write(to: set.appending(path: "icon_\(size)x\(size)@2x.png"))
        }
        try png(256).write(to: URL(filePath: CommandLine.arguments[2]))
    }
}
