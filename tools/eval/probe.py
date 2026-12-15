"""Prototype of the two-model engine, in Python, for scoring before the Swift port.

    work/venv/bin/python tools/eval/probe.py parts MODEL.onnx SIZE IMAGE...     # NudeNet hits
    work/venv/bin/python tools/eval/probe.py words s0|s2 IMAGE...               # MobileCLIP word scores

Preprocessing copies Lookout's Detector.swift (pad to a square at the right
and bottom, shrink, blue in the red slot) so scores match the app.
"""
import json, os, sys
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
MODELS = os.path.join(HERE, "..", "..", "work", "models")
LABELS = ["FEMALE_GENITALIA_COVERED", "FACE_FEMALE", "BUTTOCKS_EXPOSED", "FEMALE_BREAST_EXPOSED",
          "FEMALE_GENITALIA_EXPOSED", "MALE_BREAST_EXPOSED", "ANUS_EXPOSED", "FEET_EXPOSED",
          "BELLY_COVERED", "FEET_COVERED", "ARMPITS_COVERED", "ARMPITS_EXPOSED", "FACE_MALE",
          "BELLY_EXPOSED", "MALE_GENITALIA_EXPOSED", "ANUS_COVERED", "FEMALE_BREAST_COVERED",
          "BUTTOCKS_COVERED"]

_sessions = {}


def parts(model, size, img):
    """NudeNet hits for a PIL image: [(label, score, x, y, w, h)]."""
    fast = model.replace(".onnx", "").replace("640m", "NudeNet640m") + ".mlpackage"
    use_coreml = os.path.exists(fast)
    if model not in _sessions:
        if use_coreml:
            import coremltools as ct
            _sessions[model] = ct.models.MLModel(fast)
        else:
            import onnxruntime as ort
            _sessions[model] = ort.InferenceSession(model, providers=["CPUExecutionProvider"])
    sess = _sessions[model]
    rgb = np.asarray(img.convert("RGB"))
    h, w = rgb.shape[:2]
    side = max(h, w)
    sq = np.zeros((side, side, 3), np.uint8)
    sq[:h, :w] = rgb
    small = np.asarray(Image.fromarray(sq).resize((size, size), Image.BILINEAR))
    if use_coreml:
        out = sess.predict({"image": Image.fromarray(np.ascontiguousarray(small[:, :, ::-1]))})["detections"][0]
    else:
        x = (small[:, :, ::-1].transpose(2, 0, 1)[None] / 255.0).astype(np.float32)
        out = sess.run(None, {sess.get_inputs()[0].name: x})[0][0]  # [22, n]
    scores = out[4:].max(0)
    ids = out[4:].argmax(0)
    keep = np.where(scores >= 0.25)[0]
    keep = keep[np.argsort(-scores[keep])]
    scale = side / size
    hits, boxes = [], []
    for i in keep:
        cx, cy, bw, bh = out[:4, i] * scale
        b = (cx - bw / 2, cy - bh / 2, bw, bh)
        clash = False
        for o in boxes:
            iw = max(0, min(b[0] + b[2], o[0] + o[2]) - max(b[0], o[0]))
            ih = max(0, min(b[1] + b[3], o[1] + o[3]) - max(b[1], o[1]))
            inter = iw * ih
            if inter / (b[2] * b[3] + o[2] * o[3] - inter) > 0.45:
                clash = True
                break
        if not clash:
            boxes.append(b)
            hits.append((LABELS[ids[i]], float(scores[i]), *[int(v) for v in b]))
    return hits


_clip = {}


def clip(kind):
    import coremltools as ct
    if kind not in _clip:
        _clip[kind] = (ct.models.MLModel(os.path.join(MODELS, f"mobileclip_{kind}_image.mlpackage")),
                       ct.models.MLModel(os.path.join(MODELS, f"mobileclip_{kind}_text.mlpackage")))
    return _clip[kind]


def embed_text(kind, phrases):
    import open_clip
    tok = open_clip.get_tokenizer("ViT-B-32")
    _, text = clip(kind)
    name = text.get_spec().description.input[0].name
    out = []
    for p in phrases:
        ids = tok([p]).numpy().astype(np.int32)
        v = list(text.predict({name: ids}).values())[0].reshape(-1)
        out.append(v / np.linalg.norm(v))
    return np.stack(out)


def embed_image(kind, img):
    image, _ = clip(kind)
    spec = image.get_spec().description.input[0]
    size = spec.type.imageType.width or 256
    v = list(image.predict({spec.name: img.convert("RGB").resize((size, size), Image.BICUBIC)}).values())[0].reshape(-1)
    return v / np.linalg.norm(v)


def words(kind, img, vocab):
    """Softmax over every phrase; returns (share on unsafe phrases, top 3 phrases)."""
    phrases = vocab["unsafe"] + vocab["safe"]
    key = (kind, tuple(phrases))
    if key not in _clip:
        _clip[key] = embed_text(kind, phrases)
    sims = 100.0 * _clip[key] @ embed_image(kind, img)
    p = np.exp(sims - sims.max())
    p /= p.sum()
    top = sorted(zip(p, phrases), reverse=True)[:3]
    return float(p[:len(vocab["unsafe"])].sum()), [(round(float(a), 2), b) for a, b in top]


if __name__ == "__main__":
    mode = sys.argv[1]
    if mode == "parts":
        for f in sys.argv[4:]:
            print("==", os.path.basename(f))
            for hit in parts(sys.argv[2], int(sys.argv[3]), Image.open(f)):
                print("  %s %.2f %d %d %d %d" % hit)
    else:
        src = json.load(open(os.path.join(HERE, "..", "..", "mac", "assets", "scene-words-src.json")))
        vocab = {"unsafe": src["explicit"] + src["revealing"], "safe": src["safe"]}
        for f in sys.argv[3:]:
            share, top = words(sys.argv[2], Image.open(f), vocab)
            print("%.2f %s %s" % (share, os.path.basename(f), top))
