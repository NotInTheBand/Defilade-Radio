"""Makes the files of defilade_radio/art out of raw pictures: python3 dev/art/finish.py <folder with raw-<piece>.png>

Every piece is a picture of the whole frame of 300 x 280, so nobody has to know where it belongs. Whoever draws them anew keeps the
names, the frame and the places in art/tin.json. Pointers, signs, writing and the paper tag are drawn by window/tin.gd.
The raw ones come from pieces.py, which needs `pip install bpy` (Blender) and about 15 seconds each."""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parents[2] / "defilade_radio/art"
SIZE = (900, 840)

for raw in sorted(Path(sys.argv[1]).glob("raw-*.png")):
    pixels = np.array(Image.open(raw).convert("RGBA").resize(SIZE, Image.LANCZOS))
    pixels[pixels[..., 3] < 6] = 0                       # what nobody sees would only make the file larger
    to = OUT / (raw.stem.removeprefix("raw-") + ".png")
    Image.fromarray(pixels).save(to, optimize=True)
    print(to.name, to.stat().st_size, Image.fromarray(pixels).getbbox())
