class_name MatchManager
extends Node3D
## Maçın beyni: süre, skor, takımlar, patlamalar, radyasyon ve büyük bomba senaryosu.
## Arayüzü tanımaz; olanları Events sinyalleriyle duyurur (Mediator deseni).

const MATCH_SECONDS: float = 300.0
const SCORE_LIMIT: int = 60
const RESPAWN_SECONDS: float = 4.0
const BIG_COUNTDOWN: float = 25.0
const DOOR_CLOSE_AT: float = 3.0
## Kırmızı takım, sürenin bu anında kendi büyük bombasını fırlatır.
const RED_LAUNCH_AT: float = 150.0

var arena: Arena
var player: Player
var my_team: int = 0
## Bu cihaz hakem mi? Tek oyunculuda ve oda kurucusunda doğru.
var host: bool = true
## Mağaza veya duraklatma penceresi açık.
var menu_open: bool = false
## Diğer oyuncuların haritayı yüklemesi bekleniyor.
var waiting: bool = true
var soldiers: Array[Soldier] = []
var score: Array[int] = [0, 0]
var time_left: float = MATCH_SECONDS
var running: bool = false
## Sinematik sırasında askerler donar.
var frozen: bool = false
var touch_mode: bool = false
## Büyük bomba havada: herkes sığınağa!
var danger: bool = false
var big_timer: float = 0.0
var strike: AirStrike
var strike_target: Vector3 = Vector3.INF
var fallout_left: float = 0.0
var _zones: Array[Dictionary] = []  # {pos, radius, left, node}
var _respawns: Dictionary = {}
var _big_by: Soldier
var _big_bomb: BombType
var _doors_closed: bool = false
var _red_launched: bool = false
var _was_inside: bool = true
var _cine: Camera3D
var _ash: CPUParticles3D


func _ready() -> void:
	touch_mode = DisplayServer.is_touchscreen_available() and (OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios") or OS.has_feature("web_macos") or _web_touch())  # iPad kendini Mac olarak tanıtır
	host = not Net.is_client()
	if not Net.active():
		Net.start_solo()
	arena = Arena.new()
	arena.map = MapDef.ALL[Net.map]
	add_child(arena)
	for r: Dictionary in Net.roster:
		if r["peer"] == Net.my_id():
			my_team = r["team"]
	for r: Dictionary in Net.roster:
		_add_soldier(r)
	_cine = Camera3D.new()
	_cine.far = 900.0
	_cine.fov = 65.0
	add_child(_cine)
	player.camera.make_current()
	add_child(Hud.new().setup(self))
	Sfx.stop_loops()
	Sfx.music("music_battle")
	frozen = true
	if not touch_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if Net.active():
		Net.match_ready(self)
	else:
		begin()


## Tabletlerdeki Chrome siteyi "masaüstü" diye açar ve kendini Linux bilgisayar olarak tanıtır.
## O yüzden tarayıcıya ana işaretçinin parmak olup olmadığı sorulur.
static func _web_touch() -> bool:
	return OS.has_feature("web") and bool(JavaScriptBridge.eval("matchMedia('(pointer: coarse)').matches"))


## Herkes hazır: savaş başlar.
func begin() -> void:
	if running:
		return
	waiting = false
	frozen = false
	running = true
	await get_tree().create_timer(0.4).timeout
	Events.banner.emit("MAÇ BAŞLADI!", "%s TAKIMDASIN" % ("MAVİ" if my_team == 0 else "KIRMIZI"), Color.WHITE, 3.0)
	Events.chat.emit("Takım", "Hadi bombaları hazırlayın!", Soldier.TEAM_COLORS[my_team])


func _add_soldier(r: Dictionary) -> void:
	var s: Soldier
	if r["peer"] == Net.my_id():
		player = Player.new()
		s = player
	elif host and r["peer"] == 0:
		s = Bot.new()
	else:
		s = NetSoldier.new()
	s.id = soldiers.size()
	s.peer = r["peer"]
	add_child(s)
	s.setup(self, r["team"], r["index"], r["name"])
	soldiers.append(s)


## Seçilen zorluk rakip botlara uygulanır; takımda insan rakip varsa iki tarafa da.
func bot_level(team: int) -> int:
	return Net.level if Net.active() or team != my_team else 1


func _process(delta: float) -> void:
	if not running:
		return
	if not frozen:
		time_left -= delta
		if host and time_left <= RED_LAUNCH_AT and not _red_launched and not danger:
			_red_launched = true
			use_bomb(soldiers[-1], Vector3.ZERO, Vector3.ZERO, GameData.bomb(&"big"))
		if danger:
			_tick_big(delta)
		_tick_radiation(delta)
		_tick_respawns(delta)
		if host and ((time_left <= 0.0 and not danger) or maxi(score[0], score[1]) >= SCORE_LIMIT):
			finish()
	if strike and not is_instance_valid(strike):
		strike = null
		strike_target = Vector3.INF
	if _ash:
		_ash.global_position = get_viewport().get_camera_3d().global_position + Vector3.UP * 2.0


# ---------------------------------------------------------------- Skor ve ölüm

func on_death(victim: Soldier, killer: Soldier, weapon: String) -> void:
	_respawns[victim] = RESPAWN_SECONDS
	Net.died(victim, killer, weapon)
	var valid: bool = killer != null and is_instance_valid(killer) and killer != victim
	Events.kill_feed.emit(killer.display_name if valid else "Çevre", killer.team if valid else -1, weapon, victim.display_name, victim.team)
	if valid and killer.team != victim.team:
		if host:  # katılanlarda skor ve eleme sayısı anlık görüntüyle gelir
			killer.kills += 1
			score[killer.team] += 1
		elif killer == player:
			Events.hit_confirmed.emit(true)
		if killer == player:
			GameData.add_money(100)
			Events.player_kill.emit(weapon, weapon == "TÜFEK" and player.last_head, player.sliding > 0.0)


func _tick_respawns(delta: float) -> void:
	for s: Soldier in _respawns.keys():
		_respawns[s] -= delta
		if host and _respawns[s] <= 0.0 and not danger:
			respawn(s)
			Net.respawned(s)


func respawn(s: Soldier) -> void:
	_respawns.erase(s)
	s.respawn()


func respawn_time(s: Soldier) -> float:
	return maxf(0.0, _respawns.get(s, 0.0))


# ---------------------------------------------------------------- Bombalar

## Bomba şu an kullanılamıyorsa nedenini, kullanılabiliyorsa boş yazı döndürür.
func refusal(bomb: BombType) -> String:
	if bomb.delivery == BombType.Delivery.AIR_STRIKE and strike != null:
		return "Uçak zaten yolda, bekle!"
	if bomb.delivery == BombType.Delivery.SILO and (danger or time_left < 5.0):
		return "Silo şu an fırlatma yapamaz."
	return ""


## Bombayı başlatır; kurucuysa diğer cihazlara da haber verir.
func use_bomb(by: Soldier, from: Vector3, target: Vector3, bomb: BombType) -> void:
	Net.bomb_used(by, from, target, bomb)
	match bomb.delivery:
		BombType.Delivery.ROCKET:
			fire_rocket(by, from, target, bomb)
		BombType.Delivery.AIR_STRIKE:
			call_air_strike(by, target, bomb)
		BombType.Delivery.SILO:
			launch_big(by, bomb)


func fire_rocket(by: Soldier, from: Vector3, target: Vector3, bomb: BombType) -> void:
	var r: Rocket = Rocket.new()
	add_child(r)
	r.start(by, from, target, bomb)
	Sfx.play_at("rocket", from, 4.0)
	Events.chat.emit(by.display_name, "Mini nuke ateşlendi!", Soldier.TEAM_COLORS[by.team])


func call_air_strike(by: Soldier, target: Vector3, bomb: BombType) -> void:
	strike = AirStrike.new()
	add_child(strike)
	strike.start(by, target, bomb)
	strike_target = target
	Events.chat.emit("Hava Kuvvetleri", "Koordinat alındı, uçak yolda.", Color(0.45, 0.75, 1.0))


## Küçük ve orta bombanın patlaması: hasar mesafeyle azalır, sığınaktakiler etkilenmez.
func explode(pos: Vector3, bomb: BombType, by: Soldier) -> void:
	if not host:
		return  # patlamanın yerini kurucu bildirir
	show_explosion(pos, bomb)
	Net.exploded(pos, bomb)
	for s: Soldier in soldiers:
		if not s.alive or arena.is_sheltered(s.global_position):
			continue
		var friendly: bool = by != null and s.team == by.team and s != by
		var dmg: float = bomb.damage_at(s.global_position.distance_to(pos))
		if dmg <= 0.0 or friendly:
			continue
		s.take_damage(dmg * (0.5 if s == by else 1.0), by, bomb.title + " NÜKLEER")
		if by == player and s != player:
			Events.hit_confirmed.emit(not s.alive)


## Patlamanın görüntüsü, sesi, radyasyonu ve haritadaki yıkımı.
func show_explosion(pos: Vector3, bomb: BombType) -> void:
	var medium: bool = bomb.delivery == BombType.Delivery.AIR_STRIKE
	MushroomCloud.spawn(self, Vector3(pos.x, 0.0 if medium else maxf(0.0, pos.y - 0.6), pos.z), bomb.cloud_height, 9.0 if medium else 4.2)
	Fx.scorch(self, pos, bomb.blast_radius * 0.75)
	Sfx.play_at("boom_medium" if medium else "boom_small", pos + Vector3.UP * 2, 16.0 if medium else 10.0)
	var near: float = clampf(1.0 - player.global_position.distance_to(pos) / (bomb.blast_radius * 5.0), 0.0, 1.0)
	Events.shake.emit((0.9 if medium else 0.5) * near + 0.05, 2.2 if medium else 0.7)
	if medium:
		strike = null
		strike_target = Vector3.INF
		Events.banner.emit("DİKKAT: NÜKLEER PATLAMA!", "ORTA BOMBA", Color(1, 0.35, 0.3), 3.5)
		Events.flash.emit(Color(1, 0.9, 0.75, 0.7 * near + 0.1), 1.2)
		Events.chat.emit("Sistem", "ORTA bomba patladı! Radyasyondan uzak durun!", Color(1, 0.9, 0.5))
		_add_zone(pos, bomb.blast_radius * 0.8, bomb.radiation_seconds)
	arena.destroy_in_radius(pos, bomb.blast_radius)


# ---------------------------------------------------------------- Radyasyon

func _add_zone(pos: Vector3, radius: float, seconds: float) -> void:
	var haze: CPUParticles3D = Fx.smoke_burst(26, 7.0, 0.6, Color(0.72, 0.78, 0.22, 0.26))
	haze.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	haze.emission_sphere_radius = radius * 0.7
	haze.lifetime = 6.0
	add_child(haze)
	haze.global_position = pos * Vector3(1, 0, 1) + Vector3.UP * 0.6
	_zones.append({"pos": pos, "radius": radius, "left": seconds, "node": haze})


func _tick_radiation(delta: float) -> void:
	fallout_left = maxf(0.0, fallout_left - delta)
	for z: Dictionary in _zones.duplicate():
		z["left"] -= delta
		if z["left"] <= 0.0:
			(z["node"] as CPUParticles3D).emitting = false
			get_tree().create_timer(6.0).timeout.connect((z["node"] as Node).queue_free)
			_zones.erase(z)


## Noktadaki doz (saniyedeki hasar).
func radiation_at(p: Vector3) -> float:
	if arena.is_sheltered(p):
		return 0.0
	var dose: float = 1.5 if fallout_left > 0.0 else 0.0
	for z: Dictionary in _zones:
		if Vector2(p.x - z["pos"].x, p.z - z["pos"].z).length() < z["radius"]:
			dose += 9.0
	return dose


func radiation_left(p: Vector3) -> float:
	var left: float = fallout_left
	for z: Dictionary in _zones:
		if Vector2(p.x - z["pos"].x, p.z - z["pos"].z).length() < z["radius"]:
			left = maxf(left, z["left"])
	return left


# ---------------------------------------------------------------- Büyük bomba

func launch_big(by: Soldier, bomb: BombType) -> void:
	danger = true
	big_timer = BIG_COUNTDOWN
	_big_by = by
	_big_bomb = bomb
	_doors_closed = false
	Events.banner.emit("BÜYÜK BOMBA FIRLATILDI! - KAÇIN!", "%s ateşledi" % by.display_name, Color(1, 0.25, 0.2), 5.0)
	Events.chat.emit("ANONS", "BÜYÜK BOMBA ATEŞLENDİ! SIĞINAKLARA GİRİN!", Color(1, 0.35, 0.3))
	Sfx.set_loop("siren", true, -8.0)
	for b: Bunker in arena.bunkers:
		b.set_alarm(true)
	arena.silo.launch()
	await _cinematic(arena.silo.position + Vector3(23, 2.6, 5), arena.silo.position + Vector3(20, 2.2, -2), arena.silo.position + Vector3(0, 7.5, 0), 5.0)
	arena.mood.go("alarm", 3.0)


func _tick_big(delta: float) -> void:
	big_timer -= delta
	if big_timer <= DOOR_CLOSE_AT and not _doors_closed:
		_doors_closed = true
		for b: Bunker in arena.bunkers:
			b.set_closed(true, DOOR_CLOSE_AT - 0.4)
	_check_door_slide()
	if host and big_timer <= 0.0:
		Net.detonated()
		detonate()


## Kapı inerken kayarak içeri girdiyse: başarım.
func _check_door_slide() -> void:
	var inside: bool = arena.is_sheltered(player.global_position)
	if inside and not _was_inside and player.sliding > 0.0 and arena.nearest_bunker(player.global_position).closing():
		Events.player_door_slide.emit()
		_door_moment()
	_was_inside = inside


## Kapının altından geçiş anı: kıvılcım, sarsıntı ve (tek oyuncuda) kısa ağır çekim.
func _door_moment() -> void:
	Events.shake.emit(0.25, 0.5)
	Fx.impact(self, player.global_position + Vector3.UP * 0.9, Vector3.UP, Color(1.0, 0.7, 0.25))
	if Net.active():
		return
	Engine.time_scale = 0.3
	await get_tree().create_timer(0.75, true, false, true).timeout
	Engine.time_scale = 1.0


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func detonate() -> void:
	danger = false
	if player.alive and arena.is_sheltered(player.global_position):
		Events.player_sheltered.emit()
	Sfx.set_loop("siren", false)
	Sfx.play("boom_big", 6.0)
	Events.flash.emit(Color(1, 0.97, 0.9, 0.9), 1.4)
	Events.banner.emit("KRİTİK UYARI: BÜYÜK BOMBA PATLADI!", "TÜM HARİTA ETKİLENDİ", Color(1, 0.25, 0.2), 6.0)
	MushroomCloud.spawn(self, Vector3.ZERO, _big_bomb.cloud_height, 9.5)
	arena.mood.go("sunset", 0.4)
	Events.shake.emit(1.0, 4.0)
	for s: Soldier in soldiers:
		if s.alive and not arena.is_sheltered(s.global_position):
			s.take_damage(_big_bomb.max_damage, _big_by, "BÜYÜK NÜKLEER")
	get_tree().create_timer(1.6).timeout.connect(arena.apocalypse)
	await _cinematic(Vector3(92, 64, 130), Vector3(68, 72, 146), Vector3(0, 55, 0), 7.4)
	fallout_left = _big_bomb.radiation_seconds
	if _ash == null:
		_ash = Fx.ash(self)
	for b: Bunker in arena.bunkers:
		b.set_alarm(false)
		b.set_closed(false)
	Events.chat.emit("Sistem", "Harita temizlendi. Krater bölgesini keşfedin!", Color(1, 0.95, 0.8))


## Kamerayı a'dan b'ye kaydırır, bu sırada savaşı dondurur.
func _cinematic(a: Vector3, b: Vector3, target: Vector3, seconds: float) -> void:
	frozen = true
	_cine.make_current()
	var t: Tween = create_tween()
	t.tween_method(func(f: float) -> void:
		var jitter: Vector3 = Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * 0.12 * (1.0 - f)
		_cine.look_at_from_position(a.lerp(b, f) + jitter, target), 0.0, 1.0, seconds)
	await t.finished
	frozen = false
	if running:
		player.camera.make_current()


# ---------------------------------------------------------------- Maç sonu

func finish() -> void:
	if not running:
		return
	Net.finished()
	Net.match_over()
	running = false
	menu_open = false
	get_tree().paused = false
	frozen = true
	var result: String = "draw" if score[0] == score[1] else ("win" if score[my_team] > score[1 - my_team] else "lose")
	GameData.finish_match(result, player.kills, player.bombs_used, score[0], score[1], my_team)
	Events.match_finished.emit(result, Net.map, Net.level, Net.active())
	Events.banner.emit("MAÇ BİTTİ!", "%d - %d" % score, Color(1, 0.85, 0.3), 3.0)
	Sfx.stop_loops()
	await get_tree().create_timer(2.6).timeout
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/victory.tscn")


func leave() -> void:
	running = false
	Net.leave()
	Sfx.stop_loops()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
