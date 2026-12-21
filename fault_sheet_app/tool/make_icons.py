"""生成“故障快录”应用图标（蓝绿色底 + 白色闪电/表单符号）。"""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'tool' / 'icons'


def make_icon(size: int) -> Image.Image:
    scale = 4
    s = size * scale
    img = Image.new('RGBA', (s, s), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)

    # 圆角方形渐变底。
    radius = int(s * 0.23)
    mask = Image.new('L', (s, s), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, s - 1, s - 1], radius=radius, fill=255)
    gradient = Image.new('RGBA', (s, s))
    gd = ImageDraw.Draw(gradient)
    top, bottom = (18, 158, 131), (9, 92, 82)
    for y in range(s):
        t = y / max(1, s - 1)
        gd.line(
            [(0, y), (s, y)],
            fill=(
                round(top[0] + (bottom[0] - top[0]) * t),
                round(top[1] + (bottom[1] - top[1]) * t),
                round(top[2] + (bottom[2] - top[2]) * t),
                255,
            ),
        )
    img.paste(gradient, (0, 0), mask)

    # 斜向高光。
    glow = Image.new('RGBA', (s, s), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse(
        [int(s * 0.42), int(-s * 0.38), int(s * 1.35), int(s * 0.62)],
        fill=(255, 255, 255, 34),
    )
    glow = glow.filter(ImageFilter.GaussianBlur(s * 0.05))
    img = Image.alpha_composite(img, Image.composite(glow, Image.new('RGBA', (s, s)), mask))
    draw = ImageDraw.Draw(img)

    # 白色闪电（故障/突发）。
    bolt = [
        (0.59, 0.13),
        (0.27, 0.56),
        (0.49, 0.56),
        (0.40, 0.87),
        (0.75, 0.42),
        (0.53, 0.42),
        (0.64, 0.13),
    ]
    pts = [(round(x * s), round(y * s)) for x, y in bolt]
    shadow = [(x + int(s * 0.008), y + int(s * 0.022)) for x, y in pts]
    draw.polygon(shadow, fill=(3, 52, 46, 80))
    draw.polygon(pts, fill=(255, 255, 255, 255))

    return img.resize((size, size), Image.LANCZOS)


def main() -> None:
    densities = {
        'mipmap-mdpi': 48,
        'mipmap-hdpi': 72,
        'mipmap-xhdpi': 96,
        'mipmap-xxhdpi': 144,
        'mipmap-xxxhdpi': 192,
    }
    for folder, size in densities.items():
        dst = OUT / folder
        dst.mkdir(parents=True, exist_ok=True)
        make_icon(size).save(dst / 'ic_launcher.png')
    assets = ROOT / 'assets'
    assets.mkdir(exist_ok=True)
    make_icon(512).save(assets / 'app_icon.png')
    print('icons generated')


if __name__ == '__main__':
    main()
