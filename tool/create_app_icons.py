from pathlib import Path
import math

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SIZE = 1024


def dial_icon(scale: float) -> Image.Image:
    icon = Image.new('RGB', (SIZE, SIZE))
    pixels = icon.load()
    upper, lower = (13, 22, 43), (39, 35, 75)
    for y in range(SIZE):
        for x in range(SIZE):
            diffusion = 0.34 * max(0, 1 - math.hypot((x - 740) / 850, (y - 600) / 950))
            level = min(1, 0.61 * y / SIZE + diffusion)
            pixels[x, y] = tuple(round(a + (b - a) * level) for a, b in zip(upper, lower))
    draw = ImageDraw.Draw(icon)
    center, rim = 512, 300 * scale
    def point(start: float, angle: float) -> tuple[float, float]:
        return center + math.cos(angle) * start, center + math.sin(angle) * start
    for tick in range(60):
        angle = math.tau * tick / 60 - math.pi / 2
        bold = tick % 5 == 0
        color = '#d9dcff' if bold else '#777eaf'
        draw.line([point(rim, angle), point(rim - (26 if bold else 15) * scale, angle)],
                  fill=color, width=round((7 if bold else 3) * scale))
    r = 215 * scale
    ring = (center - r, center - r, center + r, center + r)
    draw.arc(ring, 0, 360, fill='#424d78', width=round(22 * scale))
    draw.arc(ring, -90, 166, fill='#ffbcac', width=round(25 * scale))
    end = point(r - 12 * scale, math.radians(166))
    rr = 15 * scale
    draw.ellipse((end[0] - rr, end[1] - rr, end[0] + rr, end[1] + rr), fill='#ffe3d9')
    size = 134 * scale
    draw.line([(center, center - size), (center, center), (center + size * .62, center + size * .2)], fill='#eeeaff', width=round(23 * scale), joint='curve')
    rr = 14 * scale
    draw.ellipse((center - rr, center - rr, center + rr, center + rr), fill='#ffbcac')
    return icon


def save(image: Image.Image, filename: Path, size: int) -> None:
    image.resize((size, size), Image.Resampling.LANCZOS).save(filename, optimize=True)


if __name__ == '__main__':
    normal, maskable = dial_icon(1.10), dial_icon(0.88)
    android = ROOT / 'android/app/src/main/res'
    for density, size in [('mdpi', 48), ('hdpi', 72), ('xhdpi', 96), ('xxhdpi', 144), ('xxxhdpi', 192)]:
        save(maskable, android / f'mipmap-{density}/ic_launcher.png', size)
    for file in (ROOT / 'ios/Runner/Assets.xcassets/AppIcon.appiconset').glob('Icon-*.png'):
        with Image.open(file) as original:
            size = original.width
        save(normal, file, size)
    save(normal, ROOT / 'web/favicon.png', 64)
    for size in (192, 512):
        save(normal, ROOT / f'web/icons/Icon-{size}.png', size)
        save(maskable, ROOT / f'web/icons/Icon-maskable-{size}.png', size)
