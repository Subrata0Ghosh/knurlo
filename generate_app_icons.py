import os
import math
from PIL import Image, ImageDraw, ImageFilter

def create_app_icon(size=512, is_round=False):
    # Render at 4x for supersampling anti-aliasing
    scale = 4
    canvas_size = size * scale
    img = Image.new("RGBA", (canvas_size, canvas_size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)

    cx = canvas_size / 2.0
    cy = canvas_size / 2.0

    # 1. Background Mask
    mask = Image.new("L", (canvas_size, canvas_size), 0)
    mask_draw = ImageDraw.Draw(mask)

    if is_round:
        # Full circle
        radius = canvas_size * 0.47
        mask_draw.ellipse(
            [cx - radius, cy - radius, cx + radius, cy + radius],
            fill=255
        )
    else:
        # Smooth squircle / rounded rect
        pad = canvas_size * 0.05
        corner_r = canvas_size * 0.22
        mask_draw.rounded_rectangle(
            [pad, pad, canvas_size - pad, canvas_size - pad],
            radius=corner_r,
            fill=255
        )

    # 2. Rich Emerald-Obsidian Gradient Background
    bg = Image.new("RGBA", (canvas_size, canvas_size), (0, 0, 0, 0))
    bg_draw = ImageDraw.Draw(bg)

    # Draw vertical gradient with radial center glow
    for y in range(canvas_size):
        ratio = y / float(canvas_size)
        # Gradient: Top (#0a291f) -> Center (#104031) -> Bottom (#04140e)
        if ratio < 0.5:
            t = ratio / 0.5
            r = int(10 + (16 - 10) * t)
            g = int(41 + (64 - 41) * t)
            b = int(31 + (49 - 31) * t)
        else:
            t = (ratio - 0.5) / 0.5
            r = int(16 + (4 - 16) * t)
            g = int(64 + (20 - 64) * t)
            b = int(49 + (14 - 49) * t)
        bg_draw.line([(0, y), (canvas_size, y)], fill=(r, g, b, 255))

    # Add soft radial glow in center
    glow = Image.new("RGBA", (canvas_size, canvas_size), (0, 0, 0, 0))
    glow_draw = ImageDraw.Draw(glow)
    glow_r = canvas_size * 0.38
    glow_draw.ellipse(
        [cx - glow_r, cy - glow_r, cx + glow_r, cy + glow_r],
        fill=(46, 252, 143, 40)
    )
    glow = glow.filter(ImageFilter.GaussianBlur(canvas_size * 0.12))
    bg = Image.alpha_composite(bg, glow)

    # Apply mask
    bg_masked = Image.new("RGBA", (canvas_size, canvas_size), (0, 0, 0, 0))
    bg_masked.paste(bg, (0, 0), mask)

    # Border stroke
    stroke_layer = Image.new("RGBA", (canvas_size, canvas_size), (0, 0, 0, 0))
    stroke_draw = ImageDraw.Draw(stroke_layer)
    if is_round:
        radius = canvas_size * 0.47
        stroke_draw.ellipse(
            [cx - radius, cy - radius, cx + radius, cy + radius],
            outline=(46, 252, 143, 60),
            width=int(canvas_size * 0.015)
        )
    else:
        pad = canvas_size * 0.05
        corner_r = canvas_size * 0.22
        stroke_draw.rounded_rectangle(
            [pad, pad, canvas_size - pad, canvas_size - pad],
            radius=corner_r,
            outline=(46, 252, 143, 60),
            width=int(canvas_size * 0.015)
        )
    bg_masked = Image.alpha_composite(bg_masked, stroke_layer)

    # 3. Draw Motif: Luminous Regain Hourglass & Futuristic Assistant Power/Wave Ring
    motif = Image.new("RGBA", (canvas_size, canvas_size), (0, 0, 0, 0))
    motif_draw = ImageDraw.Draw(motif)

    # Outer Power Arc (Ring)
    ring_r = canvas_size * 0.33
    ring_w = int(canvas_size * 0.038)
    # Background ring
    motif_draw.arc(
        [cx - ring_r, cy - ring_r, cx + ring_r, cy + ring_r],
        start=45, end=315,
        fill=(20, 80, 55, 180),
        width=ring_w
    )
    # Glowing power accent
    motif_draw.arc(
        [cx - ring_r, cy - ring_r, cx + ring_r, cy + ring_r],
        start=110, end=250,
        fill=(46, 252, 143, 230),
        width=ring_w
    )
    # Power vertical notch at top
    notch_top = cy - ring_r - ring_w * 0.5
    notch_bot = cy - ring_r + ring_w * 1.5
    motif_draw.line(
        [(cx, notch_top), (cx, notch_bot)],
        fill=(255, 255, 255, 250),
        width=int(ring_w * 0.8)
    )

    # 4. Regain Hourglass in center
    # Hourglass geometry
    hg_w = canvas_size * 0.28
    hg_h = canvas_size * 0.38
    neck_w = canvas_size * 0.045

    top_y = cy - hg_h / 2.0
    bot_y = cy + hg_h / 2.0
    mid_y = cy

    # Top bulb (trapezoid pointing down to neck)
    top_bulb = [
        (cx - hg_w / 2.0, top_y),
        (cx + hg_w / 2.0, top_y),
        (cx + neck_w / 2.0, mid_y),
        (cx - neck_w / 2.0, mid_y),
    ]

    # Bottom bulb (trapezoid pointing up to neck)
    bot_bulb = [
        (cx - neck_w / 2.0, mid_y),
        (cx + neck_w / 2.0, mid_y),
        (cx + hg_w / 2.0, bot_y),
        (cx - hg_w / 2.0, bot_y),
    ]

    # Glow under hourglass
    glow_hg = Image.new("RGBA", (canvas_size, canvas_size), (0, 0, 0, 0))
    glow_hg_draw = ImageDraw.Draw(glow_hg)
    glow_hg_draw.polygon(top_bulb, fill=(46, 252, 143, 160))
    glow_hg_draw.polygon(bot_bulb, fill=(46, 252, 143, 160))
    glow_hg = glow_hg.filter(ImageFilter.GaussianBlur(canvas_size * 0.05))
    motif = Image.alpha_composite(motif, glow_hg)

    # Draw solid bulbs with neon emerald gradient fill
    motif_draw.polygon(top_bulb, fill=(46, 252, 143, 220))
    motif_draw.polygon(bot_bulb, fill=(0, 230, 118, 235))

    # Hourglass top and bottom rim bars
    bar_h = int(canvas_size * 0.025)
    bar_w = hg_w * 1.15
    motif_draw.rounded_rectangle(
        [cx - bar_w / 2.0, top_y - bar_h, cx + bar_w / 2.0, top_y],
        radius=bar_h / 2.0,
        fill=(255, 255, 255, 240)
    )
    motif_draw.rounded_rectangle(
        [cx - bar_w / 2.0, bot_y, cx + bar_w / 2.0, bot_y + bar_h],
        radius=bar_h / 2.0,
        fill=(255, 255, 255, 240)
    )

    # Internal glowing sand particles
    particle_r = canvas_size * 0.012
    # Falling stream
    motif_draw.line(
        [(cx, mid_y - neck_w), (cx, mid_y + hg_h * 0.35)],
        fill=(255, 255, 255, 230),
        width=int(neck_w * 0.4)
    )
    # Bottom sand pile
    pile_w = hg_w * 0.65
    motif_draw.chord(
        [cx - pile_w / 2.0, bot_y - hg_h * 0.3, cx + pile_w / 2.0, bot_y],
        start=0, end=180,
        fill=(255, 255, 255, 210)
    )

    # Hourglass glass shine / reflection
    shine = [
        (cx - hg_w * 0.42, top_y + bar_h),
        (cx - hg_w * 0.25, top_y + bar_h),
        (cx - neck_w * 0.8, mid_y - canvas_size * 0.02),
        (cx - neck_w * 1.4, mid_y - canvas_size * 0.02),
    ]
    motif_draw.polygon(shine, fill=(255, 255, 255, 120))

    # Merge motif onto background
    final_img = Image.alpha_composite(bg_masked, motif)

    # Downsample with high-quality Lanczos resampling
    final_img = final_img.resize((size, size), Image.Resampling.LANCZOS)
    return final_img

def main():
    densities = {
        'mipmap-mdpi': 48,
        'mipmap-hdpi': 72,
        'mipmap-xhdpi': 96,
        'mipmap-xxhdpi': 144,
        'mipmap-xxxhdpi': 192,
    }

    base_res = r"c:\Users\sulat\Desktop\projects\flutter_workspace\tools_app\android\app\src\main\res"

    for folder, size in densities.items():
        folder_path = os.path.join(base_res, folder)
        os.makedirs(folder_path, exist_ok=True)

        # Standard squircle launcher icon
        icon_standard = create_app_icon(size=size, is_round=False)
        icon_standard.save(os.path.join(folder_path, "ic_launcher.png"), "PNG")

        # Round launcher icon
        icon_round = create_app_icon(size=size, is_round=True)
        icon_round.save(os.path.join(folder_path, "ic_launcher_round.png"), "PNG")
        print(f"Generated {folder}: {size}x{size} icons")

    # High-res 512x512 Store Listing Icon
    store_icon = create_app_icon(size=512, is_round=False)
    store_path = r"c:\Users\sulat\Desktop\projects\flutter_workspace\tools_app\app_icon_512.png"
    store_icon.save(store_path, "PNG")
    print("Generated 512x512 Play Store icon at app_icon_512.png")

if __name__ == "__main__":
    main()
