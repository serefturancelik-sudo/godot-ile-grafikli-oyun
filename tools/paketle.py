"""Dışa aktarılmış sürümlerden çift tıklanıp kurulan paketleri yapar: Linux için .deb, macOS için .dmg.
dpkg-deb, unzip ve genisoimage gerekir. Çıktı: build/paket"""
import os, plistlib, re, shutil, struct, subprocess, tempfile, uuid, zlib
R = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")); B = R + "/build"; P = B + "/paket"
os.makedirs(P, exist_ok=True)
surum = re.search(r'config/version="([^"]+)"', open(R + "/project.godot", encoding="utf8").read()).group(1)


def yaz(yol, metin, mod=0o644):
    os.makedirs(os.path.dirname(yol), exist_ok=True)
    open(yol, "w", encoding="utf8").write(metin)
    os.chmod(yol, mod)


def deb(mimari, klasor, dosya):
    with tempfile.TemporaryDirectory() as d:
        os.chmod(d, 0o755)
        hedef = d + "/opt/nukleer-savasi"
        shutil.copytree(f"{B}/{klasor}", hedef)
        for f in os.listdir(hedef): os.chmod(f"{hedef}/{f}", 0o755 if f == dosya else 0o644)
        yaz(d + "/usr/bin/nukleer-savasi", f'#!/bin/sh\nexec /opt/nukleer-savasi/{dosya} "$@"\n', 0o755)
        yaz(d + "/usr/share/applications/nukleer-savasi.desktop", "[Desktop Entry]\nType=Application\nName=Nükleer Savaşı\nComment=3B nükleer bomba savaş oyunu\n"
            "Exec=nukleer-savasi\nIcon=nukleer-savasi\nCategories=Game;ActionGame;\nTerminal=false\n")
        ikon = d + "/usr/share/icons/hicolor/256x256/apps/nukleer-savasi.png"; os.makedirs(os.path.dirname(ikon))
        from PIL import Image
        Image.open(R + "/assets/ui/icon.png").convert("RGBA").resize((256, 256), Image.LANCZOS).save(ikon)
        boy = sum(os.path.getsize(os.path.join(k, f)) for k, _, fs in os.walk(d) for f in fs) // 1024
        yaz(d + "/DEBIAN/control", f"Package: nukleer-savasi\nVersion: {surum}\nArchitecture: {mimari}\nMaintainer: Cipil Games <noreply@example.com>\n"
            f"Installed-Size: {boy}\nSection: games\nPriority: optional\nDepends: libc6, libgl1, libx11-6, libxcursor1, libxinerama1, libxext6, libxrandr2, libxi6, libxkbcommon0, libfontconfig1\n"
            "Description: Nükleer Savaşı\n Kırmızı takıma karşı küçük, orta ve büyük bombalarla oynanan 3B savaş oyunu.\n")
        for k, ds, fs in os.walk(d):
            for x in ds: os.chmod(os.path.join(k, x), 0o755)
        subprocess.check_call(["dpkg-deb", "--root-owner-group", "-Zxz", "--build", d, f"{P}/NukleerSavasi_{mimari}.deb"], stdout=subprocess.DEVNULL)


def udzo(iso, cikti):
    """Disk kalıbını macOS'un sıkıştırılmış .dmg biçimine (UDIF, zlib) çevirir."""
    veri = open(iso, "rb").read(); veri += bytes(-len(veri) % 512)
    parca, bloklar, govde = 512 * 512, [], bytearray()
    for i in range(0, len(veri), parca):
        ham = veri[i:i + parca]; z = zlib.compress(ham, 9)
        tur, z = (0x80000005, z) if len(z) < len(ham) else (1, ham)  # 1: olduğu gibi
        bloklar.append(struct.pack(">IIQQQQ", tur, 0, i // 512, len(ham) // 512, len(govde), len(z))); govde += z
    n = len(veri) // 512
    bloklar.append(struct.pack(">IIQQQQ", 0xFFFFFFFF, 0, n, 0, len(govde), 0))
    ozet = lambda b: struct.pack(">III", 2, 32, zlib.crc32(b)) + bytes(124)  # CRC32
    tablo = struct.pack(">4sIQQQII", b"mish", 1, 0, n, 0, parca // 512 + 8, 0) + bytes(24) + ozet(veri) + struct.pack(">I", len(bloklar)) + b"".join(bloklar)
    xml = plistlib.dumps({"resource-fork": {"blkx": [{"Attributes": "0x0050", "CFName": "disk image", "Data": tablo, "ID": "0", "Name": "disk image"}], "plst": []}})
    ana = struct.pack(">III", 2, 32, zlib.crc32(struct.pack(">I", zlib.crc32(veri)))) + bytes(124)
    son = struct.pack(">4sIIIQQQQQII", b"koly", 4, 512, 1, 0, 0, len(govde), 0, 0, 1, 1) + uuid.uuid4().bytes + ozet(bytes(govde)) + struct.pack(">QQ", len(govde), len(xml)) + bytes(120) + ana + struct.pack(">IQ", 1, n) + bytes(12)
    assert len(son) == 512
    open(cikti, "wb").write(bytes(govde) + xml + son)


def dmg():
    with tempfile.TemporaryDirectory() as d:
        # unzip dosya izinlerini korur; çalıştırma izni kaybolursa uygulama açılmaz
        subprocess.check_call(["unzip", "-q", B + "/macos/NukleerSavasi.zip", "-d", d])
        os.symlink("/Applications", d + "/Applications")
        with tempfile.TemporaryDirectory() as t:
            subprocess.check_call(["genisoimage", "-quiet", "-V", "Nukleer Savasi", "-D", "-R", "-apple", "-no-pad", "-o", t + "/d.iso", d], stderr=subprocess.DEVNULL)
            udzo(t + "/d.iso", P + "/NukleerSavasi.dmg")


import sys
if "dmg" not in sys.argv:
    deb("amd64", "linux-x86_64", "NukleerSavasi.x86_64")
    deb("arm64", "linux-arm64", "NukleerSavasi.arm64")
dmg()
for f in sorted(os.listdir(P)): print(f, os.path.getsize(f"{P}/{f}") // 1000000, "MB")
