class_name TouchControls
extends Control
## Telefon denetimleri: solda sanal çubuk, sağda bakış alanı, ateş ve zıplama düğmeleri.

const RADIUS: float = 78.0

var player: Player
var _move_id: int = -1
var _look_id: int = -1
var _fire_id: int = -1
var _origin: Vector2
var _fire_last: Vector2
var _last: Vector2  # bakan parmağın son yeri
var _knob: Vector2


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _fire_pos() -> Vector2:
	return size - Vector2(125, 190)


func _jump_pos() -> Vector2:
	return size - Vector2(245, 120)


func _slide_pos() -> Vector2:
	return size - Vector2(250, 222)


func _reload_pos() -> Vector2:
	return size - Vector2(70, 320)


func _input(event: InputEvent) -> void:
	if player.game.menu_open or player.game.frozen:
		release()
		return
	if event is InputEventScreenTouch:
		var p: Vector2 = event.position
		if event.pressed:
			if p.distance_to(_fire_pos()) < 68:
				_fire_id = event.index
				_fire_last = p
				if _look_id < 0:
					_last = p
				player.touch_fire = true
			elif p.distance_to(_jump_pos()) < 46:
				player.touch_jump = true
			elif p.distance_to(_slide_pos()) < 46:
				player.touch_slide = true
			elif p.distance_to(_reload_pos()) < 42:
				player.reload()
			elif p.x < size.x * 0.4 and p.y > size.y * 0.35 and _move_id < 0:
				_move_id = event.index
				_origin = p
				_knob = Vector2.ZERO
			elif p.y > 110 and p.y < size.y - 90 and _look_id < 0:
				_look_id = event.index
				_last = p
		else:
			if event.index == _move_id:
				_move_id = -1
				player.touch_move = Vector2.ZERO
			if event.index == _look_id:
				_look_id = -1
				_last = _fire_last
			if event.index == _fire_id:
				_fire_id = -1
				player.touch_fire = false
	elif event is InputEventScreenDrag:
		if event.index == _fire_id:
			_fire_last = event.position
		if event.index == _move_id:
			_knob = (event.position - _origin).limit_length(RADIUS)
			player.touch_move = _knob / RADIUS
		elif event.index == (_look_id if _look_id >= 0 else _fire_id):
			# event.relative kullanılmaz: tarayıcıda Godot parmakları sırasına göre karıştırır, iki parmakta kamera sıçrar
			if player.alive:
				player.look((event.position - _last) * 2.1)
			_last = event.position
	queue_redraw()


func release() -> void:
	_move_id = -1
	_look_id = -1
	_fire_id = -1
	player.touch_move = Vector2.ZERO
	player.touch_fire = false


func _draw() -> void:
	var base: Vector2 = _origin if _move_id >= 0 else Vector2(150, size.y - 200)
	draw_circle(base, RADIUS, Color(0, 0, 0, 0.25))
	draw_arc(base, RADIUS, 0, TAU, 48, Color(1, 1, 1, 0.45), 3.0, true)
	draw_circle(base + (_knob if _move_id >= 0 else Vector2.ZERO), 32, Color(1, 1, 1, 0.5))
	var f: Font = UiKit.black()
	for b: Array in [[_fire_pos(), 58.0, "ATEŞ", Color(0.85, 0.2, 0.15, 0.6)], [_jump_pos(), 40.0, "ZIPLA", Color(0, 0, 0, 0.4)], [_slide_pos(), 40.0, "KAY", Color(0.1, 0.45, 0.6, 0.5)], [_reload_pos(), 36.0, "DOLDUR", Color(0, 0, 0, 0.4)]]:
		draw_circle(b[0], b[1], b[3])
		draw_arc(b[0], b[1], 0, TAU, 40, Color(1, 1, 1, 0.6), 3.0, true)
		var fs: int = 24 if b[1] > 50.0 else 15
		var w: Vector2 = f.get_string_size(b[2], HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_string(f, b[0] + Vector2(-w.x / 2, fs * 0.35), b[2], HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
