#!/usr/bin/env python3
"""Wi-Fi ekranının yazı tipini üretir (main/Source/ascii.h): ağ adı ve şifre için küçük harf ve işaretler. Pillow gerekir."""
import os
from PIL import Image, ImageDraw, ImageFont
K = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
f = ImageFont.truetype(K + "/../assets/fonts/FiraSansCondensed-Bold.ttf", 17); H = 20
o = "// araclar/ascii_uret.py üretir. Her harf: 20 satır, en soldaki nokta en üst bit.\n#pragma once\n#include <stdint.h>\nenum { ASCII_H = 20 };\n"
en, satir = [], []
for c in map(chr, range(32, 127)):
    im = Image.new("L", (16, H)); ImageDraw.Draw(im).text((1, 0), c, 255, f)
    en.append(min(16, round(f.getlength(c)) + 1))
    satir.append("{" + ",".join("0x%04X" % sum((im.getpixel((x, y)) > 110) << (15 - x) for x in range(16)) for y in range(H)) + "}")
o += "static const uint8_t ASCII_W[95] = {" + ",".join(map(str, en)) + "};\nstatic const uint16_t ASCII_FONT[95][ASCII_H] = {\n" + ",\n".join(satir) + " };\n"
open(K + "/main/Source/ascii.h", "w", encoding="utf-8").write(o)
