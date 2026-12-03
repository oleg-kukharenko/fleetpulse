#!/usr/bin/env python3
"""Draw the illustrated avatars of the demo drivers (fictional people).

    python3 tools/avatars/avatars.py data/drivers/avatars.yaml data/drivers/photos

One PNG per entry, named after the driver ("Grace Okafor" -> grace_okafor.png).
Drawn at 4x and downscaled for smooth edges; deterministic.
"""
import sys
from pathlib import Path

import yaml
from PIL import Image, ImageDraw

SS = 4  # supersampling


def shade(hex_colour, k):
    """Darker (k < 1) or lighter (k > 1) version of a #rrggbb colour."""
    r, g, b = (int(hex_colour[i:i + 2], 16) for i in (1, 3, 5))
    f = (lambda c: int(c * k)) if k < 1 else (lambda c: int(c + (255 - c) * (k - 1)))
    return tuple(max(0, min(255, f(c))) for c in (r, g, b))


def draw(spec, size):
    n = size * SS
    u = n / 100  # drawing units: the canvas is 100 x 100
    im = Image.new("RGB", (n, n), shade(spec["bg"], 1.0))
    d = ImageDraw.Draw(im)

    def box(x0, y0, x1, y1):
        return [x0 * u, y0 * u, x1 * u, y1 * u]

    skin, hair, shirt, style = spec["skin"], spec["hair"], spec["shirt"], spec["style"]
    skin_dark = shade(skin, 0.86)

    # hair behind the head and shoulders (long styles)
    if style == "long":
        d.rounded_rectangle(box(27, 26, 73, 82), radius=18 * u, fill=hair)

    # shoulders: uniform with a collar and a hi-vis stripe
    d.ellipse(box(12, 70, 88, 130), fill=shirt)
    d.polygon([(40 * u, 72 * u), (50 * u, 84 * u), (60 * u, 72 * u)], fill=shade(shirt, 1.55))
    d.rectangle(box(16, 88, 84, 92), fill=(238, 214, 76))
    # neck
    d.rounded_rectangle(box(43, 58, 57, 76), radius=5 * u, fill=skin_dark)
    # ears and head
    d.ellipse(box(29, 40, 37, 52), fill=skin_dark)
    d.ellipse(box(63, 40, 71, 52), fill=skin_dark)
    d.ellipse(box(33, 22, 67, 66), fill=skin)

    # hair on top
    if style == "short":
        d.chord(box(32, 19, 68, 50), 180, 360, fill=hair)
        d.rectangle(box(33, 33, 37, 42), fill=hair)
        d.rectangle(box(63, 33, 67, 42), fill=hair)
    elif style == "buzz":
        d.chord(box(33, 20, 67, 46), 185, 355, fill=hair)
    elif style == "side":
        d.chord(box(32, 18, 68, 50), 180, 360, fill=hair)
        d.polygon([(34 * u, 34 * u), (56 * u, 25 * u), (66 * u, 34 * u), (66 * u, 40 * u)], fill=hair)
    elif style == "long":
        d.chord(box(31, 18, 69, 52), 180, 360, fill=hair)
        d.polygon([(33 * u, 34 * u), (50 * u, 28 * u), (40 * u, 44 * u)], fill=hair)
    elif style == "bun":
        d.ellipse(box(42, 10, 58, 25), fill=hair)
        d.chord(box(32, 19, 68, 50), 180, 360, fill=hair)
    elif style == "curly":
        for cx, cy in [(36, 30), (42, 24), (50, 21), (58, 24), (64, 30), (34, 38), (66, 38)]:
            d.ellipse(box(cx - 7, cy - 7, cx + 7, cy + 7), fill=hair)
    elif style == "bald":
        d.chord(box(33, 30, 67, 56), 160, 200, fill=hair)
        d.chord(box(33, 30, 67, 56), 340, 20, fill=hair)

    # face
    eye = (40, 32, 30)
    d.ellipse(box(41.5, 42, 45.5, 46.5), fill=eye)
    d.ellipse(box(54.5, 42, 58.5, 46.5), fill=eye)
    d.line([(40 * u, 39.5 * u), (46 * u, 38.5 * u)], fill=shade(hair, 0.9), width=int(1.3 * u))
    d.line([(54 * u, 38.5 * u), (60 * u, 39.5 * u)], fill=shade(hair, 0.9), width=int(1.3 * u))
    d.line([(50 * u, 46 * u), (48.5 * u, 52 * u), (50.5 * u, 52.5 * u)], fill=skin_dark, width=int(1.1 * u))
    if spec["beard"]:
        d.chord(box(34, 38, 66, 67), 10, 170, fill=hair)
        d.ellipse(box(44, 55.5, 56, 59.5), fill=skin)
    d.arc(box(44, 51, 56, 59), 20, 160, fill=(150, 70, 60), width=int(1.4 * u))
    if spec["glasses"]:
        frame = (45, 45, 50)
        d.rounded_rectangle(box(39, 40, 48, 48), radius=2 * u, outline=frame, width=int(1.1 * u))
        d.rounded_rectangle(box(52, 40, 61, 48), radius=2 * u, outline=frame, width=int(1.1 * u))
        d.line([(48 * u, 43.5 * u), (52 * u, 43.5 * u)], fill=frame, width=int(1.1 * u))

    return im.resize((size, size), Image.LANCZOS)


def file_name(name):
    return "_".join(name.lower().split()) + ".png"


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    spec_path, out_dir = Path(sys.argv[1]), Path(sys.argv[2])
    doc = yaml.safe_load(spec_path.read_text())
    out_dir.mkdir(parents=True, exist_ok=True)
    for name, spec in doc["drivers"].items():
        draw(spec, doc["size"]).save(out_dir / file_name(name), optimize=True)
        print(out_dir / file_name(name))


if __name__ == "__main__":
    main()
