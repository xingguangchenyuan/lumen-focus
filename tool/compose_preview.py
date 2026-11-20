from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

root = Path(__file__).resolve().parent.parent
source = root / '.dsh-vision-router/artifacts/.runs/.vision-run-handoff/materialized'
canvas = Image.new('RGB', (744, 610), '#11182b')
draw = ImageDraw.Draw(canvas)
font_path = Path('C:/Windows/Fonts/msyh.ttc')
font = ImageFont.truetype(str(font_path), 20) if font_path.exists() else ImageFont.load_default()
for x, filename, label in [
    (30, '79b43265354fcc6a5516.png', '专注'),
    (394, '88da99ca996df2f3e355.png', '任务'),
]:
    image = Image.open(source / filename).convert('RGB')
    image.thumbnail((320, 520), Image.Resampling.LANCZOS)
    draw.rounded_rectangle((x - 5, 47, x + 325, 47 + image.height + 10), radius=25, fill='#303952')
    canvas.paste(image, (x, 52))
    draw.text((x, 14), label, font=font, fill='#e0e2f8')
draw.text((30, 566), '刻光 · Lumen Focus  /  浏览器实景预览', font=font, fill='#a9b4d2')
output = root / 'artifacts/lumen-focus-preview.png'
output.parent.mkdir(parents=True, exist_ok=True)
canvas.save(output)
print(output)
