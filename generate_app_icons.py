import os
from PIL import Image, ImageDraw

SOURCE_LOGO = r"C:/Users/sulat/.gemini/antigravity/brain/324b7c18-712c-4902-b5d2-6e2f28c391c1/app_icon_m_logo_v2_1796009303456.jpg"
BG_COLOR = (6, 12, 26)


def load_seamless_tile() -> Image.Image:
    """
    Loads the full 1024x1024 m-gear-key-shield source artwork and smoothly
    blends only the outer 6% frame into #060C1A so it composites invisibly
    on solid #060C1A backgrounds without clipping any part of the key or gear.
    """
    src = Image.open(SOURCE_LOGO).convert("RGBA")
    w, h = src.size
    edge_margin = int(w * 0.06)

    mask = Image.new("L", (w, h), 255)
    m_px = mask.load()
    for y in range(h):
        dy = min(y, h - 1 - y)
        ay = 1.0 if dy >= edge_margin else (dy / float(edge_margin))
        for x in range(w):
            dx = min(x, w - 1 - x)
            ax = 1.0 if dx >= edge_margin else (dx / float(edge_margin))
            a = ax * ay
            if a < 1.0:
                m_px[x, y] = int(255 * a)

    base = Image.new("RGBA", (w, h), (*BG_COLOR, 255))
    overlay = Image.new("RGBA", (w, h), (*BG_COLOR, 255))
    overlay.paste(src, (0, 0), mask)
    return Image.alpha_composite(base, overlay)


def make_adaptive_foreground(tile: Image.Image, canvas_size: int = 432, fill_ratio: float = 0.68) -> Image.Image:
    """
    Produces a seamless 432x432 foreground layer on matching #060C1A so Android's
    adaptive launcher mask never reveals any inner box seam or clipped outline.
    """
    canvas = Image.new("RGBA", (canvas_size, canvas_size), (*BG_COLOR, 255))
    target = int(canvas_size * fill_ratio)
    scaled = tile.resize((target, target), Image.Resampling.LANCZOS)
    offset = (canvas_size - target) // 2
    canvas.paste(scaled, (offset, offset))
    return canvas


def make_square_badge(tile: Image.Image, size: int, rounded: bool = False, is_round: bool = False) -> Image.Image:
    scale = 4
    cs = size * scale
    bg = Image.new("RGBA", (cs, cs), (*BG_COLOR, 255))

    target = int(cs * 0.90)
    fg = tile.resize((target, target), Image.Resampling.LANCZOS)
    ox = (cs - target) // 2
    oy = (cs - target) // 2
    bg.paste(fg, (ox, oy))

    if is_round or rounded:
        mask = Image.new("L", (cs, cs), 0)
        md = ImageDraw.Draw(mask)
        if is_round:
            md.ellipse([0, 0, cs - 1, cs - 1], fill=255)
        else:
            md.rounded_rectangle([0, 0, cs - 1, cs - 1], radius=int(cs * 0.22), fill=255)
        out = Image.new("RGBA", (cs, cs), (0, 0, 0, 0))
        out.paste(bg, (0, 0), mask)
        bg = out

    return bg.resize((size, size), Image.Resampling.LANCZOS)


def main():
    root = r"c:\Users\sulat\Desktop\projects\flutter_workspace\tools_app"
    res = os.path.join(root, "android", "app", "src", "main", "res")

    tile = load_seamless_tile()

    # 1. In-app logo (crisp 512x512 seamless square badge clipped cleanly in Flutter)
    assets_dir = os.path.join(root, "assets", "images")
    os.makedirs(assets_dir, exist_ok=True)
    make_square_badge(tile, 512, rounded=False, is_round=False).save(
        os.path.join(assets_dir, "modemint_logo.png"), "PNG"
    )

    # 2. Android adaptive foreground (seamless #060C1A canvas matching ic_launcher_background)
    fg_dir = os.path.join(res, "drawable-nodpi")
    os.makedirs(fg_dir, exist_ok=True)
    make_adaptive_foreground(tile, 432, 0.68).save(
        os.path.join(fg_dir, "modemint_logo_fg.png"), "PNG"
    )

    # 3. Legacy mipmap densities + root launcher/store icons
    densities = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    for folder, size in densities.items():
        folder_path = os.path.join(res, folder)
        os.makedirs(folder_path, exist_ok=True)
        make_square_badge(tile, size, rounded=True, is_round=False).save(
            os.path.join(folder_path, "ic_launcher.png"), "PNG"
        )
        make_square_badge(tile, size, rounded=False, is_round=True).save(
            os.path.join(folder_path, "ic_launcher_round.png"), "PNG"
        )

    make_square_badge(tile, 512, rounded=True, is_round=False).save(
        os.path.join(root, "app_icon_512.png"), "PNG"
    )
    make_square_badge(tile, 512, rounded=True, is_round=False).save(
        os.path.join(root, "launcher_icon.png"), "PNG"
    )
    print("Generated seamless edge-to-edge ModeMint icons.")


if __name__ == "__main__":
    main()
