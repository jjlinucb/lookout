import AppKit
import CoreText

/// The look: "Salt flat and rust". Salt-crust paper, umber ink, dusk blue and
/// rust, Instrument Serif for titles and Public Sans for the rest, a glossy
/// finish on buttons and the icon, and a 3-point seam as the one signature.
/// Lookout's screens sit over a dark or blurred screen, so they use the dark
/// values; the icon uses the light ones.
@MainActor
enum Brand {
    static func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
                blue: CGFloat(hex & 0xff) / 255, alpha: alpha)
    }

    static let paperDark = rgb(0x16120f), surfaceDark = rgb(0x211b16), ruleDark = rgb(0x3a3129)
    static let inkDark = rgb(0xede6de), ink2Dark = rgb(0xb3a597)
    static let ink = rgb(0x292019), rule = rgb(0xcbc5be)
    static let scrim = rgb(0x1a1512, 0.62)
    static let sky: [UInt32] = [0x7bc0e5, 0x328fd3, 0x183c5d]
    static let earth: [UInt32] = [0xe8905a, 0xc1582f, 0x4e291d]
    static let seam: [UInt32] = [0x7bc0e5, 0x328fd3, 0xebdec8, 0xe8905a, 0xc1582f]

    // MARK: Type

    /// Registers the two bundled fonts for this process. Without them (a bare
    /// `swift run`) titles fall back to the system serif and the rest to the
    /// system font.
    static func registerFonts() {
        guard let folder = Bundle.main.resourceURL?.appendingPathComponent("fonts") else { return }
        for name in ["instrument-serif.woff2", "public-sans.woff2"] {
            CTFontManagerRegisterFontsForURL(folder.appendingPathComponent(name) as CFURL, .process, nil)
        }
    }

    static func title(_ size: CGFloat) -> NSFont {
        if let f = NSFont(name: "InstrumentSerif-Regular", size: size) { return f }
        let d = NSFont.systemFont(ofSize: size).fontDescriptor.withDesign(.serif)
        return d.flatMap { NSFont(descriptor: $0, size: size) } ?? .systemFont(ofSize: size)
    }

    static func body(_ size: CGFloat, bold: Bool = false) -> NSFont {
        NSFont(name: bold ? "PublicSansRoman-SemiBold" : "PublicSansRoman-Regular", size: size)
            ?? .systemFont(ofSize: size, weight: bold ? .semibold : .regular)
    }

    // MARK: Parts

    /// The signature: a 3-point seam, dusk blue through sand to rust.
    static func seamView(width: CGFloat, y: CGFloat) -> NSView {
        let v = NSView(frame: NSRect(x: 0, y: y, width: width, height: 3))
        let g = CAGradientLayer()
        g.colors = seam.map { rgb($0).cgColor }
        g.locations = [0, 0.28, 0.5, 0.72, 1]
        (g.startPoint, g.endPoint) = (CGPoint(x: 0, y: 0.5), CGPoint(x: 1, y: 0.5))
        g.frame = v.bounds
        v.wantsLayer = true
        v.layer?.addSublayer(g)
        return v
    }

    enum ButtonStyle { case primary, quiet, quietDark }

    /// A glossy button: a gradient, a white sheen over the top half, a light
    /// top edge. White text sits only on the dark blue.
    static func button(_ title: String, _ style: ButtonStyle, frame: NSRect, target: AnyObject, action: Selector) -> NSView {
        let (top, bottom, text, edge): (UInt32, UInt32, NSColor, NSColor) = switch style {
        case .primary: (0x3279b3, 0x255983, .white, rgb(0x183c5d))
        case .quiet: (0xfdfdfc, 0xe7e2dc, ink, rule)
        case .quietDark: (0x2a221c, 0x211b16, inkDark, ruleDark)
        }
        let box = NSView(frame: frame)
        box.wantsLayer = true
        box.layer?.cornerRadius = 12
        box.layer?.masksToBounds = true
        box.layer?.borderWidth = 1
        box.layer?.borderColor = edge.cgColor
        let fill = CAGradientLayer()
        fill.colors = [rgb(top).cgColor, rgb(bottom).cgColor]
        let gloss = CAGradientLayer()
        let sheen: CGFloat = style == .quietDark ? 0.10 : 0.45
        gloss.colors = [NSColor(white: 1, alpha: sheen).cgColor, NSColor(white: 1, alpha: sheen / 4).cgColor,
                        NSColor(white: 1, alpha: 0).cgColor]
        gloss.locations = [0, 0.48, 0.5]
        for l in [fill, gloss] {
            // Layer gradients run bottom to top in AppKit's flipped-up space.
            (l.startPoint, l.endPoint) = (CGPoint(x: 0.5, y: 1), CGPoint(x: 0.5, y: 0))
            l.frame = box.bounds
            box.layer?.addSublayer(l)
        }
        let b = NSButton(title: "", target: target, action: action)
        b.isBordered = false
        b.attributedTitle = NSAttributedString(string: title, attributes: [
            .foregroundColor: text, .font: body(16, bold: true)])
        b.frame = box.bounds
        box.addSubview(b)
        return box
    }

    // MARK: The eye

    /// Lookout's mark on a 1024 grid, y down: an upper lid, a lower lid and
    /// an iris ring. The lids are the two halves of the brand's pair.
    static func lid(upper: Bool) -> CGPath {
        let p = CGMutablePath(), dy: CGFloat = upper ? -232 : 232
        p.move(to: CGPoint(x: 236, y: 512))
        p.addCurve(to: CGPoint(x: 788, y: 512), control1: CGPoint(x: 370, y: 512 + dy), control2: CGPoint(x: 654, y: 512 + dy))
        return p
    }

    static func iris() -> CGPath {
        let p = CGMutablePath()
        p.addEllipse(in: CGRect(x: 512 - 106, y: 512 - 106, width: 212, height: 212))
        p.addEllipse(in: CGRect(x: 512 - 38, y: 512 - 38, width: 76, height: 76))
        return p
    }

    private static func gradient(_ stops: [UInt32], _ at: [CGFloat]) -> CGGradient {
        CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map { rgb($0).cgColor } as CFArray, locations: at)!
    }

    /// The app and Dock icon: the eye on a glossy sand plate.
    static func appIcon(size: Int = 1024) -> CGImage? {
        guard let c = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let s = CGFloat(size) / 1024
        c.translateBy(x: 0, y: CGFloat(size)); c.scaleBy(x: s, y: -s)   // y down, 1024 grid
        let plate = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
        c.saveGState()
        c.setShadow(offset: CGSize(width: 0, height: -10 * s), blur: 24 * s, color: rgb(0x3c2814, 0.35).cgColor)
        c.addPath(plate); c.setFillColor(rgb(0xf3f0ec).cgColor); c.fillPath()
        c.restoreGState()
        c.saveGState()
        c.addPath(plate); c.clip()
        c.drawLinearGradient(gradient([0xfdfdfc, 0xe7e2dc], [0, 1]), start: CGPoint(x: 0, y: 100), end: CGPoint(x: 0, y: 924), options: [])
        for (upper, stops, from, to) in [(true, sky, CGFloat(322), CGFloat(520)), (false, earth, CGFloat(702), CGFloat(504))] {
            c.saveGState()
            c.addPath(lid(upper: upper).copy(strokingWithWidth: 46, lineCap: .round, lineJoin: .round, miterLimit: 10)); c.clip()
            c.drawLinearGradient(gradient(stops, [0, 0.43, 1]), start: CGPoint(x: 0, y: from), end: CGPoint(x: 0, y: to),
                                 options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            c.restoreGState()
        }
        c.addPath(iris()); c.setFillColor(ink.cgColor); c.fillPath(using: .evenOdd)
        // Gloss: a sheen fading out by the middle, and a hairline of light on the edge.
        c.saveGState()
        c.addEllipse(in: CGRect(x: -100, y: -330, width: 1224, height: 760)); c.clip()
        c.drawLinearGradient(gradient([0xffffff, 0xffffff], [0, 1]).withAlpha(0.7, 0), start: CGPoint(x: 0, y: 100), end: CGPoint(x: 0, y: 430), options: [])
        c.restoreGState()
        c.restoreGState()
        c.addPath(CGPath(roundedRect: CGRect(x: 103, y: 103, width: 818, height: 818), cornerWidth: 183, cornerHeight: 183, transform: nil))
        c.setStrokeColor(NSColor(white: 1, alpha: 0.7).cgColor); c.setLineWidth(6); c.strokePath()
        return c.makeImage()
    }

    /// The menu bar icon: the same eye, one colour so macOS can tint it for
    /// light and dark menu bars. A slash through it when the guard is off.
    static func menuBarIcon(on: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 22, height: 16), flipped: true) { _ in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            c.translateBy(x: 11, y: 8); c.scaleBy(x: 0.034, y: 0.034); c.translateBy(x: -512, y: -512)
            c.setStrokeColor(NSColor.black.cgColor); c.setFillColor(NSColor.black.cgColor)
            c.setLineWidth(46); c.setLineCap(.round)
            c.addPath(lid(upper: true)); c.addPath(lid(upper: false)); c.strokePath()
            c.addPath(iris()); c.fillPath(using: .evenOdd)
            if !on {
                c.setBlendMode(.clear); c.setLineWidth(110)
                c.move(to: CGPoint(x: 300, y: 300)); c.addLine(to: CGPoint(x: 724, y: 724)); c.strokePath()
                c.setBlendMode(.normal); c.setLineWidth(46)
                c.move(to: CGPoint(x: 300, y: 300)); c.addLine(to: CGPoint(x: 724, y: 724)); c.strokePath()
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Lookout"
        return image
    }
}

private extension CGGradient {
    /// White fading from one alpha to another.
    func withAlpha(_ a: CGFloat, _ b: CGFloat) -> CGGradient {
        CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                   colors: [NSColor(white: 1, alpha: a).cgColor, NSColor(white: 1, alpha: b).cgColor] as CFArray, locations: [0, 1])!
    }
}
