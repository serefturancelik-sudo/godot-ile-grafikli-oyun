class_name Hud
extends CanvasLayer
## Savaş arayüzü: süre, skor, can, silah yuvaları, mini harita, öldürme akışı, uyarılar.

const SLOT_TITLES: Array[String] = ["TÜFEK", "KÜÇÜK\nNÜKLEER", "ORTA\nHAVA", "BÜYÜK\nSİLO"]
const SLOT_ICONS: Array[String] = ["rifle", "launcher", "plane", "missile"]

var game: MatchManager
var _root: Control
var _play: Control
var _timer: Label
var _score_bar: ProgressBar
var _score: Label
var _hp: ProgressBar
var _hp_text: Label
var _ammo: Label
var _slots: Array[PanelContainer] = []
var _slot_counts: Array[Label] = []
var _feed: VBoxContainer
var _chat: VBoxContainer
var _banner: Label
var _banner_sub: Label
var _banner_left: float = 0.0
var _alert: Label
var _rad: Control
var _rad_bar: ProgressBar
var _rad_text: Label
var _cross: Control
var _hit_left: float = 0.0
var _hit_kill: bool = false
var _hurt: TextureRect
var _flash: ColorRect
var _center: Label
var _pause: Control
var _mouse_inside: bool = false
## Tarayıcıda fare kilidi: bekleyen tıklama ve arka arkaya reddedilen denemeler.
var _lock_wait: float = 0.0
var _lock_fails: int = 0
var _esc_guard: float = 0.0
var _shown_ammo: int = -1
var _shop: Control


func setup(p_game: MatchManager) -> Hud:
	game = p_game
	return self


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = _full(Control.new(), self)
	_make_overlays()
	_play = _full(Control.new(), _root)
	if Net.active():
		var marks: FriendMarks = FriendMarks.new()
		marks.game = game
		_full(marks, _play)
	_make_top()
	_make_bottom()
	_make_feeds()
	_make_messages()
	if game.touch_mode:
		_add_touch()
	_make_buttons()
	Events.kill_feed.connect(_on_kill)
	Net.closed.connect(_on_closed)
	Events.chat.connect(_on_chat)
	Events.banner.connect(_on_banner)
	Events.hit_confirmed.connect(func(killed: bool) -> void:
		_hit_left = 0.25
		_hit_kill = killed
		Sfx.play("hit", 0.0 if killed else -6.0, 0.7 if killed else 1.0))
	Events.player_kill.connect(_on_my_kill)
	Events.player_door_slide.connect(func() -> void: _float_text("KIL PAYI!", 72, 0.0, 0.9))
	Events.player_hurt.connect(func(a: float) -> void: _hurt.modulate.a = minf(1.0, _hurt.modulate.a + a * 0.03 + 0.15))
	Events.flash.connect(func(c: Color, s: float) -> void:
		_flash.color = c
		create_tween().tween_property(_flash, "color:a", 0.0, s))


func _full(c: Control, parent: Node) -> Control:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c


func _make_overlays() -> void:
	var g: Gradient = Gradient.new()
	g.colors = PackedColorArray([Color(0.7, 0, 0, 0), Color(0.75, 0.03, 0, 0.75)])
	g.offsets = PackedFloat32Array([0.55, 1.0])
	var gt: GradientTexture2D = GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.05, 0.5)
	_hurt = TextureRect.new()
	_hurt.texture = gt
	_hurt.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hurt.modulate.a = 0.0
	_full(_hurt, _root)
	_cross = _full(Control.new(), _root)
	_cross.draw.connect(_draw_cross)
	_flash = ColorRect.new()
	_flash.color = Color(1, 1, 1, 0)
	_full(_flash, _root)


func _make_top() -> void:
	var box: VBoxContainer = VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 4)
	_play.add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.offset_top = 8
	_timer = UiKit.label("", 25, Color.WHITE, 8, true)
	_timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_timer)
	_score_bar = UiKit.bar(Soldier.TEAM_COLORS[0].darkened(0.3), Vector2(400, 26))
	_score_bar.add_theme_stylebox_override("background", UiKit.panel_style(Color(0.78, 0.2, 0.18), 5, Color(0, 0, 0, 0.6)))
	_score_bar.max_value = 1.0
	_score_bar.step = 0.001
	box.add_child(_score_bar)
	_score = UiKit.label("", 19, Color.WHITE, 6, true)
	_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_score.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_score_bar.add_child(_score)
	_score.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var map: Minimap = Minimap.new()
	map.game = game
	_play.add_child(map)
	map.position = Vector2(14, 66 if game.touch_mode else 14)
	map.size = Vector2(176, 176)
	_alert = UiKit.label("", 20, Color(1, 0.35, 0.3), 7, true)
	_alert.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_alert.position = Vector2(14, map.position.y + 182)
	_alert.custom_minimum_size.x = 176
	_play.add_child(_alert)


func _make_bottom() -> void:
	var hp_row: HBoxContainer = HBoxContainer.new()
	hp_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_row.add_theme_constant_override("separation", 8)
	_play.add_child(hp_row)
	hp_row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	hp_row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hp_row.offset_left = 16
	hp_row.offset_bottom = -14
	hp_row.add_child(UiKit.icon("heart", 30, Color(1, 0.35, 0.35)))
	_hp = UiKit.bar(Color(0.25, 0.72, 0.3), Vector2(230, 30))
	hp_row.add_child(_hp)
	_hp_text = UiKit.label("", 19, Color.WHITE, 6, true)
	_hp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hp_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hp.add_child(_hp_text)
	_hp_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var col: VBoxContainer = VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_play.add_child(col)
	col.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	col.grow_horizontal = Control.GROW_DIRECTION_BOTH
	col.grow_vertical = Control.GROW_DIRECTION_BEGIN
	col.offset_bottom = -12
	_rad = HBoxContainer.new()
	(_rad as HBoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	_rad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_rad)
	var ri: TextureRect = UiKit.icon("coin", 46)
	ri.texture = Mats.tex("rad_tri")
	_rad.add_child(ri)
	var rv: VBoxContainer = VBoxContainer.new()
	rv.add_theme_constant_override("separation", 0)
	_rad.add_child(rv)
	_rad_text = UiKit.label("", 21, Color(1, 0.82, 0.15), 7, true)
	rv.add_child(_rad_text)
	_rad_bar = UiKit.bar(Color(0.95, 0.72, 0.1), Vector2(290, 14))
	_rad_bar.max_value = 40.0
	_rad_bar.step = 0.1
	rv.add_child(_rad_bar)
	_ammo = UiKit.label("", 27, Color.WHITE, 9, true)
	_ammo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_ammo)
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 7)
	col.add_child(row)
	for i: int in 4:
		var p: PanelContainer = PanelContainer.new()
		p.custom_minimum_size = Vector2(80, 78)
		var v: VBoxContainer = VBoxContainer.new()
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", -4)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(v)
		var top: HBoxContainer = HBoxContainer.new()
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(top)
		top.add_child(UiKit.label(str(i + 1), 15, Color(1, 1, 1, 0.8), 4))
		top.add_child(UiKit.icon(SLOT_ICONS[i], 30, Color.WHITE if i == 0 else GameData.bombs[i - 1].color))
		var cnt: Label = UiKit.label("", 17, UiKit.CASH, 5, true)
		top.add_child(cnt)
		_slot_counts.append(cnt)
		var t: Label = UiKit.label(SLOT_TITLES[i], 13, Color.WHITE, 4)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t.add_theme_constant_override("line_spacing", -4)
		v.add_child(t)
		p.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and e.pressed:
				game.player.select(i))
		row.add_child(p)
		_slots.append(p)
	_select_slot(0)
	game.player.weapon_changed.connect(_select_slot)


func _select_slot(slot: int) -> void:
	for i: int in 4:
		var s: StyleBoxFlat = UiKit.panel_style(Color(0.1, 0.12, 0.16, 0.75), 5, Color(0.35, 0.62, 1.0) if i == slot else Color(1, 1, 1, 0.16), 4 if i == slot else 2)
		s.content_margin_left = 5
		s.content_margin_right = 5
		s.content_margin_top = 3
		s.content_margin_bottom = 3
		_slots[i].add_theme_stylebox_override("panel", s)
	UiKit.bump(_slots[slot], 1.18)


func _make_feeds() -> void:
	_feed = VBoxContainer.new()
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_play.add_child(_feed)
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_feed.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_feed.offset_right = -14
	_feed.offset_top = 66
	_chat = VBoxContainer.new()
	_chat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chat.add_theme_constant_override("separation", 0)
	_play.add_child(_chat)
	_chat.position = Vector2(16, 300 if game.touch_mode else 250)


func _make_messages() -> void:
	var box: VBoxContainer = VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", -4)
	_root.add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.offset_top = 84
	_banner = UiKit.label("", 44, Color.WHITE, 14, true)
	_banner_sub = UiKit.label("", 28, Color.WHITE, 10, true)
	for l: Label in [_banner, _banner_sub]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(l)
	_center = UiKit.label("", 34, Color.WHITE, 12, true)
	_center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_center)
	_center.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_center.offset_top = 60


func _make_buttons() -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_play.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	row.offset_right = -14
	row.offset_top = 12
	row.add_child(UiKit.money_chip())
	var s: Button = UiKit.button("" if game.touch_mode else "B", UiKit.ORANGE, 19, "cart", Vector2(0, 46))
	s.focus_mode = Control.FOCUS_NONE
	s.pressed.connect(open_shop)
	row.add_child(s)
	var p: Button = UiKit.button("" if game.touch_mode else "ESC", UiKit.SLATE, 19, "gear", Vector2(0, 46))
	p.focus_mode = Control.FOCUS_NONE
	p.pressed.connect(open_pause)
	row.add_child(p)


func _on_kill(killer: String, kt: int, weapon: String, victim: String, vt: int) -> void:
	var p: PanelContainer = UiKit.panel(Color(0.06, 0.06, 0.08, 0.72), 5)
	(p.get_theme_stylebox("panel") as StyleBoxFlat).content_margin_top = 2
	(p.get_theme_stylebox("panel") as StyleBoxFlat).content_margin_bottom = 2
	p.size_flags_horizontal = Control.SIZE_SHRINK_END
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var r: HBoxContainer = HBoxContainer.new()
	p.add_child(r)
	r.add_child(UiKit.label(killer, 17, Soldier.TEAM_COLORS[kt] if kt >= 0 else Color(0.85, 0.85, 0.5)))
	if weapon == "TÜFEK":
		r.add_child(UiKit.icon("rifle", 24))
	else:
		r.add_child(UiKit.label("[%s]" % weapon, 16, Color(1, 0.9, 0.7)))
	r.add_child(UiKit.label(victim, 17, Soldier.TEAM_COLORS[vt]))
	_feed.add_child(p)
	p.modulate.a = 0.0
	p.create_tween().tween_property(p, "modulate:a", 1.0, 0.2)
	UiKit.bump.call_deferred(p, 1.25)
	if _feed.get_child_count() > 8:
		_feed.get_child(0).queue_free()
	var t: Tween = p.create_tween()
	t.tween_interval(5.0)
	t.tween_property(p, "modulate:a", 0.0, 0.5)
	t.tween_callback(p.queue_free)


## Eleme sonrası nişangâhın yanından yükselen ödül yazısı.
func _on_my_kill(_weapon: String, headshot: bool, sliding: bool) -> void:
	_float_text(("KAFADAN! " if headshot else "KAYARAK! " if sliding else "") + "+100 $", 30, 40.0, 0.7)


func _float_text(text: String, font_size: int, y: float, hold: float) -> void:
	var l: Label = UiKit.label(text, font_size, UiKit.CASH, 12, true)
	_play.add_child(l)
	l.position = _play.size / 2 + Vector2(-l.get_minimum_size().x / 2, y)
	UiKit.bump(l, 1.7)
	var t: Tween = l.create_tween().set_parallel()
	t.tween_property(l, "position:y", l.position.y - 130, hold + 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	t.tween_property(l, "modulate:a", 0.0, 0.4).set_delay(hold)
	t.chain().tween_callback(l.queue_free)


func _on_chat(sender: String, text: String, col: Color) -> void:
	var r: HBoxContainer = HBoxContainer.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_child(UiKit.label("[%s]:" % sender, 18, col, 6))
	r.add_child(UiKit.label(text, 18, Color.WHITE, 6))
	_chat.add_child(r)
	r.modulate.a = 0.0
	r.create_tween().tween_property(r, "modulate:a", 1.0, 0.25)
	if _chat.get_child_count() > 5:
		_chat.get_child(0).queue_free()
	var t: Tween = r.create_tween()
	t.tween_interval(6.0)
	t.tween_property(r, "modulate:a", 0.0, 0.6)
	t.tween_callback(r.queue_free)


func _on_banner(text: String, sub: String, col: Color, seconds: float) -> void:
	_banner.text = text
	_banner_sub.text = sub
	_banner.add_theme_color_override("font_color", col)
	_banner_left = seconds
	_banner.pivot_offset = _banner.size / 2
	_banner.scale = Vector2.ONE * 1.4
	create_tween().tween_property(_banner, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


static func clock(seconds: float) -> String:
	var s: int = maxi(0, ceili(seconds))
	return "%d:%02d" % [s / 60, s % 60]


func _process(delta: float) -> void:
	_play.visible = not game.frozen and not _shop
	_banner_left -= delta
	_banner.visible = _banner_left > 0.0
	_banner_sub.visible = _banner_left > 0.0
	_hurt.modulate.a = move_toward(_hurt.modulate.a, 0.35 if game.player.hp < 30 and game.player.alive else 0.0, delta * 0.8)
	_hit_left -= delta
	_cross.queue_redraw()
	_timer.text = "Süre: %s  |  Skor: %d - %d" % [clock(game.time_left), game.score[0], game.score[1]]
	var total: float = game.score[0] + game.score[1]
	_score_bar.value = 0.5 if total == 0 else clampf(game.score[0] / total, 0.08, 0.92)
	_score.text = "MAVİ  %d  /  %d  KIRMIZI" % game.score
	var pl: Player = game.player
	_hp.value = pl.hp
	_hp_text.text = "%d/100" % ceili(pl.hp)
	if pl.slot == 0:
		_ammo.text = "DOLDURULUYOR..." if pl.is_reloading() else "MERMİ: %d/%d" % [pl.ammo, Soldier.MAG_SIZE]
	else:
		_ammo.text = "MÜHİMMAT: %d" % GameData.count(pl.current_bomb().id)
	for i: int in range(1, 4):
		_slot_counts[i].text = "x%d" % GameData.count(GameData.bombs[i - 1].id)
	_update_warnings(pl)
	if pl.slot == 0 and pl.ammo != _shown_ammo:
		_shown_ammo = pl.ammo
		UiKit.bump(_ammo, 1.12)
	if not game.touch_mode:
		_watch_mouse(delta)


func _update_warnings(pl: Player) -> void:
	_alert.text = ""
	if game.strike:
		_alert.text = "HAVA SALDIRISI YOLDA!\n(%s)" % clock(game.strike.time_left)
	var dose: float = game.radiation_at(pl.global_position)
	_rad.visible = dose > 0.0
	if dose > 0.0:
		_rad_text.text = "RADYASYON TEHLİKESİ: SEVİYE %d" % (5 if dose > 5.0 else 2)
		_rad_bar.value = game.radiation_left(pl.global_position)
	Sfx.set_loop("geiger", dose > 0.0 and pl.alive and not get_tree().paused and game.running, -6.0)
	_center.text = "DİĞER OYUNCULAR BEKLENİYOR..." if game.waiting else ""
	if not game.touch_mode and not game.waiting and not game.menu_open and pl.mouse_look.waiting():
		_center.text = "BAKMAK İÇİN EKRANA TIKLA"
	if game.frozen:
		return
	if not pl.alive:
		_center.text = "ELENDİN!\nYeniden doğuş: %d" % ceili(game.respawn_time(pl)) if not game.danger else "ELENDİN!\nBomba düşünce geri döneceksin"
	if game.danger:
		_banner_left = maxf(_banner_left, 0.1)
		_banner.text = "BOMBA ÇARPMA SÜRESİ: %s!" % clock(game.big_timer)
		_banner.add_theme_color_override("font_color", Color(1, 0.3, 0.25))
		if game.arena.is_sheltered(pl.global_position):
			_banner_sub.text = "SIĞINAKTASIN, GÜVENDESİN"
		elif game.big_timer < MatchManager.DOOR_CLOSE_AT:
			_banner_sub.text = "KAPI KAPANIYOR! %s KAYARAK GİR!" % ("KAY İLE" if game.touch_mode else "C İLE")
		else:
			_banner_sub.text = "Sığınağa koş: %d metre (haritadaki sarı çizgi)" % pl.global_position.distance_to(game.arena.nearest_bunker(pl.global_position).position)


func _draw_cross() -> void:
	if game.frozen or not game.player.alive:
		return
	var c: Vector2 = _cross.size / 2
	var gap: float = 8.0 + game.player.velocity.length() * 0.9
	for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		_cross.draw_line(c + d * (gap - 1), c + d * (gap + 14), Color(0, 0, 0, 0.7), 5.0)
		_cross.draw_line(c + d * gap, c + d * (gap + 13), Color.WHITE, 2.5)
	_cross.draw_circle(c, 2.0, Color.WHITE)
	if _hit_left > 0.0:
		var col: Color = Color(1, 0.2, 0.15) if _hit_kill else Color.WHITE
		for d: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			_cross.draw_line(c + d * 9, c + d * 19, col, 3.5)


func _add_touch() -> void:
	var t: TouchControls = TouchControls.new()
	t.player = game.player
	_play.add_child(t)


## Tarayıcıda Esc fareyi serbest bırakır ama oyuna haber vermez; kilit kaybolunca biz duraklatırız.
func _watch_mouse(delta: float) -> void:
	var locked: bool = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var look: MouseLook = game.player.mouse_look
	_esc_guard -= delta
	if look.update(delta, locked) and game.running and not game.menu_open:
		_esc_guard = 0.4
		open_pause()
	if locked:
		_lock_fails = 0
		look.free_mode = false
		_lock_wait = 0.0
	elif _lock_wait > 0.0:
		_lock_wait -= delta
		if _lock_wait <= 0.0 and not game.menu_open:
			_lock_fails += 1
			look.free_mode = _lock_fails >= 3  # bu sayfa kilide hiç izin vermiyor
	if look.web and look.free_mode and not locked and _mouse_inside and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and game.running and not game.menu_open:
		_edge_turn(delta)


## Kilitsiz bakış: düğme basılıyken fare kenardaysa yavaşça döner. Basılı değilken kamera asla kendi kendine dönmez.
func _edge_turn(delta: float) -> void:
	var m: Vector2 = _root.get_local_mouse_position()
	var edge: float = 70.0  # kenara yaklaştıkça hızlanır
	var push: float = clampf((m.x - _root.size.x + edge) / edge, 0.0, 1.0) - clampf((edge - m.x) / edge, 0.0, 1.0)
	game.player.look(Vector2(push * 500.0 * delta, 0))


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed and not game.touch_mode:  # tablet kendini bilgisayar diye tanıttı
		game.touch_mode = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		game.player.mouse_look.free_mode = false
		_add_touch()
	if not game.running:
		return
	if event is InputEventMouseButton and event.pressed and not game.touch_mode and not game.menu_open and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if _lock_wait <= 0.0:
			_lock_wait = 1.5
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_B and not _pause:
			if _shop:
				close_shop()
			else:
				open_shop()
		elif event.physical_keycode == KEY_ESCAPE and _esc_guard <= 0.0:
			if _shop:
				close_shop()
			elif _pause:
				close_pause()
			else:
				open_pause()


func open_shop() -> void:
	if _shop or game.frozen:
		return
	_set_paused(true)
	var s: Shop = Shop.new()
	s.closed.connect(close_shop)
	_root.add_child(s)
	_shop = s
	UiKit.fade_in(s)


func close_shop() -> void:
	_shop.queue_free()
	_shop = null
	_set_paused(false)


func open_pause() -> void:
	if _pause:
		return
	_set_paused(true)
	_pause = ColorRect.new()
	(_pause as ColorRect).color = Color(0.03, 0.03, 0.05, 0.72)
	_full(_pause, _root)
	_pause.mouse_filter = Control.MOUSE_FILTER_STOP
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	_pause.add_child(v)
	v.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	v.grow_horizontal = Control.GROW_DIRECTION_BOTH
	v.grow_vertical = Control.GROW_DIRECTION_BOTH
	var title: Label = UiKit.label("MENÜ - SAVAŞ SÜRÜYOR!" if Net.active() else "DURAKLATILDI", 46, UiKit.CASH, 12, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var help: Label = UiKit.label("WASD hareket   ·   Fare nişan   ·   Sol tık ateş   ·   Sağ tık yakınlaş\n1-4 silah   ·   R doldur   ·   Shift koş   ·   Boşluk zıpla   ·   C kay   ·   B mağaza", 21, Color.WHITE, 6)
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(help)
	var a: Button = UiKit.button("DEVAM ET", UiKit.GREEN, 28, "play", Vector2(320, 60))
	a.pressed.connect(close_pause)
	v.add_child(a)
	var b: Button = UiKit.button("ODADAN AYRIL" if Net.active() else "ANA MENÜYE DÖN", UiKit.SLATE, 26, "home", Vector2(320, 56))
	b.pressed.connect(game.leave)
	v.add_child(b)
	for x: Button in [a, b]:
		x.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	UiKit.fade_in(_pause)
	UiKit.pop(v)


## Kurucu ayrıldı: ana menüye dön, nedenini orada göster.
func _on_closed(reason: String) -> void:
	MainMenu.notice = reason
	game.leave()


func close_pause() -> void:
	_pause.queue_free()
	_pause = null
	_set_paused(false)


func _set_paused(on: bool) -> void:
	game.menu_open = on
	get_tree().paused = on and not Net.active()  # çok oyunculuda savaş durmaz
	if not game.touch_mode:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and game and game.running:  # telefonun geri tuşu
		if _shop:
			close_shop()
		elif _pause:
			close_pause()
		else:
			open_pause()
	if what == NOTIFICATION_WM_MOUSE_ENTER:
		_mouse_inside = true
	elif what == NOTIFICATION_WM_MOUSE_EXIT:  # fare sayfadan çıkınca dönme dursun
		_mouse_inside = false
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and game and game.running and not _shop and not _pause and not OS.has_feature("editor"):
		open_pause()
