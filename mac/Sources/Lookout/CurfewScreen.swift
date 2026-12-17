import AppKit

/// The curfew: a calm screen over every display with the time and one way
/// out, the working-late pass. Unlike the flag cover it never lifts by itself.
/// Also the small notice before it starts.
@MainActor
final class CurfewScreen {
    private var windows: [NSWindow] = []
    private var clocks: [NSTextField] = []
    private var notice: NSWindow?
    var onPass: () -> Void = {}
    var isShown: Bool { !windows.isEmpty }

    private final class Panel: NSPanel {
        override var canBecomeKey: Bool { true }
    }

    private static func label(_ text: String, font: NSFont, color: NSColor? = nil) -> NSTextField {
        let l = NSTextField(labelWithString: text)
        l.font = font
        l.textColor = color ?? Brand.inkDark
        l.alignment = .center
        return l
    }

    private static func time() -> String {
        let f = DateFormatter()
        f.timeStyle = .short
        return f.string(from: Date())
    }

    func show(until end: String, passMinutes: Int) {
        guard windows.isEmpty else {
            clocks.forEach { $0.stringValue = Self.time() }
            return
        }
        hideNotice()
        for screen in NSScreen.screens {
            let f = screen.frame
            let w = Panel(contentRect: f, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            w.level = .screenSaver
            w.backgroundColor = Brand.paperDark
            w.isOpaque = true
            w.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
            w.setFrame(f, display: false)

            let clock = Self.label(Self.time(), font: Brand.title(84))
            clock.frame = NSRect(x: 0, y: f.height / 2 + 24, width: f.width, height: 104)
            clocks.append(clock)
            let words = Self.label("Rest now. See you at \(end).", font: Brand.body(22), color: Brand.ink2Dark)
            words.frame = NSRect(x: 0, y: f.height / 2 - 30, width: f.width, height: 40)
            let b = Brand.button("Working late (\(passMinutes) min)", .quietDark,
                frame: NSRect(x: f.width / 2 - 130, y: f.height / 2 - 110, width: 260, height: 44),
                target: self, action: #selector(passClicked))

            [Brand.seamView(width: f.width, y: f.height - 3), clock, words, b].forEach { w.contentView?.addSubview($0) }
            w.orderFrontRegardless()
            windows.append(w)
        }
    }

    func hide() {
        windows.forEach { $0.orderOut(nil) }
        windows = []
        clocks = []
    }

    /// A small note at the top of the main display. It can be closed, and
    /// goes by itself after a few minutes.
    func showNotice(_ text: String) {
        guard notice == nil, let screen = NSScreen.main else { return }
        let size = NSSize(width: 420, height: 64)
        let f = NSRect(x: screen.frame.midX - size.width / 2, y: screen.visibleFrame.maxY - size.height - 16,
                       width: size.width, height: size.height)
        let w = Panel(contentRect: f, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        w.level = .statusBar
        w.backgroundColor = .clear
        w.isOpaque = false
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        w.contentView?.wantsLayer = true
        w.contentView?.layer?.cornerRadius = 12
        w.contentView?.layer?.masksToBounds = true
        w.contentView?.layer?.backgroundColor = Brand.surfaceDark.withAlphaComponent(0.97).cgColor
        w.contentView?.layer?.borderWidth = 1
        w.contentView?.layer?.borderColor = Brand.ruleDark.cgColor
        let l = Self.label(text, font: Brand.body(15, bold: true))
        l.frame = NSRect(x: 16, y: 20, width: size.width - 72, height: 24)
        let x = NSButton(title: "", target: self, action: #selector(closeNotice))
        x.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: "Close")
        x.contentTintColor = Brand.inkDark
        x.isBordered = false
        x.frame = NSRect(x: size.width - 48, y: 16, width: 32, height: 32)
        [Brand.seamView(width: size.width, y: size.height - 3), l, x].forEach { w.contentView?.addSubview($0) }
        w.orderFrontRegardless()
        notice = w
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000_000)
            self?.hideNotice()
        }
    }

    func hideNotice() {
        notice?.orderOut(nil)
        notice = nil
    }

    @objc private func passClicked() { onPass() }
    @objc private func closeNotice() { hideNotice() }
}
