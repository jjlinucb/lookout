import AppKit
import CoreImage

/// Windows over every display, above everything including full-screen apps,
/// with two ways out so a wrong flag never locks the screen. Behind the
/// words is the screen itself, blurred past recognition, or black.
@MainActor
final class Cover {
    private var windows: [NSWindow] = []
    var onContinue: () -> Void = {}
    var onWrongFlag: () -> Void = {}

    private final class Panel: NSPanel {
        override var canBecomeKey: Bool { true }
    }

    /// Pixelated in big blocks, then blurred and darkened: only colour is left.
    static func blurred(_ frame: CVPixelBuffer) -> CGImage? {
        let image = CIImage(cvPixelBuffer: frame)
        let size = image.extent.size
        let block = max(size.width, size.height) / 16
        let out = image
            .applyingFilter("CIPixellate", parameters: [kCIInputScaleKey: block])
            .clampedToExtent()
            .applyingGaussianBlur(sigma: block)
            .applyingFilter("CIColorControls", parameters: [kCIInputBrightnessKey: -0.35, kCIInputSaturationKey: 0.8])
            .cropped(to: image.extent)
        return CIContext().createCGImage(out, from: image.extent)
    }

    func show(_ message: String, pauseMinutes: Int, backgrounds: [CGDirectDisplayID: CGImage] = [:]) {
        hide()
        for screen in NSScreen.screens {
            let f = screen.frame
            let w = Panel(contentRect: f, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            w.level = .screenSaver
            w.backgroundColor = Brand.paperDark
            w.isOpaque = true
            w.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
            w.setFrame(f, display: false)
            let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
            if let id, let image = backgrounds[id] {
                let back = NSImageView(frame: NSRect(origin: .zero, size: f.size))
                back.image = NSImage(cgImage: image, size: f.size)
                back.imageScaling = .scaleAxesIndependently
                w.contentView?.addSubview(back)
                // An umber tint so the words read on a blurred white page.
                let tint = NSView(frame: NSRect(origin: .zero, size: f.size))
                tint.wantsLayer = true
                tint.layer?.backgroundColor = Brand.scrim.cgColor
                w.contentView?.addSubview(tint)
            }
            w.contentView?.addSubview(Brand.seamView(width: f.width, y: f.height - 3))

            let label = NSTextField(labelWithString: message)
            label.font = Brand.title(36)
            label.textColor = Brand.inkDark
            label.alignment = .center
            label.frame = NSRect(x: 0, y: f.height / 2 - 30, width: f.width, height: 60)
            w.contentView?.addSubview(label)

            // Continue is the main way on; Wrong flag is the quiet one beside it.
            let mid = f.width / 2
            w.contentView?.addSubview(Brand.button("Continue", .primary,
                frame: NSRect(x: mid - 265, y: f.height / 2 - 100, width: 250, height: 44),
                target: self, action: #selector(continueClicked)))
            w.contentView?.addSubview(Brand.button("Wrong flag: pause \(pauseMinutes) min", .quiet,
                frame: NSRect(x: mid + 15, y: f.height / 2 - 100, width: 250, height: 44),
                target: self, action: #selector(wrongFlagClicked)))
            // An X in the top right corner, the same as Continue.
            let x = NSButton(title: "", target: self, action: #selector(continueClicked))
            x.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: "Close")?
                .withSymbolConfiguration(.init(pointSize: 28, weight: .semibold))
            x.contentTintColor = Brand.inkDark
            x.isBordered = false
            x.frame = NSRect(x: f.width - 84, y: f.height - 84, width: 56, height: 56)
            w.contentView?.addSubview(x)
            w.orderFrontRegardless()
            windows.append(w)
        }
    }

    func hide() {
        windows.forEach { $0.orderOut(nil) }
        windows = []
    }

    @objc private func continueClicked() { onContinue() }
    @objc private func wrongFlagClicked() { onWrongFlag() }
}
