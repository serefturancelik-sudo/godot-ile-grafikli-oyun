extends Node
## Geliştirici aracı: çalışan bir kutuya (veya PC'deki sanal kutuya) bağlanıp maçı dener.
## godot --path . --rendering-driver opengl3 res://tests/kutu_test.tscn -- <adres> <çıktı klasörü>

var fails: int = 0


func check(ok: bool, text: String) -> void:
	print("GECTI " if ok else "KALDI ", text)
	fails += int(not ok)


func until(cond: Callable, seconds: float) -> bool:
	var end: int = Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await get_tree().process_frame
	return false


func shot(path: String) -> void:
	RenderingServer.render_loop_enabled = true  # ekran kartı yoksa yalnız resim çekilen kareler çizilir
	for i: int in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	RenderingServer.render_loop_enabled = false


func _ready() -> void:
	GameData.persist = false
	RenderingServer.render_loop_enabled = false
	Engine.max_fps = 60
	var a: PackedStringArray = OS.get_cmdline_user_args()
	BoxMatch.targets = ["127.0.0.2", a[0]]  # ilki yanlış adres: sıradakine geçmeli
	if BoxRelay.is_far_code(a[0]):  # uzaktan kod: bilgisayardaki MQTT sunucusu üzerinden
		BoxMatch.far_room = a[0]
		BoxRelay.servers = ["ws://127.0.0.1:9/mqtt", "ws://127.0.0.1:9001/mqtt"]
	check(BoxRelay.is_far_code("065536") and BoxRelay.is_far_code("099999") and not BoxRelay.is_far_code("065535") and not BoxRelay.is_far_code("100000"), "uzaktan kod ayirt ediliyor")
	var mine: PackedStringArray = ["127.0.0.1", "fe80:0:0:0:1:2:3:4", "100.70.1.2", "192.168.1.35", "10.20.3.4"]
	check(BoxMatch.find_box("000266", mine) == PackedStringArray(["192.168.1.10", "10.20.1.10"]), "koddan adres bulundu")
	check(BoxMatch.find_box("001025", ["192.168.4.2"]) == PackedStringArray(["192.168.4.1"]), "kutunun kendi agi")
	check(BoxMatch.is_box_code("065535") and not BoxMatch.is_box_code("100000"), "internet kodu kutu sanilmiyor")
	var g: BoxMatch = (load("res://scenes/box.tscn") as PackedScene).instantiate()
	add_child(g)
	check(await until(func() -> bool: return g.linked, 14.0), "kutuya baglandi")
	await get_tree().create_timer(7.0).timeout
	check(g.linked, "oda ekraninda beklerken atilmadi")
	await shot(a[1] + "/k_oda.png")
	FileAccess.open(a[1] + "/k.go", FileAccess.WRITE).store_string("1")
	check(await until(func() -> bool: return g.state == BoxMatch.PLAY, 8.0), "mac basladi")
	var me: BoxMatch.Unit = g.units[g.me]
	await until(func() -> bool: return me.alive, 4.0)
	var from: Vector2 = Vector2(me.x, me.y)
	g.move = Vector2(0, 1)
	await get_tree().create_timer(1.6).timeout
	var here: Vector2 = Vector2(me.x, me.y)
	check(from.distance_to(here) > 0.8, "yuruyor %.1f kare" % from.distance_to(here))
	check(here.distance_to(Vector2(me.net.x, me.net.y)) < 1.2, "kutu ayni yeri gosteriyor (fark %.2f)" % here.distance_to(Vector2(me.net.x, me.net.y)))
	await shot(a[1] + "/k_yuru.png")
	g.press(4)
	check(await until(func() -> bool: return me.z > 0.3, 1.0), "zipliyor")
	await shot(a[1] + "/k_zipla.png")
	await until(func() -> bool: return me.z == 0.0, 2.0)
	g.move = Vector2.ZERO
	g.press(0)
	check(await until(func() -> bool: return not g._effects.is_empty(), 3.0), "roket kutuda atildi, para %d" % g.money)
	await shot(a[1] + "/k_roket.png")
	await get_tree().create_timer(5.0).timeout
	await shot(a[1] + "/k_son.png")
	check(g.linked, "baglanti surdu, skor %s, %d FPS" % [g.score, Engine.get_frames_per_second()])
	print("SONUC ", "HATA VAR" if fails else "HEPSI GECTI")
	get_tree().quit(fails)
