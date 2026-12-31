extends Node
## Oyuncunun kalıcı verisi: para, bomba envanteri, XP, skor tablosu ve ayarlar.
## user://kayit.json dosyasına yazılır.

signal changed
## Kayıt yazıldı; Google hesabı açıksa internete de saklanır.
signal saved

const SAVE_PATH: String = "user://kayit.json"
const RANKS: Array[String] = ["Er", "Onbaşı", "Çavuş", "Üsteğmen", "Yüzbaşı", "Binbaşı", "Albay", "Komutan"]
const XP_PER_RANK: int = 500
const MAX_SCORES: int = 8

var bombs: Array[BombType] = [
	preload("res://resources/small.tres"), preload("res://resources/medium.tres"), preload("res://resources/big.tres"),
]
var player_name: String = "Oyuncu_%d" % randi_range(100, 999)
var money: int = 10000
var xp: int = 0
var inventory: Dictionary = {"small": 3, "medium": 1, "big": 0}
var scores: Array = []
var stats: Dictionary = {"matches": 0, "wins": 0, "kills": 0, "bombs": 0}
## Başarım ilerlemesi: id -> sayı
var achievements: Dictionary = {}
var settings: Dictionary = {"music": 0.6, "sfx": 0.8, "sensitivity": 1.0, "quality": 2, "map": 0, "difficulty": 1}
## Biten maçın özeti; zafer ekranı bunu okur.
var last_match: Dictionary = {}
## Testler kayıt dosyasını bozmasın diye kapatılabilir.
var persist: bool = true


func _ready() -> void:
	load_game()
	apply_quality()


func bomb(id: StringName) -> BombType:
	for b: BombType in bombs:
		if b.id == id:
			return b
	return null


func count(id: StringName) -> int:
	return int(inventory.get(String(id), 0))


## Para yeterse satın alır. Başarılıysa true döner.
func buy(id: StringName) -> bool:
	var b: BombType = bomb(id)
	if b == null or money < b.price:
		return false
	money -= b.price
	inventory[String(id)] = count(id) + 1
	save_game()
	return true


func use_bomb(id: StringName) -> bool:
	if count(id) <= 0:
		return false
	inventory[String(id)] = count(id) - 1
	stats["bombs"] = int(stats["bombs"]) + 1
	save_game()
	return true


func add_money(amount: int) -> void:
	money += amount
	changed.emit()


func rank_index(for_xp: int = -1) -> int:
	return mini((xp if for_xp < 0 else for_xp) / XP_PER_RANK, RANKS.size() - 1)


func rank_name() -> String:
	return RANKS[rank_index()]


func rank_progress() -> float:
	return 1.0 if rank_index() == RANKS.size() - 1 else float(xp % XP_PER_RANK) / XP_PER_RANK


## Maç sonucunu işler: ödül verir, istatistik ve skor tablosunu günceller.
func finish_match(result: String, kills: int, bombs_used: int, blue: int, red: int, team: int = 0) -> void:
	var score: int = kills * 150 + bombs_used * 200 + (500 if result == "win" else 0)
	var cash: int = 1500 if result == "win" else (750 if result == "draw" else 400)
	var gained: int = 250 if result == "win" else 100
	var old_rank: int = rank_index()
	money += cash
	xp += gained
	stats["matches"] = int(stats["matches"]) + 1
	stats["kills"] = int(stats["kills"]) + kills
	if result == "win":
		stats["wins"] = int(stats["wins"]) + 1
	add_score(player_name, score)
	last_match = {"result": result, "score": score, "bombs": bombs_used, "kills": kills, "cash": cash, "xp": gained,
		"blue": blue, "red": red, "team": team, "promoted": rank_index() > old_rank}
	save_game()


func add_score(who: String, score: int) -> void:
	scores.append({"name": who, "score": score})
	scores.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["score"]) > int(b["score"]))
	if scores.size() > MAX_SCORES:
		scores.resize(MAX_SCORES)


## 0 düşük, 1 orta, 2 yüksek.
func apply_quality() -> void:
	var q: int = int(settings["quality"])
	var vp: Viewport = get_viewport()
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][q]
	vp.scaling_3d_scale = [0.65, 0.85, 1.0][q]
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 4096][q], true)


func save_game() -> void:
	changed.emit()
	if not persist:
		return
	var f: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(to_dict()))
	saved.emit()


func to_dict() -> Dictionary:
	return {"name": player_name, "money": money, "xp": xp, "inventory": inventory,
		"scores": scores, "stats": stats, "settings": settings, "achievements": achievements}


func load_game() -> void:
	if OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
		settings["quality"] = 0
	elif OS.has_feature("web"):
		settings["quality"] = 1
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not data is Dictionary:
		return
	_apply_progress(data)
	settings.merge(data.get("settings", {}), true)
	scores = data.get("scores", [])
	achievements = data.get("achievements", {})


func _apply_progress(data: Dictionary) -> void:
	player_name = str(data.get("name", player_name)).left(16)
	money = int(data.get("money", money))
	xp = int(data.get("xp", xp))
	inventory.merge(data.get("inventory", {}), true)
	stats.merge(data.get("stats", {}), true)


## İnternetteki kayıtla birleştirir: XP'si çok olan taraf geçerlidir, başarımlar ve skorlar iki taraftan toplanır.
func merge_cloud(data: Dictionary) -> void:
	if int(data.get("xp", 0)) >= xp:
		_apply_progress(data)
	var other: Dictionary = data.get("achievements", {})
	for id: String in other:
		achievements[id] = maxi(int(achievements.get(id, 0)), int(other[id]))
	for s: Dictionary in data.get("scores", []):
		if not scores.any(func(o: Dictionary) -> bool: return o["name"] == s["name"] and int(o["score"]) == int(s["score"])):
			add_score(str(s["name"]), int(s["score"]))


func money_text(amount: int) -> String:
	var s: String = str(amount)
	var out: String = ""
	for i: int in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			out += ","
		out += s[i]
	return out
