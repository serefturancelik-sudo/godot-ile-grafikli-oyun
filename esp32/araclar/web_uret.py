#!/usr/bin/env python3
"""Oyunu tarayıcı için derler (clang + wasm-ld gerekir) ve assets/oyun.html.gz dosyasını üretir."""
import base64, gzip, os, subprocess, tempfile
kok = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
with tempfile.TemporaryDirectory() as d:
    wasm = os.path.join(d, "oyun.wasm")
    subprocess.check_call(["clang", "--target=wasm32", "-O2", "-ffast-math", "-nostdlib", "-ffreestanding", "-Wall",
                           "-isystem", os.path.join(kok, "web/kutuphane"), "-Wl,--no-entry", "-Wl,--allow-undefined", "-Wl,-z,stack-size=32768",
                           "-Wl,--strip-all", "-o", wasm, os.path.join(kok, "web/web.c")])
    kod = base64.b64encode(open(wasm, "rb").read()).decode()
sayfa = open(os.path.join(kok, "web/sayfa.html"), encoding="utf-8").read().replace("@@WASM@@", kod)
os.makedirs(os.path.join(kok, "assets"), exist_ok=True)
veri = gzip.compress(sayfa.encode(), 9, mtime=0)
open(os.path.join(kok, "assets/oyun.html.gz"), "wb").write(veri)
print("oyun.html.gz", len(veri), "bayt")
