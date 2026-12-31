class_name UiKit
extends RefCounted
## Arayüz parçaları tek yerde: renkler, yazılar, parlak düğmeler ve paneller.

const GREEN: Color = Color(0.20, 0.70, 0.24)
const ORANGE: Color = Color(0.93, 0.47, 0.10)
const BLUE: Color = Color(0.13, 0.50, 0.88)
const GOLD: Color = Color(0.94, 0.66, 0.08)
const SLATE: Color = Color(0.42, 0.48, 0.55)
const RED: Color = Color(0.85, 0.22, 0.18)
const CASH: Color = Color(1.0, 0.86, 0.35)

static var _black_font: Font


static func black() -> Font:
	if _black_font == null:
		_black_font = load("res://assets/fonts/FiraSansCondensed-Black.ttf")
	return _black_font


static func icon(icon_name: String, size: float, tint: Color = Color.WHITE) -> TextureRect:
	var t: TextureRect = TextureRect.new()
	t.texture = load("res://assets/ui/%s.svg" % icon_name)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2.ONE * size
	t.modulate = tint
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## Kısa büyüyüp yerine oturma.
static func bump(c: Control, amount: float = 1.15) -> void:
	c.pivot_offset = c.size / 2
	c.scale = Vector2.ONE * amount
	c.create_tween().tween_property(c, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Pencere açılışı: ortasından büyür. Boyut ilk karede belli olduğu için ertelenir.
static func pop(c: Control, delay: float = 0.0) -> void:
	c.scale = Vector2.ONE * 0.01
	await c.get_tree().process_frame
	if not is_instance_valid(c):
		return
	c.pivot_offset = c.size / 2
	c.scale = Vector2.ONE * 0.72
	var a: float = c.modulate.a
	c.modulate.a = 0.0
	var t: Tween = c.create_tween().set_parallel()
	t.tween_property(c, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(delay)
	t.tween_property(c, "modulate:a", a, 0.15).set_delay(delay)


static func fade_in(c: CanvasItem, seconds: float = 0.18) -> void:
	c.modulate.a = 0.0
	c.create_tween().tween_property(c, "modulate:a", 1.0, seconds)


static func label(text: String, size: int, col: Color = Color.WHITE, outline: int = 0, heavy: bool = false) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if heavy:
		l.add_theme_font_override("font", black())
	if outline > 0:
		l.add_theme_constant_override("outline_size", outline)
		l.add_theme_color_override("font_outline_color", Color(0.07, 0.05, 0.05))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func panel_style(col: Color, radius: int = 10, border: Color = Color(1, 1, 1, 0.14), width: int = 2) -> StyleBoxFlat:
	var s: StyleBoxFlat = StyleBoxFlat.new()
	s.bg_color = col
	s.set_corner_radius_all(radius)
	s.set_border_width_all(width)
	s.border_color = border
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


static func panel(col: Color = Color(0.09, 0.09, 0.11, 0.88), radius: int = 10) -> PanelContainer:
	var p: PanelContainer = PanelContainer.new()
	p.add_theme_stylebox_override("panel", panel_style(col, radius))
	return p


## Parlak, kabartmalı düğme.
static func button(text: String, col: Color, font_size: int = 26, icon_name: String = "", min_size: Vector2 = Vector2(0, 54)) -> Button:
	var b: Button = Button.new()
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_ALL
	for st: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		var c: Color = {"normal": col, "hover": col.lightened(0.14), "pressed": col.darkened(0.15), "disabled": Color(0.3, 0.3, 0.32)}.get(st, col)
		var s: StyleBoxFlat = panel_style(c, 11, c.lightened(0.38), 3)
		s.shadow_color = Color(0, 0, 0, 0.35)
		s.shadow_size = 5
		s.shadow_offset = Vector2(0, 3)
		if st == "focus":
			s.draw_center = false
			s.border_color = Color(1, 1, 1, 0.75)
			s.shadow_size = 0
		b.add_theme_stylebox_override(st, s)
	var gloss: Panel = Panel.new()
	var gs: StyleBoxFlat = StyleBoxFlat.new()
	gs.bg_color = Color(1, 1, 1, 0.15)
	gs.corner_radius_top_left = 9
	gs.corner_radius_top_right = 9
	gloss.add_theme_stylebox_override("panel", gs)
	gloss.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(gloss)
	gloss.anchor_right = 1.0
	gloss.anchor_bottom = 0.48
	gloss.offset_left = 4
	gloss.offset_right = -4
	gloss.offset_top = 4
	var row: HBoxContainer = HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 14
	row.offset_right = -14
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	if icon_name != "":
		row.add_child(icon(icon_name, font_size * 1.3))
	else:
		row.alignment = BoxContainer.ALIGNMENT_CENTER
	var l: Label = label(text, font_size, Color.WHITE, 7, true)
	l.name = "Text"
	l.add_theme_color_override("font_outline_color", col.darkened(0.55))
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	if min_size.x == 0.0:
		b.custom_minimum_size.x = l.get_minimum_size().x + 40 + (font_size * 1.3 + 12 if icon_name != "" else 0.0)
	b.pressed.connect(func() -> void:
		Sfx.play("click")
		if b.is_inside_tree():
			bump(b, 0.92))
	b.mouse_entered.connect(func() -> void:
		b.pivot_offset = b.size / 2
		b.create_tween().tween_property(b, "scale", Vector2.ONE * 1.035, 0.08))
	b.mouse_exited.connect(func() -> void: b.create_tween().tween_property(b, "scale", Vector2.ONE, 0.1))
	return b


static func bar(col: Color, size: Vector2) -> ProgressBar:
	var p: ProgressBar = ProgressBar.new()
	p.custom_minimum_size = size
	p.show_percentage = false
	p.add_theme_stylebox_override("background", panel_style(Color(0.07, 0.07, 0.08, 0.8), 5, Color(0, 0, 0, 0.6)))
	var f: StyleBoxFlat = panel_style(col, 5, col.lightened(0.25), 2)
	p.add_theme_stylebox_override("fill", f)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


## Bakiye rozeti (sağ üst). GameData değişince kendini yeniler.
static func money_chip() -> PanelContainer:
	var p: PanelContainer = panel(Color(0.1, 0.09, 0.08, 0.78), 9)
	var r: HBoxContainer = HBoxContainer.new()
	r.add_theme_constant_override("separation", 10)
	p.add_child(r)
	r.add_child(icon("coin", 34))
	var l: Label = label("", 25, CASH, 5)
	r.add_child(l)
	# Para değişince sayı akarak yeni değere gelir
	var show: Callable = func(v: float) -> void:
		l.set_meta("v", v)
		l.text = "%s $" % GameData.money_text(int(v))
	show.call(float(GameData.money))
	var refresh: Callable = func() -> void:
		var from: float = l.get_meta("v")
		if int(from) != GameData.money and p.is_inside_tree():
			if l.has_meta("t"):
				(l.get_meta("t") as Tween).kill()
			var t: Tween = l.create_tween()
			t.tween_method(show, from, float(GameData.money), 0.5)
			l.set_meta("t", t)
			bump(p, 1.12)
	GameData.changed.connect(refresh)
	p.tree_exiting.connect(func() -> void: GameData.changed.disconnect(refresh))
	return p
