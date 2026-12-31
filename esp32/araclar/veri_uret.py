#!/usr/bin/env python3
"""Orijinal oyundan çekilen resimleri (tests/esp32_resim.gd) ESP32'nin okuyacağı tek dosyaya paketler.
Kullanım: veri_uret.py <resim klasörü>          ->  firmware/veri.bin ve main/Source/veri.h
          veri_uret.py <resim klasörü> kucuk   ->  tactility/veri.bin (Tactility'nin yanına sığan yarı boy resimler)"""
import math, os, struct, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont

KOK = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OYUN = os.path.join(KOK, "..")
R = sys.argv[1]
KUCUK = "kucuk" in sys.argv[2:]
DOKU = 64 if KUCUK else 128
adlar, parcalar, boylar = [], [], []

def ekle(ad, veri, w, h):
    adlar.append(ad); parcalar.append(bytes(veri)); boylar.append((w, h))

def ac(ad): return Image.open(os.path.join(R, ad + ".png")).convert("RGBA")

def kucult(im, w, h):
    """Saydam kenarları karartmadan küçültür"""
    a = np.asarray(im, np.float32) / 255
    a = a.copy(); a[..., :3] *= a[..., 3:]
    kanal = [np.asarray(Image.fromarray(a[..., i], "F").resize((w, h), Image.LANCZOS if w < im.width else Image.BICUBIC)) for i in range(4)]
    alfa = np.clip(kanal[3], 0, 1)
    rgb = np.stack(kanal[:3], -1) / np.maximum(alfa, 1e-3)[..., None]
    return np.clip(rgb, 0, 1), alfa

def palet_yap(rgbler, n=255):
    px = np.concatenate([r.reshape(-1, 3) for r in rgbler])
    px = (np.clip(px, 0, 1) * 255).astype(np.uint8)
    if len(px) > 400000: px = px[np.random.default_rng(1).choice(len(px), 400000, False)]
    k = int(math.sqrt(len(px)))
    im = Image.fromarray(px[:k * k].reshape(k, k, 3))
    q = im.quantize(n, Image.MEDIANCUT, kmeans=3)
    p = np.array(q.getpalette()[:n * 3], np.uint8).reshape(-1, 3)
    return np.concatenate([p, np.zeros((n - len(p), 3), np.uint8)])

def esle(rgb, palet, titrek=False):
    im = Image.fromarray((np.clip(rgb, 0, 1) * 255 + .5).astype(np.uint8))
    pi = Image.new("P", (1, 1)); pi.putpalette(palet.reshape(-1).tolist() + palet[-1].tolist() * (256 - len(palet)))
    return np.minimum(np.asarray(im.quantize(palette=pi, dither=Image.FLOYDSTEINBERG if titrek else Image.NONE)), len(palet) - 1).astype(np.uint8)

def palet_ekle(ad, palet, bos=True):
    p = np.concatenate([np.zeros((1, 3), np.uint8), palet]) if bos else palet
    p = np.concatenate([p, np.zeros((256 - len(p), 3), np.uint8)])
    ekle(ad, p.tobytes(), 256, 1)

# ---- Haritaların duvar ve zeminleri: kare, her biri yarı boylarıyla birlikte (uzakta titremesin) ----
def boylari(rgb, enk=8):
    out = [rgb]
    while out[-1].shape[0] > enk:
        a = out[-1]; out.append((a[0::2, 0::2] + a[1::2, 0::2] + a[0::2, 1::2] + a[1::2, 1::2]) / 4)
    return out

def duvar(ad, kutu=None, boy=DOKU, parlak=1.0):
    im = ac(ad)
    if kutu: im = im.crop(kutu)
    zemin = Image.new("RGBA", im.size, (22, 20, 20, 255)); zemin.alpha_composite(im)
    return np.asarray(zemin.convert("RGB").resize((boy, boy), Image.LANCZOS), np.float32) / 255 * parlak

DUVARLAR = ["A_ALT", "A_UST", "A_KAPI", "B_ALT", "B_UST", "SIGINAK", "KAPI", "SANDIK", "KONTEYNER", "KUM"]
for m in range(3):
    t = {}
    sol = (9, 0, 249, 256)  # 3 metrelik bölme, 3.2 metrelik karenin ortası
    t["A_ALT"] = duvar(f"duvar_{m}_0_0", sol); t["A_UST"] = duvar(f"duvar_{m}_0_1", sol, parlak=.93); t["A_KAPI"] = duvar(f"duvar_{m}_0_2", sol)
    t["B_ALT"] = duvar(f"duvar_{m}_1_0", sol); t["B_UST"] = duvar(f"duvar_{m}_1_1", sol, parlak=.9)
    t["SIGINAK"] = duvar(f"siginak_{m}"); t["KAPI"] = duvar(f"kapi_{m}"); t["SANDIK"] = duvar(f"sandik_{m}", boy=DOKU // 2); t["KONTEYNER"] = duvar(f"konteyner_{m}")
    kum = ac("n_sandbags"); t["KUM"] = duvar("n_sandbags", kum.getbbox())
    if m == 2: t["KUM"][:DOKU // 5] = t["KUM"][:DOKU // 5] * .2 + np.array([.90, .94, 1.0]) * .8
    cim = np.asarray(ac(f"zemin_{m}_{0 if m == 0 else 2}").convert("RGB").resize((DOKU, DOKU), Image.LANCZOS), np.float32) / 255
    if m == 0:
        toprak = np.asarray(ac("zemin_0_2").convert("RGB").resize((DOKU, DOKU), Image.LANCZOS), np.float32) / 255
        y, x = np.mgrid[0:DOKU, 0:DOKU] * 2 * math.pi / DOKU  # tekrar eden toprak lekeleri
        leke = np.clip((np.sin(x + 1) * np.cos(y) + .5 * np.sin(2 * x - y) + .35 * np.cos(3 * y + x) - .55) * 2, 0, .8)[..., None]
        cim = cim * (1 - leke) + toprak * leke * .85
    if m == 1: cim = cim * .45 + np.array([.90, .70, .44]) * .55
    if m == 2: cim = cim.mean(-1, keepdims=True) * .22 + np.array([.90, .94, 1.0]) * .78
    yol = np.asarray(ac(f"zemin_{m}_1").convert("RGB").resize((DOKU, DOKU), Image.LANCZOS), np.float32) / 255
    yol = np.clip(yol * 1.35 * np.array([(1, 1, 1), (1.3, 1.1, .85), (1.5, 1.55, 1.62)][m]), 0, 1)
    t["CIM"], t["YOL"] = cim, yol
    palet = palet_yap(list(t.values()))
    palet_ekle(f"P_HARITA{m}", palet)
    for ad in DUVARLAR + ["CIM", "YOL"]:
        b = b""
        for k in boylari(t[ad]):
            q = esle(k, palet) + 1
            b += (q if ad in ("CIM", "YOL") else q.T).astype(np.uint8).tobytes()  # duvarlar sütun sütun, zemin satır satır
        ekle(f"D{m}_{ad}", b, t[ad].shape[0], t[ad].shape[0])

# ---- Asker, patlama, ağaç...: ortak paletli, saydam (0) resimler; sütun sütun saklanır ----
resimler = []
BOY = {"ASK": .5, "BEN": .625, "YER": .5, "MAN": .5, "AGA": .6, "ARA": .6} if KUCUK else {}
def resim(ad, im, w, h, parlak=1.0):
    if ad[:3] in ("ASK", "BEN", "YER"): # çekimde güneş teni beyaza patlatıyor: ten rengine döndür
        q = np.asarray(im, np.float32).copy(); ak = (q[..., :3].min(-1) > 200) & (q[..., 3] > 0)
        q[ak, :3] = np.array([242, 194, 153]) / parlak; im = Image.fromarray(q.astype(np.uint8))
    k = BOY.get(ad[:3], 1)
    rgb, alfa = kucult(im, max(1, round(w * k)), max(1, round(h * k)))
    resimler.append((ad, np.clip(rgb * np.minimum(parlak, 1 / np.maximum(rgb.max(-1, keepdims=True), 1e-3)), 0, 1), alfa))
for t in range(2):
    for k in range(5):
        for y in range(8): resim(f"ASKER_{t}_{k}_{y}", ac(f"asker_{t}_{k}_{y}"), 76, 108, 1.25 if t == 0 else 1.0)
for t in range(2):
    for k in range(5): resim(f"BEN_{t}_{k}", ac(f"ben_{t}_{k}"), 112, 160, 1.25 if t == 0 else 1.0)
for t in range(2):
    im = ac(f"yerde_{t}"); im = im.crop(im.getbbox()); resim(f"YERDE_{t}", im, 96, 96 * im.height // im.width, 1.2)
for i in range(8): resim(f"MANTAR_{i}", ac(f"mantar_{i if i else 1}").crop((40, 20, 280, 320)), 96, 120)
for i, (ad, boy) in enumerate([("tree", 128), ("palm", 112), ("snowpine", 128)]):
    im = ac("n_" + ad); im = im.crop(im.getbbox()); resim(f"AGAC_{i}", im, boy * im.width // im.height, boy, 1.2)
for i, ad in enumerate(["humvee", "truck", "tank"]):
    im = ac("n_" + ad); im = im.crop(im.getbbox()); resim(f"ARAC_{i}", im, 128, 128 * im.height // im.width, 1.4)
im = ac("bomba"); im = im.crop(im.getbbox()); resim("BOMBA", im, 40, 40 * im.height // im.width)
for i, ad in enumerate(["small", "medium", "big"]):
    im = ac("ikon_" + ad); im = im.crop(im.getbbox()); resim(f"IKON_{i}", im, 40, 40 * im.height // im.width, 1.25)
im = Image.open(os.path.join(OYUN, "assets/ui/logo.png")).convert("RGBA"); im = im.crop(im.getbbox())
resim("LOGO", im, 134, 134 * im.height // im.width)
palet = palet_yap([r[a > .5] for _, r, a in resimler] + [r[a > .5] for ad, r, a in resimler if ad[:4] in ("MANT", "LOGO", "IKON")] * 3)
palet_ekle("P_RESIM", palet)
for ad, r, a in resimler:
    q = np.where(a > .5, esle(r, palet) + 1, 0).astype(np.uint8)
    ekle(ad, q.T.tobytes(), q.shape[1], q.shape[0])

# ---- Gökyüzü: 360 derecelik şerit, ekranla aynı incelikte ----
GW, GH, ODAK = (480, 66, 160 * .5 / .62) if KUCUK else (1620, 132, 320 * .5 / .62)
for m in range(4):
    dilim = [np.asarray(ac(f"gok_{m}_{i:02d}").convert("RGB"), np.float32) / 255 for i in range(24)]
    out = np.zeros((GH, GW, 3), np.float32)
    az = (np.arange(GW) + .5) / GW * 2 * math.pi
    n = np.round(az / (math.pi / 12)).astype(int)
    fark = az - n * math.pi / 12
    tan30 = math.tan(math.radians(30)); e18 = math.radians(18)
    for y in range(GH):
        yuk = (GH - 1 - y) / ODAK
        z, x = np.cos(fark), np.sin(fark)
        ileri = z * math.cos(e18) + yuk * math.sin(e18); yukari = yuk * math.cos(e18) - z * math.sin(e18)
        px = 71.5 + x / ileri / tan30 * 240; py = 239.5 - yukari / ileri / tan30 * 240
        for s in range(24):
            sec = (n % 24) == s
            if not sec.any(): continue
            a, b = np.clip(py[sec], 0, 478.9), np.clip(px[sec], 0, 142.9)
            i, j = a.astype(int), b.astype(int); fa, fb = (a - i)[:, None], (b - j)[:, None]; d = dilim[s]
            out[y, sec] = (d[i, j] * (1 - fa) + d[i + 1, j] * fa) * (1 - fb) + (d[i, j + 1] * (1 - fa) + d[i + 1, j + 1] * fa) * fb
    palet = palet_yap([out]); palet_ekle(f"P_GOK{m}", palet)
    ekle(f"GOK_{m}", (esle(out, palet, True) + 1).astype(np.uint8).tobytes(), GW, GH)
KW, KH = (240, 180) if KUCUK else (320, 240)
im = Image.open(os.path.join(R, "kapak.jpg")).convert("RGB"); g = im.height * 4 // 3
im = im.crop((im.width - g - 60, 0, im.width - 60, im.height)).resize((KW, KH), Image.LANCZOS)
a = np.asarray(im, np.float32) / 255; palet = palet_yap([a]); palet_ekle("P_KAPAK", palet)
ekle("KAPAK", (esle(a, palet, True) + 1).astype(np.uint8).tobytes(), KW, KH)

# ---- Yazı: oyunun kendi yazı tipi. Nokta başına 4 bit: 0 boş, 1-3 siyah kenar, 4-15 siyahtan renge ----
HARF = "ABCÇDEFGĞHIİJKLMNOÖPQRSŞTUÜVWXYZ0123456789 .,:;!?+-/$'<>()%#_=abcçdefgğhıijklmnoöpqrsştuüvwxyz"
for s, em in enumerate([12, 19, 28, 38, 48]):
    f = ImageFont.truetype(os.path.join(OYUN, "assets/fonts/FiraSansCondensed-ExtraBold.ttf"), em)
    kenar = 1 if s < 2 else 2
    ust = f.getbbox("H")[1]
    tablo, piksel = b"", b""
    for h in HARF if s < 3 or not KUCUK else "0123456789" + ("DURAKLI" if s == 3 else ""):
        w = max(1, int(f.getlength(h) + .5)); W, H = w + 2 * kenar + 2, em + 2 * kenar + 4
        def ciz(k):
            im = Image.new("L", (W, H)); ImageDraw.Draw(im).text((kenar + 1, kenar + 4 - ust + em // 5), h, 255, f, stroke_width=k); return np.asarray(im, np.float32) / 255
        ic, dis = ciz(0), ciz(kenar)
        d = np.where(ic > .06, 4 + np.round(ic * 11), np.round(dis * 3)).astype(np.uint8)
        d = d.T.reshape(-1); d = np.append(d, np.uint8(0)) if len(d) & 1 else d  # sütun sütun
        tablo += struct.pack("<HBBI", ord(h), W, w, len(piksel)); piksel += (d[0::2] | d[1::2] << 4).tobytes()
    ekle(f"YAZI_{s + 1}", struct.pack("<HBB", len(tablo) // 8, em + 2 * kenar + 4, kenar + 4 + em // 5) + tablo + piksel, em, kenar)

# ---- Dosya ----
bas = 8 + 8 * len(adlar); yer = bas; tablo = b""
for p, (w, h) in zip(parcalar, boylar):
    yer = (yer + 3) & ~3; tablo += struct.pack("<IHH", yer, w, h); yer += len(p)
govde = bytearray(b"NSV1" + struct.pack("<I", len(adlar)) + tablo)
for p in parcalar: govde += b"\0" * (-len(govde) % 4) + p
open(os.path.join(KOK, "tactility/veri.bin" if KUCUK else "firmware/veri.bin"), "wb").write(govde)
with open(os.path.join(KOK, "main/Source/veri.h"), "w", encoding="utf-8") as f:
    f.write("// araclar/veri_uret.py üretir: veri.bin içindeki resimlerin sırası\n#pragma once\nenum {\n")
    for i in range(0, len(adlar), 8): f.write("    " + ", ".join("R_" + a for a in adlar[i:i + 8]) + ",\n")
    f.write("    R_COUNT\n};\n")
print("veri.bin", len(govde), "bayt,", len(adlar), "parça")
