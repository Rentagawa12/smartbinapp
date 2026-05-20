"""
Simple converter: converts assets/icon/app_icon.svg -> assets/icon/app_icon.png
Requires: cairosvg (pip install cairosvg)
Run: python tools/svg_to_png.py
"""
import os
from pathlib import Path

try:
    import cairosvg
except Exception:
    raise SystemExit("cairosvg not installed. Install with: pip install cairosvg")

ROOT = Path(__file__).resolve().parents[1]
SVG = ROOT / "assets" / "icon" / "app_icon.svg"
PNG = ROOT / "assets" / "icon" / "app_icon.png"

if not SVG.exists():
    raise SystemExit(f"SVG not found: {SVG}")

PNG.parent.mkdir(parents=True, exist_ok=True)

print(f"Converting {SVG} -> {PNG} (1024x1024)...")

cairosvg.svg2png(url=str(SVG), write_to=str(PNG), output_width=1024, output_height=1024)

print("Done.")
