from PIL import Image, ImageDraw, ImageFilter, ImageFont
import os

OUT = os.path.join("assets", "icon", "app_icon.png")
os.makedirs(os.path.dirname(OUT), exist_ok=True)

SIZE = 1024

# Gradient background colors (teal -> cyan)
TOP_COLOR = (0, 150, 136)
BOTTOM_COLOR = (0, 188, 212)

def lerp(a, b, t):
    return int(a + (b - a) * t)

bg = Image.new("RGBA", (SIZE, SIZE))
for y in range(SIZE):
    t = y / (SIZE - 1)
    r = lerp(TOP_COLOR[0], BOTTOM_COLOR[0], t)
    g = lerp(TOP_COLOR[1], BOTTOM_COLOR[1], t)
    bcol = lerp(TOP_COLOR[2], BOTTOM_COLOR[2], t)
    for x in range(SIZE):
        bg.putpixel((x, y), (r, g, bcol, 255))

draw = ImageDraw.Draw(bg)

# Foreground icon layer (white bin) with shadow
fg = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
fd = ImageDraw.Draw(fg)

# Dimensions for icon (occupies ~64% of size)
icon_scale = 0.64
iw = int(SIZE * icon_scale)
ih = int(SIZE * icon_scale)
ix0 = (SIZE - iw) // 2
iy0 = (SIZE - ih) // 2

# Bin body (rounded rectangle)
body_w = int(iw * 0.68)
body_h = int(ih * 0.52)
body_x0 = (SIZE - body_w) // 2
body_y0 = iy0 + int(ih * 0.18)
body_x1 = body_x0 + body_w
body_y1 = body_y0 + body_h
radius = int(SIZE * 0.03)
fd.rounded_rectangle([body_x0, body_y0, body_x1, body_y1], radius=radius, fill=(255,255,255,255))

# Lid (slightly offset, thin rounded rectangle)
lid_w = int(body_w * 1.1)
lid_h = int(SIZE * 0.06)
lid_x0 = (SIZE - lid_w) // 2
lid_y0 = body_y0 - int(lid_h * 1.6)
fd.rounded_rectangle([lid_x0, lid_y0, lid_x0 + lid_w, lid_y0 + lid_h], radius=int(lid_h/2), fill=(255,255,255,255))

# Inner cut (slits) to give stylized ribbing
slit_w = int(body_w * 0.09)
gap = int(body_w * 0.08)
center_x = SIZE // 2
for dx in (-slit_w - gap, 0, slit_w + gap):
    sx0 = center_x + dx - slit_w // 2
    sy0 = body_y0 + int(body_h * 0.12)
    sx1 = sx0 + slit_w
    sy1 = body_y1 - int(body_h * 0.12)
    fd.rectangle([sx0, sy0, sx1, sy1], fill=(0,0,0,0))

# Create shadow by blurring an alpha mask
alpha = fg.split()[3]
shadow = Image.new("RGBA", (SIZE, SIZE), (0,0,0,0))
sh = alpha.filter(ImageFilter.GaussianBlur(radius=18))
sd = ImageDraw.Draw(shadow)
sd.bitmap((12, 18), sh, fill=(0,0,0,80))

# Composite: background + shadow + fg
out = Image.alpha_composite(bg, shadow)
out = Image.alpha_composite(out, fg)

# Optional subtle inner stroke (slightly darker) to add depth
stroke = Image.new("RGBA", (SIZE, SIZE), (0,0,0,0))
sd = ImageDraw.Draw(stroke)
sd.rounded_rectangle([body_x0, body_y0, body_x1, body_y1], radius=radius, outline=(0,0,0,25), width=6)
out = Image.alpha_composite(out, stroke)

# Draw text "smartbin" centered at bottom with subtle shadow
text = "smartbin"
font_size = int(SIZE * 0.08)
try:
    font = ImageFont.truetype("DejaVuSans-Bold.ttf", font_size)
except Exception:
    try:
        font = ImageFont.truetype("arial.ttf", font_size)
    except Exception:
        font = ImageFont.load_default()

td = ImageDraw.Draw(out)
try:
    text_w, text_h = font.getsize(text)
except Exception:
    bbox = td.textbbox((0, 0), text, font=font)
    text_w = bbox[2] - bbox[0]
    text_h = bbox[3] - bbox[1]
text_x = (SIZE - text_w) // 2
# Position text below the bin but above bottom margin
text_y = min(body_y1 + int(SIZE * 0.04), SIZE - text_h - int(SIZE * 0.035))
# shadow
td.text((text_x+3, text_y+3), text, font=font, fill=(0,0,0,140))
# main
td.text((text_x, text_y), text, font=font, fill=(255,255,255,255))

out.save(OUT)
print(f"Generated modern icon: {OUT}")
