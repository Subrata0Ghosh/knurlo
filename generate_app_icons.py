import os
from PIL import Image, ImageDraw, ImageFilter


def create_app_icon(size=512, is_round=False):
    scale = 4
    cs = size * scale
    img = Image.new("RGBA", (cs, cs), (0, 0, 0, 0))
    cx = cs / 2.0
    cy = cs / 2.0

    # 1. Background Mask
    mask = Image.new("L", (cs, cs), 0)
    mask_draw = ImageDraw.Draw(mask)
    if is_round:
        r = cs * 0.47
        mask_draw.ellipse([cx - r, cy - r, cx + r, cy + r], fill=255)
    else:
        pad = cs * 0.05
        mask_draw.rounded_rectangle([pad, pad, cs - pad, cs - pad], radius=cs * 0.22, fill=255)

    # 2. ModeMint Deep Navy-Obsidian Gradient Background (#091326 -> #111D30 -> #0B1A2E)
    bg = Image.new("RGBA", (cs, cs), (0, 0, 0, 0))
    bg_draw = ImageDraw.Draw(bg)
    for y in range(cs):
        ratio = y / float(cs)
        if ratio < 0.55:
            t = ratio / 0.55
            r = int(9 + (17 - 9) * t)
            g = int(19 + (29 - 19) * t)
            b = int(38 + (48 - 38) * t)
        else:
            t = (ratio - 0.55) / 0.45
            r = int(17 + (11 - 17) * t)
            g = int(29 + (26 - 29) * t)
            b = int(48 + (46 - 48) * t)
        bg_draw.line([(0, y), (cs, y)], fill=(r, g, b, 255))

    # Subtle radial mint glow
    glow = Image.new("RGBA", (cs, cs), (0, 0, 0, 0))
    glow_draw = ImageDraw.Draw(glow)
    gr = cs * 0.36
    glow_draw.ellipse([cx - gr, cy - gr, cx + gr, cy + gr], fill=(53, 221, 170, 38))
    glow = glow.filter(ImageFilter.GaussianBlur(cs * 0.11))
    bg = Image.alpha_composite(bg, glow)

    bg_masked = Image.new("RGBA", (cs, cs), (0, 0, 0, 0))
    bg_masked.paste(bg, (0, 0), mask)

    # Subtle slate-mint border
    stroke_layer = Image.new("RGBA", (cs, cs), (0, 0, 0, 0))
    stroke_draw = ImageDraw.Draw(stroke_layer)
    if is_round:
        r = cs * 0.47
        stroke_draw.ellipse([cx - r, cy - r, cx + r, cy + r], outline=(53, 221, 170, 64), width=int(cs * 0.015))
    else:
        pad = cs * 0.05
        stroke_draw.rounded_rectangle(
            [pad, pad, cs - pad, cs - pad],
            radius=cs * 0.22,
            outline=(53, 221, 170, 64),
            width=int(cs * 0.015),
        )
    bg_masked = Image.alpha_composite(bg_masked, stroke_layer)

    # 3. ModeMint Shield-Arc + Power Notch + Geometric 'M'
    motif = Image.new("RGBA", (cs, cs), (0, 0, 0, 0))
    md = ImageDraw.Draw(motif)

    ring_r = cs * 0.30
    ring_w = max(4, int(cs * 0.042))
    md.arc(
        [cx - ring_r, cy - ring_r, cx + ring_r, cy + ring_r],
        start=315,
        end=225,
        fill=(53, 221, 170, 245),
        width=ring_w,
    )
    # Top power/mode vertical bar
    md.line(
        [(cx, cy - ring_r - ring_w * 0.6), (cx, cy - ring_r + ring_w * 0.9)],
        fill=(32, 191, 198, 255),
        width=ring_w,
    )

    # Geometric 'M'
    m_w = cs * 0.28
    m_top = cy - cs * 0.08
    m_bot = cy + cs * 0.14
    m_mid = cy + cs * 0.05
    m_stroke = max(4, int(cs * 0.045))
    pts = [
        (cx - m_w / 2.0, m_bot),
        (cx - m_w / 2.0, m_top),
        (cx, m_mid),
        (cx + m_w / 2.0, m_top),
        (cx + m_w / 2.0, m_bot),
    ]
    md.line(pts, fill=(244, 247, 251, 255), width=m_stroke, joint="curve")

    # Mint dot below M apex
    dot_r = cs * 0.032
    md.ellipse([cx - dot_r, m_bot - dot_r * 0.6, cx + dot_r, m_bot + dot_r * 1.4], fill=(53, 221, 170, 255))

    final_img = Image.alpha_composite(bg_masked, motif)
    return final_img.resize((size, size), Image.Resampling.LANCZOS)


def main():
    densities = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    base_res = r"c:\Users\sulat\Desktop\projects\flutter_workspace\tools_app\android\app\src\main\res"
    for folder, size in densities.items():
        folder_path = os.path.join(base_res, folder)
        os.makedirs(folder_path, exist_ok=True)
        create_app_icon(size=size, is_round=False).save(os.path.join(folder_path, "ic_launcher.png"), "PNG")
        create_app_icon(size=size, is_round=True).save(os.path.join(folder_path, "ic_launcher_round.png"), "PNG")
        print(f"Generated {folder}: {size}x{size}")

    store_icon = create_app_icon(size=512, is_round=False)
    store_icon.save(r"c:\Users\sulat\Desktop\projects\flutter_workspace\tools_app\app_icon_512.png", "PNG")
    store_icon.save(r"c:\Users\sulat\Desktop\projects\flutter_workspace\tools_app\launcher_icon.png", "PNG")
    print("Generated app_icon_512.png and launcher_icon.png")


if __name__ == "__main__":
    main()
