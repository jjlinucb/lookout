import Foundation
import Testing
@testable import LookoutCore

@Suite struct SceneTests {
    let words = SceneWords(model: "test", scale: 10, phrases: [
        .init(text: "nude", group: "explicit", vec: [1, 0, 0]),
        .init(text: "lingerie", group: "revealing", vec: [0, 1, 0]),
        .init(text: "football", group: "safe", vec: [0, 0, 1]),
    ])

    /// Worked by hand: [0, 3, 4] has length 5, so the matches are 0, 6 and 8;
    /// softmax gives e^-8, e^-2 and 1 over their sum.
    @Test func sharesAreASoftmaxOverThePhrases() {
        let s = sceneShares([0, 3, 4], words: words)
        let total = exp(Float(-8)) + exp(Float(-2)) + 1
        #expect(abs(s["revealing"]! - exp(Float(-2)) / total) < 1e-5)
        #expect(abs(s["safe"]! - 1 / total) < 1e-5)
        #expect(abs(s.values.reduce(0, +) - 1) < 1e-5)
    }

    @Test func aBrighterCopyOfThePictureReadsTheSame() {
        let a = sceneShares([0.2, 0.9, 0.1], words: words), b = sceneShares([2, 9, 1], words: words)
        for g in ["explicit", "revealing", "safe"] { #expect(abs(a[g]! - b[g]!) < 1e-5) }
    }

    @Test func theHitIsTheUnsafeShareAndWeakOnesDrop() {
        let box = Box(5, 6, 70, 80)
        #expect(sceneHits([0, 1, 0], words: words, box: box).map(\.label) == [sceneRevealing])
        let s = sceneShares([1, 1, 0], words: words)
        #expect(sceneHits([1, 1, 0], words: words, box: box) == [Hit(sceneRevealing, s["explicit"]! + s["revealing"]!, box)])
        #expect(sceneHits([0, 0, 1], words: words, box: box).isEmpty)
    }

    @Test func aSceneAloneWaitsButWithABodyPartFlagsAtOnce() {
        var j = Judge(Settings())
        #expect(j.judge([Hit(sceneRevealing, 0.69)]) == nil)
        #expect(j.judge([Hit(sceneRevealing, 0.9)]) == nil)
        #expect(j.judge([Hit(sceneRevealing, 0.9)])?.0 == .revealing)
        j.reset()
        #expect(j.judge([Hit(sceneRevealing, 0.9), Hit("FEMALE_BREAST_COVERED", 0.6)])?.0 == .revealing)
    }

    @Test func aSceneAloneOnlyCoversUnlessVerySure() {
        let s = Settings()
        func closes(_ hits: [Hit]) -> Bool { shouldClose(.revealing, closingHits(hits, settings: s), settings: s) }
        #expect(!closes([Hit(sceneRevealing, 0.8)]))
        #expect(closes([Hit(sceneRevealing, 0.9)]))
        #expect(!closes([Hit(sceneRevealing, 0.8), Hit("FEMALE_BREAST_COVERED", 0.6)]))
        #expect(closes([Hit(sceneRevealing, 0.8), Hit("FEMALE_BREAST_COVERED", 0.7)]))
    }

    @Test func aFilesPartBarsAddToTheDefaults() throws {
        let s = try JSONDecoder().decode(Settings.self, from: Data(#"{"part_bars": {"BELLY_EXPOSED": 0.6}}"#.utf8))
        #expect(s.partBars == [sceneRevealing: 0.7, "BELLY_EXPOSED": 0.6])
    }

    @Test func wordsReadFromJSON() throws {
        let f = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        try JSONEncoder().encode(words).write(to: f)
        #expect(SceneWords.load(from: f) == words)
        #expect(SceneWords.load(from: f.appendingPathExtension("missing")) == nil)
    }
}
