from pathlib import Path
import math

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
SIZE = 1024

LIGHT = {
    'canvas': '#FAF8F2',
    'surface': '#FFFDF8',
    'ink': '#2B2A26',
    'muted': '#6F6A60',
    'accent': '#D97757',
    'accent_soft': '#F6D9CC',
    'track': '#2B2A26',
    'peach': '#F3D9C9',
    'sand': '#EDE4D3',
    'mist': '#DCE6E4',
    'lilac': '#E3D9E8',
    'sage': '#D7E0D2',
}
DARK = {
    'canvas': '#1F1D1A',
    'surface': '#2A2723',
    'ink': '#F4EFE6',
    'muted': '#B9B2A6',
    'accent': '#E08A6A',
    'accent_soft': '#4A3128',
    'track': '#F4EFE6',
    'peach': '#3A2E28',
    'sand': '#3A332B',
    'mist': '#2E3A3A',
    'lilac': '#3A3340',
    'sage': '#2F3A31',
}


def rgb(value: str) -> tuple[int, int, int]:
    value = value.lstrip('#')
    return tuple(int(value[i : i + 2], 16) for i in (0, 2, 4))


def blend(a: str, b: str, amount: float) -> tuple[int, int, int]:
    ca, cb = rgb(a), rgb(b)
    amount = max(0, min(1, amount))
    return tuple(round(x + (y - x) * amount) for x, y in zip(ca, cb))


def monet_background(width: int, height: int, dark: bool = False) -> Image.Image:
    palette = DARK if dark else LIGHT
    background = Image.new('RGBA', (width, height), (*rgb(palette['canvas']), 255))
    fog = Image.new('RGBA', (width, height), (0, 0, 0, 0))
    draw = ImageDraw.Draw(fog)
    glows = [
        (0.12, 0.18, 0.63, palette['peach']),
        (0.89, 0.22, 0.68, palette['sand']),
        (0.27, 0.83, 0.66, palette['mist']),
        (0.86, 0.79, 0.62, palette['lilac']),
        (0.53, 0.48, 0.56, palette['sage']),
    ]
    for x, y, extent, color in glows:
        cx, cy = x * width, y * height
        radius = extent * max(width, height)
        draw.ellipse(
            (cx - radius, cy - radius, cx + radius, cy + radius),
            fill=(*rgb(color), 80 if dark else 72),
        )
    fog = fog.filter(ImageFilter.GaussianBlur(max(18, round(max(width, height) * 0.14))))
    background.alpha_composite(fog)
    return background


def draw_arc(draw: ImageDraw.ImageDraw, center: tuple[float, float], radius: float,
             start: float, end: float, width: int, color: tuple[int, int, int, int]) -> None:
    points = []
    steps = max(24, round(abs(end - start) * radius / 8))
    for step in range(steps + 1):
        angle = start + (end - start) * step / steps
        points.append((center[0] + math.cos(angle) * radius,
                       center[1] + math.sin(angle) * radius))
    draw.line(points, fill=color, width=max(1, width), joint='curve')
    half = width / 2
    for point in (points[0], points[-1]):
        draw.ellipse((point[0] - half, point[1] - half,
                      point[0] + half, point[1] + half), fill=color)


def glass_orb(diameter: int, dark: bool = False) -> Image.Image:
    palette = DARK if dark else LIGHT
    result = Image.new('RGBA', (diameter, diameter), (0, 0, 0, 0))
    pixels = result.load()
    cx, cy = diameter * 0.34, diameter * 0.30
    reach = diameter * 0.93
    stops = [
        (0.0, palette['surface'], 252),
        (0.44, palette['surface'], 235),
        (0.76, palette['mist'], 208),
        (1.0, palette['accent_soft'], 220),
    ]
    for y in range(diameter):
        for x in range(diameter):
            dx, dy = x - cx, y - cy
            distance = min(1.0, math.sqrt(dx * dx + dy * dy) / reach)
            for index in range(1, len(stops)):
                if distance <= stops[index][0]:
                    left, right = stops[index - 1], stops[index]
                    t = (distance - left[0]) / (right[0] - left[0])
                    color = blend(left[1], right[1], t)
                    alpha = round(left[2] + (right[2] - left[2]) * t)
                    break
            else:
                color, alpha = rgb(stops[-1][1]), stops[-1][2]
            pixels[x, y] = (*color, alpha)
    mask = Image.new('L', (diameter, diameter), 0)
    ImageDraw.Draw(mask).ellipse((1, 1, diameter - 2, diameter - 2), fill=255)
    result.putalpha(ImageChops_multiply(result.getchannel('A'), mask))
    return result


def ImageChops_multiply(a: Image.Image, b: Image.Image) -> Image.Image:
    from PIL import ImageChops
    return ImageChops.multiply(a, b)


def feature_layer(scale: float = 1.0, dark: bool = False) -> Image.Image:
    palette = DARK if dark else LIGHT
    layer = Image.new('RGBA', (SIZE, SIZE), (0, 0, 0, 0))
    center = (SIZE / 2, SIZE / 2)
    draw = ImageDraw.Draw(layer)
    ring_radius = 354 * scale
    track = (*rgb(palette['track']), 38 if dark else 34)
    draw.ellipse((center[0] - ring_radius, center[1] - ring_radius,
                  center[0] + ring_radius, center[1] + ring_radius),
                 outline=track, width=max(2, round(11 * scale)))

    # The progress trace is the icon's orbit; the icon has no clock ticks or
    # digits so the hourglass remains the only interior symbol.
    draw_arc(draw, center, ring_radius, -math.pi / 2,
             -math.pi / 2 + math.tau * 0.77,
             max(2, round(14 * scale)), (*rgb(palette['accent']), 238))
    endpoint_angle = -math.pi / 2 + math.tau * 0.77
    endpoint = (center[0] + math.cos(endpoint_angle) * ring_radius,
                center[1] + math.sin(endpoint_angle) * ring_radius)
    glow = Image.new('RGBA', (SIZE, SIZE), (0, 0, 0, 0))
    glow_draw = ImageDraw.Draw(glow)
    glow_r = 32 * scale
    glow_draw.ellipse((endpoint[0] - glow_r, endpoint[1] - glow_r,
                       endpoint[0] + glow_r, endpoint[1] + glow_r),
                      fill=(*rgb(palette['accent']), 56))
    glow = glow.filter(ImageFilter.GaussianBlur(max(1, round(14 * scale))))
    layer.alpha_composite(glow)
    draw = ImageDraw.Draw(layer)
    dot_r = 15 * scale
    draw.ellipse((endpoint[0] - dot_r, endpoint[1] - dot_r,
                  endpoint[0] + dot_r, endpoint[1] + dot_r),
                 fill=(*rgb(palette['accent']), 255))
    orb_diameter = round(478 * scale)
    orb = glass_orb(orb_diameter, dark)
    orb_left = round(center[0] - orb_diameter / 2)
    orb_top = round(center[1] - orb_diameter / 2)
    layer.alpha_composite(orb, (orb_left, orb_top))

    # Soft glass edge and a narrow upper-left reflection.
    draw = ImageDraw.Draw(layer)
    orb_box = (orb_left, orb_top, orb_left + orb_diameter, orb_top + orb_diameter)
    draw.ellipse(orb_box, outline=(*rgb('#FFFFFF' if not dark else '#F4EFE6'),
                                   142 if not dark else 40),
                 width=max(1, round(3 * scale)))
    highlight = Image.new('RGBA', (SIZE, SIZE), (0, 0, 0, 0))
    hdraw = ImageDraw.Draw(highlight)
    hdraw.arc((orb_left + 26 * scale, orb_top + 20 * scale,
               orb_left + orb_diameter * .75, orb_top + orb_diameter * .60),
              198, 294, fill=(*rgb('#FFFFFF' if not dark else '#F4EFE6'),
                             146 if not dark else 50),
              width=max(1, round(5 * scale)))
    highlight = highlight.filter(ImageFilter.GaussianBlur(max(1, round(3 * scale))))
    layer.alpha_composite(highlight)

    # A sandglass silhouette lives inside the sphere; its sand stays quiet at
    # launcher scale and becomes a discoverable detail when viewed larger.
    draw = ImageDraw.Draw(layer)
    cx, cy = center
    hw, hh, neck = 72 * scale, 103 * scale, 13 * scale
    outline = (*rgb(palette['accent']), 126 if not dark else 145)
    shape = [
        (cx - hw, cy - hh), (cx + hw, cy - hh),
        (cx + neck, cy - 8 * scale), (cx - neck, cy + 8 * scale),
        (cx + hw, cy + hh), (cx - hw, cy + hh),
        (cx - neck, cy + 8 * scale), (cx + neck, cy - 8 * scale),
    ]
    draw.line(shape + [shape[0]], fill=outline, width=max(1, round(5 * scale)), joint='curve')
    sand = (*rgb(palette['sand']), 165 if not dark else 126)
    draw.polygon([
        (cx, cy + 7 * scale),
        (cx - hw * .78, cy + hh * .72),
        (cx + hw * .78, cy + hh * .72),
    ], fill=sand)
    draw.ellipse((cx - 4 * scale, cy - 2 * scale,
                  cx + 4 * scale, cy + 6 * scale), fill=sand)

    dust = (*rgb(palette['ink']), 44 if not dark else 62)
    for dx, dy, radius in [(-0.33, -0.15, 5), (0.31, -0.27, 4),
                           (0.34, 0.18, 5), (-0.28, 0.32, 4)]:
        x, y = cx + dx * orb_diameter, cy + dy * orb_diameter
        r = radius * scale
        draw.ellipse((x - r, y - r, x + r, y + r), fill=dust)
    return layer


def icon(scale: float = 1.0, dark: bool = False) -> Image.Image:
    background = monet_background(SIZE, SIZE, dark)
    background.alpha_composite(feature_layer(scale, dark))
    return background.convert('RGB')


def save(image: Image.Image, filename: Path, size: int) -> None:
    filename.parent.mkdir(parents=True, exist_ok=True)
    image.resize((size, size), Image.Resampling.LANCZOS).save(
        filename, format='PNG', optimize=True
    )


def launch_image(width: int, height: int, dark: bool = False) -> Image.Image:
    palette = DARK if dark else LIGHT
    background = Image.new('RGBA', (width, height), (*rgb(palette['canvas']), 255))
    # Keep the launch canvas flat at the edges so it meets the native window
    # background without a visible rectangle.
    mark = feature_layer(.65, dark).resize((round(min(width, height) * .86),) * 2,
                                           Image.Resampling.LANCZOS)
    background.alpha_composite(mark, ((width - mark.width) // 2,
                                      (height - mark.height) // 2))
    return background


if __name__ == '__main__':
    normal = icon(1.0)
    maskable = icon(.82)
    foreground = feature_layer(.82)
    background = monet_background(SIZE, SIZE)

    android = ROOT / 'android/app/src/main/res'
    for density, size in [
        ('mdpi', 48), ('hdpi', 72), ('xhdpi', 96),
        ('xxhdpi', 144), ('xxxhdpi', 192),
    ]:
        save(maskable, android / f'mipmap-{density}/ic_launcher.png', size)
        launch_mark = feature_layer(.65).resize((int(size * 1.8),) * 2,
                                                 Image.Resampling.LANCZOS)
        save(launch_mark, android / f'mipmap-{density}/lumen_launch_mark.png',
             int(size * 1.8))
    save(foreground, android / 'drawable-nodpi/lumen_icon_foreground.png', SIZE)
    save(background, android / 'drawable-nodpi/lumen_icon_background.png', SIZE)

    app_icons = ROOT / 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
    for file in app_icons.glob('Icon-*.png'):
        with Image.open(file) as original:
            output_size = original.width
        save(normal, file, output_size)

    launch_set = ROOT / 'ios/Runner/Assets.xcassets/LaunchImage.imageset'
    for filename, width, height in [
        ('LaunchImage.png', 168, 185),
        ('LaunchImage@2x.png', 336, 370),
        ('LaunchImage@3x.png', 504, 555),
    ]:
        launch_image(width, height).save(launch_set / filename, format='PNG', optimize=True)

    save(normal, ROOT / 'web/favicon.png', 64)
    for size in (192, 512):
        save(normal, ROOT / f'web/icons/Icon-{size}.png', size)
        save(maskable, ROOT / f'web/icons/Icon-maskable-{size}.png', size)
