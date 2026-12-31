# Nükleer Savaşı - ESP32 sürümü

Oyunun, [Tactility 0.12](https://tactilityproject.org) kurulu, 320x240 dokunmatik ekranlı bir ESP32'de çalışan küçük sürümü. Godot ESP32'de çalışmadığı için baştan C/C++ ile yazıldı. Ayrı bir uygulama olarak (`.app`) SD karta kurulur, karttaki yazılıma dokunmaz.

Var olanlar: 4'e 4 maç (3 dakika), 3 harita, 3 bot zorluğu, roket (100 $), uçak bombası (500 $), nükleer bomba (2.500 $), 25 saniyelik siren, kapanan sığınak kapısının altından kayma, 10 başarım, SD karta kayıt. Çok oyunculu ve ses yok.

## Kontroller
Ekran aynı anda tek dokunuş algılar. Bu yüzden asker düşmanı görünce kendisi ateş eder.

- Sol alttaki çubuk: ileri, geri ve dönme
- Boş yerde parmağını kaydır: bakış
- Sağdaki düğmeler: ROKET, UÇAK, NÜKLEER, KAY
- Sağ üst: duraklat

## Bağlantılar
| Parça | ESP32 pinleri |
|---|---|
| Ekran ILI9341 | SCK 18, MOSI 23, MISO 19, CS 15, DC 13, RST 4 |
| Dokunma XPT2046 | CLK 25, DIN 26, DO 27, CS 21 |
| SD kart | SCK 17, MOSI 32, MISO 14, CS 33 |

Pinler oyunun kodunda yazmaz; oyun ekranı ve dokunmayı Tactility'den ister.

## Nasıl çalışıyor
- `main/Source/game.c`: oyun mantığı ve çizim. Görüntü ışın atmayla (raycasting) oluşur: ekranın 320 sütununun her biri için bir ışın atılır, duvarın uzaklığı sütunun boyunu verir.
- `main/Source/main.cpp`: ekran, dokunma ve kayıt. Bütün ekran 150 KB tuttuğu için görüntü 16 satırlık şeritlerle çizilir. Bir şerit ekrana giderken öteki hazırlanır.
- Botlar yolu BFS ile bulur: her kareye en yakın düşmanın (siren çalınca sığınağın) uzaklığı yazılır, bot küçülen sayıyı izler.
- Yazı tipi `araclar/yazi_uret.py` ile üretilir.

## Test ve derleme
```
cd testler && gcc -O2 oyna.c -lm -o /tmp/oyna && /tmp/oyna /tmp
```
Paket için ESP-IDF 6.1 ve Tactility'nin `tt` aracı gerekir: bu klasörde `tt app build --architecture esp32`. Sonuç `build/cipilgames.nukleersavasi.app` olur.
