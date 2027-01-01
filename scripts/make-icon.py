#!/usr/bin/env python3
"""Draws the layered app icon and the Top Shelf images. Needs Pillow.

Usage: scripts/make-icon.py
"""
import json
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent / "App/TV/Assets.xcassets/App Icon & Top Shelf Image.brandassets"
INFO = {"author": "xcode", "version": 1}

# A cut gem in units of its own width, centered on 0,0.
TOP, GIRDLE, TIP = -0.36, -0.12, 0.44
CROWN = [(-0.28, TOP), (0.0, TOP), (0.28, TOP)]
BELT = [(-0.5, GIRDLE), (-0.17, GIRDLE), (0.17, GIRDLE), (0.5, GIRDLE)]
BODY = [  # facet, grey
    ((BELT[0], CROWN[0], BELT[1]), 205), ((CROWN[0], CROWN[1], BELT[1]), 235),
    ((CROWN[1], BELT[1], BELT[2]), 255), ((CROWN[1], CROWN[2], BELT[2]), 225), ((BELT[3], CROWN[2], BELT[2]), 180),
    ((BELT[0], BELT[1], (0, TIP)), 170), ((BELT[2], BELT[3], (0, TIP)), 140),
]
TABLE = [((BELT[1], BELT[2], (0, TIP)), 245)]  # the front layer, a play button pointing down


def gem(size, facets):
    """Facets on a transparent layer, drawn large and scaled down for smooth edges."""
    width, height = size[0] * 3, size[1] * 3
    image = Image.new("RGBA", (width, height))
    draw, scale = ImageDraw.Draw(image), height * 0.62
    for points, grey in facets:
        draw.polygon([(width / 2 + x * scale, height / 2 + y * scale) for x, y in points], fill=(grey,) * 3 + (255,))
    return image.resize(size, Image.LANCZOS)


def background(size):
    column = Image.new("RGB", (1, size[1]))
    for y in range(size[1]):
        grey = round(44 - 30 * y / size[1])
        column.putpixel((0, y), (grey, grey, grey + 2))
    return column.resize(size)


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
    layers = {"Front": lambda s: gem(s, TABLE), "Middle": lambda s: gem(s, BODY), "Back": background}
    for layer, draw in layers.items():
        folder = ROOT / name / f"{layer}.imagestacklayer"
        write_json(folder)
        image_set(folder / "Content.imageset", size, scales, draw)
    write_json(ROOT / name, layers=[{"filename": f"{layer}.imagestacklayer"} for layer in layers])


def shelf(size):
    image = background(size).convert("RGBA")
    image.alpha_composite(gem(size, BODY + TABLE))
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
