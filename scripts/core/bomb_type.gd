class_name BombType
extends Resource
## Bir bombanın tüm ayarları. Değerler resources/*.tres dosyalarındadır;
## denge ayarı yapmak için koda dokunmak gerekmez.

enum Delivery { ROCKET, AIR_STRIKE, SILO }

@export var id: StringName = &"small"
@export var title: String = "KÜÇÜK"
@export var color: Color = Color.YELLOW
@export var price: int = 100
@export var delivery: Delivery = Delivery.ROCKET
## Metre cinsinden hasar yarıçapı (SILO tüm haritayı etkiler).
@export var blast_radius: float = 9.0
@export var max_damage: float = 160.0
@export var radiation_seconds: float = 0.0
@export var cloud_height: float = 13.0
@export_multiline var description: String = ""


## Patlama merkezine uzaklığa göre hasar: içeride tam, kenara doğru azalır.
func damage_at(distance: float) -> float:
	if distance >= blast_radius:
		return 0.0
	var t: float = distance / blast_radius
	return max_damage * (1.0 - t * t)
