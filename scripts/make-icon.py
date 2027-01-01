#!/usr/bin/env python3
"""Makes the layered app icon and the Top Shelf images from design/icon. Needs Pillow.

Usage: scripts/make-icon.py
"""
import json
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent / "App/TV/Assets.xcassets/App Icon & Top Shelf Image.brandassets"
INFO = {"author": "xcode", "version": 1}

# The finished drawing, one image per layer, 2000 x 1200: blue, the disc with its light beam, the sound waves and hub.
ART = {name: Image.open(ROOT.parents[3] / "design/icon" / f"{name}.png") for name in ("back", "disc", "front")}


def drawing(name):
    return lambda size: ART[name].resize(size, Image.LANCZOS)


def write_json(folder, **content):
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "Contents.json").write_text(json.dumps({**content, "info": INFO}, indent=2) + "\n")


def image_set(folder, size, scales, draw):
    images = []
    for scale in scales:
        name = f"image@{scale}x.png"
        folder.mkdir(parents=True, exist_ok=True)
        draw((size[0] * scale, size[1] * scale)).save(folder / name, optimize=True)
        images.append({"idiom": "tv", "filename": name, "scale": f"{scale}x"})
    write_json(folder, images=images)


def image_stack(name, size, scales):
    layers = {"Front": drawing("front"), "Middle": drawing("disc"), "Back": drawing("back")}
    for layer, draw in layers.items():
        folder = ROOT / name / f"{layer}.imagestacklayer"
        write_json(folder)
        image_set(folder / "Content.imageset", size, scales, draw)
    write_json(ROOT / name, layers=[{"filename": f"{layer}.imagestacklayer"} for layer in layers])


def shelf(size):
    image = ART["back"].resize(size, Image.LANCZOS).convert("RGBA")
    art = (size[1] * 4 // 3, size[1] * 4 // 5)
    for name in ("disc", "front"):
        image.alpha_composite(drawing(name)(art), ((size[0] - art[0]) // 2, (size[1] - art[1]) // 2))
    return image.convert("RGB")


image_stack("App Icon.imagestack", (400, 240), (1, 2))
image_stack("App Icon - App Store.imagestack", (1280, 768), (1,))
image_set(ROOT / "Top Shelf Image.imageset", (1920, 720), (1, 2), shelf)
image_set(ROOT / "Top Shelf Image Wide.imageset", (2320, 720), (1, 2), shelf)
write_json(ROOT, assets=[
    {"filename": "App Icon.imagestack", "idiom": "tv", "role": "primary-app-icon", "size": "400x240"},
    {"filename": "App Icon - App Store.imagestack", "idiom": "tv", "role": "primary-app-icon", "size": "1280x768"},
    {"filename": "Top Shelf Image.imageset", "idiom": "tv", "role": "top-shelf-image", "size": "1920x720"},
    {"filename": "Top Shelf Image Wide.imageset", "idiom": "tv", "role": "top-shelf-image-wide", "size": "2320x720"},
])
write_json(ROOT.parent)
