extends Node
## Otomatik testler (ekransız çalışır):
## godot --headless --path . --fixed-fps 60 res://tests/test_rules.tscn -- [rules|play|match|touch|camera|slide|achieve|maps|level|host|client]
## host ve client aynı anda iki ayrı işlemde açılır; bkz. tests/ag_testi.sh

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
	Achievements.active = false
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
		"slide": await test_slide()
		"achieve": await test_achieve()
		"maps": await test_maps()
		"level": await test_level(int(a[1]), int(a[2]))
		"host": await test_host()
		"client": await test_client()
		"google": await test_google()
		"look": test_look()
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
	# Tarayıcıda Godot event.relative'i iki parmakta yanlış verir: kamera ona güvenmemeli
	touch(3, Vector2(150, t.size.y - 200), true)
	var most: float = 0.0
	for k: int in 15:
		var before: float = pl.yaw
		for f: Array in [[3, Vector2(150 + k, t.size.y - 220)], [2, Vector2(864 + 4 * k, 300)]]:
			d = InputEventScreenDrag.new()
			d.index = f[0]
			d.position = px(f[1])
			d.relative = px(Vector2(-600, 250) if f[0] == 3 else Vector2(600, -250))
			Input.parse_input_event(d)
		await wait(0.03)
		most = maxf(most, absf(wrapf(pl.yaw - before, -PI, PI)))
	check(most > 0.005 and most < 0.15, "iki parmakta kamera sıçramıyor (en büyük adım %.3f)" % most)


## Kayma: hareket, inen kepengin altından geçiş ve başarımı.
func test_slide() -> void:
	Achievements.active = true
	GameData.achievements = {}
	GameData.money = 0
	GameData.inventory = {"small": 0, "medium": 0, "big": 1}
	var g: MatchManager = await open_match()
	g._red_launched = true
	var pl: Player = g.player
	for s: Soldier in g.soldiers:
		if s != pl:
			s.set_physics_process(false)
			s._protect = 1e9
	pl._protect = 1e9
	pl.global_position = Vector3(0, 0.1, 50)
	pl.yaw = 0.0
	await wait(0.4)
	var z0: float = pl.global_position.z
	key(KEY_C, true)
	key(KEY_C, false)
	await wait(0.35)
	check(pl.sliding > 0.0 and pl.model.sliding and pl.model._low > 0.9 and (pl._shape.shape as CapsuleShape3D).height < 1.0, "C ile yere yatıp kayar")
	await wait(0.8)
	check(pl.sliding <= 0.0 and not pl.model.sliding and z0 - pl.global_position.z > 5.0, "kayma biter, ayağa kalkar (%.1f m)" % (z0 - pl.global_position.z))
	var b: Bunker = g.arena.bunkers[0]
	var start: Vector3 = b.to_global(Vector3(0, 0.1, -Bunker.D / 2 - 3.0))
	var dir: Vector3 = b.global_basis.z
	b.set_closed(true, 2.6)
	await until(func() -> bool: return b.gap < 1.7, 3.0)
	pl.global_position = start
	pl.yaw = atan2(-dir.x, -dir.z)
	key(KEY_W, true)
	await wait(0.45)
	check(not b.contains(pl.global_position), "kapı yarı kapalıyken ayakta girilemez")
	key(KEY_W, false)
	b.set_closed(false, 0.1)
	await wait(0.4)
	pl.global_position = start
	g.danger = true
	g.big_timer = MatchManager.DOOR_CLOSE_AT + 0.05
	g._was_inside = false
	await until(func() -> bool: return b.closing() and b.gap < 1.8, 4.0)
	check(b.gap > 1.0, "kapı aşağı iner (%.2f m açık)" % b.gap)
	key(KEY_C, true)
	key(KEY_C, false)
	await until(func() -> bool: return Achievements.unlocked("son_saniye"), 2.0)
	check(b.contains(pl.global_position) and Achievements.unlocked("son_saniye"), "kapanan kapının altından kayarak girer, SON SANİYE başarımı açılır")
	g.danger = false  # gerçek bomba yok, patlama beklenmesin
	await wait(1.6)
	check(b.gap == 0.0 and pl.sliding <= 0.0 and Engine.time_scale == 1.0 and GameData.money >= 2000, "kapı kapanır, ağır çekim biter, ödül gelir")


## Başarım kuralları, kart kuyruğu ve fare süzgeci.
func test_achieve() -> void:
	Achievements.active = true
	GameData.achievements = {}
	GameData.money = 0
	GameData.stats["maps"] = 0
	var ids: Dictionary = {}
	for a: Dictionary in Achievements.LIST:
		ids[a["id"]] = true
		check(ResourceLoader.exists("res://assets/ui/%s.svg" % a["icon"]) and a["goal"] > 0, "%s tanımı geçerli" % a["title"])
	check(ids.size() == Achievements.LIST.size(), "başarım kimlikleri benzersiz")
	Events.player_kill.emit("TÜFEK", true, false)
	check(Achievements.unlocked("ilk") and GameData.money == 200 and Achievements.progress("kafa") == 1, "ilk eleme başarımı ve ödülü")
	Events.player_died.emit()
	for i: int in 4:
		Events.player_kill.emit("TÜFEK", false, false)
	check(not Achievements.unlocked("seri"), "ölünce seri sıfırlanır")
	Events.player_kill.emit("TÜFEK", false, true)
	check(Achievements.unlocked("seri") and Achievements.unlocked("kayan") and GameData.money == 1900, "5'li seri ve kayarak eleme; ödül bir kez verilir")
	for i: int in 3:
		Events.match_finished.emit("win", i, 2, false)
	check(Achievements.unlocked("gezgin") and Achievements.unlocked("zor") and not Achievements.unlocked("dost") and Achievements.progress("efsane") == 3, "maç sonu başarımları")
	await get_tree().process_frame
	await get_tree().process_frame
	var cards: Callable = func() -> int: return Achievements.get_children().filter(func(n: Node) -> bool: return n is AchievementCard and not n.is_queued_for_deletion()).size()
	check(cards.call() == 1 and Achievements._queue.size() >= 3, "kartlar üst üste binmez, sırayla oynar")
	check(await until(func() -> bool: return Achievements._queue.is_empty() and cards.call() == 0, 60.0), "bütün kartlar oynayıp kapanır")
	var m: MouseLook = MouseLook.new()
	m.web = true
	check(m.waiting() and not m.update(0.016, true) and not m.waiting(), "tıklayınca bakış açılır")
	m.is_spike(8.0)
	check(m.is_spike(640.0) and not m.is_spike(9.0), "tarayıcının dev fare sıçraması süzülür")
	var fast: bool = true
	for v: float in [15.0, 40.0, 80.0, 140.0, 200.0]:
		fast = fast and not m.is_spike(v)
	check(fast, "gerçek hızlı dönüş engellenmez")
	check(m.update(0.016, false) and m.waiting(), "Esc ile kilit kaybı fark edilir")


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


## Her haritada iki üs, sığınaklar ve eşyalar birbirine ulaşabilmeli.
func test_maps() -> void:
	for i: int in MapDef.ALL.size():
		GameData.settings["map"] = i
		var g: MatchManager = await open_match()
		var a: Arena = g.arena
		var ok: bool = true
		for t: int in 2:
			for n: int in Net.TEAM_SIZE:
				var from: Vector3 = a.spawn_point(t, n)
				ok = ok and a.nav.is_free(from)
				for goal: Vector3 in [a.spawn_point(1 - t, n), a.bunkers[0].position, a.bunkers[1].position]:
					var p: PackedVector3Array = a.nav.path(from, goal)
					ok = ok and p.size() > 5 and p[-1].distance_to(goal) < 4.0
		check(ok, "%s: doğuş noktaları açık, iki üs ve sığınaklar bağlantılı" % MapDef.ALL[i]["name"])
		var near: int = 0
		await wait(24.0)
		for s: Soldier in g.soldiers:
			near += int(s != g.player and absf(s.global_position.z) < 60.0)
		check(near >= 7, "%s: botlar cepheye ulaşır (%d/11)" % [MapDef.ALL[i]["name"], near])


## Hareketsiz oyuncu, seçilen zorlukta ne kadar hasar alıyor? Botların farkını ölçer.
func test_level(level: int, map: int) -> void:
	GameData.settings["difficulty"] = level
	GameData.settings["map"] = map
	var g: MatchManager = await open_match()
	g._red_launched = true
	g.player._protect = 1e9
	while g.time_left > 60.0 and g.running:
		await wait(0.5)
	print("ZORLUK %s, harita %d: mavi %d - kırmızı %d" % [Bot.LEVEL_NAMES[level], map, g.score[0], g.score[1]])


func until(what: Callable, seconds: float) -> bool:
	var t: float = 0.0
	while not what.call() and t < seconds:
		await wait(0.05)
		t += 0.05
	return what.call()


func net_match() -> MatchManager:
	await until(func() -> bool: return get_tree().current_scene is MatchManager and Net.game == get_tree().current_scene and Net.game.running, 40.0)
	return Net.game


func test_host() -> void:
	GameData.player_name = "Kurucu"
	GameData.settings["map"] = 1
	Net.host_room()
	Net.code = "123456"
	Net._connect_signal(Net.ROOM_PREFIX + "123456")
	check(await until(func() -> bool: return Net.players.size() == 2, 20.0), "oda kurulur, ikinci oyuncu girer")
	check(Net.players.values().all(func(p: Dictionary) -> bool: return p["team"] == 0), "arkadaş kurucuyla aynı takımda başlar")
	Net.set_match(2, 2)
	check(await until(func() -> bool: return Net._team_count(1) == 1, 5.0), "arkadaş lobide takım değiştirebilir")
	Net.start_match()
	var g: MatchManager = await net_match()
	check(g.running and g.my_team == 0 and g.soldiers[6] is NetSoldier and g.soldiers[1] is Bot, "maç başlar, konuk kırmızı takımda, boş yerler bot")
	for s: Soldier in g.soldiers:
		if not s is NetSoldier and s != g.player:
			s.set_physics_process(false)
	var guest: NetSoldier = g.soldiers[6]
	var from: Vector3 = guest.global_position
	check(await until(func() -> bool: return guest.global_position.distance_to(from) > 4.0, 8.0), "konuğun yürüyüşü kurucuda görünür")
	g.soldiers[3]._protect = 0.0
	g.soldiers[3].global_position = Vector3(0, 0.1, -40)
	check(await until(func() -> bool: return g.score[1] == 1, 12.0), "konuğun tüfeğiyle elenen bot kurucuda sayılır (canı kurucu hesaplar)")
	check(await until(func() -> bool: return g.strike != null, 8.0), "konuğun hava saldırısı kurucuda başlar")
	await until(func() -> bool: return g.strike == null, 10.0)
	check(g._zones.size() == 1, "orta bomba patlar")
	guest._protect = 0.0
	guest.take_damage(500.0, g.player, "TÜFEK")
	var life: int = guest.lives
	check(not guest.alive and await until(func() -> bool: return guest.alive and guest.lives == life + 1, 8.0), "konuk elenir ve yeniden doğar")
	check(await until(func() -> bool: return g.danger, 8.0), "konuğun büyük bombası kurucuda fırlar")
	check(await until(func() -> bool: return g.arena.ruined_world and not g.frozen, 50.0), "büyük bomba patlar, harita küle döner")
	g._red_launched = true
	g.time_left = 0.1
	check(await until(func() -> bool: return get_tree().current_scene is VictoryScreen, 8.0) and Net.players.size() == 2, "maç biter, oda açık kalır")
	await wait(3.0)  # konuk da sonuç ekranını görsün
	Net.start_match()
	g = await net_match()
	guest = g.soldiers[6]
	check(await until(func() -> bool: return guest.peer == 0, 20.0) and not guest.remote, "konuk çıkınca yerini bot alır")
	from = guest.global_position
	await wait(5.0)
	check(guest.global_position.distance_to(from) > 3.0, "yerine geçen bot oynamaya devam eder")


func test_client() -> void:
	GameData.player_name = "Konuk"
	GameData.money = 10000
	GameData.inventory = {"small": 2, "medium": 1, "big": 1}
	await wait(2.0)
	Net.join_room("123456")
	check(await until(func() -> bool: return Net.players.size() == 2, 20.0), "kodla odaya girilir")
	check(await until(func() -> bool: return Net.map == 2 and Net.level == 2, 5.0), "kurucunun harita ve zorluk seçimi gelir")
	Net.switch_team()
	var g: MatchManager = await net_match()
	var pl: Player = g.player
	check(g.my_team == 1 and pl.global_position.z < -60.0 and g.soldiers[0].display_name == "Kurucu" and g.arena.map["snow"], "kırmızı üste, doğru haritada doğar")
	await wait(1.0)
	key(KEY_W, true)
	await wait(1.6)
	key(KEY_W, false)
	var foe: Soldier = g.soldiers[3]
	check(await until(func() -> bool: return foe.global_position.distance_to(Vector3(0, 0.1, -40)) < 0.5, 10.0), "botların yeri konukta güncellenir")
	pl.global_position = Vector3(0, 0.1, -54)
	pl.yaw = PI
	await wait(0.4)
	pl.camera.look_at(foe.global_position + Vector3.UP * 1.2)
	pl.pitch = pl.camera.rotation.x
	pl.yaw = pl.camera.rotation.y
	await wait(0.2)
	mouse(true)
	await until(func() -> bool: return not foe.alive, 4.0)
	mouse(false)
	await wait(0.4)
	check(not foe.alive and g.score[1] == 1 and pl.kills == 1 and GameData.money == 10100, "eleme, skor ve 100 $ konuğa işler")
	pl.select(2)
	pl.pitch = -0.12
	await wait(1.0)
	mouse(true)
	await wait(0.1)
	mouse(false)
	check(await until(func() -> bool: return g.strike != null, 3.0) and GameData.count(&"medium") == 0, "hava saldırısı isteği kabul edilir")
	Net.ask_bomb(GameData.bomb(&"medium"), pl.eye(), Vector3.ZERO)
	check(await until(func() -> bool: return GameData.count(&"medium") == 1, 3.0), "uçak yoldayken ikinci istek reddedilir, bomba geri verilir")
	check(await until(func() -> bool: return g._zones.size() == 1, 12.0), "patlama ve radyasyon konukta görünür")
	check(await until(func() -> bool: return not pl.alive, 5.0), "kurucunun verdiği hasar konuğu eler")
	check(await until(func() -> bool: return pl.alive and pl.hp == 100.0, 8.0), "konuk yeniden doğar")
	pl.select(3)
	await wait(1.4)
	mouse(true)
	await wait(0.1)
	mouse(false)
	check(await until(func() -> bool: return g.danger, 4.0), "büyük bomba iki tarafta da geri sayar")
	check(await until(func() -> bool: return g.arena.ruined_world, 50.0), "büyük bomba konukta da patlar")
	check(await until(func() -> bool: return get_tree().current_scene is VictoryScreen, 25.0) and GameData.last_match["team"] == 1, "sonuç ekranı kendi takımına göre açılır")
	g = await net_match()
	await wait(2.0)
	Net.leave()


## Kilitsiz bakışa düşen tarayıcıda kamera kendi kendine dönmemeli; işaretler ekranda doğru yere düşmeli.
func test_look() -> void:
	var cam: Camera3D = Camera3D.new()
	add_child(cam)
	cam.make_current()
	var area: Vector2 = get_viewport().get_visible_rect().size
	var m: Dictionary = FriendMarks.place(cam, Vector3(0, 0, -20), area)
	check(m["inside"] and m["at"].distance_to(area / 2) < 2.0, "öndeki arkadaş ekranın ortasında işaretlenir")
	m = FriendMarks.place(cam, Vector3(50, 0, -5), area)
	check(not m["inside"] and m["at"].x > area.x * 0.8 and m["dir"].x > 0.9, "sağdaki arkadaş için ok sağ kenarda")
	m = FriendMarks.place(cam, Vector3(0, 0, 30), area)
	check(not m["inside"] and m["at"].y > area.y * 0.8, "arkadaki arkadaş için ok altta")


## Google girişi, yerel sahte sunucuyla: tests/sahte_google.cjs çalışıyor olmalı.
func test_google() -> void:
	var base: String = "http://127.0.0.1:9124"
	check(Account.available() == (Account.desktop_id != ""), "kimlik yokken Google düğmesi gizli")
	Account.desktop_id = "deneme"
	Account.auth_url = base + "/auth"
	Account.token_url = base + "/token"
	Account.api_url = base
	GameData.xp = 100
	GameData.achievements = {"a": 5, "b": 1}
	Account.sign_in()
	var h: HTTPRequest = HTTPRequest.new()
	add_child(h)
	h.request(Account._redirect() + "/?state=yanlis&code=calinti")
	await h.request_completed
	check(not Account.signed_in and Account._server != null, "state değeri yanlış istek yok sayılır")
	h.request(Account.auth_link())  # sahte Google, onay verilmiş gibi oyuna geri yönlendirir
	check(await until(func() -> bool: return Account.signed_in, 10.0), "PKCE ile giriş yapılır (%s)" % Account.status)
	check(GameData.xp == 900 and GameData.achievements["a"] == 5 and GameData.achievements["b"] == 7, "internetteki kayıt yerel kayıtla birleşir")
	await wait(1.5)
	h = HTTPRequest.new()
	add_child(h)
	h.request(base + "/son")
	var r: Array = await h.request_completed
	var up: Variant = JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8())
	check(up is Dictionary and int(up["xp"]) == 900 and int(up["achievements"]["a"]) == 5, "birleşen kayıt internete yazılır")
	Account.sign_out()
	check(not Account.signed_in and Account._token == "", "çıkış yapılır")
	var fake: FakeAndroid = FakeAndroid.new()
	Account.use_android(fake)
	Account.desktop_id = ""
	check(Account.available(), "Android'de düğme görünür")
	Account.sign_in()
	Account.sign_in()
	check(fake.calls == 1 and fake.scopes.contains("drive.appdata"), "Google penceresi bir kez açılır")
	fake.answer("giris_hata", 16)
	check(await until(func() -> bool: return Account.status.contains("iptal"), 3.0) and not Account.signed_in, "iptal edilince uyarı çıkar")
	fake.answer("giris_hata", 10)
	await wait(0.2)
	check(Account.status.contains("iptal"), "istenmeyen cevap yok sayılır")
	Account.sign_in()
	fake.answer("giris_hata", 10)
	check(await until(func() -> bool: return Account.status.contains("açılmadı"), 3.0), "Google kaydı eksikse söylenir")
	Account.sign_in()
	fake.answer("giris_tamam", "T")
	check(await until(func() -> bool: return Account.signed_in, 10.0), "Android anahtarıyla giriş yapılır (%s)" % Account.status)
	Account.sign_out()
	check(fake.left and not Account.signed_in, "Android'de çıkış yapılır")


## Telefondaki eklentinin yerine geçer; o da cevabı başka iş parçacığından verir.
class FakeAndroid extends RefCounted:
	signal giris_tamam(token: String)
	signal giris_hata(code: int)
	var calls: int = 0
	var scopes: String = ""
	var left: bool = false

	func giris(s: String) -> void:
		calls += 1
		scopes = s

	func cikis() -> void:
		left = true

	func answer(name: String, value: Variant) -> void:
		var t: Thread = Thread.new()
		t.start(func() -> void: emit_signal(name, value))
		t.wait_to_finish()
