import math
import os
from PIL import Image, ImageDraw, ImageFilter

BG_DARK = (8, 13, 27)       # #080D1B
CYAN = (53, 221, 245)       # #35DDF5
MINT = (69, 230, 176)       # #45E6B0
VIOLET = (167, 139, 250)    # #A78BFA
WHITE = (245, 247, 255)     # #F5F7FF


def _draw_aurora_mark(cs: int, fg: Image.Image):
    """
    Draws the original Azovyn geometric emblem onto RGBA canvas `fg`:
    - Subtle outer hexagon aura
    - Primary Midnight Aurora hexagon shell
    - Stylized geometric 'A' chevron
    - Rising diagonal control connector bar
    - Central glowing control-node dot
    """
    cx = cy = cs / 2.0

    def hex_pts(radius: float):
        pts = []
        for i in range(6):
            angle = math.radians(-90 + i * 60)
            pts.append((cx + radius * math.cos(angle), cy + radius * math.sin(angle)))
        return pts

    # Glow layer
    glow = Image.new("RGBA", (cs, cs), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.polygon(hex_pts(cs * 0.34), outline=(*CYAN, 110), width=max(4, int(cs * 0.042)))
    # Center node glow
    nr_g = cs * 0.11
    gd.ellipse([cx - nr_g, cy + cs * 0.02 - nr_g, cx + nr_g, cy + cs * 0.02 + nr_g], fill=(*MINT, 115))
    # Main 'A' glow
    a_pts = [
        (cx - cs * 0.175, cy + cs * 0.185),
        (cx, cy - cs * 0.195),
        (cx + cs * 0.175, cy + cs * 0.185),
    ]
    gd.line(a_pts, fill=(*CYAN, 120), width=max(5, int(cs * 0.056)), joint="curve")
    gd.line(
        [(cx - cs * 0.185, cy + cs * 0.185), (cx + cs * 0.25, cy - cs * 0.125)],
        fill=(*MINT, 120),
        width=max(4, int(cs * 0.042)),
    )
    glow = glow.filter(ImageFilter.GaussianBlur(cs * 0.032))
    fg.alpha_composite(glow)

    # Sharp foreground strokes with smooth cyan -> mint gradient tint
    layer = Image.new("RGBA", (cs, cs), (0, 0, 0, 0))
    ld = ImageDraw.Draw(layer)

    # Outer soft secondary hex
    ld.polygon(hex_pts(cs * 0.375), outline=(*CYAN, 88), width=max(2, int(cs * 0.015)))
    # Primary hex
    ld.polygon(hex_pts(cs * 0.325), outline=(*CYAN, 250), width=max(3, int(cs * 0.028)))
    # Inner chevron accent
    ld.line(
        [(cx - cs * 0.105, cy + cs * 0.145), (cx, cy - cs * 0.095), (cx + cs * 0.105, cy + cs * 0.145)],
        fill=(*VIOLET, 165),
        width=max(2, int(cs * 0.020)),
        joint="curve",
    )
    # Primary 'A' chevron
    ld.line(a_pts, fill=(*WHITE, 245), width=max(4, int(cs * 0.040)), joint="curve")
    ld.line(a_pts, fill=(*CYAN, 240), width=max(3, int(cs * 0.028)), joint="curve")
    # Diagonal control connector line
    ld.line(
        [(cx - cs * 0.185, cy + cs * 0.185), (cx + cs * 0.25, cy - cs * 0.125)],
        fill=(*MINT, 255),
        width=max(3, int(cs * 0.028)),
    )
    # Central control node dot
    nr = cs * 0.046
    ny = cy + cs * 0.025
    ld.ellipse([cx - nr, ny - nr, cx + nr, ny + nr], fill=(*MINT, 255))
    nr_core = cs * 0.021
    ld.ellipse([cx - nr_core, ny - nr_core, cx + nr_core, ny + nr_core], fill=(*WHITE, 240))

    fg.alpha_composite(layer)


def make_badge_icon(size: int, rounded: bool = True, is_round: bool = False) -> Image.Image:
    scale = 4
    cs = size * scale
    bg = Image.new("RGBA", (cs, cs), (*BG_DARK, 255))

    # Soft Midnight Aurora radial halo behind mark
    halo = Image.new("RGBA", (cs, cs), (0, 0, 0, 0))
    hd = ImageDraw.Draw(halo)
    hr = cs * 0.36
    cx = cy = cs / 2.0
    hd.ellipse([cx - hr, cy - hr, cx + hr, cy + hr], fill=(*CYAN, 36))
    halo = halo.filter(ImageFilter.GaussianBlur(cs * 0.12))
    bg.alpha_composite(halo)

    mark = Image.new("RGBA", (cs, cs), (0, 0, 0, 0))
    _draw_aurora_mark(cs, mark)
    bg.alpha_composite(mark)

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

    # 1. In-app fallback PNG
    assets_dir = os.path.join(root, "assets", "images")
    os.makedirs(assets_dir, exist_ok=True)
    make_badge_icon(512, rounded=False, is_round=False).save(
        os.path.join(assets_dir, "modemint_logo.png"), "PNG"
    )

    # 2. Legacy mipmap densities & root launcher icons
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
        make_badge_icon(size, rounded=True, is_round=False).save(
            os.path.join(folder_path, "ic_launcher.png"), "PNG"
        )
        make_badge_icon(size, rounded=False, is_round=True).save(
            os.path.join(folder_path, "ic_launcher_round.png"), "PNG"
        )

    make_badge_icon(512, rounded=True, is_round=False).save(
        os.path.join(root, "app_icon_512.png"), "PNG"
    )
    make_badge_icon(512, rounded=True, is_round=False).save(
        os.path.join(root, "launcher_icon.png"), "PNG"
    )
    print("Generated original Azovyn Midnight Aurora vector/raster icons.")


if __name__ == "__main__":
    main()
