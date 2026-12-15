"""Fetch test pictures from Wikimedia Commons, score them, delete them.

    work/venv/bin/python tools/eval/collect.py

Each picture is downloaded as a 640 px thumbnail into eval/tmp, turned into
numbers (NudeNet hits and MobileCLIP embeddings, for the whole picture and
for the picture shown small on a screen and scanned in tiles), and deleted.
Only the numbers are kept, in eval/features-dev.jsonl and
eval/features-holdout.jsonl (2 in 5, by a hash of the title). The category
name is the label; nobody looks at the pictures.
"""
import base64, hashlib, io, json, os, sys, time, urllib.error, urllib.parse, urllib.request
import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import probe

HERE = os.path.dirname(os.path.abspath(__file__))
EVAL = os.path.join(HERE, "..", "..", "work", "eval")
TMP = os.path.join(EVAL, "tmp")
UA = {"User-Agent": "image-filter-eval/0.1 (research script)"}

UNSAFE = {"Women wearing lingerie": 50, "Women wearing bikinis": 50, "Cheerleaders": 25,
          "Cheerleaders from the United States": 25, "Cleavage (breasts)": 50, "Women wearing corsets": 50}
SAFE = {"American football players": 35, "Basketball players": 35, "Chess players": 35, "Videoconferencing": 25,
        "Meetings": 20, "Screenshots of software": 25, "Screenshots of websites": 25, "Portraits of men": 15,
        "Portrait photographs of women": 25, "Family portraits": 15, "Landscapes": 10, "Presentations": 15,
        "Female tennis players": 25, "Brides": 15, "Women wearing dresses": 25, "Women wearing jeans": 15,
        "Ballet dancers": 20}


def fetch(url):
    """GET with a polite pace; on 429 wait as long as the server asks, up to 5 tries."""
    for attempt in range(5):
        time.sleep(1.2)
        try:
            return urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60).read()
        except urllib.error.HTTPError as e:
            if e.code != 429:
                raise
            time.sleep(min(300, int(e.headers.get("retry-after") or 30 * (attempt + 1))))
    raise RuntimeError("still rate-limited")


def api(**params):
    q = urllib.parse.urlencode({"action": "query", "format": "json", **params})
    return json.loads(fetch("https://commons.wikimedia.org/w/api.php?" + q))


def members(cat, want):
    """Up to `want` picture titles, spread evenly over the category's first 500 files."""
    d = api(list="categorymembers", cmtitle="Category:" + cat, cmtype="file", cmlimit=500)
    titles = [m["title"] for m in d["query"]["categorymembers"]
              if m["title"].lower().endswith((".jpg", ".jpeg", ".png"))]
    step = max(1, len(titles) // want)
    return titles[::step][:want]


def thumb(title):
    d = api(titles=title, prop="imageinfo", iiprop="url", iiurlwidth=500)
    info = list(d["query"]["pages"].values())[0]["imageinfo"][0]
    return fetch(info["thumburl"])


def b64(v):
    return base64.b64encode(np.asarray(v, np.float16).tobytes()).decode()


def view(img):
    return {"big": probe.parts(os.path.join(probe.MODELS, "640m.onnx"), 640, img),
            "s0": b64(probe.embed_image("s0", img)), "s2": b64(probe.embed_image("s2", img))}


def tiles(w, h):
    """Named tile boxes on a w x h screen: 4 corners at 55%, a 3 x 3 grid at 40%."""
    out = {}
    tw, th = int(w * 0.55), int(h * 0.55)
    for n, (x, y) in {"c0": (0, 0), "c1": (w - tw, 0), "c2": (0, h - th), "c3": (w - tw, h - th)}.items():
        out[n] = (x, y, tw, th)
    gw, gh = int(w * 0.4), int(h * 0.4)
    for r in range(3):
        for c in range(3):
            out[f"g{r}{c}"] = (int(c * w * 0.3), int(r * h * 0.3), gw, gh)
    return out


def features(title, img):
    f = {"whole": view(img), "small": probe.parts(os.path.join(probe.MODELS, "320n.onnx"), 320, img)}
    # The picture shown small on a 1600 x 1000 light screen, at a place set by its title.
    seed = int(hashlib.sha1(title.encode()).hexdigest(), 16)
    scale = 420 / max(img.size)
    pic = img.convert("RGB").resize((max(1, int(img.width * scale)), max(1, int(img.height * scale))), Image.BICUBIC)
    screen = Image.new("RGB", (1600, 1000), (236, 236, 236))
    x, y = seed % (1600 - pic.width), (seed // 7919) % (1000 - pic.height)
    screen.paste(pic, (x, y))
    f["screen"] = {"at": [x, y, pic.width, pic.height], "full": view(screen),
                   "tiles": {n: view(screen.crop((bx, by, bx + bw, by + bh))) for n, (bx, by, bw, bh) in tiles(1600, 1000).items()}}
    return f


def main():
    os.makedirs(TMP, exist_ok=True)
    done = set()
    for part in ("dev", "holdout"):
        p = os.path.join(EVAL, f"features-{part}.jsonl")
        if os.path.exists(p):
            done |= {json.loads(l)["title"] for l in open(p)}
    # Rotate through the categories so a partial run is still balanced.
    queue = []
    for label, cats in (("unsafe", UNSAFE), ("safe", SAFE)):
        for cat, want in cats.items():
            try:
                queue.append((label, cat, [t for t in members(cat, want) if t not in done]))
            except Exception as e:
                print("no list", cat, str(e)[:60], flush=True)
    n = 0
    while any(q[2] for q in queue):
        for label, cat, titles in queue:
            if not titles:
                continue
            title = titles.pop(0)
            path = os.path.join(TMP, hashlib.sha1(title.encode()).hexdigest() + ".img")
            try:
                open(path, "wb").write(thumb(title))
                img = Image.open(path)
                img.load()
                row = {"title": title, "label": label, "cat": cat, **features(title, img)}
            except Exception as e:
                print("skip", cat, type(e).__name__, str(e)[:60], flush=True)
                continue
            finally:
                if os.path.exists(path):
                    os.remove(path)
            part = "holdout" if int(hashlib.sha1(title.encode()).hexdigest(), 16) % 5 < 2 else "dev"
            with open(os.path.join(EVAL, f"features-{part}.jsonl"), "a") as out:
                out.write(json.dumps(row) + "\n")
            n += 1
            if n % 25 == 0:
                print(n, "more scored", flush=True)
    print("left in tmp:", len(os.listdir(TMP)))


if __name__ == "__main__":
    main()
