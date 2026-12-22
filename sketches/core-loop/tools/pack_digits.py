"""The crew numbers' stencil: ten digits in a row, 0 to 9, white on black, with the bridges a stencil needs."""
import os

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
FONT = os.path.join(HERE, "..", "assets", "fonts", "ArchivoBlack-Regular.ttf")
OUT = os.path.join(HERE, "..", "assets", "textures", "surfaces", "worn_digits.webp")
W, H = 104, 160
sheet = Image.new("L", (W * 10, H), 0)
font = ImageFont.truetype(FONT, 168)
for n in range(10):
    big = Image.new("L", (300, 300), 0)
    ImageDraw.Draw(big).text((60, 30), str(n), fill=255, font=font)
    cut = big.crop(big.getbbox()).resize((W - 22, H - 24), Image.LANCZOS)
    if n in (0, 4, 6, 8, 9):
        ImageDraw.Draw(cut).rectangle((cut.width // 2 - 5, 0, cut.width // 2 + 4, cut.height), fill=0)
    sheet.paste(cut, (W * n + 11, 12))
sheet.save(OUT, lossless=True)
