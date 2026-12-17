import AppKit
import CoreML
import LookoutCore

// Lookout: a menu bar app that checks the screen on this Mac, covers explicit
// images, and keeps a local log. Nothing it sees ever leaves the Mac.

// build_app.sh: `Lookout --compile-model IN.mlpackage OUT.mlmodelc`, since
// the Command Line Tools have no Core ML compiler.
let args = CommandLine.arguments
if args.count == 4, args[1] == "--compile-model" {
    do {
        let out = URL(fileURLWithPath: args[3])
        try? FileManager.default.removeItem(at: out)
        try FileManager.default.moveItem(at: MLModel.compileModel(at: URL(fileURLWithPath: args[2])), to: out)
        exit(0)
    } catch {
        FileHandle.standardError.write(Data("compile failed: \(error)\n".utf8))
        exit(1)
    }
}

// `Lookout --make-icon OUT.png` draws the app icon (kept in assets/icon-1024.png);
// `--make-menu-icon OUT.png` draws the menu bar icons, on and off, enlarged to look at.
func writePNG(_ image: CGImage, _ path: String) {
    let rep = NSBitmapImageRep(cgImage: image)
    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
}
// An optional third word tries another letter fill: `solid` or `reverse`.
if (args.count == 3 || args.count == 4), args[1] == "--make-icon" {
    let g = args.count == 4 ? (args[3] == "solid" ? 0 : args[3] == "reverse" ? -1 : 1) : 1
    MainActor.assumeIsolated {
        Brand.appIcon(letterGradient: g).map { writePNG($0, args[2]) }
    }
    exit(0)
}
if args.count == 3, args[1] == "--make-menu-icon" {
    MainActor.assumeIsolated {
        let out = NSImage(size: NSSize(width: 440, height: 160), flipped: false) { _ in
            NSColor.white.setFill(); NSRect(x: 0, y: 0, width: 440, height: 160).fill()
            Brand.menuBarIcon(on: true).draw(in: NSRect(x: 30, y: 0, width: 160, height: 160))
            Brand.menuBarIcon(on: false).draw(in: NSRect(x: 250, y: 0, width: 160, height: 160))
            return true
        }
        out.cgImage(forProposedRect: nil, context: nil, hints: nil).map { writePNG($0, args[2]) }
    }
    exit(0)
}

// `Lookout --demo cover|curfew|notice`: show one screen for four seconds, to
// look at the design without waiting for a flag or the curfew.
if args.count == 3, args[1] == "--demo" {
    MainActor.assumeIsolated {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Brand.registerFonts()
        let cover = Cover(), curfew = CurfewScreen()
        switch args[2] {
        case "cover": cover.show("Lookout covered this screen", pauseMinutes: 10)
        case "curfew": curfew.show(until: "7:00 AM", passMinutes: 30)
        default: curfew.showNotice("Curfew starts in 15 minutes")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { exit(0) }
        app.run()
    }
}

// `Lookout --scan-image FILE`: run the detector on one picture and print what
// it finds, to check the model without anything on screen.
if args.count == 3, args[1] == "--scan-image" {
    guard let (model, size) = try? Models.detector(),
          let detector = try? Detector(bundled: model, cache: FileManager.default.temporaryDirectory, size: size),
          let image = NSImage(contentsOfFile: args[2])?.cgImage(forProposedRect: nil, context: nil, hints: nil),
          let frame = pixelBuffer(from: image) else {
        FileHandle.standardError.write(Data("could not load the model or the image\n".utf8))
        exit(1)
    }
    // As the guard weighs one look: the scene model backs the revealing parts.
    let parts = detector.scan(frame, region: nil), said = Models.scene()?.scan(frame, region: nil)
    let settings = Settings.load(from: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Lookout/settings.json"))
    for hit in weigh(parts: parts, sceneShare: said.map { $0.first?.score ?? 0 }, settings: settings) + (said ?? []) {
        print(hit.label, String(format: "%.2f", hit.score), hit.box.x, hit.box.y, hit.box.w, hit.box.h)
    }
    exit(0)
}

func pixelBuffer(from image: CGImage) -> CVPixelBuffer? {
    var pb: CVPixelBuffer?
    CVPixelBufferCreate(nil, image.width, image.height, kCVPixelFormatType_32BGRA, nil, &pb)
    guard let pb else { return nil }
    CVPixelBufferLockBaseAddress(pb, [])
    defer { CVPixelBufferUnlockBaseAddress(pb, []) }
    let ctx = CGContext(data: CVPixelBufferGetBaseAddress(pb), width: image.width, height: image.height,
                        bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pb),
                        space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
    ctx?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return pb
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
