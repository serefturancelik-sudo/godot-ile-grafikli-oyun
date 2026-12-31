# Nükleer Savaşı

Godot 4.5 ile yapılmış 3B, üçüncü şahıs takım savaşı. Yapımcı: Çipil Games.

Mavi takımı 5 bot arkadaşınla yönet, 5 dakikada kırmızı takımdan çok eleme yap. Kazandığın parayla üç farklı nükleer bomba al.
Büyük bomba fırlatılınca siren çalar: 25 saniyen var, **sığınağa gir** yoksa elenirsin.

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
| B | Mağaza | Esc | Duraklat |

Telefonda tarayıcı sürümü dokunmatik düğmelerle oynanır.

## Kod yapısı

```
scripts/
  autoload/    Events (olay yolu), GameData (kayıt), Sfx (ses havuzu)
  core/        MeshKit (kodla 3B model), Mats (malzeme), BombType (veri), BombModels
  characters/  Soldier -> Player, Bot        SoldierModel (animasyon)
  weapons/     Rocket, AirStrike, TargetMarker
  world/       Arena, Building, Bunker, Silo, NavGrid (A*), Mood (hava)
  fx/          MushroomCloud, Fx
  match/       MatchManager (kurallar)
  ui/          MainMenu, Shop, Hud, Minimap, TouchControls, VictoryScreen
resources/     Bomba ayarları (.tres): fiyat, hasar, yarıçap
shaders/       Mantar bulutu, şok dalgası, gökyüzü, zemin, çim, bayrak
tools/         Doku ve sesleri üreten Python kodları
tests/         Otomatik testler
```

## Kullanılan yazılım kavramları

| Kavram | Nerede | Neden |
|---|---|---|
| Kalıtım ve çok biçimlilik | `Soldier` → `Player`, `Bot` | Can, ateş ve ölüm tek yerde; yalnızca `think()` farklı |
| Sonlu durum makinesi | `bot.gd` | ADVANCE, ATTACK, EVADE, SHELTER durumları |
| A* yol bulma | `nav_grid.gd` | Botlar binaların etrafından dolaşır; yıkılan siper yolu açar |
| Observer | `events.gd` | Oyun mantığı arayüzü tanımaz |
| Factory + önbellek | `props.gd`, `bomb_models.gd` | Aynı model bir kez üretilir |
| Builder | `mesh_kit.gd` | Modeller parça parça kurulur, malzeme başına tek yüzeyde birleşir |
| Flyweight | `mats.gd` | Malzemeler paylaşılır |
| Object Pool | `sfx.gd` | Ses oynatıcıları yeniden kullanılır |
| Veri odaklı tasarım | `resources/*.tres` | Denge ayarı için koda dokunulmaz |

Dış 3B model, doku veya ses kullanılmadı: hepsi kodla üretildi. Tek dış kaynak Fira Sans yazı tipidir (SIL OFL, `assets/fonts`).

## Testler

```
godot --headless --path . --fixed-fps 60 res://tests/test_rules.tscn -- rules   # kurallar
godot --headless --path . --fixed-fps 60 res://tests/test_rules.tscn -- play    # gerçek tuş ve fare olaylarıyla oynanış
godot --headless --path . --fixed-fps 60 res://tests/test_rules.tscn -- match   # botlarla baştan sona maç
godot --headless --path . --fixed-fps 60 res://tests/test_rules.tscn -- touch   # telefon denetimleri
godot --headless --path . --fixed-fps 144 res://tests/test_rules.tscn -- camera # kamera akıcılığı
```
