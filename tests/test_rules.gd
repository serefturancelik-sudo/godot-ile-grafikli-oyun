extends Node
## Otomatik testler (ekransız çalışır):
## godot --headless --path . --fixed-fps 60 res://tests/test_rules.tscn -- [rules|play|match|touch|camera]

var passed: int = 0
var failed: int = 0


func check(ok: bool, what: String) -> void:
	print("  %s %s" % ["GEÇTİ" if ok else "KALDI", what])
	if ok:
		passed += 1
	else:
		failed += 1


func _ready() -> void:
	GameData.persist = false
	get_tree().current_scene = null
	run.call_deferred()


func run() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	var what: String = a[0] if a.size() > 0 else "rules"
	match what:
		"rules": test_rules()
		"play": await test_play()
		"match": await test_match()
		"touch": await test_touch()
		"camera": await test_camera()
	print("SONUÇ %s: %d geçti, %d kaldı" % [what, passed, failed])
	get_tree().quit(1 if failed else 0)


func test_rules() -> void:
	GameData.money = 600
	GameData.inventory = {"small": 0, "medium": 0, "big": 0}
	check(GameData.buy(&"medium") and GameData.money == 100 and GameData.count(&"medium") == 1, "satın alma parayı düşürür, bombayı ekler")
	check(not GameData.buy(&"big") and GameData.money == 100, "para yetmezse alınamaz")
	check(GameData.use_bomb(&"medium") and not GameData.use_bomb(&"medium"), "olmayan bomba kullanılamaz")
	var b: BombType = GameData.bomb(&"small")
	check(is_equal_approx(b.damage_at(0), b.max_damage) and b.damage_at(b.blast_radius) == 0.0, "hasar merkezde tam, kenarda sıfır")
	check(b.damage_at(2) > b.damage_at(6), "hasar mesafeyle azalır")
	check(GameData.rank_index(0) == 0 and GameData.rank_index(500) == 1 and GameData.rank_index(999999) == GameData.RANKS.size() - 1, "rütbe sınırları")
	check(GameData.money_text(2500) == "2,500" and GameData.money_text(1000000) == "1,000,000" and GameData.money_text(7) == "7", "para biçimi")
	GameData.scores = []
	for i: int in 12:
		GameData.add_score("x", (i * 37) % 100)
	check(GameData.scores.size() == 8 and int(GameData.scores[0]["score"]) >= int(GameData.scores[7]["score"]), "skor tablosu sıralı ve 8 satır")
	var nav: NavGrid = NavGrid.new(20, 20)
	nav.block(Rect2(-15, -1, 30, 2))
	var p: PackedVector3Array = nav.path(Vector3(0, 0, -8), Vector3(0, 0, 8))
	var clear: bool = p.size() > 16
	for q: Vector3 in p:
		clear = clear and nav.is_free(q)
	check(clear, "A* duvarın etrafından dolaşır")


func key(code: Key, down: bool) -> void:
	var e: InputEventKey = InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func mouse(down: bool) -> void:
	var e: InputEventMouseButton = InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	e.pressed = down
	e.position = Vector2(640, 300)
	Input.parse_input_event(e)


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func open_match() -> MatchManager:
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await get_tree().process_frame
	await get_tree().process_frame
	return get_tree().current_scene as MatchManager


## Gerçek tuş ve fare olaylarıyla oynar.
func test_play() -> void:
	GameData.money = 10000
	GameData.inventory = {"small": 2, "medium": 1, "big": 1}
	var g: MatchManager = await open_match()
	var pl: Player = g.player
	for s: Soldier in g.soldiers:
		if s != pl:
			s.set_physics_process(false)
	await wait(0.6)
	var z0: float = pl.global_position.z
	key(KEY_W, true)
	await wait(1.0)
	key(KEY_W, false)
	check(z0 - pl.global_position.z > 4.0, "W ile ileri yürür (%.1f m)" % (z0 - pl.global_position.z))
	key(KEY_SPACE, true)
	await wait(0.25)
	key(KEY_SPACE, false)
	check(pl.global_position.y > 0.8, "Boşluk ile zıplar")
	await wait(1.0)
	pl.global_position = Vector3(0, 0.1, 45)
	pl.yaw = 0.0
	var foe: Soldier = g.soldiers[-1]
	foe._protect = 0.0
	foe.global_position = Vector3(0, 0.1, 30)
	await wait(0.2)
	pl.camera.look_at(foe.global_position + Vector3.UP * 1.2)
	pl.pitch = pl.camera.rotation.x
	pl.yaw = pl.camera.rotation.y
	await wait(0.1)
	mouse(true)
	await wait(1.3)
	mouse(false)
	check(not foe.alive and g.score[0] == 1, "tüfekle düşman elenir ve skor artar")
	check(GameData.money == 10100, "eleme 100 $ kazandırır")
	key(KEY_2, true)
	key(KEY_2, false)
	await wait(0.2)
	check(pl.slot == Player.Slot.ROCKET, "2 tuşu roketatarı seçer")
	pl.yaw = 0.0
	pl.pitch = -0.04
	mouse(true)
	await wait(0.1)
	mouse(false)
	check(GameData.count(&"small") == 1, "roket envanterden düşer")
	await wait(3.0)
	key(KEY_3, true)
	key(KEY_3, false)
	pl.pitch = -0.12
	pl.global_position = Vector3(0, 0.1, 60)
	await wait(0.3)
	mouse(true)
	await wait(0.1)
	mouse(false)
	check(g.strike != null, "hava saldırısı çağrılır")
	var target: Vector3 = g.strike_target
	await wait(8.0)
	check(g.strike == null and g.radiation_at(target) > 0.0, "orta bomba radyasyon alanı bırakır")
	key(KEY_B, true)
	key(KEY_B, false)
	await wait(0.05)
	await get_tree().process_frame
	check(get_tree().paused, "B mağazayı açar ve oyunu durdurur")
	key(KEY_B, true)
	key(KEY_B, false)
	for i: int in 3:
		await get_tree().process_frame
	check(not get_tree().paused, "B mağazayı kapatır")
	key(KEY_4, true)
	key(KEY_4, false)
	await wait(1.3)
	mouse(true)
	await wait(0.1)
	mouse(false)
	check(g.danger, "büyük bomba fırlatılır")
	pl.global_position = g.arena.bunkers[0].position + Vector3(0, 0.1, 1)
	foe = g.soldiers[-2]
	foe._protect = 0.0
	pl._protect = 0.0
	while g.danger:
		await wait(0.2)
	check(pl.alive, "sığınaktaki oyuncu hayatta kalır")
	check(not foe.alive, "dışarıdaki düşman elenir")
	await wait(9.0)
	check(g.arena.ruined_world and not g.arena.bunkers[0].closed and not g.frozen, "harita yıkılır, kapılar açılır, oyun sürer")


## Botlar baştan sona bir maç oynar.
func test_match() -> void:
	var g: MatchManager = await open_match()
	Engine.time_scale = 1.0
	var sheltered: int = -1
	var alive_before: int = 0
	g.player._protect = 1e9
	while is_instance_valid(g) and g.running:
		if g.danger and g.big_timer < 0.4:
			sheltered = 0
			alive_before = 0
			for s: Soldier in g.soldiers:
				if s.alive and s != g.player:
					alive_before += 1
					sheltered += int(g.arena.is_sheltered(s.global_position))
		await wait(0.1)
	check(sheltered >= 0, "kırmızı takım büyük bombayı fırlattı")
	check(sheltered >= alive_before * 0.7, "botlar sığınağa kaçtı (%d/%d)" % [sheltered, alive_before])
	var total: int = int(GameData.last_match["blue"]) + int(GameData.last_match["red"])
	check(total >= 12, "takımlar gerçekten savaştı (%d - %d)" % [GameData.last_match["blue"], GameData.last_match["red"]])
	await wait(4.0)
	check(get_tree().current_scene is VictoryScreen, "sonuç ekranı açıldı")


## Arayüz koordinatını pencere pikseline çevirir (ekransız modda pencere 64x64'tür).
func px(p: Vector2) -> Vector2:
	return get_tree().root.get_final_transform() * p


func touch(id: int, pos: Vector2, down: bool) -> void:
	var e: InputEventScreenTouch = InputEventScreenTouch.new()
	e.index = id
	e.position = px(pos)
	e.pressed = down
	Input.parse_input_event(e)


## Telefon denetimleri: aynı anda çubukla yürü, ekranı kaydır, ateş et.
func test_touch() -> void:
	var g: MatchManager = await open_match()
	var pl: Player = g.player
	g.touch_mode = true
	pl._protect = 1e9
	var layer: CanvasLayer = CanvasLayer.new()
	var t: TouchControls = TouchControls.new()
	t.player = pl
	layer.add_child(t)
	g.add_child(layer)
	await wait(0.5)
	var z0: float = pl.global_position.z
	touch(0, Vector2(150, t.size.y - 200), true)
	var d: InputEventScreenDrag = InputEventScreenDrag.new()
	d.index = 0
	d.position = px(Vector2(150, t.size.y - 280))
	Input.parse_input_event(d)
	touch(1, t._fire_pos(), true)
	await wait(0.8)
	check(z0 - pl.global_position.z > 3.0, "sol çubuk yürütür (%.1f m)" % (z0 - pl.global_position.z))
	check(pl.ammo < Soldier.MAG_SIZE, "ateş düğmesi yürürken çalışır")
	touch(0, Vector2(150, 400), false)
	touch(1, t._fire_pos(), false)
	var yaw0: float = pl.yaw
	touch(2, Vector2(800, 300), true)
	d = InputEventScreenDrag.new()
	d.index = 2
	d.position = px(Vector2(860, 300))
	d.relative = px(Vector2(60, 0))
	Input.parse_input_event(d)
	await wait(0.1)
	check(pl.yaw < yaw0 - 0.1 and pl.touch_move == Vector2.ZERO and not pl.touch_fire, "kaydırınca bakış döner, bırakınca durur")


## Yürürken kamera akıcı mı? 144 Hz ekran gibi çalıştır: --fixed-fps 144
func test_camera() -> void:
	var g: MatchManager = await open_match()
	var pl: Player = g.player
	for s: Soldier in g.soldiers:
		if s != pl:
			s.set_physics_process(false)
			s.global_position.x = 50.0
	await wait(0.6)
	# 1) Açık yolda sabit hızla yürürken her karedeki adım eşit olmalı
	pl.global_position = Vector3(0, 0.05, 50)
	pl.yaw = 0.0
	await wait(0.3)
	key(KEY_W, true)
	await wait(0.6)
	var r: Vector2 = await camera_steps(pl, 120)
	key(KEY_W, false)
	check(r.x > r.y * 0.7, "açık yolda kamera titremez (adım %.3f - %.3f m)" % [r.x, r.y])
	# 2) Binanın köşesinden yana yürü: kamera duvara denk gelince zıplamadan yaklaşmalı
	pl.global_position = Vector3(7.5, 0.05, 11.2)
	await wait(0.5)
	key(KEY_D, true)
	r = await camera_steps(pl, 300)
	key(KEY_D, false)
	var speed: float = r.y / get_process_delta_time()
	check(speed < 45.0, "duvar kenarında kamera zıplamaz, kayar (en hızlı %.0f m/sn)" % speed)


## n kare boyunca kameranın en küçük ve en büyük adımını ölçer.
func camera_steps(pl: Player, n: int) -> Vector2:
	var r: Vector2 = Vector2(INF, 0)
	await get_tree().process_frame
	var last: Vector3 = pl.camera.global_position
	for i: int in n:
		await get_tree().process_frame
		var step: float = pl.camera.global_position.distance_to(last)
		last = pl.camera.global_position
		r = Vector2(minf(r.x, step), maxf(r.y, step))
	return r
