class_name Shop
extends Control
## Bomba mağazası. Üç bomba ayrı bir 3B sahnede sergilenir; hem menüden hem maç içinden açılır.

signal closed

const X: Array[float] = [-5.3, -0.75, 4.75]
const LABEL_Y: Array[float] = [2.1, 3.05, 4.35]

var _cam: Camera3D
var _titles: Array[Label] = []
var _cards: Array[VBoxContainer] = []
var _owned: Array[Label] = []
var _buttons: Array[Button] = []
var _models: Array[Node3D] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_make_scene()
	var bar: ColorRect = ColorRect.new()
	bar.color = Color(0.24, 0.25, 0.27)
	add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = 74
	var title: Label = UiKit.label("BOMBA MAĞAZASI", 42, Color.WHITE, 12, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(title)
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var back: Button = UiKit.button("GERİ", UiKit.SLATE, 24, "home", Vector2(0, 50))
	back.pressed.connect(func() -> void: closed.emit())
	bar.add_child(back)
	back.position = Vector2(16, 12)
	var chip: PanelContainer = UiKit.money_chip()
	bar.add_child(chip)
	chip.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	chip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	chip.offset_right = -16
	chip.offset_top = 12
	for i: int in 3:
		_make_card(i)
	GameData.changed.connect(_refresh)
	_refresh()


func _exit_tree() -> void:
	GameData.changed.disconnect(_refresh)


func _make_scene() -> void:
	var c: SubViewportContainer = SubViewportContainer.new()
	c.stretch = true
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var vp: SubViewport = SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	c.add_child(vp)
	var mood: Mood = Mood.new()
	vp.add_child(mood)
	mood.setup("studio", Vector3(-52, -38, 0), 40.0)
	mood.env.background_mode = Environment.BG_COLOR
	mood.env.background_color = Color(0.95, 0.96, 0.98)
	mood.env.glow_enabled = false
	mood.env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	mood.env.tonemap_exposure = 0.92
	var floor_: MeshInstance3D = MeshInstance3D.new()
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = Vector2(80, 60)
	var fm: StandardMaterial3D = StandardMaterial3D.new()
	fm.albedo_color = Color(0.95, 0.96, 0.98)
	fm.roughness = 1.0
	pm.material = fm
	floor_.mesh = pm
	vp.add_child(floor_)
	for i: int in 3:
		var m: Node3D = BombModels.create(GameData.bombs[i].id, true)
		m.position = Vector3(X[i], 0, 0)
		m.rotation.y = [-0.32, -0.38, -0.42][i]
		m.scale = Vector3.ONE * [1.35, 1.12, 1.12][i]
		vp.add_child(m)
		_models.append(m)
	var looks: Array[String] = ["rookie", "special", "officer"]
	var poses: Array[SoldierModel.Pose] = [SoldierModel.Pose.WAVE, SoldierModel.Pose.POINT, SoldierModel.Pose.POINT]
	var at: Array[Vector3] = [Vector3(-3.35, 0, 1.0), Vector3(1.6, 0, 1.5), Vector3(7.35, 0, 1.7)]
	for i: int in 3:
		var s: SoldierModel = SoldierModel.new().build(SoldierModel.look(looks[i]))
		s.position = at[i]
		s.rotation.y = PI + [0.15, 0.1, -0.25][i]
		s.pose = poses[i]
		vp.add_child(s)
	_cam = Camera3D.new()
	_cam.keep_aspect = Camera3D.KEEP_WIDTH
	_cam.fov = 47.0
	vp.add_child(_cam)
	_cam.look_at_from_position(Vector3(0.75, 3.0, 20.0), Vector3(0.75, 1.75, 0))


func _make_card(i: int) -> void:
	var b: BombType = GameData.bombs[i]
	var t: Label = UiKit.label(b.title, [44, 54, 66][i], b.color, 16, true)
	add_child(t)
	_titles.append(t)
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	add_child(v)
	_cards.append(v)
	var price: Label = UiKit.label("%s $" % GameData.money_text(b.price), 36, UiKit.CASH, 12, true)
	var info: Label = UiKit.label(b.description, 17, Color(0.18, 0.19, 0.22))
	info.custom_minimum_size = Vector2(290, 46)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var own: Label = UiKit.label("", 19, Color(0.12, 0.35, 0.65))
	_owned.append(own)
	for l: Label in [price, info, own]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	var btn: Button = UiKit.button("SATIN AL", UiKit.GREEN, 26, "cart", Vector2(210, 54))
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.pressed.connect(_buy.bind(i))
	v.add_child(btn)
	_buttons.append(btn)


func _buy(i: int) -> void:
	if GameData.buy(GameData.bombs[i].id):
		Sfx.play("buy")
		var t: Tween = create_tween()
		t.tween_property(_models[i], "position:y", 0.5, 0.14).set_ease(Tween.EASE_OUT)
		t.tween_property(_models[i], "position:y", 0.0, 0.3).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	else:
		Sfx.play("deny")


func _refresh() -> void:
	for i: int in 3:
		_owned[i].text = "Envanterinde: %d" % GameData.count(GameData.bombs[i].id)
		_buttons[i].modulate = Color.WHITE if GameData.money >= GameData.bombs[i].price else Color(0.6, 0.6, 0.6)


func _process(_delta: float) -> void:
	for i: int in 3:
		var p: Vector2 = _cam.unproject_position(Vector3(X[i], LABEL_Y[i], 0))
		_titles[i].position = p - Vector2(_titles[i].size.x / 2, _titles[i].size.y)
		_cards[i].position = Vector2(clampf(p.x - _cards[i].size.x / 2, 8, size.x - _cards[i].size.x - 8), size.y - _cards[i].size.y - 14)
