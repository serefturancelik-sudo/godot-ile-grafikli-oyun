extends Node
## Geliştirici aracı: sahneyi açar, adım adım ekran görüntüsü alır.
## godot --path . --fixed-fps 30 res://tests/capture.tscn -- <senaryo> <çıktı klasörü>

var out: String = ""


func _ready() -> void:
	GameData.persist = false
	var a: PackedStringArray = OS.get_cmdline_user_args()
	out = a[1]
	get_tree().root.size = Vector2i(1280, 720)
	get_tree().current_scene = null  # sahne değişince bu araç silinmesin
	# Yalnızca fotoğraf anında çiz (--fixed-fps ister; GPU parçacığı kullanılırsa kaldırılmalı)
	RenderingServer.render_loop_enabled = false
	get_tree().create_timer(120.0).timeout.connect(get_tree().quit)
	call_deferred("run", a[0])


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func snap(n: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i: int in 4:
		await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_jpg("%s/%s.jpg" % [out, n], 0.92)
	RenderingServer.render_loop_enabled = false
	print("kare: ", n, " ", Time.get_ticks_msec() / 1000, " sn")


func open(scene: String) -> Node:
	get_tree().change_scene_to_file("res://scenes/%s.tscn" % scene)
	await get_tree().process_frame
	await get_tree().process_frame
	return get_tree().current_scene


func run(what: String) -> void:
	match what:
		"menu":
			var m: Node = await open("main_menu")
			await wait(0.6)
			await snap("menu")
			m._ui.visible = false
			await snap("kapak")
			m._ui.visible = true
			m._open_shop()
			await wait(0.4)
			await snap("magaza")
			m._popup.queue_free()
			m._open_inventory()
			await wait(0.2)
			await snap("envanter")
			m._open_settings()
			await wait(0.2)
			await snap("ayarlar")
			await open("victory")
			await wait(2.0)
			await snap("zafer")
		"play":
			var m: MainMenu = await open("main_menu")
			await wait(0.4)
			m._open_play()
			await wait(0.2)
			await snap("oyun_kur")
			m._open_multi()
			m._type("48")
			await wait(0.2)
			await snap("cok_oyunculu")
			Net.mode = Net.Mode.HOST
			Net.code = "482913"
			Net.players = {1: {"name": "Oyuncu_123", "team": 0}, 55: {"name": "Kaan_06", "team": 1}, 56: {"name": "ElifTR", "team": 0}}
			m._show_lobby()
			await wait(0.2)
			await snap("lobi")
			Net.leave()
		"map0", "map1", "map2":
			GameData.settings["map"] = int(what.right(1))
			var g: MatchManager = await open("match")
			await wait(5.0)
			g.player._protect = 999.0
			for v: Array in [["a", Vector3(4, 0.1, 45), 0.12, 0.02], ["b", Vector3(-22, 0.1, 31), -0.75, 0.0], ["c", Vector3(20, 0.1, 7), 1.2, 0.03]]:
				g.player.global_position = v[1]
				g.player.yaw = v[2]
				g.player.pitch = v[3]
				await wait(0.7)
				await snap(what + v[0])
			g._cine.make_current()
			g._cine.look_at_from_position(Vector3(26, 15, 40), Vector3(-6, 0, 4))
			g.get_children().filter(func(n: Node) -> bool: return n is Hud)[0].visible = false
			await wait(0.3)
			await snap(what + "_kart")
		"match":
			var g: MatchManager = await open("match")
			await wait(1.2)
			await snap("m1_baslangic")
			await wait(7.0)
			await snap("m2")
			g.player._protect = 999.0
			g.player.global_position = Vector3(-1, 0.1, 30)
			g.player.yaw = 0.15
			g.player.pitch = 0.0
			g.player.select(1)
			await wait(0.6)
			await snap("m3_roketatar")
			g.fire_rocket(g.player, g.player.model.muzzle.global_position, Vector3(-1, 1, -1), GameData.bombs[0])
			await wait(0.35)
			await snap("m4_roket")
			await wait(1.5)
			await snap("m5_kucuk")
			g.player.select(2)
			await wait(0.4)
			g.call_air_strike(g.player, Vector3(-10, 0, -20), GameData.bombs[1])
			g.player.pitch = 0.3
			await wait(4.0)
			await snap("m6_hava")
			g.player.pitch = 0.12
			await wait(5.0)
			await snap("m7_orta")
			await wait(2.5)
			await snap("m8_orta")
		"big":
			var g: MatchManager = await open("match")
			await wait(1.0)
			g.player._protect = 999.0
			g._red_launched = true
			g.launch_big(g.player, GameData.bombs[2])
			await wait(3.2)
			await snap("b1_silo")
			await wait(1.0)
			await snap("b2_silo")
			await wait(2.6)
			g.player.global_position = Vector3(-29, 0.1, 43)
			g.player.yaw = PI
			await wait(10.0)
			await snap("b3_siginak")
			g.player.global_position = Vector3(-31, 0.1, 65)
			g.player.yaw = 0.0
			while g.big_timer > 0.8:
				await wait(0.2)
			await snap("b4_iceride")
			await wait(2.2)
			await snap("b5_patlama")
			await wait(2.0)
			await snap("b6_patlama")
			await wait(6.5)
			g.player.global_position = Vector3(-14, 0.1, 27)
			g.player.yaw = -0.5
			await wait(1.0)
			await snap("b7_kul")
	print("çizim çağrısı: %d, üçgen: %d" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	get_tree().quit()
