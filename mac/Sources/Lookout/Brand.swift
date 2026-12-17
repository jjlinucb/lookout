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
    /// blue and its right half rust, with the JL monogram in white.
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

    enum Letters { case script, straight }

    /// The L for the right half of the shield, as a filled outline. The J on
    /// the left half is its mirror image across the shield's centre line.
    /// `script` is the brand kit's handwritten L set upright; `straight` is a
    /// plain stem with a rounded foot.
    static func letterL(_ style: Letters) -> CGPath {
        switch style {
        case .straight:
            let p = CGMutablePath()
            p.move(to: CGPoint(x: 598, y: 346))
            p.addLine(to: CGPoint(x: 598, y: 584))
            p.addQuadCurve(to: CGPoint(x: 650, y: 636), control: CGPoint(x: 598, y: 636))
            p.addLine(to: CGPoint(x: 704, y: 636))
            return p.copy(strokingWithWidth: 60, lineCap: .round, lineJoin: .round, miterLimit: 10)
        case .script:
            // The kit's L is its J turned half a turn about (270, 300); it leans, so
            // shear it upright, then fit it into the right half of the shield.
            var turn = CGAffineTransform(translationX: 270, y: 300).rotated(by: .pi).translatedBy(x: -270, y: -300)
            var shear = CGAffineTransform(a: 1, b: 0, c: 0.216, d: 1, tx: 0, ty: 0)
            let upright = kitJ().copy(using: &turn)!.copy(using: &shear)!
            let box = upright.boundingBoxOfPath, k = 300 / box.height
            var fit = CGAffineTransform(translationX: 640, y: 492).scaledBy(x: k, y: k).translatedBy(x: -box.midX, y: -box.midY)
            return upright.copy(using: &fit)!
        }
    }

    static func letterJ(_ style: Letters) -> CGPath {
        var mirror = CGAffineTransform(translationX: 1024, y: 0).scaledBy(x: -1, y: 1)
        return letterL(style).copy(using: &mirror)!
    }

    private static func gradient(_ stops: [UInt32], _ at: [CGFloat]) -> CGGradient {
        CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map { rgb($0).cgColor } as CFArray, locations: at)!
    }

    /// The app icon: the emblem on a glossy sand plate.
    static func appIcon(size: Int = 1024, letters style: Letters = .straight) -> CGImage? {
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
        // Yin and yang: a rust J on the blue half, a blue L on the rust half.
        for (path, stops) in [(letterJ(style), [0xf7c9a8, 0xee9a66] as [UInt32]), (letterL(style), [0xc4e4f7, 0x86c6ea])] {
            c.saveGState()
            c.setShadow(offset: CGSize(width: 0, height: -3 * s), blur: 7 * s, color: NSColor(white: 0, alpha: 0.32).cgColor)
            c.beginTransparencyLayer(auxiliaryInfo: nil)
            if style == .script {      // the handwritten outline is fine, so thicken it with a stroke
                c.setFillColor(rgb(stops[0]).cgColor); c.setStrokeColor(rgb(stops[0]).cgColor)
                c.setLineWidth(16); c.setLineJoin(.round)
                c.addPath(path); c.drawPath(using: .eoFillStroke)
            } else {
                c.addPath(path); c.clip(using: .evenOdd)
                c.drawLinearGradient(gradient(stops, [0, 1]), start: CGPoint(x: 0, y: 330), end: CGPoint(x: 0, y: 680),
                                     options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            }
            c.endTransparencyLayer()
            c.restoreGState()
        }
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
                c.addPath(letterJ(.straight)); c.addPath(letterL(.straight)); c.fillPath()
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
