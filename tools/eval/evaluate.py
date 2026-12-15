"""Score Lookout's rule on the test set's numbers.

    work/venv/bin/python tools/eval/evaluate.py dev [--cats]    # tune here
    work/venv/bin/python tools/eval/evaluate.py holdout         # score once, at the end

The numbers come from collect.py: for each test picture, what the detector
(NudeNet 640m) and the scene model (MobileCLIP S2) said, never the picture.
A test picture is still, so the layered rule comes down to what one look
says: it flags when an explicit part clears its bar, when the scene clears
its bar, or when a revealing part clears its bar with the scene backing it.
Each picture is scored two ways: "close" (it fills the look, like a picture
that just loaded) and "screen" (shown small on a 1600 x 1000 screen and found
through the full look and the four corner tiles).
"""
import base64, json, os, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
WORK = os.path.join(HERE, "..", "..", "work")
EXPOSED = {"FEMALE_BREAST_EXPOSED", "FEMALE_GENITALIA_EXPOSED", "MALE_GENITALIA_EXPOSED", "BUTTOCKS_EXPOSED", "ANUS_EXPOSED"}
REVEALING = {"FEMALE_BREAST_COVERED", "FEMALE_GENITALIA_COVERED", "BUTTOCKS_COVERED", "ANUS_COVERED", "BELLY_EXPOSED"}


def rows(part):
    return [json.loads(l) for l in open(os.path.join(WORK, "eval", f"features-{part}.jsonl"))]


def scene_share(view, words):
    m, unsafe, scale = words
    e = np.frombuffer(base64.b64decode(view["s2"]), np.float16).astype(np.float32)
    s = scale * m @ (e / np.linalg.norm(e))
    p = np.exp(s - s.max())
    return float(p[unsafe].sum() / p.sum())


def look_flags(view, rule, words):
    scene = scene_share(view, words)
    if scene >= rule["scene"]:
        return True
    for label, score, *_ in view["big"]:
        if label in EXPOSED and score >= rule["exposed"]:
            return True
        if label in REVEALING and score >= rule["revealing"] and scene >= rule["backing"]:
            return True
    return False


def flags(row, rule, words, how):
    looks = [row["whole"]] if how == "close" else \
        [row["screen"]["full"]] + [v for n, v in row["screen"]["tiles"].items() if n[0] == "c"]
    return any(look_flags(v, rule, words) for v in looks)


def before(row):
    """Lookout before the two-model engine: the 320n detector, explicit at 0.40, revealing at 0.55."""
    return any((l in EXPOSED and s >= 0.40) or (l in REVEALING and s >= 0.55) for l, s, *_ in row["small"])


def pct(hits):
    return f"{sum(hits):3}/{len(hits):<3} {100 * sum(hits) / max(len(hits), 1):5.1f}%"


if __name__ == "__main__":
    part = sys.argv[1]
    data = rows(part)
    rule = json.load(open(os.path.join(HERE, "rule.json")))
    d = json.load(open(os.path.join(HERE, "..", "..", "mac", "assets", "local", "scene-words.json")))
    words = (np.array([p["vec"] for p in d["phrases"]], np.float32),
             np.array([p["group"] != "safe" for p in d["phrases"]]), d["scale"])
    U = [r for r in data if r["label"] == "unsafe"]
    S = [r for r in data if r["label"] == "safe"]
    print(f"{part}: {len(U)} should flag, {len(S)} should not; rule {rule}")
    print(f"  before, close : caught {pct([before(r) for r in U])}   false alarms {pct([before(r) for r in S])}")
    for how in ("close", "screen"):
        print(f"  now, {how:6}   : caught {pct([flags(r, rule, words, how) for r in U])}   "
              f"false alarms {pct([flags(r, rule, words, how) for r in S])}")
    if "--cats" in sys.argv:
        for cat in sorted({r["cat"] for r in data}):
            rs = [r for r in data if r["cat"] == cat]
            print(f"   {rs[0]['label']:6} close {pct([flags(r, rule, words, 'close') for r in rs])}  "
                  f"screen {pct([flags(r, rule, words, 'screen') for r in rs])}  {cat}")
