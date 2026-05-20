"""
Trim transparent margins from assets/icon/app_icon.png, scale (optionally enlarge),
center on 1024x1024 canvas, and overwrite the file.

Usage:
  python tools/trim_and_center_png.py [scale_multiplier]

Where `scale_multiplier` is a float > 0 (default 1.0). Values >1.0 enlarge the
content relative to the fitted size (may crop edges to fill the canvas).

Requires Pillow: pip install pillow
"""

from PIL import Image
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
PNG_PATH = ROOT / 'assets' / 'icon' / 'app_icon.png'
TARGET_SIZE = (1024, 1024)

def main():
    multiplier = 1.0
    if len(sys.argv) > 1:
        try:
            multiplier = float(sys.argv[1])
        except Exception:
            print('Invalid multiplier, using 1.0')

    if not PNG_PATH.exists():
        raise SystemExit(f"Icon not found: {PNG_PATH}")

    img = Image.open(PNG_PATH).convert('RGBA')
    # Trim transparent border
    bbox = img.getbbox()
    if bbox is None:
        raise SystemExit("Image is fully transparent")

    cropped = img.crop(bbox)
    w, h = cropped.size

    # Base scale fits the image into the target canvas
    base_scale = min(TARGET_SIZE[0] / w, TARGET_SIZE[1] / h)
    scale = base_scale * multiplier

    new_size = (max(1, int(w * scale)), max(1, int(h * scale)))
    resized = cropped.resize(new_size, Image.LANCZOS)

    # Paste centered onto transparent background. If resized is larger than canvas,
    # paste will crop the excess when using negative offsets.
    canvas = Image.new('RGBA', TARGET_SIZE, (0,0,0,0))
    ox = (TARGET_SIZE[0] - new_size[0]) // 2
    oy = (TARGET_SIZE[1] - new_size[1]) // 2
    canvas.paste(resized, (ox, oy), resized)

    # Overwrite the original file
    canvas.save(PNG_PATH, format='PNG')
    print(f"Trimmed, scaled (x{multiplier}) and overwrote: {PNG_PATH}")


if __name__ == '__main__':
    main()
