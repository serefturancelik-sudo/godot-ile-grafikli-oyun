extends CanvasLayer
## Başarımlar. Oyun olaylarını Events üzerinden dinler, ilerlemeyi GameData'ya yazar,
## açılan başarımın kartını sırayla ekranda oynatır.

## id, ad, açıklama, simge, renk, hedef, para ödülü, simge animasyonu
const LIST: Array[Dictionary] = [
	{"id": "ilk", "title": "İLK ELEME", "text": "Bir rakibi ele", "icon": "rifle", "color": Color(0.36, 0.64, 0.95), "goal": 1, "cash": 200, "anim": "shake"},
	{"id": "son_saniye", "title": "SON SANİYE!", "text": "Sığınak kapısı kapanırken kayarak gir", "icon": "door", "color": Color(1.0, 0.45, 0.15), "goal": 1, "cash": 2000, "anim": "drop"},
	{"id": "hayatta", "title": "HAYATTA KALDIM", "text": "Büyük bombadan sığınakta kurtul", "icon": "shield", "color": Color(0.3, 0.75, 0.4), "goal": 1, "cash": 500, "anim": "pulse"},
	{"id": "kafa", "title": "KESKİN NİŞANCI", "text": "5 rakibi kafadan vurarak ele", "icon": "target", "color": Color(0.9, 0.25, 0.25), "goal": 5, "cash": 600, "anim": "spin"},
	{"id": "seri", "title": "DURDURULAMAZ", "text": "Elenmeden 5 rakip ele", "icon": "flame", "color": Color(1.0, 0.55, 0.1), "goal": 5, "cash": 1000, "anim": "flicker"},
	{"id": "avci", "title": "USTA AVCI", "text": "Toplam 100 rakip ele", "icon": "skull", "color": Color(0.62, 0.4, 0.9), "goal": 100, "cash": 2500, "anim": "shake"},
	{"id": "ikili", "title": "BİR TAŞLA İKİ KUŞ", "text": "Tek bombayla 2 rakip ele", "icon": "launcher", "color": Color(0.95, 0.72, 0.15), "goal": 1, "cash": 700, "anim": "shake"},
	{"id": "hava", "title": "GÖKTEN GELEN", "text": "Hava saldırısı çağır", "icon": "plane", "color": Color(0.3, 0.7, 0.95), "goal": 1, "cash": 300, "anim": "fly"},
	{"id": "silo", "title": "KIYAMET GÜNÜ", "text": "Büyük bombayı fırlat", "icon": "missile", "color": Color(0.95, 0.25, 0.2), "goal": 1, "cash": 1000, "anim": "launch"},
	{"id": "kayan", "title": "KAYAN AVCI", "text": "Kayarken bir rakip ele", "icon": "slide", "color": Color(0.15, 0.75, 0.7), "goal": 1, "cash": 700, "anim": "slide"},
	{"id": "kayak", "title": "BUZ GİBİ", "text": "50 kez kay", "icon": "slide", "color": Color(0.45, 0.8, 1.0), "goal": 50, "cash": 500, "anim": "slide"},
	{"id": "zafer", "title": "İLK ZAFER", "text": "Bir maç kazan", "icon": "trophy", "color": Color(1.0, 0.78, 0.2), "goal": 1, "cash": 500, "anim": "bounce"},
	{"id": "efsane", "title": "EFSANE", "text": "10 maç kazan", "icon": "star", "color": Color(1.0, 0.7, 0.1), "goal": 10, "cash": 3000, "anim": "spin"},
	{"id": "zor", "title": "ZORU SEVERİM", "text": "Zor botlara karşı maç kazan", "icon": "flame", "color": Color(0.85, 0.15, 0.3), "goal": 1, "cash": 1500, "anim": "flicker"},
	{"id": "gezgin", "title": "GEZGİN", "text": "Üç haritada da maç bitir", "icon": "globe", "color": Color(0.25, 0.65, 0.45), "goal": 3, "cash": 800, "anim": "spin"},
	{"id": "dost", "title": "EKİP RUHU", "text": "Çok oyunculu bir maç bitir", "icon": "friends", "color": Color(0.35, 0.55, 1.0), "goal": 1, "cash": 1000, "anim": "bounce"},
]

## Testler kapatabilir.
var active: bool = true
var _queue: Array[Dictionary] = []
var _showing: bool = false
var _streak: int = 0
var _bomb_kills: int = 0
var _bomb_time: float = -9.0


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	Events.player_kill.connect(_on_kill)
	Events.player_died.connect(func() -> void: _streak = 0)
	Events.player_slid.connect(func() -> void: add("kayak"))
	Events.player_door_slide.connect(func() -> void: add("son_saniye"))
	Events.player_sheltered.connect(func() -> void: add("hayatta"))
	Events.player_bomb.connect(func(id: StringName) -> void:
		if id != &"small":
			add("hava" if id == &"medium" else "silo"))
	Events.match_finished.connect(_on_match)


static func find(id: String) -> Dictionary:
	for a: Dictionary in LIST:
		if a["id"] == id:
			return a
	return {}


func progress(id: String) -> int:
	return mini(int(GameData.achievements.get(id, 0)), int(find(id)["goal"]))


func unlocked(id: String) -> bool:
	return progress(id) >= int(find(id)["goal"])


func unlocked_count() -> int:
	var n: int = 0
	for a: Dictionary in LIST:
		n += int(unlocked(a["id"]))
	return n


func add(id: String, amount: int = 1) -> void:
	reach(id, progress(id) + amount)


## İlerlemeyi en az value yapar; hedefe ilk kez ulaşınca ödülü verir ve kartı sıraya koyar.
func reach(id: String, value: int) -> void:
	if not active or unlocked(id) or value <= progress(id):
		return
	var a: Dictionary = find(id)
	GameData.achievements[id] = mini(value, a["goal"])
	if unlocked(id):
		GameData.money += int(a["cash"])
		_queue.append(a)
		_next.call_deferred()
	GameData.save_game()


func _on_kill(weapon: String, headshot: bool, sliding: bool) -> void:
	add("ilk")
	add("avci")
	_streak += 1
	reach("seri", _streak)
	if headshot:
		add("kafa")
	if sliding:
		add("kayan")
	if weapon.ends_with("NÜKLEER"):
		var now: float = Time.get_ticks_msec() / 1000.0
		_bomb_kills = _bomb_kills + 1 if now - _bomb_time < 0.4 else 1
		_bomb_time = now
		if _bomb_kills >= 2:
			add("ikili")


func _on_match(result: String, map: int, level: int, online: bool) -> void:
	_streak = 0
	if result == "win":
		add("zafer")
		add("efsane")
		if level == 2:
			add("zor")
	if online:
		add("dost")
	GameData.stats["maps"] = int(GameData.stats.get("maps", 0)) | 1 << map
	var seen: int = 0
	for i: int in MapDef.ALL.size():
		seen += int(int(GameData.stats["maps"]) >> i & 1)
	reach("gezgin", seen)


func _next() -> void:
	if _showing or _queue.is_empty():
		return
	_showing = true
	var card: AchievementCard = AchievementCard.new()
	card.setup(_queue.pop_front())
	card.done.connect(func() -> void:
		_showing = false
		_next())
	add_child(card)
