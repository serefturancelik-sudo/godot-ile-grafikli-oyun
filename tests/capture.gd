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
		"yeni":
			for a: String in ["ilk", "son_saniye", "kafa", "seri", "silo"]:
				GameData.achievements[a] = 99
			GameData.achievements["avci"] = 37
			var m: MainMenu = await open("main_menu")
			await wait(1.6)
			await snap("menu")
			m._open_achievements()
			await wait(1.6)
			await snap("basarimlar")
			GameData.achievements = {}
			var g: MatchManager = await open("match")
			await wait(1.0)
			g._red_launched = true
			var pl: Player = g.player
			pl._protect = 999.0
			pl.global_position = Vector3(0, 0.1, 50)
			pl.yaw = 0.0
			await wait(0.3)
			pl.touch_slide = true
			await wait(0.35)
			await snap("kay_arka")
			g._cine.make_current()
			g._cine.look_at_from_position(pl.global_position + Vector3(3.2, 1.1, -1.5), pl.global_position + Vector3(0, 0.5, 0))
			await snap("kay_yan")
			pl.camera.make_current()
			pl.touch_slide = false
			await wait(1.6)
			var b: Bunker = g.arena.bunkers[0]
			for s: Soldier in g.soldiers:
				if s != pl:
					s.set_physics_process(false)
			var dir: Vector3 = b.global_basis.z
			pl.global_position = b.to_global(Vector3(0, 0.1, -Bunker.D / 2 - 3.0))
			pl.yaw = atan2(-dir.x, -dir.z)
			pl.rotation.y = pl.yaw
			g._cine.make_current()
			g._cine.look_at_from_position(b.to_global(Vector3(5.5, 1.7, -Bunker.D / 2 - 6.0)), b.to_global(Vector3(0, 1.3, -Bunker.D / 2)))
			g._was_inside = false
			g.danger = true
			g.big_timer = MatchManager.DOOR_CLOSE_AT + 0.05
			while b.gap > 1.9:
				await get_tree().physics_frame
			pl.touch_slide = true
			await wait(0.18)
			await snap("kapi1")
			await wait(0.12)
			await snap("kapi2")
			g.danger = false
			for i: int in 4:
				await wait(0.3)
				await snap("kart%d" % i)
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
			g._cine.look_at_from_position(Vector3(100, 95, 125), Vector3(0, 0, 12))
			await wait(0.2)
			await snap(what + "_genis")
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
