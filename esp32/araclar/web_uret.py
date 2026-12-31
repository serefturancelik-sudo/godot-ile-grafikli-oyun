#!/usr/bin/env python3
"""Oyunu tarayıcı için derler (clang + wasm-ld gerekir) ve assets/oyun.html.gz dosyasını üretir."""
import base64, gzip, os, subprocess, sys, tempfile, zlib
kok = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
kucuk = "tactility" in sys.argv[1:]  # Tactility'nin içindeki sürümün sayfası
hd = kucuk or "hd" in sys.argv[1:]  # hd: tek başına çalışan yazılımın sayfası
yer = "tactility" if kucuk else "firmware"
with tempfile.TemporaryDirectory() as d:
    wasm = os.path.join(d, "oyun.wasm")
    subprocess.check_call(["clang", "--target=wasm32", "-O2", "-ffast-math", "-nostdlib", "-ffreestanding", "-Wall", *(["-DHD=1"] if hd else []), *(["-DHD_KUCUK=1"] if kucuk else []),
                           "-isystem", os.path.join(kok, "web/kutuphane"), "-Wl,--no-entry", "-Wl,--allow-undefined", "-Wl,-z,stack-size=32768",
                           "-Wl,--strip-all", "-o", wasm, os.path.join(kok, "web/web.c")])
    kod = base64.b64encode(open(wasm, "rb").read()).decode()
sayfa = open(os.path.join(kok, "web/sayfa.html"), encoding="utf-8").read().replace("@@WASM@@", kod)
if hd: sayfa = sayfa.replace("@@SURUM@@", "%08x" % zlib.crc32(open(os.path.join(kok, yer + "/veri.bin"), "rb").read()))
hedef = os.path.join(kok, yer + "/oyun-hd.html.gz" if hd else "assets/oyun.html.gz")
os.makedirs(os.path.join(kok, "assets"), exist_ok=True)
veri = gzip.compress(sayfa.encode(), 9, mtime=0)
open(hedef, "wb").write(veri)
print(os.path.basename(hedef), len(veri), "bayt")
