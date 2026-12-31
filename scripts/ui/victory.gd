class_name VictoryScreen
extends Node3D
## Maç sonu: askerler, bayraklar, havai fişek ve ödül özeti.

var _cam: Camera3D
var _time: float = 0.0
var _next_firework: float = 0.3
var _won: bool = true
var _flags: Array[MeshInstance3D] = []


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if GameData.last_match.is_empty():
		GameData.last_match = {"result": "win", "score": 2450, "bombs": 3, "kills": 13, "cash": 1500, "xp": 250, "blue": 30, "red": 22, "promoted": false}
	_won = GameData.last_match["result"] == "win"
	_make_stage()
	_make_ui()
	Sfx.stop_loops()
	Sfx.music("music_victory" if _won else "music_menu")


func _make_stage() -> void:
	var mood: Mood = Mood.new()
	add_child(mood)
	mood.setup("sunset" if _won else "ash", Vector3(-34, 38, 0), 50.0)
	var k: MeshKit = MeshKit.new()
	k.box("dirt", Vector3(0, -0.1, 0), Vector3(300, 0.2, 300), Color(0.95, 0.86, 0.78))
	k.ground_ao = true
	Props.sandbag_ring(k, Vector3(0, 0, -0.6), 5.4, 4, 0.0, 9)
	add_child(k.node())
	Props.place(self, "humvee", Vector3(0, 0, -1.2), 2.75)
	Props.place(self, "truck", Vector3(-11.5, 0, -9), 1.9)
	Props.place(self, "crates", Vector3(9.0, 0, -5), 0.4)
	Props.place(self, "nest", Vector3(14, 0, -14), 0.5)
	for i: int in 4:
		var b: Building = Building.new().setup(Vector2(13, 9), 3, "plaster" if i % 2 else "concrete", Color(0.8, 0.72, 0.64), 0.7, i + 3)
		b.position = Vector3(-33 + i * 21, 0, -31 - (i % 2) * 8)
		add_child(b)
	Fx.fire(self, Vector3(-11.5, 1.5, -9), 1.4)
	Fx.fire(self, Vector3(10.5, 0.4, -9), 1.2)
	var spots: Array[Vector3] = [Vector3(-3.7, 0, 1.6), Vector3(-1.0, 1.98, -0.9), Vector3(1.2, 1.35, -2.7), Vector3(3.7, 0, 1.6)]
	var poses: Array[SoldierModel.Pose] = [SoldierModel.Pose.FLAG, SoldierModel.Pose.CHEER, SoldierModel.Pose.CHEER, SoldierModel.Pose.WAVE]
	spots[2] = Vector3(1.05, 1.98, -1.4)
	for i: int in 4:
		var s: SoldierModel = SoldierModel.new().build(SoldierModel.look("red" if GameData.last_match.get("team", 0) == 1 else "blue", i))
		s.position = Vector3.ZERO
		var root: Node3D = Node3D.new()
		root.position = spots[i]
		root.rotation.y = PI + [0.25, 0.1, -0.1, -0.25][i]
		root.scale = Vector3.ONE * (1.25 if i in [0, 3] else 1.0)
		root.add_child(s)
		add_child(root)
		if _won:
			s.pose = poses[i]
			if poses[i] == SoldierModel.Pose.FLAG:
				_make_flag(s.arm_r)
	var fill: OmniLight3D = OmniLight3D.new()
	fill.position = Vector3(0, 5, 9)
	fill.omni_range = 22.0
	fill.light_energy = 2.2
	fill.light_color = Color(1, 0.88, 0.75)
	add_child(fill)
	var cloud: MushroomCloud = MushroomCloud.spawn(self, Vector3(56, 0, -95), 34.0, 60.0)
	cloud._t = 9.0
	_cam = Camera3D.new()
	_cam.fov = 42.0
	_cam.far = 700.0
	add_child(_cam)
	_cam.make_current()
	_process(0.0)


func _make_flag(hand: Node3D) -> void:
	var k: MeshKit = MeshKit.new()
	k.cyl("wood", Vector3(0, -1.0, 0), 0.035, 3.4, Color(0.6, 0.42, 0.28), Vector3.ZERO, 8)
	k.sphere("metal", Vector3(0, -2.75, 0), 0.07, Color(0.9, 0.7, 0.3), 1.0, 10)
	var pole: MeshInstance3D = k.node()
	pole.position = Vector3(0, -0.6, 0)
	pole.rotation.z = 0.35
	hand.add_child(pole)
	var f: MeshInstance3D = MeshInstance3D.new()
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = Vector2(1.7, 1.05)
	pm.subdivide_width = 24
	pm.subdivide_depth = 6
	pm.orientation = PlaneMesh.FACE_Z
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = load("res://shaders/flag.gdshader")
	pm.material = m
	f.mesh = pm
	f.position = Vector3(-0.87, -2.15, 0)
	f.rotation.z = PI
	pole.add_child(f)
	f.position.x = 0.87
	_flags.append(f)


func _process(delta: float) -> void:
	_time += delta
	_cam.look_at_from_position(Vector3(sin(_time * 0.3) * 0.5, 2.7, 12.4), Vector3(0, 1.85, 0))
	if not _won:
		return
	_next_firework -= delta
	if _next_firework <= 0.0:
		_next_firework = randf_range(0.35, 0.8)
		_firework(Vector3(randf_range(-15, 15), randf_range(7.5, 11.5), -14))


func _firework(pos: Vector3) -> void:
	var col: Color = [Color(1, 0.55, 0.65), Color(1, 0.85, 0.4), Color(0.55, 0.85, 1), Color(0.7, 1, 0.6)].pick_random()
	var p: CPUParticles3D = Fx._emitter(90, 1.7, 0.42, "glow", true)
	p.spread = 180.0
	p.initial_velocity_min = 4.5
	p.initial_velocity_max = 5.5
	p.damping_min = 1.5
	p.damping_max = 2.0
	p.gravity = Vector3(0, -1.6, 0)
	p.scale_amount_curve = Fx._curve(1.0, 0.3)
	p.color_ramp = Fx._fade([Color(1, 1, 0.95), col, Color(col, 0)], [0.0, 0.25, 1.0])
	Fx._once(self, p, pos)


func _make_ui() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	var ui: Control = Control.new()
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _won:
		var conf: CPUParticles2D = CPUParticles2D.new()
		conf.amount = 130
		conf.lifetime = 7.0
		conf.preprocess = 5.0
		conf.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		conf.emission_rect_extents = Vector2(900, 10)
		conf.position = Vector2(640, -20)
		conf.direction = Vector2.DOWN
		conf.gravity = Vector2(0, 14)
		conf.initial_velocity_min = 50.0
		conf.initial_velocity_max = 120.0
		conf.angular_velocity_min = -220.0
		conf.angular_velocity_max = 220.0
		conf.angle_max = 360.0
		var img: Image = Image.create(15, 7, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		conf.texture = ImageTexture.create_from_image(img)
		var g: Gradient = Gradient.new()
		g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
		g.colors = PackedColorArray([Color(0.95, 0.25, 0.3), Color(1, 0.8, 0.2), Color(0.25, 0.65, 1), Color(0.4, 0.85, 0.35), Color(0.8, 0.35, 0.9)])
		g.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8])
		conf.color_initial_ramp = g
		ui.add_child(conf)
	var d: Dictionary = GameData.last_match
	var top: VBoxContainer = VBoxContainer.new()
	top.add_theme_constant_override("separation", -8)
	ui.add_child(top)
	top.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	top.offset_top = 14
	var big: Label = UiKit.label({"win": "ZAFER!", "lose": "YENİLGİ", "draw": "BERABERE"}[d["result"]], 96, Color(1, 0.8, 0.28) if _won else Color(0.85, 0.4, 0.35), 26, true)
	big.add_theme_color_override("font_outline_color", Color(0.36, 0.2, 0.05) if _won else Color(0.15, 0.06, 0.06))
	var sub: Label = UiKit.label({"win": "TAKIMINIZ KAZANDI!", "lose": "Rakip takım kazandı. Rövanş zamanı!", "draw": "İki takım da pes etmedi!"}[d["result"]] + "   %d - %d" % [d["blue"], d["red"]], 32, Color.WHITE, 10, true)
	for l: Label in [big, sub]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		top.add_child(l)
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	ui.add_child(v)
	v.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	v.grow_horizontal = Control.GROW_DIRECTION_BOTH
	v.grow_vertical = Control.GROW_DIRECTION_BEGIN
	v.offset_bottom = -16
	var mvp: PanelContainer = UiKit.panel(Color(0.18, 0.15, 0.09, 0.93), 11)
	(mvp.get_theme_stylebox("panel") as StyleBoxFlat).border_color = Color(0.85, 0.68, 0.32)
	v.add_child(mvp)
	var mv: VBoxContainer = VBoxContainer.new()
	mv.add_theme_constant_override("separation", 0)
	mvp.add_child(mv)
	for t: Array in [["SENİN MAÇIN", 24, UiKit.CASH], ["%s - Skor: %s" % [GameData.player_name, GameData.money_text(d["score"])], 23, Color.WHITE], ["Eleme: %d   Atılan bomba: %d" % [d["kills"], d["bombs"]], 21, Color.WHITE]]:
		var l: Label = UiKit.label(t[0], t[1], t[2], 4)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mv.add_child(l)
	var rew: PanelContainer = UiKit.panel(Color(0.09, 0.09, 0.1, 0.93), 11)
	v.add_child(rew)
	var rv: VBoxContainer = VBoxContainer.new()
	rv.add_theme_constant_override("separation", 3)
	rew.add_child(rv)
	for r: Array in [["coin", "+ %s $ Para" % GameData.money_text(d["cash"])], ["xp", "+ %d XP" % d["xp"]], ["trophy", ("+ Yeni Rütbe: %s" if d["promoted"] else "Rütbe: %s") % GameData.rank_name()]]:
		var h: HBoxContainer = HBoxContainer.new()
		h.add_theme_constant_override("separation", 18)
		h.add_child(UiKit.icon(r[0], 27, UiKit.CASH if r[0] == "trophy" else Color.WHITE))
		h.add_child(UiKit.label(r[1], 22))
		rv.add_child(h)
	var bar: ProgressBar = UiKit.bar(UiKit.GOLD, Vector2(340, 14))
	rv.add_child(bar)
	create_tween().tween_property(bar, "value", GameData.rank_progress() * 100, 1.4).set_delay(0.5)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	v.add_child(row)
	var again: Button = UiKit.button("YENİDEN OYNA", UiKit.GREEN, 23, "", Vector2(196, 54))
	again.visible = not Net.active()
	again.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/match.tscn"))
	row.add_child(again)
	var lobby: Button = UiKit.button("ODAYA DÖN" if Net.active() else "ANA MENÜ", UiKit.SLATE, 23, "", Vector2(180, 54))
	lobby.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
	row.add_child(lobby)
