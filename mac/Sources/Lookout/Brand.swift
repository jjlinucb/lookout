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

    // MARK: The emblem

    /// Lookout's mark on a 1024 grid, y down: a shield, its left half dusk
    /// blue and its right half rust, with the JL monogram counterchanged on it.
    static func shield() -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 512, y: 206))
        p.addLine(to: CGPoint(x: 780, y: 300))
        p.addLine(to: CGPoint(x: 780, y: 512))
        p.addCurve(to: CGPoint(x: 512, y: 846), control1: CGPoint(x: 780, y: 682), control2: CGPoint(x: 664, y: 790))
        p.addCurve(to: CGPoint(x: 244, y: 512), control1: CGPoint(x: 360, y: 790), control2: CGPoint(x: 244, y: 682))
        p.addLine(to: CGPoint(x: 244, y: 300))
        p.closeSubpath()
        return p
    }

    /// The J of the JL monogram, as drawn in the brand kit (its own grid).
    private static let jPath = "M90 203 C81 196 80 185 89 173 C119 139 169 119 211 120 C248 121 267 135 269 160 C271 183 263 217 257 244 L212 452 C202 499 178 527 149 528 C120 529 99 512 99 487 C99 454 145 408 205 358 L230 242 C240 194 244 168 237 161 C224 150 195 155 170 163 C144 172 124 186 108 204 C103 210 95 210 90 203 Z M140 491 C126 488 134 468 146 454 L190 410 L180 454 C171 480 152 496 140 491 Z"

    /// The kit's J outline on its own grid, read from `jPath`.
    private static func kitJ() -> CGPath {
        let j = CGMutablePath()
        var nums: [CGFloat] = [], cmd: Character = "M"
        func flush() {
            let pts = stride(from: 0, to: nums.count - 1, by: 2).map { CGPoint(x: nums[$0], y: nums[$0 + 1]) }
            switch cmd {
            case "M": if let p = pts.first { j.move(to: p) }
            case "L": pts.forEach { j.addLine(to: $0) }
            case "C": stride(from: 0, to: pts.count - 2, by: 3).forEach { j.addCurve(to: pts[$0 + 2], control1: pts[$0], control2: pts[$0 + 1]) }
            default: j.closeSubpath()
            }
            nums = []
        }
        for token in jPath.split(separator: " ") {
            if let n = Double(token) { nums.append(CGFloat(n)); continue }
            flush()                       // a letter starts the next command: "M90", "C81", "Z"
            cmd = token.first!
            if let n = Double(token.dropFirst()) { nums.append(CGFloat(n)) }
        }
        flush()
        return j
    }

    /// The JL monogram as in the brand kit: the J, and the same shape turned
    /// half a turn for the L, centred on (512, cy) and `height` tall.
    static func monogram(centerY cy: CGFloat, height: CGFloat, overlap: CGFloat = 0) -> CGPath {
        // The pair spans 80...460 by 72...528 around (270, 300) on the kit's grid.
        let k = height / 456, j = kitJ()
        // `overlap` slides the two letters toward each other (still a half-turn
        // pair about the centre), so each stem crosses the centre line.
        var place = CGAffineTransform(translationX: 512 + overlap, y: cy).scaledBy(x: k, y: k).translatedBy(x: -270, y: -300)
        var turned = CGAffineTransform(translationX: 512 - overlap, y: cy).scaledBy(x: k, y: k).translatedBy(x: -270, y: -300)
            .translatedBy(x: 270, y: 300).rotated(by: .pi).translatedBy(x: -270, y: -300)
        let both = CGMutablePath()
        both.addPath(j.copy(using: &place)!)
        both.addPath(j.copy(using: &turned)!)
        return both
    }

    private static func gradient(_ stops: [UInt32], _ at: [CGFloat]) -> CGGradient {
        CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map { rgb($0).cgColor } as CFArray, locations: at)!
    }

    /// The app icon: the emblem on a glossy sand plate.
    static func appIcon(size: Int = 1024, letterGradient: Int = 1) -> CGImage? {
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
        // The shield, with a soft contact shadow so it sits on the plate.
        c.saveGState()
        c.setShadow(offset: CGSize(width: 0, height: -8 * s), blur: 18 * s, color: rgb(0x3c2814, 0.30).cgColor)
        c.addPath(shield()); c.setFillColor(rgb(0x255983).cgColor); c.fillPath()
        c.restoreGState()
        // Each half is kept dark so the other half's colour reads on it.
        for (x, stops, from, to) in [(CGFloat(0), [0x3a86c4, 0x2c699b, 0x183c5d] as [UInt32], CGFloat(206), CGFloat(846)),
                                     (CGFloat(512), [0xc1582f, 0xa5462c, 0x5e2c1c], CGFloat(846), CGFloat(206))] {
            c.saveGState()
            c.addPath(shield()); c.clip()
            c.clip(to: CGRect(x: x, y: 0, width: 512, height: 1024))
            c.drawLinearGradient(gradient(stops, [0, 0.3, 1]), start: CGPoint(x: 0, y: from), end: CGPoint(x: 0, y: to), options: [])
            c.restoreGState()
        }
        // A sheen over the top of the shield.
        c.saveGState()
        c.addPath(shield()); c.clip()
        c.addEllipse(in: CGRect(x: 100, y: -60, width: 824, height: 520)); c.clip()
        c.drawLinearGradient(gradient([0xffffff, 0xffffff], [0, 1]).withAlpha(0.26, 0), start: CGPoint(x: 0, y: 206), end: CGPoint(x: 0, y: 460), options: [])
        c.restoreGState()
        // Yin and yang: the monogram is rust where it lies on the blue half and
        // blue where it lies on the rust half, so a stroke changes colour as it
        // crosses the centre line.
        let letters = monogram(centerY: 512, height: 420, overlap: -14)
        c.saveGState()
        c.setShadow(offset: CGSize(width: 0, height: -3 * s), blur: 7 * s, color: NSColor(white: 0, alpha: 0.34).cgColor)
        c.beginTransparencyLayer(auxiliaryInfo: nil)
        // letterGradient (default 1, John 2026-12-16): 0 solid tint; 1 light-to-deep the same way as the half
        // behind it; -1 the reverse way.
        let box = letters.boundingBox
        for (x, tint, light, deep, lightAtTop) in [(CGFloat(0), UInt32(0xf5bd98), UInt32(0xfbdcc6), UInt32(0xe8905a), true),
                                                   (CGFloat(512), 0xb5dcf5, 0xdcf0fb, 0x6fb6e2, false)] {
            c.saveGState()
            c.clip(to: CGRect(x: x, y: 0, width: 512, height: 1024))
            c.beginTransparencyLayer(auxiliaryInfo: nil)
            c.setFillColor(rgb(tint).cgColor); c.setStrokeColor(rgb(tint).cgColor)
            c.setLineWidth(9); c.setLineJoin(.round)
            c.addPath(letters); c.drawPath(using: .eoFillStroke)
            if letterGradient != 0 {
                let top = (letterGradient > 0) == lightAtTop
                c.setBlendMode(.sourceIn)
                c.drawLinearGradient(gradient(top ? [light, deep] : [deep, light], [0, 1]),
                                     start: CGPoint(x: 0, y: box.minY), end: CGPoint(x: 0, y: box.maxY), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            }
            c.endTransparencyLayer()
            c.restoreGState()
        }
        c.endTransparencyLayer()
        c.restoreGState()
        // Gloss on the plate: a sheen fading out by the middle, and a hairline of light on the edge.
        c.saveGState()
        c.addEllipse(in: CGRect(x: -100, y: -330, width: 1224, height: 760)); c.clip()
        c.drawLinearGradient(gradient([0xffffff, 0xffffff], [0, 1]).withAlpha(0.45, 0), start: CGPoint(x: 0, y: 100), end: CGPoint(x: 0, y: 430), options: [])
        c.restoreGState()
        c.restoreGState()
        c.addPath(CGPath(roundedRect: CGRect(x: 103, y: 103, width: 818, height: 818), cornerWidth: 183, cornerHeight: 183, transform: nil))
        c.setStrokeColor(NSColor(white: 1, alpha: 0.7).cgColor); c.setLineWidth(6); c.strokePath()
        return c.makeImage()
    }

    /// The menu bar icon: the shield in one colour, so macOS can tint it for
    /// light and dark menu bars. Solid with the JL cut out when the guard is
    /// on; an outline with a slash when it is off.
    static func menuBarIcon(on: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            c.translateBy(x: 9, y: 9); c.scaleBy(x: 0.0262, y: 0.0262); c.translateBy(x: -512, y: -526)
            c.setStrokeColor(NSColor.black.cgColor); c.setFillColor(NSColor.black.cgColor)
            c.setLineJoin(.round); c.setLineCap(.round)
            if on {
                // Solid shield with the JL cut out, so the menu bar shows through the letters.
                c.addPath(shield()); c.fillPath()
                c.setBlendMode(.clear)
                // Thickened a little: the kit's strokes are finer than a menu bar pixel.
                c.setLineWidth(14)
                c.addPath(monogram(centerY: 512, height: 420, overlap: -14)); c.drawPath(using: .eoFillStroke)
                c.setBlendMode(.normal)
            } else {
                c.setLineWidth(56)
                c.addPath(shield().copy(using: [CGAffineTransform(translationX: 512, y: 526).scaledBy(x: 0.9, y: 0.9).translatedBy(x: -512, y: -526)])!)
                c.strokePath()
                c.setBlendMode(.clear); c.setLineWidth(150)
                c.move(to: CGPoint(x: 250, y: 264)); c.addLine(to: CGPoint(x: 774, y: 788)); c.strokePath()
                c.setBlendMode(.normal); c.setLineWidth(56)
                c.move(to: CGPoint(x: 250, y: 264)); c.addLine(to: CGPoint(x: 774, y: 788)); c.strokePath()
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
