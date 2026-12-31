extends Node
## Geliştirici aracı: ESP32 sürümünün resimlerini orijinal modellerden çeker (asker, duvar, zemin, gökyüzü).
## godot --path . --rendering-driver opengl3 res://tests/esp32_resim.tscn -- <çıktı klasörü> <ne>
## <ne>: asker | duvar | nesne | gok0..gok3

var out: String = ""
var vp: SubViewport
var cam: Camera3D


func _ready() -> void:
	GameData.persist = false
	var a: PackedStringArray = OS.get_cmdline_user_args()
	out = a[0]
	get_tree().create_timer(100.0).timeout.connect(get_tree().quit)
	call_deferred("run", a[1])


func studio(size: Vector2i, mood: String, sun: Vector3, clear: bool) -> void:
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.size = size
	vp.transparent_bg = clear
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var m: Dictionary = Mood.MOODS[mood]
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = m["ambient"]
	env.ambient_light_energy = float(m["amb_e"]) * 1.5
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 5.0
	env.tonemap_exposure = 1.1
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var l: DirectionalLight3D = DirectionalLight3D.new()
	l.rotation_degrees = sun
	l.light_color = m["light"]
	l.light_energy = m["energy"]
	l.shadow_enabled = true
	vp.add_child(l)
	cam = Camera3D.new()
	vp.add_child(cam)
	cam.current = true


func shot(n: String) -> void:
	for i: int in 2:
		await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png("%s/%s.png" % [out, n])


func soldiers() -> void:
	studio(Vector2i(224, 320), "day", Vector3(-45, 25, 0), true)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.36
	for team: int in 2:
		var root: Node3D = Node3D.new()
		vp.add_child(root)
		var s: SoldierModel = SoldierModel.new().build(SoldierModel.look("red" if team else "blue", 1 if team else 0))
		root.add_child(s)
		s.hold("rifle")
		s.set_process(false)
		for kare: int in 5:
			s.move_speed = 0.0 if kare == 4 else 5.0
			s.sliding = kare == 4
			for i: int in 60:
				s._time = 0.4
				s._phase = kare * PI / 2 + 0.35
				s._process(0.0001 if i == 59 else 0.05)
				s._phase = kare * PI / 2 + 0.35
			s._process(0.0001)
			for yon: int in 8:  # 0: yüzü bize dönük
				root.rotation.y = PI + yon * PI / 4
				cam.position = Vector3(0, 1.55, 6)
				cam.rotation = Vector3(-0.08, 0, 0)
				await shot("asker_%d_%d_%d" % [team, kare, yon])
			root.rotation.y = -0.16  # omuz üstü görüş için arkadan
			cam.position = Vector3(0, 2.6, 5.5)
			cam.rotation = Vector3(-0.27, 0, 0)
			await shot("ben_%d_%d" % [team, kare])
		if true:  # yerde yatan
			s.sliding = false
			s.move_speed = 0.0
			for i: int in 40:
				s._process(0.05)
			s.rotation.x = PI / 2
			s.position.y = 0.3
			root.rotation.y = 0.9
			root.position.x = -0.8
			cam.position = Vector3(0, 2.2, 5.5)
			cam.rotation = Vector3(-0.35, 0, 0)
			cam.size = 3.9
			cam.position.y = 2.6
			await shot("yerde_%d" % team)
			cam.size = 2.36
		root.queue_free()
	var b: MeshInstance3D = BombModels.create(&"medium")
	vp.add_child(b)
	b.rotation = Vector3(0.0, 0.5, -1.35)
	cam.size = 3.4
	cam.position = Vector3(0, 0, 8)
	cam.rotation = Vector3.ZERO
	await shot("bomba")
	b.queue_free()


func face(n: String, node: Node3D, center: Vector3, size: float) -> void:
	vp.add_child(node)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = size
	cam.position = center + Vector3(0, 0, 12)
	cam.rotation = Vector3.ZERO
	await shot(n)
	vp.remove_child(node)
	node.queue_free()


func walls() -> void:
	var tints: Array = [["day", "brick", Color(0.95, 0.9, 0.86), "plaster", Color(0.86, 0.80, 0.68)], ["desert", "plaster", Color(0.96, 0.78, 0.55), "plaster", Color(0.93, 0.74, 0.52)], ["snow", "brick", Color(0.82, 0.8, 0.84), "concrete", Color(0.72, 0.77, 0.84)]]
	for m: int in 3:
		var t: Array = tints[m]
		studio(Vector2i(256, 256), t[0], Vector3(-42, 28, 0), true)
		for w: int in 2:
			for kat: int in 3:  # zemin kat, üst kat, kapılı bölme
				var b: Building = Building.new()
				b.setup(Vector2(9, 9), 2, t[1 + w * 2], t[2 + w * 2], 0.0, 5 + w)
				await face("duvar_%d_%d_%d" % [m, w, kat], b, Vector3(0 if kat == 2 else -3, 4.8 if kat == 1 else 1.6, 0), 3.2)
		var bu: Node3D = Node3D.new()
		var k: MeshKit = MeshKit.new()
		k.ground_ao = true
		k.box("concrete", Vector3(0, 1.6, 0), Vector3(3.2, 3.2, 0.5), Color(0.72, 0.71, 0.68))
		k.box("metal", Vector3(0, 0.2, 0.28), Vector3(3.2, 0.4, 0.1), Color(0.4, 0.41, 0.4))
		k.box("hazard", Vector3(0, 2.7, 0.27), Vector3(3.2, 0.32, 0.08), Color.WHITE)
		for i: int in 7:
			k.sphere("metal", Vector3(-1.4 + i * 0.46, 0.2, 0.34), 0.055, Color(0.5, 0.5, 0.48), 1.0, 6)
		bu.add_child(k.node())
		await face("siginak_%d" % m, bu, Vector3(0, 1.6, 0), 3.2)
		var dk: MeshKit = MeshKit.new()
		var dc: Color = Color(0.40, 0.42, 0.39)
		for p: int in 3:
			dk.box("metal", Vector3(0, 0.53 + p * 1.07, 0), Vector3(3.3, 1.05, 0.12), dc, 0.03)
			for y: float in [-0.38, 0.38]:
				dk.box("metal", Vector3(0, 0.53 + p * 1.07 + y, 0.03), Vector3(3.3, 0.14, 0.17), dc * 1.15, 0.02)
				for j: int in 6:
					dk.sphere("metal", Vector3(-1.35 + j * 0.54, 0.53 + p * 1.07 + y, 0.13), 0.045, dc * 1.35, 1.0, 6)
		dk.box("hazard", Vector3(0, 0.14, 0.06), Vector3(3.3, 0.28, 0.2), Color.WHITE)
		var kapi: Node3D = Node3D.new()
		kapi.add_child(dk.node())
		await face("kapi_%d" % m, kapi, Vector3(0, 1.6, 0), 3.2)
		var ck: MeshKit = MeshKit.new()
		Props._crate(ck, Vector3(0, 0.5, 0), Vector3(1, 1, 1))
		var c: Node3D = Node3D.new()
		c.add_child(ck.node())
		await face("sandik_%d" % m, c, Vector3(0, 0.5, 0), 1.0)
		var kc: Node3D = Node3D.new()
		var ko: MeshInstance3D = Props.place(kc, "cont_red", Vector3.ZERO)
		var box: AABB = ko.mesh.get_aabb()
		if box.size.z > box.size.x:
			ko.rotation.y = PI / 2
		await face("konteyner_%d" % m, kc, Vector3(0, box.size.y / 2, 0), box.size.y)
		for z: int in 3:
			var zk: Node3D = Node3D.new()
			var q: MeshInstance3D = MeshInstance3D.new()
			var pm: PlaneMesh = PlaneMesh.new()
			pm.size = Vector2(4, 4)
			q.mesh = pm
			var mat: StandardMaterial3D = StandardMaterial3D.new()
			mat.albedo_texture = Mats.tex(["grass", "asphalt", "dirt"][z])
			mat.normal_enabled = true
			mat.normal_texture = Mats.tex(["grass_n", "asphalt_n", "dirt_n"][z])
			q.material_override = mat
			zk.add_child(q)
			vp.add_child(zk)
			cam.position = Vector3(0, 5, 0)
			cam.rotation = Vector3(-PI / 2, 0, 0)
			cam.size = 4.0
			await shot("zemin_%d_%d" % [m, z])
			zk.queue_free()
		vp.queue_free()


func things() -> void:
	studio(Vector2i(320, 320), "day", Vector3(-45, 25, 0), true)
	for k: String in ["tree", "pine", "palm", "snowpine", "boulder", "deadtree", "sandbags", "barrier", "humvee", "tank", "truck"]:
		var n: Node3D = Node3D.new()
		var mi: MeshInstance3D = Props.place(n, k, Vector3.ZERO, 0.0 if k in ["sandbags", "barrier"] else 0.6)
		var b: AABB = mi.mesh.get_aabb()
		print(k, " ", b.size)
		await face("n_" + k, n, Vector3(0, b.size.y / 2, 0), maxf(b.size.y, Vector2(b.size.x, b.size.z).length()))
	for id: String in ["small", "medium", "big"]:
		var n: Node3D = Node3D.new()
		var mi: MeshInstance3D = BombModels.create(StringName(id))
		n.add_child(mi)
		mi.rotation = Vector3(0, 0.35, 0.35)
		await face("ikon_" + id, n, Vector3.ZERO, mi.mesh.get_aabb().size.x * 1.05)
	var root: Node3D = Node3D.new()
	vp.add_child(root)
	var c: MushroomCloud = MushroomCloud.spawn(root, Vector3.ZERO, 40.0, 12.0)
	cam.size = 52.0
	cam.position = Vector3(0, 23, 90)
	cam.far = 300.0
	for i: int in 8:
		await shot("mantar_%d" % i)
		for j: int in 13:
			c._process(0.05 if i < 4 else 0.1)


func sky(m: int) -> void:
	var arena: Arena = Arena.new()
	arena.map = MapDef.ALL[m % 3]
	add_child(arena)
	await get_tree().process_frame
	if m == 3:
		arena.mood.go("ash", 0.01)
		await get_tree().create_timer(0.3).timeout
	get_tree().root.size = Vector2i(144, 480)
	cam = Camera3D.new()
	add_child(cam)
	cam.current = true
	cam.position = Vector3(0, 11, 0)
	cam.fov = 60.0
	cam.far = 900.0
	for i: int in 24:  # 24 dilim, her biri 15 derece
		cam.rotation = Vector3(deg_to_rad(18.0), -deg_to_rad(i * 15.0), 0)
		for j: int in 3:
			await RenderingServer.frame_post_draw
		get_tree().root.get_texture().get_image().save_png("%s/gok_%d_%02d.png" % [out, m, i])


func run(what: String) -> void:
	if what == "asker":
		await soldiers()
	elif what == "duvar":
		await walls()
	elif what == "nesne":
		await things()
	else:
		await sky(int(what.right(1)))
	get_tree().quit()
