"""Kutunun gerçek yazılımını sanal ESP32'de, sahte modemlerle dener (root gerekir; unshare -n her denemeye ayrı sanal ağ verir).

    NS_TEST=1 NS_SIM=1 ile derlenmiş 4 MB görüntü (CONFIG_ETH_USE_OPENETH=y):
    unshare -n python3 kutu_sim.py qemu-system-xtensa kutu.bin cikti_klasoru senaryo

uzak* senaryoları mosquitto ister. Modem davranışları: normal, onaysiz (adres teklif eder, onay vermez), sessiz (DHCP'ye hiç cevap vermez), yok (çıt çıkmaz)
"""
import fcntl, http.client, os, re, shutil, socket, struct, subprocess, sys, threading, time

QEMU, IMAGE, OUT, NAME = sys.argv[1:5]
DEV = "ns" + NAME[:8]
KEYS = [["1234567890", "qwertyuiop", "asdfghjkl", "zxcvbnm"], ["1234567890", "QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM"], ["!@#$%^&*()", "-_=+[]{}|\\", ";:'\",.<>", "/?`~"]]
failed = 0


def check(ok, text):
    global failed
    failed += not ok
    print("GECTI" if ok else "KALDI", text, flush=True)
    return ok


ip = socket.inet_aton


class Lan:
    """Linux'taki sanal kart: tablet bu bilgisayardır, modemin DHCP'si buradan konuşur"""
    def __init__(self, address):
        self.tap = os.open("/dev/net/tun", os.O_RDWR)
        fcntl.ioctl(self.tap, 0x400454CA, struct.pack("16sH", DEV.encode(), 0x1002))
        self.address(address)
        self.mode, self.asked, self.seen = "normal", 0, set()
        self.raw = socket.socket(socket.AF_PACKET, socket.SOCK_RAW, socket.htons(3))
        self.raw.bind((DEV, 0))
        self.peer, self.box = None, socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self.box.bind(("127.0.0.1", 0))
        for f in (self.to_box, self.from_box, self.modem):
            threading.Thread(target=f, daemon=True).start()

    def address(self, a):
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        r = lambda v: struct.pack("16sH2s4s8s", DEV.encode(), socket.AF_INET, b"\0\0", ip(v), bytes(8))
        fcntl.ioctl(s, 0x8916, r(a)); fcntl.ioctl(s, 0x891C, r("255.255.255.0"))
        for d in (DEV, "lo"): fcntl.ioctl(s, 0x8914, struct.pack("16sH14s", d.encode(), 0x43, bytes(14)))

    def internet(self):
        """modemin kendisi: 192.168.1.1 adresi, ad sunucusu ve broker.hivemq.com yerine geçen MQTT sunucusu"""
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        for a in ("192.168.1.1",): fcntl.ioctl(s, 0x8916, struct.pack("16sH2s4s8s", (DEV + ":1").encode(), socket.AF_INET, b"\0\0", ip(a), bytes(8)))
        d = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); d.bind(("192.168.1.1", 53)); self.names = 0
        def names():
            while True:
                q, who = d.recvfrom(600); self.names += 1
                d.sendto(q[:2] + b"\x81\x80\0\1\0\1\0\0\0\0" + q[12:] + b"\xc0\x0c\0\1\0\1\0\0\0\x3c\0\4" + ip("192.168.1.1"), who)
        threading.Thread(target=names, daemon=True).start()
        self.relay()

    def relay(self):
        here = os.path.dirname(os.path.abspath(__file__)); self.mqtt_log = f"{OUT}/{NAME}_mqtt.log"
        self.mqtt = subprocess.Popen(["mosquitto", "-c", here + "/mqtt.conf"], stdout=open(self.mqtt_log, "a"), stderr=subprocess.STDOUT)

    def far_code(self, seconds):
        """kutunun MQTT sunucusunda açtığı odanın kodu"""
        end = time.time() + seconds
        while time.time() < end:
            m = re.findall(r"nuksav/1/(\d{6})/k", open(self.mqtt_log).read())
            if m: return m[-1]
            self.chatter(); time.sleep(.3)

    def to_box(self):
        while True:
            f = os.read(self.tap, 2000)
            if self.peer: self.box.sendto(f.ljust(60, b"\0"), self.peer)

    def from_box(self):
        while True:
            f, _ = self.box.recvfrom(2000)
            if len(f) >= 14: os.write(self.tap, f)

    def modem(self):
        mac = bytes.fromhex("020000000001")
        while True:
            f = self.raw.recv(2000)
            if f[12:14] == b"\x08\x06" and f[6] != 2 and f[28:32] != bytes(4): self.seen.add(socket.inet_ntoa(f[28:32]))
            if f[12:14] != b"\x08\0" or f[23] != 17 or f[36:38] != b"\0\x43": continue
            d, options, i = f[42:], {}, 282
            while i < len(f) - 1 and f[i] != 255:
                if f[i] == 0: i += 1; continue
                options[f[i]] = f[i + 2:i + 2 + f[i + 1]]; i += 2 + f[i + 1]
            kind = options.get(53, b"\0")[0]
            self.asked += 1
            if self.mode in ("sessiz", "yok") or kind not in (1, 3) or (kind == 3 and self.mode == "onaysiz"): continue
            o = b"\x63\x82\x53\x63\x35\1" + bytes([2 if kind == 1 else 5]) + b"\x36\4" + ip("192.168.1.1") + b"\x33\4\0\1\x51\x80\1\4\xff\xff\xff\0\3\4" + ip("192.168.1.1") + b"\6\4" + ip("192.168.1.1") + b"\xff"
            b = b"\2\1\6\0" + d[4:8] + bytes(8) + ip("192.168.1.37") + ip("192.168.1.1") + bytes(4) + d[28:44] + bytes(192) + o
            u = struct.pack("!HHHH", 67, 68, len(b) + 8, 0) + b
            h = struct.pack("!BBHHHBBH4s4s", 69, 0, len(u) + 20, 1, 0, 64, 17, 0, ip("192.168.1.1"), b"\xff" * 4)
            s = sum(struct.unpack("!10H", h)); s = (s >> 16) + (s & 0xFFFF)
            self.box.sendto(f[6:12] + mac + b"\x08\0" + h[:10] + struct.pack("!H", ~s & 0xFFFF) + h[12:] + u, self.peer)

    def chatter(self):
        """evdeki başka cihazın olağan ARP yayını"""
        m = bytes.fromhex("020000000020")
        if self.mode != "yok": self.box.sendto((b"\xff" * 6 + m + b"\x08\x06\0\1\x08\0\6\4\0\1" + m + ip("192.168.1.20") + bytes(6) + ip("192.168.1.21")).ljust(60, b"\0"), self.peer)


class Box:
    def __init__(self, lan, image):
        probe = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); probe.bind(("127.0.0.1", 0)); port = probe.getsockname()[1]; probe.close()
        lan.peer, self.lan, self.log, self.rows, self.mark = ("127.0.0.1", port), lan, [], {}, 0
        self.p = subprocess.Popen([QEMU, "-nographic", "-machine", "esp32", "-smp", "2", "-m", "4M", "-drive", f"file={image},if=mtd,format=raw",
            "-global", "driver=timer.esp32.timg,property=wdt_disable,value=true", "-nic", f"socket,model=open_eth,udp=127.0.0.1:{lan.box.getsockname()[1]},localaddr=127.0.0.1:{port}",
            "-serial", "stdio", "-monitor", "none"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        threading.Thread(target=self.read, daemon=True).start()

    def read(self):
        for line in self.p.stdout:
            t = line.decode("utf-8", "replace").strip()
            if t.startswith("KARE "):
                _, y, px = t.split(" ", 2)
                if len(px) == 1280: self.rows[int(y)] = px
            elif t: self.log.append(t)

    def send(self, t): self.p.stdin.write((t + "\n").encode()); self.p.stdin.flush()

    def wait(self, pattern, seconds):
        end = time.time() + seconds
        while time.time() < end:
            for i in range(self.mark, len(self.log)):
                m = re.search(pattern, self.log[i])
                if m: self.mark = i + 1; return m
            self.lan.chatter(); time.sleep(.25)
        return None

    def ready(self): return self.wait("FPS", 20)  # menü çizilmeye başladı

    def tap(self, x, y):
        for _ in range(4):
            self.send(f"T {x} {y}")
            if self.wait("SIM dokundu", 2): break
        time.sleep(.35)

    def type(self, text):
        keys = 0
        for c in text:
            k, r, i = next((k, r, row.index(c)) for k in [keys, 0, 1, 2] for r, row in enumerate(KEYS[k]) if c in row)
            while keys != k: self.tap(97, 220); keys = (keys + 1) % 3
            self.tap(160 - len(KEYS[k][r]) * 16 + i * 32 + 15, 58 + r * 35 + 17)

    def shot(self, name):
        self.rows = {}; self.send("K")
        for _ in range(60):
            if len(self.rows) == 240: break
            time.sleep(.1)
        with open(f"{OUT}/{NAME}_{name}.ppm", "wb") as f:
            f.write(b"P6 320 240 255\n")
            for y in range(240):
                for (c,) in struct.iter_unpack("<H", bytes.fromhex(self.rows.get(y, "0" * 1280))): f.write(bytes([(c >> 11) * 255 // 31, (c >> 5 & 63) * 255 // 63, (c & 31) * 255 // 31]))

    def page(self, address, seconds=8):
        """tabletin kutuyu bulup odaya ulaşması"""
        end = time.time() + seconds
        while time.time() < end:
            try:
                c = http.client.HTTPConnection(address, 80, timeout=3, source_address=None); c.request("GET", "/"); r = c.getresponse(); n = len(r.read())
                if r.status == 200 and n > 1000: return n
            except (OSError, http.client.HTTPException): time.sleep(.3)
        return 0

    def code(self, address):
        """ekrandaki kod satırı yeşil mi (bağlanıyor yazısı beyazdır)"""
        a = (address or "0.0.0.0").split("."); want = f"{int(a[2]) * 256 + int(a[3]):06d}"
        for _ in range(8):
            self.shot("oda"); green = 0
            for y in range(62, 95): green += sum(1 for (c,) in struct.iter_unpack("<H", bytes.fromhex(self.rows.get(y, "0" * 1280))) if (c >> 5 & 63) > 45 and (c >> 11) < 18 and (c & 31) < 18)
            if green > 300: break
        return check(green > 300, f"ekranda KOD yaziyor, {want} olmali ({NAME}_oda.ppm)")

    def crashes(self): return [l for l in self.log if re.search("Guru|abort\\(|assert|Backtrace|rst:0xc|Stack", l)]
    def stop(self): self.p.kill(); self.p.wait()


def pick(box, row, password):
    box.tap(100, 34 + row * 33 + 15); box.type(password); box.tap(276, 220)


def first_run(lan, mode, seconds):
    """ilk açılış: liste, şifre, bağlan, BİRLİKTE, tablet odaya ulaşır"""
    lan.mode = mode
    image = f"{OUT}/{NAME}.bin"
    shutil.copy(IMAGE, image); os.truncate(image, 4 << 20)
    box = Box(lan, image)
    check(box.wait("SIM alici acildi", 15), "ilk acilista Wi-Fi menusu"); time.sleep(1.8); box.shot("liste")
    pick(box, 0, "Dogru_Sifre9"); t = time.time()
    check(box.wait("SIM girdi EvAgi_X1", 8), "yazilan sifreyle modeme girdi")
    m = box.wait(r"SIM adres ([\d.]+)", seconds)
    check(m, f"adres alindi: {m and m[1]} ({time.time() - t:.0f} sn)")
    return box, m and m[1]


def room(box, address):
    time.sleep(1); box.tap(220, 95)
    ok = check(address and box.page(address), "tablet kutunun odasina ulasti")
    return box.code(address) and ok


def finish(box):
    bad = box.crashes(); check(not bad, "cokme yok " + " | ".join(bad[:2])); box.stop()
    open(f"{OUT}/{NAME}.log", "w").write("\n".join(box.log)); print("SONUC", NAME, "HEPSI GECTI" if not failed else f"{failed} KALDI"); os._exit(failed)


lan = Lan("192.168.1.50")
if NAME in ("normal", "onaysiz", "sessiz"):
    box, address = first_run(lan, NAME, 30)
    room(box, address)
elif NAME == "oyun":  # NS_TABLET komutu, kodla odaya giren gerçek istemcidir
    box, address = first_run(lan, "onaysiz", 30); room(box, address); a = address.split("."); flag = f"{OUT}/{NAME}.basla"
    if os.path.exists(flag): os.remove(flag)
    p = subprocess.Popen(os.environ["NS_TABLET"].split() + [f"{int(a[2]) * 256 + int(a[3]):06d}", flag], stdout=subprocess.PIPE, text=True)
    for line in p.stdout:
        print("   ", line.strip(), flush=True)
        if "ODADA" in line: box.shot("dolu"); box.tap(222, 214); time.sleep(3); box.shot("mac")
    check(p.wait() == 0, "web surumu kodla girip kutuyla ayni macta oynadi")
elif NAME.startswith("uzak"):  # uzaktaki oyuncu yalnız MQTT sunucusunu görür; NS_TABLET uzaktan kodla girer
    if NAME != "uzak_sonra": lan.internet()
    box, address = first_run(lan, {"uzak_onaysiz": "onaysiz", "uzak_sessiz": "sessiz"}.get(NAME, "normal"), 30); time.sleep(1); box.tap(220, 95)
    if NAME == "uzak_sonra":  # internet yokken aynı Wi-Fi kodu çalışır, internet gelince uzaktan kod kendiliğinden çıkar
        check(box.page(address), "internet yokken ayni Wi-Fi'den girilir"); box.shot("yok"); lan.internet()
    code = lan.far_code(25); check(code and 65536 <= int(code) < 100000, f"kutu internette oda acti: {code}"); time.sleep(1); box.shot("oda")
    if NAME == "uzak_kopma":
        lan.mqtt.kill(); lan.mqtt.wait(); open(lan.mqtt_log, "w").close(); check(box.page(address), "internet kopunca ayni Wi-Fi calisiyor"); box.shot("kopuk"); lan.relay()
        again = lan.far_code(30); check(again == code, f"internet gelince ayni kodla dondu: {again}"); time.sleep(1)
    if "NS_TABLET" in os.environ:
        p = subprocess.Popen(os.environ["NS_TABLET"].split() + [code], stdout=subprocess.PIPE, text=True)
        for line in p.stdout:
            print("   ", line.strip(), flush=True)
            if "ODADA" in line: time.sleep(8 if NAME == "uzak" else 1); box.shot("dolu"); box.tap(222, 214); time.sleep(3); box.shot("mac")
        check(p.wait() == 0, "uzaktaki oyuncu kodla girip kutuyla ayni macta oynadi")
    lan.mqtt.kill()
elif NAME == "tekrar":  # aç kapa: kayıtlı ağa kendiliğinden döner, modem bu kez susar
    box, address = first_run(lan, "onaysiz", 30); time.sleep(1); box.stop()
    lan.mode = "yok"; box = Box(lan, f"{OUT}/{NAME}.bin"); box.ready(); box.tap(220, 95)
    m = box.wait(r"SIM adres ([\d.]+)", 40); check(m and m[1] == address, f"sifre sorulmadan, eski adresle baglandi: {m and m[1]}")
    check(m and box.page(m[1]), "tablet kutunun odasina ulasti")
elif NAME == "yanlis":
    box = None; lan.mode = "normal"; image = f"{OUT}/{NAME}.bin"; shutil.copy(IMAGE, image); os.truncate(image, 4 << 20); box = Box(lan, image)
    box.wait("SIM alici acildi", 15); time.sleep(1.8); pick(box, 0, "yanlis_sifre")
    check(not box.wait("SIM girdi", 5), "yanlis sifreyle girmedi"); check(box.wait("ikinci MAC", 30), "baska ayarlarla yeniden denedi")
    time.sleep(45); box.shot("yanlis")
elif NAME == "atan":  # modem adres beklerken kutuyu iki kez atar
    lan.mode = "normal"; image = f"{OUT}/{NAME}.bin"; shutil.copy(IMAGE, image); os.truncate(image, 4 << 20); box = Box(lan, image)
    box.wait("SIM alici acildi", 15); time.sleep(1.8); lan.mode = "yok"; box.send("X 2"); pick(box, 0, "Dogru_Sifre9")
    for k in range(3): check(box.wait("SIM girdi", 15), f"{k + 1}. giris")
    lan.mode = "onaysiz"; m = box.wait(r"SIM adres ([\d.]+)", 30); check(m, "sonunda adres alindi"); room(box, m and m[1])
elif NAME == "sil":
    box, address = first_run(lan, "normal", 30); image = f"{OUT}/{NAME}.bin"; has = lambda: b"Dogru_Sifre9" in open(image, "rb").read()[0x9000:0xF000]
    time.sleep(1); check(has(), "sifre kutuda kayitli"); box.tap(220, 95); time.sleep(1.5); box.tap(271, 18); box.wait("SIM alici acildi", 10); time.sleep(1.8); box.shot("once")
    box.tap(271, 16); time.sleep(1.5); box.shot("sonra"); check(not has(), "SIFRELERI SIL: flasta iz kalmadi")
    pick(box, 0, "Dogru_Sifre9"); check(box.wait("SIM girdi EvAgi_X1", 8), "yeniden yazilan sifreyle girdi"); m = box.wait(r"SIM adres ([\d.]+)", 20); check(m, "adres alindi")
    box.code(m and m[1]); check(m and box.page(m[1]), "tablet kutunun odasina ulasti")
elif NAME == "ikinci":  # iki kayitli agdan yalniz ikincisi yakinda, adinin sonunda 2.4GHz var; sonra hicbiri yok
    lan.mode = "normal"; image = f"{OUT}/{NAME}.bin"
    subprocess.run([sys.executable, "-B", os.path.join(os.path.dirname(os.path.abspath(__file__)), "../araclar/ag_ekle.py"), IMAGE, image, "EvAgi_X1=Dogru_Sifre9", "FiberEv=fiber_sifre1"], check=True); os.truncate(image, 4 << 20)
    box = Box(lan, image); box.ready(); box.send("A 12"); box.tap(220, 95)
    check(box.wait("SIM girdi FiberEv_2.4GHz", 12), "yakindaki ikinci aga kendisi girdi"); m = box.wait(r"SIM adres ([\d.]+)", 20); check(m and box.page(m[1]), "tablet kutunun odasina ulasti"); box.stop()
    box = Box(lan, image); box.ready(); box.send("A 8"); box.tap(220, 95); time.sleep(6); box.shot("menu")
    box.send("A 14"); box.tap(160, 220); time.sleep(2); pick(box, 0, ""); check(box.wait("SIM girdi EvAgi_X1", 8), "ag yokken menu acildi, kayitli sifre hazir geldi")
elif NAME == "yok":  # modem hic cevap vermiyor: kutu kendi agini acar
    lan.mode = "yok"; image = f"{OUT}/{NAME}.bin"; shutil.copy(IMAGE, image); os.truncate(image, 4 << 20); box = Box(lan, image)
    box.wait("SIM alici acildi", 15); time.sleep(1.8); pick(box, 0, "Dogru_Sifre9"); box.wait("SIM girdi", 8); time.sleep(61); box.tap(220, 95)
    check(box.wait("SIM kendi agi acildi", 12), "kutu kendi agini acti"); time.sleep(1); box.code("192.168.4.1"); lan.address("192.168.4.2"); check(box.page("192.168.4.1"), "tablet kutunun agindan odaya ulasti")
finish(box)
