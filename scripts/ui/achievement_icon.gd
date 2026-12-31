class_name AchievementIcon
extends Control
## Hareketli madalya: renkli rozet, dönen ışınlar ve başarıma özel simge animasyonu.

var data: Dictionary = {}
var locked: bool = false
var _icon: TextureRect
var _time: float = randf() * 6.0
var _burst: float = 1.0


func setup(a: Dictionary, diameter: float, is_locked: bool = false) -> AchievementIcon:
	data = a
	locked = is_locked
	custom_minimum_size = Vector2.ONE * diameter
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon = UiKit.icon(a["icon"], diameter * 0.54, Color(1, 1, 1, 0.45) if is_locked else Color.WHITE)
	_icon.size = _icon.custom_minimum_size
	_icon.pivot_offset = _icon.size / 2
	add_child(_icon)
	return self


## Kart açılırken bir kez patlayan ışık halkası.
func burst() -> void:
	_burst = 0.0


func _process(delta: float) -> void:
	_time += delta
	_burst = minf(1.0, _burst + delta * 1.6)
	var o: Vector2 = Vector2.ZERO
	var rot: float = 0.0
	var scl: Vector2 = Vector2.ONE
	var r: float = size.x
	if not locked:
		var beat: float = fmod(_time, 1.6) / 1.6
		match str(data["anim"]):
			"spin":
				rot = smoothstep(0.0, 0.55, beat) * TAU
			"pulse":
				scl *= 1.0 + 0.16 * absf(sin(_time * 3.6))
			"shake":
				rot = sin(_time * 34.0) * 0.16 * maxf(0.0, 1.0 - beat * 2.2)
				o.x = -r * 0.05 * maxf(0.0, 1.0 - beat * 2.2)
			"flicker":
				scl = Vector2(1.0 + sin(_time * 11.0) * 0.05, 1.0 + sin(_time * 8.0) * 0.12)
			"fly":
				o = Vector2(lerpf(-0.55, 0.55, beat), -sin(beat * PI) * 0.1) * r
				_icon.modulate.a = clampf(sin(beat * PI) * 2.2, 0.0, 1.0)
			"launch":
				o.y = lerpf(0.5, -0.55, beat) * r
				_icon.modulate.a = clampf(sin(beat * PI) * 2.2, 0.0, 1.0)
			"slide":
				o.x = lerpf(-0.45, 0.35, ease(beat, 0.35)) * r
				rot = -0.12
				_icon.modulate.a = clampf(sin(beat * PI) * 2.4, 0.0, 1.0)
			"drop":
				var d: float = clampf(beat * 2.4, 0.0, 1.0)
				o.y = -r * 0.5 * (1.0 - d * d)
				scl = Vector2(1.12, 0.86) if beat > 0.41 and beat < 0.5 else Vector2.ONE
			"bounce":
				o.y = -absf(sin(_time * 4.2)) * r * 0.1
				rot = sin(_time * 4.2) * 0.12
	_icon.position = (size - _icon.size) / 2 + o
	_icon.rotation = rot
	_icon.scale = scl
	queue_redraw()


func _draw() -> void:
	var c: Vector2 = size / 2
	var r: float = size.x / 2
	var col: Color = Color(0.3, 0.31, 0.34) if locked else data["color"]
	if not locked:
		for i: int in 10:  # dönen ışınlar
			var a: float = _time * 0.6 + i * TAU / 10
			var w: float = 0.13
			draw_colored_polygon(PackedVector2Array([c, c + Vector2.from_angle(a - w) * r * 1.22, c + Vector2.from_angle(a + w) * r * 1.22]), Color(col.lightened(0.45), 0.3))
		if _burst < 1.0:
			draw_arc(c, r * (1.0 + _burst * 1.6), 0, TAU, 48, Color(1, 1, 1, 1.0 - _burst), 9.0 * (1.0 - _burst) + 1.0, true)
	draw_circle(c, r, col.darkened(0.45), true, -1.0, true)
	draw_circle(c, r * 0.9, col.lightened(0.25), true, -1.0, true)
	draw_circle(c, r * 0.8, col, true, -1.0, true)
	draw_circle(c - Vector2(0, r * 0.26), r * 0.5, Color(1, 1, 1, 0.1), true, -1.0, true)
