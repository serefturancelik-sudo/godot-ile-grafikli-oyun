"""Wi-Fi ağlarını yükleme dosyasına ekler; kutu ilk açılışta kaydına alır. Çıkan dosyada şifreler vardır: paylaşma, depoya koyma.

    python3 ag_ekle.py NukleerSavasi_ESP32.bin cikan.bin "Ag adi=sifre" ["Ikinci ag=sifre" ...]
"""
import struct
import sys

data = bytearray(open(sys.argv[1], "rb").read())
nets = [a.split("=", 1) for a in sys.argv[3:]]
assert 0 < len(nets) <= 4 and all(0 < len(n.encode()) < 33 and len(p.encode()) < 65 for n, p in nets)
data[0xF000:0x10000] = (b"NSW1" + b"".join(struct.pack("33s65s", n.encode(), p.encode()) for n, p in nets)).ljust(0x1000, b"\0")
open(sys.argv[2], "wb").write(data)
