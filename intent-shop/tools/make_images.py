#!/usr/bin/env python3
"""Generate one product photo per shoe in catalog.json with an image model on OpenRouter.

    python3 tools/make_images.py            # every shoe that has no image yet
    python3 tools/make_images.py kivi-plain # only these ids (overwrites)

Needs OPENROUTER_API_KEY in .env next to server.py. Uses macOS `sips` to turn the
PNG the model returns into a 1080 px wide JPEG in images/.
"""
import base64
import json
import os
import subprocess
import sys
import tempfile
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MODEL = os.environ.get("IMAGE_MODEL", "google/gemini-nano-banana-2.1")

PROMPT = (
    "Professional e-commerce product photograph, vertical 9:16 format. "
    "One single shoe: a {look}. "
    "Side profile with the toe pointing left, turned very slightly towards the camera, "
    "resting on a seamless plain {bg} studio backdrop that fills the whole frame, soft even studio light, "
    "a soft natural shadow under the shoe. "
    "The shoe sits in the middle of the frame, fairly large, with empty backdrop above and below it. "
    "Completely unbranded: no logos, no brand marks, no side stripes, no swooshes, no text, no letters, no numbers anywhere. "
    "Photorealistic, sharp focus, true-to-life materials and stitching. Only the one shoe, no people, no props."
)


def load_key():
    for line in (ROOT / ".env").read_text().splitlines():
        if line.startswith("OPENROUTER_API_KEY="):
            return line.split("=", 1)[1].strip().strip('"')
    sys.exit("OPENROUTER_API_KEY missing in .env")


def make(shoe, key):
    body = {
        "model": MODEL,
        "messages": [{"role": "user", "content": PROMPT.format(look=shoe["look"], bg=shoe["bg"])}],
        "modalities": ["image", "text"],
        "image_config": {"aspect_ratio": "9:16"},
    }
    req = urllib.request.Request(
        "https://openrouter.ai/api/v1/chat/completions",
        data=json.dumps(body).encode(),
        headers={"Authorization": "Bearer " + key, "Content-Type": "application/json", "X-Title": "intent-shop"},
    )
    with urllib.request.urlopen(req, timeout=180) as r:
        data = json.load(r)
    msg = data["choices"][0]["message"]
    images = msg.get("images") or []
    if not images:
        return shoe["id"], "no image returned: " + json.dumps(data)[:300]
    url = images[0]["image_url"]["url"]
    raw = base64.b64decode(url.split(",", 1)[1])
    out = ROOT / "images" / (shoe["id"] + ".jpg")
    with tempfile.NamedTemporaryFile(suffix=".png", delete=False) as tmp:
        tmp.write(raw)
    subprocess.run(
        ["sips", "-s", "format", "jpeg", "-s", "formatOptions", "82", "--resampleWidth", "1080", tmp.name, "--out", str(out)],
        check=True, capture_output=True,
    )
    os.unlink(tmp.name)
    cost = (data.get("usage") or {}).get("cost")
    return shoe["id"], "ok %d kB, cost %s" % (out.stat().st_size // 1024, cost)


def main():
    key = load_key()
    (ROOT / "images").mkdir(exist_ok=True)
    catalog = json.loads((ROOT / "catalog.json").read_text())
    only = sys.argv[1:]
    todo = [s for s in catalog if (s["id"] in only if only else not (ROOT / "images" / (s["id"] + ".jpg")).exists())]
    print("generating", len(todo), "images with", MODEL)

    def safe(shoe):
        try:
            return make(shoe, key)
        except Exception as e:  # keep going, report at the end
            return shoe["id"], "FAILED " + repr(e)[:300]

    with ThreadPoolExecutor(max_workers=4) as pool:
        for sid, status in pool.map(safe, todo):
            print(sid, status, flush=True)


if __name__ == "__main__":
    main()
