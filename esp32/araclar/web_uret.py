#!/usr/bin/env python3
"""Oyunu tarayıcı için derler. clang ile wasm-ld ve npm'deki binaryen ile terser gerekir.
C kodu WebAssembly'ye çevrilir; WebAssembly'yi kapatan tarayıcılar için bir de düz JavaScript hali üretilir (daha yavaş).
  web_uret.py            -> assets/oyun.html.gz    (.app sürümü, tek dosya)
  web_uret.py hd         -> firmware/sayfa.bin     (yalnız oyun)
  web_uret.py tactility  -> tactility/sayfa.bin    (sayfa.bin: resimlerin boyu, 3 boy, sonra gzip'li sayfa, wasm, js)"""
import base64, gzip, json, os, re, struct, subprocess, sys, tempfile, zlib
kok = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
kucuk = "tactility" in sys.argv[1:]  # Tactility'nin içindeki sürümün sayfası
hd = kucuk or "hd" in sys.argv[1:]  # hd: tek başına çalışan yazılımın sayfası
yer = "tactility" if kucuk else "firmware"
with tempfile.TemporaryDirectory() as d:
    wasm = os.path.join(d, "oyun.wasm")
    subprocess.check_call(["clang", "--target=wasm32", "-O2", "-ffast-math", "-nostdlib", "-ffreestanding", "-Wall", *(["-DHD=1"] if hd else []), *(["-DHD_KUCUK=1"] if kucuk else []),
                           "-isystem", os.path.join(kok, "web/kutuphane"), "-Wl,--no-entry", "-Wl,--allow-undefined", "-Wl,-z,stack-size=32768",
                           "-Wl,--strip-all", "-o", wasm, os.path.join(kok, "web/web.c")])
    js = os.path.join(d, "oyun.js")
    subprocess.check_call(["wasm2js", "-O2", wasm, "-o", js])
    kod = open(js).read()
    kod = re.sub(r"^import .*$|^export var .*$", "", kod, flags=re.M)
    kod += "\nreturn retasmFunc"
    kod = subprocess.run(["terser", "-c", "-m", "--parse", "bare_returns"], input=kod, capture_output=True, text=True, check=True).stdout
    ikili = open(wasm, "rb").read()
sayfa = open(os.path.join(kok, "web/sayfa.html"), encoding="utf-8").read()
paket = lambda b: gzip.compress(b, 9, mtime=0)
if hd:
    veri = open(os.path.join(kok, yer + "/veri.bin"), "rb").read()
    sayfa = sayfa.replace("@@SURUM@@", "%08x" % zlib.crc32(veri + ikili)).replace("@@BOY@@", str(len(veri))).replace("@@GOMULU@@", "null")
    parca = [paket(sayfa.encode()), paket(ikili), paket(kod.encode())]
    hedef, cikti = yer + "/sayfa.bin", struct.pack("<4I", len(veri), *map(len, parca)) + b"".join(parca)
else:
    b64 = lambda b: base64.b64encode(b).decode()
    sayfa = sayfa.replace("@@SURUM@@", "").replace("@@BOY@@", "0").replace("@@GOMULU@@", json.dumps({"/oyun.wasm": b64(ikili), "/oyun.js": b64(kod.encode())}))
    hedef, cikti = "assets/oyun.html.gz", paket(sayfa.encode())
os.makedirs(os.path.join(kok, "assets"), exist_ok=True)
open(os.path.join(kok, hedef), "wb").write(cikti)
print(hedef, len(cikti), "bayt")
