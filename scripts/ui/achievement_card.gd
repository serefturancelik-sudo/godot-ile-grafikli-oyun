class_name AchievementCard
extends Control
## Başarım açılınca oynayan kart: madalya düşer, şerit açılır, parıltı geçer, ödül sayılır, konfeti saçılır.

signal done

const SIZE: Vector2 = Vector2(520, 104)
const HOLD: float = 3.0

var data: Dictionary = {}
var _medal: AchievementIcon
var _strip: Panel
var _shine: ColorRect
var _cash: Label
var _texts: Control


func setup(a: Dictionary) -> void:
	data = a


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	offset_left = -SIZE.x / 2
	offset_right = SIZE.x / 2
	offset_top = -322
	offset_bottom = -322 + SIZE.y
	pivot_offset = SIZE / 2
	var col: Color = data["color"]
	_strip = Panel.new()
	_strip.clip_contents = true
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st: StyleBoxFlat = UiKit.panel_style(Color(0.09, 0.08, 0.1, 0.96), 18, col, 4)
	st.shadow_color = Color(col, 0.35)
	st.shadow_size = 14
	_strip.add_theme_stylebox_override("panel", st)
	add_child(_strip)
	_texts = Control.new()
	_texts.position = Vector2(118, 9)
	_strip.add_child(_texts)
	for t: Array in [["BAŞARIM AÇILDI", 16, col.lightened(0.35), 0], [data["title"], 31, Color.WHITE, 16], [data["text"], 18, Color(0.84, 0.84, 0.86), 54]]:
		var l: Label = UiKit.label(t[0], t[1], t[2], 4, t[1] != 18)
		l.position.y = t[3]
		_texts.add_child(l)
	_cash = UiKit.label("+0 $", 25, UiKit.CASH, 6, true)
	_cash.position = Vector2(SIZE.x - 118, 6)
	_strip.add_child(_cash)
	_shine = ColorRect.new()
	_shine.color = Color(1, 1, 1, 0.3)
	_shine.size = Vector2(46, 220)
	_shine.position = Vector2(-140, -50)
	_shine.rotation = 0.35
	_shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.add_child(_shine)
	_medal = AchievementIcon.new().setup(data, 100)
	_medal.pivot_offset = Vector2(50, 50)
	add_child(_medal)
	_play()


## Şeridin genişliğini ortadan iki yana büyütür; madalya sol ucuna oturur.
func _open(w: float) -> void:
	_strip.size = Vector2(w, SIZE.y)
	_strip.position = Vector2((SIZE.x - w) / 2, 0)
	_medal.position.x = _strip.position.x + 6 - 4.0 * w / SIZE.x


func _play() -> void:
	Sfx.play("achieve")
	_open(104)
	_strip.modulate.a = 0.0
	_texts.modulate.a = 0.0
	_cash.modulate.a = 0.0
	_medal.position.y = -260
	_medal.scale = Vector2.ONE * 2.2
	_medal.rotation = -TAU
	var t: Tween = create_tween()
	t.tween_property(_medal, "position:y", 2.0, 0.42).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(_medal, "scale", Vector2.ONE, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(_medal, "rotation", 0.0, 0.42).set_ease(Tween.EASE_OUT)
	t.tween_callback(func() -> void:
		_medal.burst()
		_confetti())
	t.tween_property(_strip, "modulate:a", 1.0, 0.06)
	t.tween_method(_open, 104.0, SIZE.x, 0.38).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(_texts, "modulate:a", 1.0, 0.18)
	t.parallel().tween_property(_texts, "position:x", 118.0, 0.25).from(170.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(_shine, "position:x", SIZE.x + 80, 0.7).set_delay(0.1)
	t.parallel().tween_property(_cash, "modulate:a", 1.0, 0.15).set_delay(0.2)
	t.parallel().tween_method(func(v: float) -> void:
		_cash.text = "+%d $" % int(v)
		_cash.position.x = SIZE.x - 18 - _cash.get_minimum_size().x, 0.0, float(data["cash"]), 0.6).set_delay(0.2)
	t.tween_property(self, "scale", Vector2.ONE * 1.04, 0.09)
	t.tween_property(self, "scale", Vector2.ONE, 0.12)
	t.tween_interval(HOLD - 1.2)
	t.tween_property(_shine, "position:x", -140.0, 0.6)
	t.tween_interval(0.4)
	t.tween_property(_texts, "modulate:a", 0.0, 0.12)
	t.parallel().tween_property(_cash, "modulate:a", 0.0, 0.12)
	t.tween_method(_open, SIZE.x, 104.0, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	t.tween_property(self, "position:y", position.y - 90, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(self, "modulate:a", 0.0, 0.3)
	t.parallel().tween_property(self, "scale", Vector2.ONE * 0.3, 0.3)
	t.tween_callback(func() -> void:
		done.emit()
		queue_free())


func _confetti() -> void:
	var p: CPUParticles2D = CPUParticles2D.new()
	p.texture = load("res://assets/ui/star.svg")
	p.amount = 34
	p.lifetime = 1.3
	p.one_shot = true
	p.explosiveness = 1.0
	p.position = SIZE / 2
	p.spread = 180.0
	p.gravity = Vector2(0, 420)
	p.initial_velocity_min = 170.0
	p.initial_velocity_max = 430.0
	p.angular_velocity_min = -400.0
	p.angular_velocity_max = 400.0
	p.scale_amount_min = 0.1
	p.scale_amount_max = 0.24
	var g: Gradient = Gradient.new()
	g.colors = PackedColorArray([Color.WHITE, (data["color"] as Color).lightened(0.2), UiKit.CASH])
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	p.color_initial_ramp = g
	var fade: Gradient = Gradient.new()
	fade.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	fade.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
	p.color_ramp = fade
	p.show_behind_parent = true
	add_child(p)
	p.emitting = true
