import Foundation

/// The words the scene model compares a picture against, each with the
/// numbers (embedding) the model's text half gave it. Made once by
/// tools/make_scene_words.py; the app never runs the text half.
public struct SceneWords: Codable, Equatable {
    public struct Phrase: Codable, Equatable {
        public var text: String
        /// "explicit", "revealing" or "safe".
        public var group: String
        public var vec: [Float]
        public init(text: String, group: String, vec: [Float]) { (self.text, self.group, self.vec) = (text, group, vec) }
    }
    /// Which image model these numbers belong to ("mobileclip_s2").
    public var model: String
    /// How sharply the best-matching phrase wins (CLIP's logit scale, 100).
    public var scale: Float
    public var phrases: [Phrase]

    public init(model: String, scale: Float, phrases: [Phrase]) { (self.model, self.scale, self.phrases) = (model, scale, phrases) }

    public static func load(from file: URL) -> SceneWords? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(SceneWords.self, from: data)
    }
}

/// The scene model's one label. It sits with the revealing parts.
public let sceneRevealing = "SCENE_REVEALING"

/// How much of the picture's meaning falls on each group of phrases: a
/// softmax over every phrase's match, summed by group. The shares add to 1.
public func sceneShares(_ embedding: [Float], words: SceneWords) -> [String: Float] {
    let norm = max(embedding.reduce(0) { $0 + $1 * $1 }.squareRoot(), .leastNormalMagnitude)
    let sims = words.phrases.map { p in
        words.scale * zip(embedding, p.vec).reduce(Float(0)) { $0 + $1.0 * $1.1 } / norm
    }
    let top = sims.max() ?? 0
    let weights = sims.map { exp($0 - top) }
    let total = weights.reduce(0, +)
    var shares: [String: Float] = [:]
    for (p, w) in zip(words.phrases, weights) { shares[p.group, default: 0] += w / total }
    return shares
}

/// The scene as a hit the Judge can weigh beside body parts: the share that
/// fell on the explicit and revealing phrases together, covering `box`.
/// Explicit nudity itself is the detector's job; this says "it looks like
/// that kind of picture". Shares under 0.2 are dropped, as the detector
/// drops weak boxes.
public func sceneHits(_ embedding: [Float], words: SceneWords, box: Box) -> [Hit] {
    let shares = sceneShares(embedding, words: words)
    let share = (shares["explicit"] ?? 0) + (shares["revealing"] ?? 0)
    return share >= 0.2 ? [Hit(sceneRevealing, share, box)] : []
}

/// The hits that may close a tab: body parts always; the scene only at
/// `closeSceneAt`, since a scene alone is a softer signal than a part.
public func closingHits(_ hits: [Hit], settings: Settings) -> [Hit] {
    hits.filter { $0.label != sceneRevealing || $0.score >= settings.closeSceneAt }
}

/// One look's body parts after the scene model has had its say about the
/// same look. A revealing part (a covered chest, a bare belly) is on any
/// clothed person too, so it counts only when the scene share is at
/// `sceneBacking` or more. Explicit parts always come through, and without a
/// scene model (`sceneShare` nil) nothing changes.
public func weigh(parts: [Hit], sceneShare: Float?, settings: Settings) -> [Hit] {
    guard let sceneShare else { return parts }
    return parts.filter { !settings.revealingClasses.contains($0.label) || sceneShare >= settings.sceneBacking }
}
