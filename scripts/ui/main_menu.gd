class_name MainMenu
extends Node3D
## Ana menü: canlı 3B sahne üzerinde düğmeler ve açılır pencereler.

## Menü açılınca bir kez gösterilecek uyarı (örneğin "kurucu ayrıldı").
static var notice: String = ""
static var _link_used: bool = false

var _ui: Control
var _left: VBoxContainer
var _popup: Control
var _last_title: String = ""
var _cam: Camera3D
var _time: float = 0.0


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_make_stage()
	_make_ui()
	Sfx.stop_loops()
	Sfx.music("music_menu")
	Net.lobby_changed.connect(_show_lobby)
	Net.closed.connect(_show_notice)
	if Net.active():
		_show_lobby()
	elif notice != "":
		_show_notice(notice)
	elif not _link_used and OS.has_feature("web"):  # davet linki: .../oyna/?oda=123456
		_link_used = true
		var room: String = str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('oda')||''"))
		if room.length() == 6 and room.is_valid_int():
			_join(room)


func _make_stage() -> void:
	var mood: Mood = Mood.new()
	add_child(mood)
	mood.setup("sunset", Vector3(-24, -152, 0), 60.0)
	var gm: ShaderMaterial = ShaderMaterial.new()
	gm.shader = load("res://shaders/ground.gdshader")
	for t: String in ["grass", "dirt"]:
		gm.set_shader_parameter(t + "_tex", Mats.tex(t))
		gm.set_shader_parameter(t + "_n", Mats.tex(t + "_n"))
	gm.set_shader_parameter("noise_tex", Mats.tex("noise"))
	var ground: MeshInstance3D = MeshInstance3D.new()
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = Vector2(500, 500)
	pm.material = gm
	ground.mesh = pm
	add_child(ground)
	var k: MeshKit = MeshKit.new()
	k.box("asphalt", Vector3(2, -0.06, -14), Vector3(34, 0.2, 46), Color(0.95, 0.88, 0.85))
	for i: int in 7:
		k.box("plaster", Vector3(7.2 + i * 1.25, 0.01, 5.6 - i * 1.5), Vector3(0.22, 0.08, 1.95), Color(0.95, 0.93, 0.88), 0.0, Vector3(0, -0.7, 0))
	# Uçak hangarı
	var wall: Color = Color(0.86, 0.78, 0.64)
	k.box("metal", Vector3(-9.5, 2.2, -21), Vector3(17, 4.4, 0.4), wall)
	k.box("plain", Vector3(-9.5, 1.9, -20.76), Vector3(12.5, 3.8, 0.1), Color(0.13, 0.1, 0.1))
	for i: int in 10:
		k.box("metal", Vector3(-15.7 + i * 1.38, 3.5, -20.6), Vector3(1.25, 0.75, 0.1), Color(0.5, 0.45, 0.42), 0.02)
	for i: int in 15:
		var a: float = lerpf(-0.95, 0.95, i / 14.0)
		k.box("metal", Vector3(-9.5 + sin(a) * 10.6, cos(a) * 10.6 - 2.0, -24), Vector3(1.6, 0.2, 9), wall * (1.0 if i % 2 else 0.88), 0.0, Vector3(0, 0, -a))
		var top: float = cos(a) * 10.6 - 2.05
		k.box("metal", Vector3(-9.5 + sin(a) * 10.6, (4.3 + top) / 2, -21), Vector3(1.3, maxf(0.05, top - 4.3), 0.3), wall * 0.95)
	# Kontrol kulesi
	k.box("concrete", Vector3(2.4, 3.4, -36), Vector3(2.4, 6.8, 2.4), Color(0.85, 0.74, 0.65))
	k.lathe("glass", Vector3(2.4, 7.6, -36), PackedVector2Array([Vector2(2.4, 0.9), Vector2(1.9, -0.8)]), 8, Color(0.4, 0.45, 0.5))
	k.cyl("concrete", Vector3(2.4, 8.7, -36), 2.6, 0.35, Color(0.8, 0.7, 0.62), Vector3.ZERO, 8)
	k.cyl("concrete", Vector3(2.4, 6.7, -36), 2.3, 0.3, Color(0.8, 0.7, 0.62), Vector3.ZERO, 8)
	for i: int in 26:  # çit
		k.box("metal", Vector3(-32 + i * 3.0, 1.3, -29), Vector3(0.09, 2.6, 0.09), Color(0.45, 0.4, 0.4))
	for w: int in 6:
		k.box("metal", Vector3(5, 0.4 + w * 0.42, -29), Vector3(76, 0.03, 0.03), Color(0.45, 0.4, 0.4))
	for i: int in 5:  # uzak dağlar
		k.lathe("dirt", Vector3(-150 + i * 72, -4, -175 - (i % 2) * 26), PackedVector2Array([Vector2(0, 30 + (i % 3) * 9), Vector2(16, 22), Vector2(42, 8), Vector2(72, 0)]), 9, Color(0.75, 0.6, 0.6))
	k.ground_ao = true
	Props.sandbag_row(k, Vector3(12.3, 0, -1.4), 4.6, 5, 3)
	k.base = Transform3D(Basis(Vector3.UP, 0.25), Vector3(-9.6, 0, -4.2))
	Props.sandbag_row(k, Vector3.ZERO, 5.0, 4, 6)
	k.base = Transform3D.IDENTITY
	add_child(k.node())
	Props.place(self, "truck", Vector3(4.6, 0, -15.5), PI / 2 + 0.12)
	Props.place(self, "radar", Vector3(17.2, 0, -22), 0.35, 0.72)
	Props.place(self, "tank", Vector3(-12.5, 0, -17), PI - 0.5)
	Props.place(self, "crates", Vector3(-4.4, 0, -13.5), 0.3)
	Props.place(self, "watertower", Vector3(22, 0, -58), 0.0, 0.9)
	for i: int in 14:
		Props.place(self, "pine", Vector3(-40 + i * 6.2 + (i % 3) * 2.0, 0, -36 - (i * 7) % 13), i, 0.9 + (i % 4) * 0.16)
	var gmat: ShaderMaterial = ShaderMaterial.new()
	gmat.shader = load("res://shaders/grass.gdshader")
	gmat.set_shader_parameter("tex", Mats.tex("tuft"))
	add_child(Arena.make_grass_patch(1500, gmat, func(rng: RandomNumberGenerator) -> Vector3:
		var p: Vector3 = Vector3(rng.randf_range(-34, 38), 0, rng.randf_range(-28, 7))
		return Vector3.INF if p.x > -15.6 and p.x < 19.6 else p))
	var looks: Array[String] = ["special", "officer", "rookie"]
	var at: Array[Vector3] = [Vector3(-1.75, 0, 0.5), Vector3(-0.2, 0, 1.2), Vector3(1.35, 0, 0.2)]
	for i: int in 3:
		var s: SoldierModel = SoldierModel.new().build(SoldierModel.look(looks[i]))
		s.position = at[i]
		s.rotation.y = PI - 0.05 + i * 0.05
		if i == 2:
			s.pose = SoldierModel.Pose.WAVE
		add_child(s)
	var bombs: Array = [[&"small", Vector3(3.3, 0, 1.9), -0.45, 1.35], [&"medium", Vector3(5.9, 0, -0.4), -0.42, 1.12], [&"big", Vector3(9.6, 0, -3.9), -0.42, 1.18]]
	for b: Array in bombs:
		var m: MeshInstance3D = BombModels.create(b[0], true)
		m.position = b[1]
		m.rotation.y = b[2]
		m.scale = Vector3.ONE * float(b[3])
		add_child(m)
	var fill: OmniLight3D = OmniLight3D.new()
	fill.position = Vector3(1, 5, 9)
	fill.omni_range = 24.0
	fill.light_energy = 3.6
	fill.light_color = Color(1, 0.86, 0.72)
	add_child(fill)
	_cam = Camera3D.new()
	_cam.fov = 40.0
	_cam.far = 700.0
	add_child(_cam)
	_cam.make_current()
	_process(0.0)


func _process(delta: float) -> void:
	_time += delta
	_cam.look_at_from_position(Vector3(1.75 + sin(_time * 0.25) * 0.35, 2.7 + sin(_time * 0.33) * 0.08, 13.2), Vector3(1.65, 2.45, 0))


func _make_ui() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	_ui = Control.new()
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_ui)
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var logo: TextureRect = TextureRect.new()
	logo.texture = load("res://assets/ui/logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(logo)
	logo.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	logo.offset_left = -240
	logo.offset_right = 270
	logo.offset_top = 14
	logo.offset_bottom = 314
	logo.pivot_offset = Vector2(255, 150)
	UiKit.pop(logo)
	var beat: Tween = logo.create_tween().set_loops()  # logo hafifçe nefes alır
	beat.tween_interval(0.4)
	beat.tween_property(logo, "scale", Vector2.ONE * 1.025, 1.5).set_trans(Tween.TRANS_SINE)
	beat.tween_property(logo, "scale", Vector2.ONE, 1.5).set_trans(Tween.TRANS_SINE)
	_left = VBoxContainer.new()
	_left.add_theme_constant_override("separation", 11)
	_ui.add_child(_left)
	_left.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	_left.grow_vertical = Control.GROW_DIRECTION_BOTH
	_left.offset_left = 26
	_left.offset_top = 40
	var items: Array = [["OYNA", UiKit.GREEN, 46, "play", 92, _open_play], ["BOMBA MAĞAZASI", UiKit.ORANGE, 26, "cart", 56, _open_shop], ["ENVANTER", UiKit.BLUE, 26, "bag", 56, _open_inventory],
		["LİDERLİK", UiKit.GOLD, 26, "trophy", 56, _open_scores], ["BAŞARIMLAR", Color(0.55, 0.32, 0.85), 26, "star", 56, _open_achievements], ["AYARLAR", UiKit.SLATE, 26, "gear", 56, _open_settings]]
	for it: Array in items:
		var b: Button = UiKit.button(it[0], it[1], it[2], it[3], Vector2(282, it[4]))
		b.pressed.connect(it[5])
		_left.add_child(b)
		b.modulate.a = 0.0
		_slide_in(b, _left.get_child_count() * 0.06)
	(_left.get_child(0) as Button).grab_focus()
	var credit: Label = UiKit.label("Yapımcı: Çipil Games   ·   Sürüm 3.3", 18, Color.WHITE, 6)
	_ui.add_child(credit)
	credit.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	credit.grow_vertical = Control.GROW_DIRECTION_BEGIN
	credit.offset_left = 28
	credit.offset_bottom = -14
	var right: VBoxContainer = VBoxContainer.new()
	right.add_theme_constant_override("separation", 9)
	_ui.add_child(right)
	right.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	right.offset_right = -20
	right.offset_top = 18
	var who: PanelContainer = UiKit.panel(Color(0.1, 0.09, 0.08, 0.78), 9)
	var wl: Label = UiKit.label("", 25, Color.WHITE, 5)
	who.add_child(wl)
	right.add_child(who)
	var money: PanelContainer = UiKit.money_chip()
	right.add_child(money)
	var xp: PanelContainer = UiKit.panel(Color(0.1, 0.09, 0.08, 0.78), 9)
	var xr: HBoxContainer = HBoxContainer.new()
	xp.add_child(xr)
	xr.add_child(UiKit.icon("xp", 34))
	var xl: Label = UiKit.label("", 22, Color(0.5, 0.85, 1.0), 5)
	xr.add_child(xl)
	right.add_child(xp)
	for c: Control in [who, money, xp]:
		c.size_flags_horizontal = Control.SIZE_SHRINK_END
	var refresh: Callable = func() -> void:
		wl.text = GameData.player_name
		xl.text = "%s  ·  %d XP" % [GameData.rank_name(), GameData.xp]
	refresh.call()
	GameData.changed.connect(refresh)
	tree_exiting.connect(func() -> void: GameData.changed.disconnect(refresh))


func _play() -> void:
	Net.start_solo()
	var cover: ColorRect = ColorRect.new()
	cover.color = Color(0.12, 0.08, 0.06)
	_ui.add_child(cover)
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var l: Label = UiKit.label("SAVAŞ ALANI HAZIRLANIYOR...", 40, UiKit.CASH, 10, true)
	var tip: Label = UiKit.label("İpucu: Siren çalınca haritadaki sarı çizgiyi izle ve sığınağa gir.", 24, Color(1, 1, 1, 0.85))
	for x: Label in [l, tip]:
		x.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cover.add_child(x)
		x.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		x.grow_horizontal = Control.GROW_DIRECTION_BOTH
	tip.offset_top = 60
	await get_tree().create_timer(0.15).timeout
	get_tree().change_scene_to_file("res://scenes/match.tscn")


# ---------------------------------------------------------------- Oyun kurma

## Seçilebilen düğme sırası; seçili olan parlak, diğerleri soluk görünür.
func _choices(names: Array, chosen: int, cols: Array, width: float, picked: Callable) -> HBoxContainer:
	var r: HBoxContainer = HBoxContainer.new()
	r.add_theme_constant_override("separation", 10)
	for i: int in names.size():
		var b: Button = UiKit.button(names[i], cols[i], 22, "", Vector2(width, 50))
		b.pressed.connect(func() -> void:
			for j: int in r.get_child_count():
				(r.get_child(j) as Control).modulate = Color.WHITE if j == i else Color(0.5, 0.5, 0.5)
			picked.call(i))
		b.modulate = Color.WHITE if i == chosen else Color(0.5, 0.5, 0.5)
		r.add_child(b)
	return r


func _map_cards(chosen: int, enabled: bool, picked: Callable) -> HBoxContainer:
	var r: HBoxContainer = HBoxContainer.new()
	r.add_theme_constant_override("separation", 12)
	var paint: Callable = func(sel: int) -> void:
		for i: int in r.get_child_count():
			var on: bool = i == sel
			(r.get_child(i) as Control).modulate = Color.WHITE if on else Color(0.62, 0.62, 0.62)
			(r.get_child(i) as Button).add_theme_stylebox_override("normal", UiKit.panel_style(Color(0.2, 0.2, 0.22), 10, UiKit.CASH if on else Color(1, 1, 1, 0.15), 4))
	for i: int in MapDef.ALL.size():
		var m: Dictionary = MapDef.ALL[i]
		var b: Button = Button.new()
		b.custom_minimum_size = Vector2(262, 196)
		b.disabled = not enabled
		for st: String in ["hover", "pressed", "disabled"]:
			b.add_theme_stylebox_override(st, UiKit.panel_style(Color(0.27, 0.27, 0.3), 10, UiKit.CASH if st != "disabled" or i == chosen else Color(1, 1, 1, 0.15), 4))
		var v: VBoxContainer = VBoxContainer.new()
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_theme_constant_override("separation", 0)
		b.add_child(v)
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
		var t: TextureRect = TextureRect.new()
		t.texture = load("res://assets/ui/%s.jpg" % m["thumb"])
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		t.custom_minimum_size = Vector2(0, 126)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(t)
		v.add_child(UiKit.label(m["name"], 23, UiKit.CASH, 5, true))
		v.add_child(UiKit.label(m["info"], 17, Color(0.86, 0.86, 0.86)))
		b.pressed.connect(func() -> void:
			Sfx.play("click")
			paint.call(i)
			picked.call(i))
		r.add_child(b)
	paint.call(chosen)
	return r


func _save_choice(key: String, value: int) -> void:
	GameData.settings[key] = value
	GameData.save_game()


const LEVEL_COLORS: Array[Color] = [UiKit.GREEN, UiKit.ORANGE, UiKit.RED]


func _open_play() -> void:
	var v: VBoxContainer = _window("OYUN KUR", UiKit.GREEN)
	v.add_child(UiKit.label("Harita", 22))
	v.add_child(_map_cards(int(GameData.settings["map"]), true, func(i: int) -> void: _save_choice("map", i)))
	_row(v, "Bot zorluğu").add_child(_choices(Bot.LEVEL_NAMES, int(GameData.settings["difficulty"]), LEVEL_COLORS, 170, func(i: int) -> void: _save_choice("difficulty", i)))
	var r: HBoxContainer = HBoxContainer.new()
	r.add_theme_constant_override("separation", 14)
	v.add_child(r)
	for it: Array in [["TEK OYUNCULU", UiKit.GREEN, "play", _play], ["ÇOK OYUNCULU", UiKit.BLUE, "bag", _open_multi]]:
		var b: Button = UiKit.button(it[0], it[1], 30, it[2], Vector2(0, 70))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(it[3])
		r.add_child(b)


func _open_multi() -> void:
	var v: VBoxContainer = _window("ÇOK OYUNCULU", UiKit.BLUE)
	_name_row(v)
	var h: Button = UiKit.button("ODA KUR", UiKit.GREEN, 30, "home", Vector2(560, 64))
	h.pressed.connect(func() -> void:
		_message("ODA KURULUYOR...", "Arkadaşların için kod hazırlanıyor.")
		Net.host_room())
	v.add_child(h)
	if not OS.has_feature("web"):  # tarayıcı güvenli sayfadan kutuya bağlanamaz, orada kutunun kendi sayfası kullanılır
		var e: Button = UiKit.button("ESP32 KUTUSUNA BAĞLAN", UiKit.ORANGE, 26, "play", Vector2(560, 56))
		e.pressed.connect(_open_box)
		v.add_child(e)
	v.add_child(UiKit.label("Ya da arkadaşının 6 haneli oda kodunu yaz:", 22))
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	v.add_child(row)
	var left: VBoxContainer = VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 14)
	row.add_child(left)
	var box: PanelContainer = UiKit.panel(Color(0.05, 0.05, 0.06), 10)
	left.add_child(box)
	_code = UiKit.label("", 52, UiKit.CASH, 6, true)
	_code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_code)
	var join: Button = UiKit.button("KATIL", UiKit.ORANGE, 30, "play", Vector2(0, 64))
	join.pressed.connect(func() -> void:
		if _typed.length() == 6:
			_join(_typed)
		else:
			Sfx.play("deny"))
	left.add_child(join)
	var pad: GridContainer = GridContainer.new()
	pad.columns = 3
	row.add_child(pad)
	for k: String in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "SİL", "0"]:
		var b: Button = UiKit.button(k, UiKit.SLATE, 24, "", Vector2(76, 52))
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_type.bind(k))
		pad.add_child(b)
	_typed = ""
	_type("")


## Kutudaki maça bağlanma: kutu kendi ekranında, bu cihaz tam çözünürlükte aynı maçı oynar.
func _open_box() -> void:
	var v: VBoxContainer = _window("ESP32 KUTUSU", UiKit.ORANGE)
	for t: String in ["1. Kutuda BİRLİKTE'ye bas.", "2. Bu cihazı kutunun ekranında yazan Wi-Fi ağına bağla.", "3. BAĞLAN'a bas, sonra kutuda BAŞLAT'a bas."]:
		v.add_child(UiKit.label(t, 24))
	if OS.has_feature("android"):
		var w: Button = UiKit.button("WI-FI AYARINI AÇ", UiKit.BLUE, 26, "gear", Vector2(560, 58))
		w.pressed.connect(func() -> void:
			var intent: JavaClass = JavaClassWrapper.wrap("android.content.Intent")
			Engine.get_singleton("AndroidRuntime").getActivity().startActivity(intent.Intent("android.settings.WIFI_SETTINGS")))
		v.add_child(w)
	var ip: LineEdit = LineEdit.new()
	ip.text = BoxMatch.address
	ip.max_length = 40
	ip.add_theme_font_size_override("font_size", 26)
	ip.custom_minimum_size = Vector2(300, 50)
	_row(v, "Kutunun adresi").add_child(ip)
	var b: Button = UiKit.button("BAĞLAN", UiKit.GREEN, 32, "play", Vector2(560, 68))
	b.pressed.connect(func() -> void:
		BoxMatch.address = ip.text.strip_edges().trim_prefix("http://").trim_suffix("/")
		get_tree().change_scene_to_file("res://scenes/box.tscn"))
	v.add_child(b)


var _code: Label
var _typed: String = ""


func _type(k: String) -> void:
	if k == "SİL":
		_typed = _typed.left(-1)
	elif _typed.length() < 6:
		_typed += k
	_code.text = _typed + "-".repeat(6 - _typed.length())


## Oda kodu bilgisayarda klavyeyle de yazılabilir.
func _input(event: InputEvent) -> void:
	var k: InputEventKey = event as InputEventKey
	if k and k.pressed and is_instance_valid(_code) and not get_viewport().gui_get_focus_owner() is LineEdit:
		var c: String = char(k.unicode)
		if c.length() == 1 and c >= "0" and c <= "9":
			_type(c)
		elif k.keycode == KEY_BACKSPACE:
			_type("SİL")


func _join(room: String) -> void:
	_message("ODAYA BAĞLANILIYOR...", "Kod: %s" % room)
	Net.join_room(room)


func _message(title: String, text: String) -> void:
	var v: VBoxContainer = _window(title, UiKit.BLUE)
	var l: Label = UiKit.label(text, 24)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 600
	v.add_child(l)


func _show_notice(text: String) -> void:
	notice = ""
	_message("BAĞLANTI", text)


## Oda ekranı: kod, iki takımın listesi, harita ve zorluk. Seçimleri yalnızca kurucu değiştirir.
func _show_lobby() -> void:
	if not Net.active() or Net.players.is_empty():
		return
	var host: bool = Net.mode == Net.Mode.HOST
	var v: VBoxContainer = _window("ODA KODU: %s" % Net.code, UiKit.BLUE)
	var teams: HBoxContainer = HBoxContainer.new()
	teams.add_theme_constant_override("separation", 14)
	v.add_child(teams)
	for team: int in 2:
		var p: PanelContainer = UiKit.panel(Soldier.TEAM_COLORS[team].darkened(0.72), 10)
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		teams.add_child(p)
		var c: VBoxContainer = VBoxContainer.new()
		c.add_theme_constant_override("separation", 0)
		p.add_child(c)
		c.add_child(UiKit.label(["MAVİ TAKIM", "KIRMIZI TAKIM"][team], 22, Soldier.TEAM_COLORS[team], 4, true))
		var n: int = 0
		for id: int in Net.players:
			if int(Net.players[id]["team"]) == team:
				n += 1
				c.add_child(UiKit.label("%s%s%s" % [Net.players[id]["name"], "  (kurucu)" if id == 1 else "", "  - SEN" if id == Net.my_id() else ""], 21))
		c.add_child(UiKit.label("+ %d bot" % (Net.TEAM_SIZE - n), 19, Color(1, 1, 1, 0.6)))
	v.add_child(_map_cards(Net.map, host, func(i: int) -> void:
		_save_choice("map", i)
		Net.set_match(i, Net.level)))
	if host:
		_row(v, "Bot zorluğu").add_child(_choices(Bot.LEVEL_NAMES, Net.level, LEVEL_COLORS, 150, func(i: int) -> void:
			_save_choice("difficulty", i)
			Net.set_match(Net.map, i)))
	else:
		v.add_child(UiKit.label("Bot zorluğu: %s   ·   Kurucunun maçı başlatması bekleniyor..." % Bot.LEVEL_NAMES[Net.level], 21))
	var r: HBoxContainer = HBoxContainer.new()
	r.add_theme_constant_override("separation", 12)
	v.add_child(r)
	var link: Button = UiKit.button("DAVET LİNKİNİ KOPYALA", UiKit.SLATE, 20, "", Vector2(270, 58))
	link.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(Net.SITE + Net.code)
		(link.find_child("Text", true, false) as Label).text = "KOPYALANDI!")
	r.add_child(link)
	var sw: Button = UiKit.button("TAKIM DEĞİŞTİR", UiKit.ORANGE, 20, "", Vector2(210, 58))
	sw.pressed.connect(Net.switch_team)
	r.add_child(sw)
	if host:
		var go: Button = UiKit.button("BAŞLAT", UiKit.GREEN, 28, "play", Vector2(0, 58))
		go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		go.pressed.connect(Net.start_match)
		r.add_child(go)


func _name_row(v: VBoxContainer) -> void:
	var e: LineEdit = LineEdit.new()
	e.text = GameData.player_name
	e.max_length = 16
	e.custom_minimum_size = Vector2(300, 44)
	e.add_theme_font_size_override("font_size", 22)
	e.text_changed.connect(func(t: String) -> void:
		GameData.player_name = t.strip_edges() if t.strip_edges() != "" else "Oyuncu"
		GameData.save_game())
	_row(v, "Oyuncu adı").add_child(e)


func _google_row(v: VBoxContainer) -> void:
	var b: Button = UiKit.button("", UiKit.BLUE, 19, "", Vector2(300, 44))
	b.pressed.connect(func() -> void:
		if Account.signed_in:
			Account.sign_out()
		else:
			Account.sign_in())
	_row(v, "Google hesabı").add_child(b)
	var info: Label = UiKit.label("", 18, Color(0.8, 0.85, 0.9))
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size.x = 560
	v.add_child(info)
	var show_state: Callable = func() -> void:
		b.text = "ÇIKIŞ YAP" if Account.signed_in else "GOOGLE İLE GİRİŞ YAP"
		info.text = Account.status if Account.status != "" else "İlerlemen kendi Google Drive'ında saklanır, başka cihazda sürer."
	show_state.call()
	Account.changed.connect(show_state)
	v.tree_exiting.connect(func() -> void: Account.changed.disconnect(show_state))


func _open_shop() -> void:
	var s: Shop = Shop.new()
	_ui.add_child(s)
	s.closed.connect(func() -> void:
		s.queue_free()
		_popup = null)
	_popup = s
	UiKit.fade_in(s)


## Ortada başlıklı pencere açar, içine doldurulacak kutuyu döndürür.
func _window(title: String, col: Color) -> VBoxContainer:
	var same: bool = title == _last_title and is_instance_valid(_popup)  # oda listesi yenilenince baştan açılmasın
	_last_title = title
	_close()
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0.04, 0.02, 0.02, 0.6)
	_ui.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_popup = shade
	var p: PanelContainer = UiKit.panel(Color(0.12, 0.11, 0.12, 0.97), 16)
	(p.get_theme_stylebox("panel") as StyleBoxFlat).border_color = col
	(p.get_theme_stylebox("panel") as StyleBoxFlat).set_border_width_all(4)
	(p.get_theme_stylebox("panel") as StyleBoxFlat).set_content_margin_all(26)
	shade.add_child(p)
	p.custom_minimum_size = Vector2(620, 0)
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	if not same:
		UiKit.fade_in(shade)
		UiKit.pop(p)
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 13)
	p.add_child(v)
	var head: HBoxContainer = HBoxContainer.new()
	v.add_child(head)
	var t: Label = UiKit.label(title, 38, col.lightened(0.35), 10, true)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var x: Button = UiKit.button("KAPAT", UiKit.RED, 20, "", Vector2(0, 46))
	x.pressed.connect(_back)
	head.add_child(x)
	return v


func _close() -> void:
	if is_instance_valid(_popup):
		_popup.queue_free()
	_popup = null


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and (event as InputEventKey).keycode == KEY_ESCAPE:
		_back()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:  # telefonun geri tuşu
		if is_instance_valid(_popup):
			_back()
		else:
			get_tree().quit()


func _back() -> void:
	if Net.active():
		Net.leave()
	_close()


func _open_achievements() -> void:
	var v: VBoxContainer = _window("BAŞARIMLAR  %d / %d" % [Achievements.unlocked_count(), Achievements.LIST.size()], Color(0.55, 0.32, 0.85))
	var sc: ScrollContainer = ScrollContainer.new()
	sc.custom_minimum_size = Vector2(960, 510)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["h_separation", "v_separation"]:
		grid.add_theme_constant_override(side, 12)
	sc.add_child(grid)
	# Kazanılanlar önce gelir
	var list: Array[Dictionary] = Achievements.LIST.filter(func(a: Dictionary) -> bool: return Achievements.unlocked(a["id"]))
	list.append_array(Achievements.LIST.filter(func(a: Dictionary) -> bool: return not Achievements.unlocked(a["id"])))
	for i: int in list.size():
		var c: Control = _achievement_row(list[i])
		grid.add_child(c)
		UiKit.pop(c, 0.05 * mini(i, 8))


func _achievement_row(a: Dictionary) -> Control:
	var got: bool = Achievements.unlocked(a["id"])
	var col: Color = a["color"]
	var p: PanelContainer = PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.panel_style(col.darkened(0.72) if got else Color(0.17, 0.17, 0.19), 12, col if got else Color(1, 1, 1, 0.12), 3))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	var r: HBoxContainer = HBoxContainer.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_constant_override("separation", 18)
	p.add_child(r)
	var medal: AchievementIcon = AchievementIcon.new().setup(a, 74, not got)
	medal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.add_child(medal)
	var c: VBoxContainer = VBoxContainer.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.add_theme_constant_override("separation", 1)
	r.add_child(c)
	c.add_child(UiKit.label(a["title"], 23, Color.WHITE if got else Color(0.75, 0.75, 0.77), 4, true))
	c.add_child(UiKit.label(a["text"], 17, Color(0.86, 0.86, 0.88)))
	var bar: ProgressBar = UiKit.bar(col.darkened(0.15), Vector2(0, 24))
	bar.max_value = a["goal"]
	bar.step = 0.01
	c.add_child(bar)
	bar.create_tween().tween_property(bar, "value", float(Achievements.progress(a["id"])), 0.7).set_delay(0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var l: Label = UiKit.label("KAZANILDI  ·  +%d $" % a["cash"] if got else "%d / %d   ·   Ödül %d $" % [Achievements.progress(a["id"]), a["goal"], a["cash"]], 15, Color.WHITE, 4)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(l)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return p


## Menü düğmesi sırası gelince soldan kayarak girer.
func _slide_in(b: Control, delay: float) -> void:
	await get_tree().process_frame
	var x: float = b.position.x
	b.position.x = x - 320
	var t: Tween = b.create_tween().set_parallel()
	t.tween_property(b, "position:x", x, 0.4).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(b, "modulate:a", 1.0, 0.2).set_delay(delay)


func _open_inventory() -> void:
	var v: VBoxContainer = _window("ENVANTER", UiKit.BLUE)
	var icons: Array[String] = ["launcher", "plane", "missile"]
	for i: int in 3:
		var b: BombType = GameData.bombs[i]
		var p: PanelContainer = UiKit.panel(Color(0.2, 0.2, 0.22), 9)
		var r: HBoxContainer = HBoxContainer.new()
		r.add_theme_constant_override("separation", 14)
		p.add_child(r)
		r.add_child(UiKit.icon(icons[i], 46, b.color))
		var c: VBoxContainer = VBoxContainer.new()
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.add_theme_constant_override("separation", -2)
		c.add_child(UiKit.label("%s NÜKLEER BOMBA" % b.title, 23, b.color, 5, true))
		c.add_child(UiKit.label(b.description, 17, Color(0.85, 0.85, 0.85)))
		r.add_child(c)
		r.add_child(UiKit.label("x%d" % GameData.count(b.id), 34, Color.WHITE, 6, true))
		v.add_child(p)
	v.add_child(UiKit.label("Rütbe: %s" % GameData.rank_name(), 24, UiKit.CASH, 5))
	var bar: ProgressBar = UiKit.bar(UiKit.GOLD, Vector2(0, 18))
	bar.value = GameData.rank_progress() * 100
	v.add_child(bar)
	v.add_child(UiKit.label("Maç: %d   Zafer: %d   Eleme: %d   Atılan bomba: %d" % [GameData.stats["matches"], GameData.stats["wins"], GameData.stats["kills"], GameData.stats["bombs"]], 21))


func _open_scores() -> void:
	var v: VBoxContainer = _window("LİDERLİK", UiKit.GOLD)
	if GameData.scores.is_empty():
		v.add_child(UiKit.label("Henüz skor yok. İlk maçını oyna, adın burada görünsün!", 22))
	for i: int in GameData.scores.size():
		var r: HBoxContainer = HBoxContainer.new()
		var col: Color = [UiKit.CASH, Color(0.82, 0.86, 0.9), Color(0.88, 0.6, 0.36)][i] if i < 3 else Color.WHITE
		r.add_child(UiKit.label("%d." % (i + 1), 25, col, 4, true))
		var n: Label = UiKit.label(str(GameData.scores[i]["name"]), 25, col, 4)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(n)
		r.add_child(UiKit.label(GameData.money_text(int(GameData.scores[i]["score"])), 25, col, 4, true))
		v.add_child(r)


func _open_settings() -> void:
	var v: VBoxContainer = _window("AYARLAR", UiKit.SLATE)
	_name_row(v)
	if Account.available():
		_google_row(v)
	for s: Array in [["Müzik", "music", 0.0, 1.0], ["Efektler", "sfx", 0.0, 1.0], ["Fare hassasiyeti", "sensitivity", 0.3, 2.5]]:
		var h: HSlider = HSlider.new()
		h.min_value = s[2]
		h.max_value = s[3]
		h.step = 0.05
		h.value = GameData.settings[s[1]]
		h.custom_minimum_size = Vector2(300, 44)
		h.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.value_changed.connect(func(x: float) -> void:
			GameData.settings[s[1]] = x
			Sfx.apply_volume()
			GameData.save_game())
		_row(v, s[0]).add_child(h)
	var qr: HBoxContainer = _row(v, "Grafik kalitesi")
	var group: Array[Button] = []
	for i: int in 3:
		var b: Button = UiKit.button(["DÜŞÜK", "ORTA", "YÜKSEK"][i], UiKit.BLUE, 19, "", Vector2(96, 44))
		b.modulate = Color.WHITE if i == int(GameData.settings["quality"]) else Color(0.55, 0.55, 0.55)
		group.append(b)
		b.pressed.connect(func() -> void:
			GameData.settings["quality"] = i
			GameData.apply_quality()
			GameData.save_game()
			for j: int in 3:
				group[j].modulate = Color.WHITE if j == i else Color(0.55, 0.55, 0.55))
		qr.add_child(b)
	if not OS.has_feature("web"):
		var q: Button = UiKit.button("OYUNDAN ÇIK", UiKit.RED, 22, "", Vector2(0, 48))
		q.pressed.connect(get_tree().quit)
		v.add_child(q)


func _row(v: VBoxContainer, text: String) -> HBoxContainer:
	var r: HBoxContainer = HBoxContainer.new()
	var l: Label = UiKit.label(text, 23)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(l)
	v.add_child(r)
	return r
