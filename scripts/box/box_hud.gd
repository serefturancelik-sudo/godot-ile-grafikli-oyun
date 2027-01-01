class_name BoxHud
extends Control
## Kutudaki maçın göstergeleri ve dokunma düğmeleri.

const NAMES: Array[String] = ["ROKET", "UÇAK", "NÜKLEER", "KAY", "ZIPLA", "ATEŞ"]
const COLORS: Array[Color] = [UiKit.ORANGE, UiKit.GREEN, UiKit.GOLD, UiKit.BLUE, UiKit.GREEN, Color(0.95, 0.25, 0.18)]
const RADIUS: float = 80.0

var game: BoxMatch
var _move_id: int = -1
var _look_id: int = -1
var _fire_id: int = -1
var _origin: Vector2
var _last: Vector2  # bakan parmağın son yeri
var _mouse: MouseLook = MouseLook.new()
var _page: Button
var _waited: float = 0.0
var _knob: Vector2
var _touch: bool = DisplayServer.is_touchscreen_available()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var exit: Button = UiKit.button("ÇIK", UiKit.SLATE, 20, "", Vector2(90, 44))
	exit.pressed.connect(game.leave)
	exit.focus_mode = Control.FOCUS_NONE
	add_child(exit)
	exit.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	exit.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	exit.offset_right = -16
	exit.offset_top = 14
	if _mouse.web:  # eski Chrome, Firefox ve Safari siteden kutuya bağlanamaz: kutunun kendi sayfasına geçilir
		_page = UiKit.button("KUTUNUN SAYFASINDA OYNA", UiKit.ORANGE, 24, "play", Vector2(420, 60))
		_page.visible = false
		_page.pressed.connect(func() -> void: JavaScriptBridge.eval("location.href='http://%s/'" % BoxMatch.targets[0]))
		add_child(_page)
		_page.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 60)


## Düğmenin yeri ve yarıçapı
func _spot(i: int) -> Vector3:
	match i:
		3: return Vector3(size.x - 95, size.y - 95, 58)
		4: return Vector3(size.x - 235, size.y - 95, 58)
		5: return Vector3(size.x - 215, size.y - 235, 66)
	return Vector3(size.x - 80, size.y - 420 + i * 112, 48)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_1: game.press(0)
			KEY_2: game.press(1)
			KEY_3: game.press(2)
			KEY_C, KEY_SHIFT: game.press(3)
			KEY_SPACE: game.press(4)
			KEY_ESCAPE:
				if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				else:
					game.leave()
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if not (_mouse.web and _mouse.is_spike(event.relative.length())):
			game.look(event.relative)
	elif event is InputEventScreenTouch:
		_on_touch(event)
	elif event is InputEventScreenDrag:
		if event.index == _move_id:
			_knob = (event.position - _origin).limit_length(RADIUS)
			game.move = Vector2(_knob.x, -_knob.y) / RADIUS
		elif event.index == (_look_id if _look_id >= 0 else _fire_id):
			game.look((event.position - _last) * 2.1)  # tarayıcıda event.relative iki parmakta hatalıdır
			_last = event.position


func _on_touch(event: InputEventScreenTouch) -> void:
	_touch = true
	if not event.pressed:
		if event.index == _move_id:
			_move_id = -1
			_knob = Vector2.ZERO
			game.move = Vector2.ZERO
		if event.index == _look_id:
			_look_id = -1
		if event.index == _fire_id:
			_fire_id = -1
			game.fire(false)
		return
	for i: int in 6:
		var s: Vector3 = _spot(i)
		if event.position.distance_to(Vector2(s.x, s.y)) < s.z + 6:
			if i == 5:
				_fire_id = event.index
				_last = event.position
				_look_id = -1
				game.fire(true)
			else:
				game.press(i)
			return
	if event.position.x < size.x * 0.4 and _move_id < 0:
		_move_id = event.index
		_origin = event.position
	elif _look_id < 0:
		_look_id = event.index
		_last = event.position


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not _touch and game.state == BoxMatch.PLAY:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			game.fire(event.pressed)
		elif event.pressed:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	_waited = 0.0 if game.linked else _waited + delta
	if _page:
		_page.visible = _waited > 9.0 and BoxMatch.far_room == ""  # uzaktayken o sayfa açılmaz
	queue_redraw()


func _text(at: Vector2, text: String, fs: int, col: Color = Color.WHITE) -> void:
	var f: Font = UiKit.black()
	var w: float = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string_outline(f, at - Vector2(w / 2, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(6, fs / 4), Color.BLACK)
	draw_string(f, at - Vector2(w / 2, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _draw() -> void:
	var mid: Vector2 = size / 2
	if game.state != BoxMatch.PLAY:
		_draw_wait(mid)
		return
	var u: BoxMatch.Unit = game.units[game.me]
	if game.hurt > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.8, 0.05, 0.02, game.hurt * 0.5))
	_text(Vector2(mid.x, 48), "%d:%02d" % [int(game.time) / 60, int(game.time) % 60], 40)
	_text(Vector2(mid.x - 110, 48), str(game.score[0]), 44, Color(0.35, 0.6, 1.0))
	_text(Vector2(mid.x + 110, 48), str(game.score[1]), 44, Color(1.0, 0.35, 0.3))
	draw_rect(Rect2(236, 20, 204, 22), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(238, 22, 2.0 * u.hp, 18), Color(0.36, 0.92, 0.28) if u.hp > 35 else Color(0.95, 0.25, 0.15))
	_text(Vector2(300, 78), "%d $" % game.money, 32, UiKit.CASH)
	_draw_map()
	if u.alive:
		draw_circle(mid, 3.0, Color.WHITE)
		draw_arc(mid, 15.0, 0, TAU, 28, Color(1, 1, 1, 0.7), 2.0, true)
	else:
		_text(mid, "ELENDİN", 60, Color(1.0, 0.3, 0.2))
		_text(mid + Vector2(0, 46), "Yeniden doğuyorsun...", 26)
	if game.nuke > 0.0:
		var inside: bool = game.world.cell(floori(u.x), floori(u.y)) == "b"
		_text(Vector2(mid.x, 130), str(ceili(game.nuke)), 72, Color(1.0, 0.35, 0.15))
		_text(Vector2(mid.x, 168), "GÜVENDESİN" if inside else "SIĞINAĞA KOŞ!", 28, Color(0.4, 1.0, 0.4) if inside else UiKit.CASH)
	elif game.message_left > 0.0:
		_text(Vector2(mid.x, 150), game.message, 38, Color(UiKit.CASH, minf(1.0, game.message_left * 2.0)))
	for i: int in 6:
		var s: Vector3 = _spot(i)
		var c: Vector2 = Vector2(s.x, s.y)
		var ok: bool = i > 2 or game.money >= BoxMatch.PRICES[i]
		draw_circle(c, s.z, Color(0.75, 0.15, 0.1, 0.55) if i == 5 else Color(0, 0, 0, 0.45))
		draw_arc(c, s.z, 0, TAU, 44, COLORS[i] if ok else Color(0.5, 0.5, 0.5), 4.0, true)
		_text(c + Vector2(0, 8 if i > 2 else 0), NAMES[i], 22 if i > 2 else 17, Color.WHITE if ok else Color(0.65, 0.65, 0.65))
		if i < 3:
			_text(c + Vector2(0, 24), "%d $" % BoxMatch.PRICES[i], 17, UiKit.CASH if ok else Color(0.65, 0.65, 0.65))
	if _touch:
		var base: Vector2 = _origin if _move_id >= 0 else Vector2(150, size.y - 160)
		draw_circle(base, RADIUS, Color(0, 0, 0, 0.25))
		draw_arc(base, RADIUS, 0, TAU, 48, Color(1, 1, 1, 0.45), 3.0, true)
		draw_circle(base + _knob, 32, Color(1, 1, 1, 0.5))
	if game.flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, minf(1.0, game.flash)))


func _draw_wait(mid: Vector2) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.05, 0.07, 0.72))
	if game.full:
		_text(mid, "ODA DOLU", 56, UiKit.CASH)
		_text(mid + Vector2(0, 50), "En fazla 4 kişi oynayabilir.", 26)
	elif game.outdated:
		_text(mid, "KUTUYU GÜNCELLE", 56, UiKit.CASH)
		_text(mid + Vector2(0, 50), "Kutuda eski sürüm var. Siteden yeni ESP32 sürümünü yükle.", 26)
	elif not game.linked:
		var far: bool = BoxMatch.far_room != ""
		_text(mid, "KUTU ARANIYOR...", 56, UiKit.CASH)
		_text(mid + Vector2(0, 50), "Kutuda BİRLİKTE açık olsun, UZAKTAN KOD'u kontrol et." if far else "Kutuda BİRLİKTE açık olsun, iki cihaz aynı Wi-Fi'de olsun.", 26)
		if not far:
			_text(mid + Vector2(0, 86), "Başka yerdeysen bu kod olmaz: kutudaki UZAKTAN KOD'u yaz.", 24, Color(1.0, 0.75, 0.4))
		_text(mid + Vector2(0, 86 if far else 120), "İnternet üzerinden bağlanıyor, biraz sürebilir." if far else "Tarayıcı yerel ağa bağlanma izni isterse İZİN VER de." if _mouse.web else "Olmazsa kodu kontrol et ve mobil veriyi kapat.", 22, Color(0.8, 0.8, 0.8))
	elif game.state == BoxMatch.END:
		var mine: int = game.score[0 if game.me < 4 else 1]
		var other: int = game.score[1 if game.me < 4 else 0]
		_text(mid, "ZAFER!" if mine > other else ("KAYBETTİN" if mine < other else "BERABERE"), 72, UiKit.CASH)
		_text(mid + Vector2(0, 56), "Mavi %d  -  %d Kırmızı   ·   Senin elemen: %d" % [game.score[0], game.score[1], game.kills], 28)
	elif game.state == BoxMatch.PAUSE:
		_text(mid, "KUTUDA DURAKLATILDI", 52, UiKit.CASH)
	else:
		_text(mid, "ODADASIN!", 64, Color(0.4, 1.0, 0.4))
		_text(mid + Vector2(0, 50), "Kutuda BAŞLAT'a basılınca maç başlar.", 28)


func _draw_map() -> void:
	const S: float = 192.0 / BoxMaps.SIZE
	var o: Vector2 = Vector2(18, 18)
	draw_rect(Rect2(o - Vector2(3, 3), Vector2(1, 1) * (S * BoxMaps.SIZE + 6)), Color(0, 0, 0, 0.7))
	for y: int in BoxMaps.SIZE:
		for x: int in BoxMaps.SIZE:
			var c: String = game.world.cell(x, y)
			var col: Color = Color(0.3, 0.38, 0.24)
			match c:
				"#", "W": col = Color(0.62, 0.62, 0.6)
				"B", "b", "D": col = Color(0.95, 0.78, 0.15)
				"C": col = Color(0.6, 0.42, 0.2)
				"K": col = Color(0.3, 0.5, 0.65)
			draw_rect(Rect2(o + Vector2(x, y) * S, Vector2(S, S)), col)
	for i: int in 8:
		var u: BoxMatch.Unit = game.units[i]
		if u.alive and (i < 4) == (game.me < 4):
			var p: Vector2 = o + Vector2(u.x, u.y) * S
			draw_circle(p, 5.0, Color.WHITE if i == game.me else (UiKit.CASH if u.human else Color(0.3, 0.55, 1.0) if i < 4 else Color(1.0, 0.35, 0.3)))
			if i == game.me:
				draw_line(p, p + Vector2.from_angle(u.angle) * 13.0, Color.WHITE, 2.5)
