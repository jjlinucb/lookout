#!/usr/bin/env python3
"""Turn the scene word list into numbers for Lookout's scene model.

    python3 -I tools/make_scene_words.py WORDS.json TEXT.mlpackage NAME OUT.json

WORDS.json: {"explicit": [...], "revealing": [...], "safe": [...]} phrases.
TEXT.mlpackage: the text half of Apple's MobileCLIP (huggingface.co/apple/
coreml-mobileclip), matching the image half the app bundles; NAME says which
("mobileclip_s2"). OUT.json: what mac/assets/local/scene-words.json holds.
The app only ever runs the image half; this runs once, when the words change.

Needs: pip install coremltools open_clip_torch numpy
"""
import json, sys

import coremltools as ct
import numpy as np
import open_clip


def main(words, text_model, name, out):
    groups = json.load(open(words))
    model = ct.models.MLModel(text_model)
    field = model.get_spec().description.input[0].name
    tokenize = open_clip.get_tokenizer("ViT-B-32")
    phrases = []
    for group in ("explicit", "revealing", "safe"):
        for text in groups[group]:
            v = list(model.predict({field: tokenize([text]).numpy().astype(np.int32)}).values())[0].reshape(-1)
            v = v / np.linalg.norm(v)
            phrases.append({"text": text, "group": group, "vec": [round(float(x), 5) for x in v]})
    json.dump({"model": name, "scale": 100.0, "phrases": phrases}, open(out, "w"))
    print(f"{len(phrases)} phrases, {len(phrases[0]['vec'])} numbers each -> {out}")


if __name__ == "__main__":
    main(*sys.argv[1:5])
