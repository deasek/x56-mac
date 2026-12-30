import AppKit

/// The outline of a flight stick seen from the side, for the icon of the program and for the menu bar. Drawn on a square of 1024 points, y downwards.
enum StickShape {
    static let grip = leaning {
        $0.move(to: CGPoint(x: 446, y: 650))
        $0.addCurve(to: CGPoint(x: 464, y: 510), control1: CGPoint(x: 446, y: 600), control2: CGPoint(x: 464, y: 560))
        $0.addCurve(to: CGPoint(x: 452, y: 372), control1: CGPoint(x: 464, y: 460), control2: CGPoint(x: 462, y: 420))
        $0.addCurve(to: CGPoint(x: 396, y: 330), control1: CGPoint(x: 446, y: 346), control2: CGPoint(x: 410, y: 350))
        $0.addCurve(to: CGPoint(x: 418, y: 238), control1: CGPoint(x: 376, y: 300), control2: CGPoint(x: 384, y: 252))
        $0.addLine(to: CGPoint(x: 590, y: 196))
        $0.addCurve(to: CGPoint(x: 654, y: 270), control1: CGPoint(x: 640, y: 186), control2: CGPoint(x: 668, y: 222))
        $0.addCurve(to: CGPoint(x: 606, y: 420), control1: CGPoint(x: 638, y: 326), control2: CGPoint(x: 606, y: 356))
        $0.addCurve(to: CGPoint(x: 644, y: 650), control1: CGPoint(x: 606, y: 500), control2: CGPoint(x: 644, y: 560))
        $0.closeSubpath()
    }
    static let trigger = leaning {
        $0.move(to: CGPoint(x: 408, y: 336))
        $0.addCurve(to: CGPoint(x: 390, y: 456), control1: CGPoint(x: 412, y: 384), control2: CGPoint(x: 408, y: 424))
        $0.addCurve(to: CGPoint(x: 412, y: 470), control1: CGPoint(x: 384, y: 470), control2: CGPoint(x: 398, y: 480))
        $0.addCurve(to: CGPoint(x: 470, y: 350), control1: CGPoint(x: 444, y: 444), control2: CGPoint(x: 466, y: 404))
        $0.closeSubpath()
    }
    /// The hat and the button on top of the head.
    static let hat = leaning { $0.addRoundedRect(in: CGRect(x: 446, y: 158, width: 62, height: 90), cornerWidth: 20, cornerHeight: 20) }
    static let button = leaning { $0.addRoundedRect(in: CGRect(x: 540, y: 168, width: 66, height: 60), cornerWidth: 18, cornerHeight: 18) }
    /// Where the edge of the hand rests.
    static let rest = leaning { $0.addRoundedRect(in: CGRect(x: 402, y: 630, width: 278, height: 46), cornerWidth: 23, cornerHeight: 23) }
    static let column = leaning { $0.addRect(CGRect(x: 490, y: 640, width: 88, height: 90)) }
    static let boot = path {
        $0.move(to: CGPoint(x: 350, y: 760))
        $0.addCurve(to: CGPoint(x: 470, y: 688), control1: CGPoint(x: 392, y: 756), control2: CGPoint(x: 426, y: 688))
        $0.addLine(to: CGPoint(x: 598, y: 688))
        $0.addCurve(to: CGPoint(x: 718, y: 760), control1: CGPoint(x: 642, y: 688), control2: CGPoint(x: 676, y: 756))
        $0.closeSubpath()
    }
    static let base = path { $0.addRoundedRect(in: CGRect(x: 286, y: 752, width: 496, height: 84), cornerWidth: 38, cornerHeight: 38) }

    /// The stick is pushed a little to the side, about the middle of its boot.
    static let lean = CGAffineTransform(translationX: 534, y: 730).rotated(by: 0.17).translatedBy(x: -534, y: -730)
    private static func leaning(_ draw: (CGMutablePath) -> Void) -> CGPath { var t = lean; let p = path(draw); return p.copy(using: &t) ?? p }
    private static func path(_ draw: (CGMutablePath) -> Void) -> CGPath { let p = CGMutablePath(); draw(p); return p }

    /// The stick for the menu bar, in the colour of the bar: filled while the device is there and keys are sent, else only its outline.
    static func menuImage(filled: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            let scale = 17.0 / 700
            c.translateBy(x: 9 - 534 * scale, y: 9 - 493 * scale); c.scaleBy(x: scale, y: scale)
            let all = [trigger, hat, button, rest, column, boot, base].reduce(grip) { $0.union($1) }
            c.addPath(all)
            if filled { c.fillPath() } else { c.setLineWidth(46); c.setLineJoin(.round); c.strokePath() }
            return true
        }
        image.isTemplate = true
        return image
    }
}
