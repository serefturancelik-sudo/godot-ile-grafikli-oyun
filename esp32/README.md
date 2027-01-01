# Nükleer Savaşı - ESP32 sürümü

ESP32 sürümü üç şekilde kurulur. İlk ikisi [siteden](https://serefturancelik-sudo.github.io/godot-ile-grafikli-oyun/esp32/), Chrome ile USB üzerinden yüklenir; Android tablette sürücü gerekmez.

| Sürüm | Ne olur | Klasör |
|---|---|---|
| Tactility + oyun (`NukleerSavasi_Tactility.bin`) | Tactility'nin içinde yerleşik uygulama. Resimler yarı boydadır. | `tactility/` |
| Yalnız oyun (`NukleerSavasi_ESP32.bin`) | Kutu doğrudan oyunla açılır. İlk açılışta Wi-Fi ağlarını tarar, seçtiğin ev ağına bağlanır. Son 4 ağı hatırlar: yakında olana kendisi bağlanır, hiçbiri yoksa listeyi açar; ağ seçilmezse ya da ev ağı 55 saniyede olmazsa kendi ağını kurar. | `firmware/` |
| Uygulama paketi (`.app`) | Karttaki yazılıma dokunmaz, SD karta kurulur. Eski, sade görüntü. | bu klasör |

İlk iki sürümde görüntüler orijinal oyunun modellerinden çekilir (`tests/esp32_resim.gd`), `araclar/veri_uret.py` tek dosyaya paketler, `main/Source/hd.h` çizer. BİRLİKTE'de gerçek arkadaşın üstünde sarı ok ve uzaklık görünür.

Tactility'li sürümü derlemek için (ESP-IDF 6.1): `python3 tactility/kur.py <Tactility klasörü>`, sonra o klasörde `python device.py cipil-esp32 && idf.py build`. Tactility GPL 3.0 lisanslıdır.

## Uygulama paketi (.app)
Oyunun, [Tactility 0.12](https://tactilityproject.org) kurulu, 320x240 dokunmatik ekranlı bir ESP32'de çalışan küçük sürümü. Godot ESP32'de çalışmadığı için baştan C/C++ ile yazıldı. Ayrı bir uygulama olarak (`.app`) SD karta kurulur, karttaki yazılıma dokunmaz.

Var olanlar: 4'e 4 maç (3 dakika), 3 harita, 3 bot zorluğu, roket (100 $), uçak bombası (500 $), nükleer bomba (2.500 $), 25 saniyelik siren, kapanan sığınak kapısının altından kayma, 10 başarım, SD karta kayıt. Aynı Wi-Fi'deki tablet, telefon ve PC ile 4 kişiye kadar birlikte oynanır. Ses yok.

## Birlikte oynama
1. Kutuda oyunu aç, **BİRLİKTE**'ye bas. Ekranda bir adres çıkar (örneğin `192.168.1.20`).
2. Aynı Wi-Fi'deki tablet veya PC'de herhangi bir tarayıcıyı aç, adresi başına `http://` koyarak yaz. Bir şey kurulmaz. Yalnız oyun sürümünde **WI-FI'SİZ** seçtiysen önce kutunun kendi Wi-Fi ağına bağlan; tablet "internet yok" derse bağlı kal.
3. Kutuda AYNI TAKIM veya KARŞI KARŞIYA'yı seç, **BAŞLAT**'a bas. Boş yerleri botlar doldurur.

PC'de WASD, fare, 1-2-3 (bombalar), Shift (kay) ve Boşluk (zıpla) kullanılır.

Android, Windows, macOS ve Linux'taki Godot sürümü (3.8) ve site (Chrome'da yerel ağ izniyle, 192.168 ile başlayan ağlarda) de aynı odaya girer: aynı Wi-Fi'de **ÇOK OYUNCULU**'ya girip kutunun 6 haneli kodunu yaz. Kod, kutunun adresinin son iki sayısıdır (192.168.1.10 → 1 x 256 + 10 → 000266); ilk iki sayıyı cihaz kendi adresinden alır. O cihaz maçı kendi çözünürlüğünde, orijinal modellerle çizer (`scripts/box/`). Denemesi: `tests/kutu_test.gd`. İnternetteki 6 haneli odalar ayrıdır.

**Haritalar (3.8):** 32x32 kare. Ağda harita numarasına 3 eklenir; eski sürümler bu kutuya giremez, güncellenmeleri gerekir.

**Görüntü (3.7):** kamera, asker, düğmeler, binaların yeri, boyu ve cephesi web sürümüyle aynıdır; iki taraf da binayı aynı hesaptan çıkarır (`hd_load` ve `scripts/box/box_world.gd`). Kutunun ekranı 320x240 nokta olduğu için 720p yalnız telefon ve bilgisayar tarafında görünür. İki görüntüyü yan yana koymak için: `tests/kutu_kiyas.tscn`.

**Yumuşak çizim ve ekran hızı (3.8, yalnız tek başına çalışan yazılım):** duvar, zemin, gökyüzü ve askerlerde doku noktaları arası karıştırılır (`hd_fine`, kutu yetişemezse kendisi azalır). Ekran hattı 40 MHz'de en çok 32 kare geçirir. Kutu açılışta ekrana 80 MHz'de desen yazıp SDO (GPIO 19) hattından geri okur (`lcd_takes_turbo`); tek bit bile bozuksa 40 MHz'de kalır. Görüntü bozulursa: kutuyu ekrana parmağını basılı tutarak aç, hep 40 MHz kullanılır.

**Uzaktan (3.6):** kutu, herkese açık bir MQTT sunucusuna kendisi bağlanır (`broker.hivemq.com`, olmazsa `broker.emqx.io`) ve ekranda ikinci bir kod gösterir. Başka ağdaki arkadaş bu **UZAKTAN KOD**'u sitede ya da uygulamada yazar. Modemde ayar gerekmez. Sunucuya yalnız oyunun durumu gider, Wi-Fi bilgisi gitmez; trafik şifresizdir ve kodu bilen girebilir. Bu sunucular ücretsizdir, sürekli çalışacakları garanti değildir. Kutu tarafı `main/Source/uzak.h`, oyun tarafı `scripts/box/box_relay.gd`. Deneme: `testler/kutu_sim.py` içindeki `uzak` senaryoları.

## Kontroller (kutu)
Ekran aynı anda tek dokunuş algılar. **ATEŞ** düğmesini basılı tutup parmağını kaydırınca asker hem ateş eder hem döner. Asker kendiliğinden ateş etmez.

- Sol alttaki çubuk: ileri, geri ve dönme
- Boş yerde parmağını kaydır: bakış
- Sağdaki düğmeler: ROKET, UÇAK, NÜKLEER, KAY, ZIPLA
- Sağ üst: duraklat

## Bağlantılar
| Parça | ESP32 pinleri |
|---|---|
| Ekran ILI9341 | SCK 18, MOSI 23, MISO 19, CS 15, DC 13, RST 4 |
| Dokunma XPT2046 | CLK 25, DIN 26, DO 27, CS 21 |
| SD kart | SCK 17, MOSI 32, MISO 14, CS 33 |

Pinler oyunun kodunda yazmaz; oyun ekranı ve dokunmayı Tactility'den ister.

## Dokunma ve çökme
- `main/Source/dokunma.h`: 5 okumanın ortancasını alır, iki kez doğrular. Denemesi: `testler/dokunma.cpp` (gürültülü sahte çip).
- Yalnız oyun sürümünde dokunma kayarsa menüdeki **DOKUNMA**'ya bas ya da kutuyu ekrana parmağını basılı tutarak aç.
- Aynı sürüm çökerse yeniden açılınca menünün üstünde nedenini yazar: `GÜÇ YETMEDİ` ya da `HATA` ve kod adresleri (`xtensa-esp32-elf-addr2line` ile okunur, başlarına `40` eklenir).

## Nasıl çalışıyor
- `main/Source/game.c`: oyun mantığı ve çizim. Görüntü ışın atmayla (raycasting) oluşur: ekranın 320 sütununun her biri için bir ışın atılır, duvarın uzaklığı sütunun boyunu verir.
- `main/Source/main.cpp`: ekran, dokunma ve kayıt. Bütün ekran 150 KB tuttuğu için görüntü 16 satırlık şeritlerle çizilir. Bir şerit ekrana giderken öteki hazırlanır.
- `main/Source/net.cpp`: beklemeyen küçük HTTP ve WebSocket sunucusu. Oyun sayfasını verir, saniyede 15 kez maçın durumunu yollar.
- `web/`: aynı `game.c` dosyası WebAssembly'ye derlenir, yani tarayıcıda da aynı oyun kodu çalışır. WebAssembly kapalıysa aynı kodun düz JavaScript hali iner (yaklaşık 18 kat yavaş). Resimler 128 KB'lık parçalarla iner, kopan parça yeniden istenir. Sayfaları `araclar/web_uret.py` üretir.
- Maçın sahibi kutudur: can, para, vuruş ve botları o hesaplar. Bağlanan oyuncu kendi askerini yürütüp yerini bildirir, böylece gecikme yürüyüşte hissedilmez.
- Botlar yolu BFS ile bulur: her kareye en yakın düşmanın (siren çalınca sığınağın) uzaklığı yazılır, bot küçülen sayıyı izler.
- Yazı tipi `araclar/yazi_uret.py` ile üretilir.

## Test ve derleme
```
cd testler && gcc -O2 oyna.c -lm -o /tmp/oyna && /tmp/oyna /tmp
```
Oyun kodu değişince `python3 araclar/web_uret.py` da çalıştırılmalı (clang ve wasm-ld gerekir), yoksa tarayıcı eski sürümde kalır. Paket için ESP-IDF 6.1 ve Tactility'nin `tt` aracı gerekir: bu klasörde `tt app build --architecture esp32`. Sonuç `build/cipilgames.nukleersavasi.app` olur.
