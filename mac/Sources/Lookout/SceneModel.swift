import CoreGraphics
import CoreML
import CoreVideo
import Foundation
import LookoutCore

/// What a picture is of, beside the detector's what-parts-show. MobileCLIP's
/// image half (Apple, Core ML) turns a look into numbers; `SceneWords` holds
/// the same kind of numbers for phrases like "a woman in lingerie" and "a
/// football game", and the closest phrases win. Optional: without the model
/// in the bundle, Lookout runs on the detector alone.
final class SceneModel {
    static let size = 256
    let model: MLModel
    let words: SceneWords
    private let inputName: String, outputName: String
    private var input: CVPixelBuffer

    init(compiled: URL, words: SceneWords) throws {
        let config = MLModelConfiguration()
        config.computeUnits = .all
        model = try MLModel(contentsOf: compiled, configuration: config)
        guard let i = model.modelDescription.inputDescriptionsByName.keys.first,
              let o = model.modelDescription.outputDescriptionsByName.keys.first else {
            throw NSError(domain: "Lookout", code: 3)
        }
        (inputName, outputName, self.words) = (i, o, words)
        var pb: CVPixelBuffer?
        CVPixelBufferCreate(nil, Self.size, Self.size, kCVPixelFormatType_32BGRA,
                            [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &pb)
        guard let pb else { throw NSError(domain: "Lookout", code: 1) }
        input = pb
    }

    /// The picture's numbers for part of a BGRA frame (all of it when
    /// `region` is nil), squeezed to 256 x 256 as the test set was.
    func embed(_ frame: CVPixelBuffer, region: Box?) -> [Float]? {
        CVPixelBufferLockBaseAddress(frame, .readOnly)
        CVPixelBufferLockBaseAddress(input, [])
        defer {
            CVPixelBufferUnlockBaseAddress(input, [])
            CVPixelBufferUnlockBaseAddress(frame, .readOnly)
        }
        let w = CVPixelBufferGetWidth(frame), h = CVPixelBufferGetHeight(frame)
        let r = region ?? Box(0, 0, w, h)
        let bgra = CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        let space = CGColorSpaceCreateDeviceRGB()
        guard r.w > 0, r.h > 0, let src = CVPixelBufferGetBaseAddress(frame),
              let provider = CGDataProvider(dataInfo: nil, data: src, size: CVPixelBufferGetBytesPerRow(frame) * h,
                                            releaseData: { _, _, _ in }),
              let whole = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32,
                                  bytesPerRow: CVPixelBufferGetBytesPerRow(frame), space: space,
                                  bitmapInfo: CGBitmapInfo(rawValue: bgra), provider: provider, decode: nil,
                                  shouldInterpolate: true, intent: .defaultIntent),
              let part = whole.cropping(to: CGRect(x: r.x, y: r.y, width: r.w, height: r.h)),
              let ctx = CGContext(data: CVPixelBufferGetBaseAddress(input), width: Self.size, height: Self.size,
                                  bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(input),
                                  space: space, bitmapInfo: bgra) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(part, in: CGRect(x: 0, y: 0, width: Self.size, height: Self.size))
        guard let out = try? model.prediction(from: MLDictionaryFeatureProvider(dictionary: [inputName: input])),
              let arr = out.featureValue(for: outputName)?.multiArrayValue else { return nil }
        return (0..<arr.count).map { arr[$0].floatValue }
    }

    /// Scene hits for that part of the frame, covering it, relative to its top left.
    func scan(_ frame: CVPixelBuffer, region: Box?) -> [Hit] {
        guard let e = embed(frame, region: region) else { return [] }
        let w = region?.w ?? CVPixelBufferGetWidth(frame), h = region?.h ?? CVPixelBufferGetHeight(frame)
        return sceneHits(e, words: words, box: Box(0, 0, w, h))
    }
}

/// Which models the bundle carries. The bigger detector and the scene model
/// are used when present; the small detector is always there.
enum Models {
    static func detector() throws -> (URL, Int) {
        for (name, size) in [("NudeNet640m", 640), ("NudeNet320n", 320)] {
            if let url = Bundle.main.url(forResource: name, withExtension: "mlmodelc")
                ?? Bundle.main.url(forResource: name, withExtension: "mlpackage") { return (url, size) }
        }
        throw NSError(domain: "Lookout", code: 2, userInfo: [NSLocalizedDescriptionKey: "model missing"])
    }

    static func scene() -> SceneModel? {
        guard let model = Bundle.main.url(forResource: "SceneImage", withExtension: "mlmodelc"),
              let file = Bundle.main.url(forResource: "scene-words", withExtension: "json"),
              let words = SceneWords.load(from: file) else { return nil }
        return try? SceneModel(compiled: model, words: words)
    }
}
