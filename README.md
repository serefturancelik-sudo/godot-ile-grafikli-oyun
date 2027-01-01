# Nükleer Savaşı

Godot 4.5 ile yapılmış 3B, üçüncü şahıs takım savaşı. Yapımcı: Çipil Games.

**Oyna ve indir:** https://serefturancelik-sudo.github.io/godot-ile-grafikli-oyun/ (tarayıcı, Android APK, Windows, macOS, Linux, ESP32)

**ESP32 sürümü:** dokunmatik ekranlı ESP32 için yazılmış sürüm [`esp32/`](esp32/) klasöründe.

Tek başına botlara karşı ya da oda koduyla en fazla 8 arkadaş birlikte. 3 harita, 3 bot zorluğu.
Takımınla 5 dakikada rakipten çok eleme yap. Kazandığın parayla üç farklı nükleer bomba al.
Büyük bomba fırlatılınca siren çalar: 25 saniyen var, **sığınağa gir** yoksa elenirsin.
Son 3 saniyede kepenk iner; ayakta geçemezsen altından **kayarak** gir. 16 başarım var, her biri para kazandırır.

## Çalıştırma

1. [Godot 4.5](https://godotengine.org/download) indir.
2. Godot'ta **Import** de, bu klasördeki `project.godot` dosyasını seç.
3. **F5** ile oyna.

## Kontroller

| Tuş | İş | Tuş | İş |
|---|---|---|---|
| W A S D | Yürü | 1 | Tüfek |
| Fare | Nişan al | 2 | Küçük nükleer (roketatar) |
| Sol tık | Ateş | 3 | Orta nükleer (hava saldırısı) |
| Sağ tık | Yakınlaş | 4 | Büyük nükleer (silo) |
| Shift / Boşluk | Koş / Zıpla | R | Şarjör doldur |
| B | Mağaza | Esc | Duraklat / Menü |
| C (bilgisayar sürümünde Ctrl de olur) | Kay | | |

Telefonda dokunmatik düğmelerle oynanır.

## Google girişini açma

Kod hazır ama Google, oyunu tanımadan giriş yaptırmaz. Tanıtmayı oyunun sahibi kendi Google hesabıyla yapar, ücretsizdir.

1. [Google Cloud Console](https://console.cloud.google.com/)'da bir proje aç, **Google Drive API**'yi etkinleştir.
2. OAuth izin ekranını doldur (**External**), `drive.appdata` iznini ekle, sonra **Publish app** ile yayınla. Yayınlamazsan yalnız test listesindeki hesaplar girebilir.
3. **Create credentials > OAuth client ID** ile kimlikleri oluştur:

| Tür | Yazılacaklar | Sonra |
|---|---|---|
| Android | Paket: `com.cipilgames.nukleersavasi`<br>SHA-1: `7D:E3:C5:E9:8C:12:ED:B3:48:2A:55:E6:BA:46:96:8D:D3:BD:96:D9` | Başka bir şey gerekmez, APK'daki düğme çalışmaya başlar |
| Web application | Authorized JavaScript origin: `https://serefturancelik-sudo.github.io` | Kimliği `resources/google.cfg`'ye yaz, web sürümünü yeniden dışa aktar |
| Desktop app | - | Kimliği `resources/google.cfg`'ye yaz, Windows, macOS ve Linux sürümlerini yeniden dışa aktar |

Kimlik yazılana kadar tarayıcı ve bilgisayar sürümlerinde düğme görünmez. Oyun yalnız adı ve kendi gizli Drive klasörünü ister; ilerleme orada saklanır. Google Play Games yoktur: oyunun Google Play Console'da kayıtlı olması gerekir.

Android'de giriş `addons/google_giris` eklentisiyle, telefonun kendi Google penceresinde yapılır. Eklentinin Java kodu `kaynak/` klasöründe. APK dışa aktarmak için Godot'ta **Project > Install Android Build Template** gerekir.

## Kod yapısı

```
scripts/
  autoload/    Events (olay yolu), GameData (kayıt), Sfx (ses havuzu), Net (çok oyunculu), Account (Google girişi), Achievements (başarımlar)
  core/        MeshKit (kodla 3B model), Mats (malzeme), BombType (veri), BombModels
  characters/  Soldier -> Player, Bot -> NetSoldier        SoldierModel (animasyon), MouseLook (fare)
  weapons/     Rocket, AirStrike, TargetMarker
  world/       Arena, MapDef (harita tarifleri), Building, Bunker, Silo, NavGrid (A*), Mood (hava)
  fx/          MushroomCloud, Fx
  match/       MatchManager (kurallar)
  ui/          MainMenu, Shop, Hud, FriendMarks (arkadaş oku), Minimap, TouchControls, VictoryScreen, AchievementCard, AchievementIcon
resources/     Bomba ayarları (.tres): fiyat, hasar, yarıçap
shaders/       Mantar bulutu, şok dalgası, gökyüzü, zemin, çim, bayrak
site/          Tanıtım sayfası (HTML)
addons/        WebRTC eklentisi (Windows, macOS, Linux ve Android için), google_giris (Android Google penceresi)
tools/         Doku, ses ve site üreten Python kodları
tests/         Otomatik testler
```

## Kullanılan yazılım kavramları

| Kavram | Nerede | Neden |
|---|---|---|
| Kalıtım ve çok biçimlilik | `Soldier` → `Player`, `Bot` | Can, ateş ve ölüm tek yerde; yalnızca `think()` farklı |
| Sonlu durum makinesi | `bot.gd` | ADVANCE, ATTACK, EVADE, SHELTER durumları |
| A* yol bulma | `nav_grid.gd` | Botlar binaların etrafından dolaşır; yıkılan siper yolu açar |
| Observer | `events.gd` | Oyun mantığı arayüzü tanımaz; başarımlar (`achievements.gd`) yalnızca olayları dinler |
| Factory + önbellek | `props.gd`, `bomb_models.gd` | Aynı model bir kez üretilir |
| Builder | `mesh_kit.gd` | Modeller parça parça kurulur, malzeme başına tek yüzeyde birleşir |
| Flyweight | `mats.gd` | Malzemeler paylaşılır |
| Object Pool | `sfx.gd` | Ses oynatıcıları yeniden kullanılır |
| Veri odaklı tasarım | `resources/*.tres`, `map_def.gd` | Bomba ayarı veya yeni harita için oyun koduna dokunulmaz |
| İstemci-sunucu, RPC | `net.gd`, `net_soldier.gd` | Can ve skoru yalnızca oda kurucusu hesaplar, herkes aynı maçı görür |

## Çok oyunculu nasıl çalışır

Oda kuran cihaz hakemdir: botları, canı, skoru ve patlamaları o hesaplar. Diğer oyuncular hareketlerini ve atışlarını ona yollar,
saniyede 20 kez oyunun anlık görüntüsünü alır. Cihazlar WebRTC ile doğrudan birbirine bağlanır; ücretsiz
[PeerJS](https://peerjs.com) sunucusu yalnızca 6 haneli kodla iki tarafı tanıştırır. Bu yüzden oyuncular birbirinin IP adresini görebilir.
Modemler doğrudan bağlantıya izin vermezse (farklı evler, mobil internet) katılan oyuncu 8 saniye sonra herkese
açık bir MQTT aracı sunucusuna geçer ve oyun verisi oradan akar: `scripts/autoload/room_peer.gd`. Kurucu iki yolu da
aynı anda dinler, RPC'ler aradaki farkı görmez. Aracı yolda gecikme biraz daha fazladır. Test: `tests/ag_testi.sh araci`.

Dış 3B model, doku veya ses kullanılmadı: hepsi kodla üretildi. Dış kaynaklar: Fira Sans yazı tipi (SIL OFL, `assets/fonts`) ve webrtc-native eklentisi (MIT, `addons/webrtc`).

## Testler

```
godot --headless --path . --fixed-fps 60 res://tests/test_rules.tscn -- rules   # kurallar
godot --headless --path . --fixed-fps 60 res://tests/test_rules.tscn -- play    # gerçek tuş ve fare olaylarıyla oynanış
godot --headless --path . --fixed-fps 60 res://tests/test_rules.tscn -- match   # botlarla baştan sona maç
godot --headless --path . --fixed-fps 60 res://tests/test_rules.tscn -- touch   # telefon denetimleri
godot --headless --path . --fixed-fps 144 res://tests/test_rules.tscn -- camera # kamera akıcılığı
godot --headless --path . --fixed-fps 60 res://tests/test_rules.tscn -- maps    # haritalarda yollar açık mı
godot --headless --path . --fixed-fps 60 res://tests/test_rules.tscn -- slide   # kayma ve kapanan kapı
godot --headless --path . --fixed-fps 60 res://tests/test_rules.tscn -- achieve # başarımlar ve fare süzgeci
tests/ag_testi.sh                                                               # iki ayrı oyun aynı odada
```
