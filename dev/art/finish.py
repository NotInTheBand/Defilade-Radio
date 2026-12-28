"""Makes the files of defilade_radio/art out of the pictures that pieces.py draws: python3 dev/art/finish.py <folder with <piece>.png>

Every piece is a picture of the whole frame of 300 x 280, so nobody has to know where it belongs. Only the tag reaches above the frame,
so it has a frame of its own (tag_frame in art/tin.json). Whoever draws them anew keeps the names, the frames and the places there.
Pointers, signs, writing and the light of the glass are drawn by window/tin.gd.
pieces.py needs `pip install bpy` (Blender) and about 15 seconds for each piece."""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[2] / "defilade_radio/art"
SPOTS = json.loads((OUT / "tin.json").read_text())
TIMES = 3                                                # pixels for one unit of the frame
IS_RAW = "--done" not in sys.argv                       # with --done the veil is off already and the tag has its own frame
PIECES = ["body", "cap", "knob", "key_back", "key_pause", "key_forward", "tag"]


def without_veil(picture, box, down):
    """What catches the shadow leaves a faint veil everywhere. A piece ends a little beyond its shadow, softly."""
    s = picture.width // SPOTS["frame"][0]
    near = Image.new("L", picture.size, 0)
    x, y, wide, high = box
    ImageDraw.Draw(near).rounded_rectangle([(x - 1) * s, (y - 1 + down) * s, (x + wide + 10) * s, (y + high + 14 + down) * s], 10 * s, fill=255)
    near = np.asarray(near.filter(ImageFilter.GaussianBlur(3 * s))) / 255
    pixels = np.array(picture)
    alpha = pixels[..., 3] / 255
    pixels[..., 3] = np.where(alpha > .97, alpha, np.clip((alpha - .10) / .90, 0, 1) * near) * 255
    return Image.fromarray(pixels)


def main(folder):
    for name in PIECES:
        picture = Image.open(folder / f"{name}.png").convert("RGBA")
        size = SPOTS["tag_frame"][2:] if name == "tag" else SPOTS["frame"]
        if IS_RAW and name != "body":
            x, y, wide, high = SPOTS[name]
            if name in ("cap", "knob"):                  # the middle and the radius
                x, y, wide, high = x - wide, y - wide, 2 * wide, 2 * wide
            s = picture.width // SPOTS["frame"][0]
            down = 20 if name == "tag" else 0            # the camera of the tag looks 20 higher
            picture = without_veil(picture, (x, y, wide, high), down)
            if name == "tag":
                fx, fy, fw, fh = SPOTS["tag_frame"]
                picture = picture.crop((fx * s, (fy + down) * s, (fx + fw) * s, (fy + down + fh) * s))
        pixels = np.array(picture.resize((size[0] * TIMES, size[1] * TIMES), Image.LANCZOS))
        pixels[pixels[..., 3] < 4] = 0                   # what nobody sees would only make the file larger
        to = OUT / f"{name}.png"
        Image.fromarray(pixels).save(to, optimize=True)
        print(to.name, to.stat().st_size, Image.fromarray(pixels).getbbox())


main(Path(sys.argv[1]))
