class_name BoxMatch
extends Node3D
## ESP32 kutusundaki maça bağlanır. Maçın sahibi kutudur; burada yalnız kendi askerimiz yürür,
## gerisi kutudan saniyede 15 kez gelen durumdan çizilir. Kutu kendi ekranında, bu cihaz kendi çözünürlüğünde oynar.
## Mesajların düzeni: esp32/main/Source/game.c (game_snapshot ve game_input).

const PLAY: int = 2
const PAUSE: int = 3
const END: int = 4
const EYE_BACK: float = 3.6
const DOOR_TIME: float = 3.0
const JUMP_TIME: float = 0.62
const PRICES: Array[int] = [100, 500, 2500]
const TEXTS: Dictionary = {0: "ELEDİN! +100 $", 4: "ELENDİN!", 6: "SIĞINAĞA KOŞ!", 7: "KURTULDUN!"}

## Kutudaki bir askerin son bilinen durumu ve görseli.
class Unit:
	var x: float
	var y: float
	var angle: float
	var net: Vector3
	var hp: int = 100
	var alive: bool = false
	var moving: bool
	var slide: bool
	var human: bool
	var z: float
	var respawn: float
	var root: Node3D
	var model: SoldierModel
	var tag: Label3D

## Kutunun olabileceği adresler: sırayla denenir, bağlanılan adreste kalınır
static var targets: PackedStringArray = ["192.168.4.1"]
## Doluysa kutu uzaktadır: adres yerine internetten bu kodla aranır
static var far_room: String = ""


## Kutunun oyun kodu 0 ile başlar (internet odalarınınki başlamaz): kutunun ev ağındaki adresinin son iki sayısıdır.
static func is_box_code(room: String) -> bool:
	return room.length() == 6 and room.is_valid_int() and room.to_int() < 65536


## Koddan adres bulur: ilk iki sayı bu cihazın kendi ağ adreslerinden gelir. Ağ yoksa boş döner.
static func find_box(room: String, mine: PackedStringArray) -> PackedStringArray:
	var out: PackedStringArray = []
	for ip: String in mine:
		var n: PackedStringArray = ip.split(".")
		if n.size() != 4:
			continue
		var second: int = n[1].to_int()
		if n[0] == "192" and second == 168 or n[0] == "10" or n[0] == "172" and second >= 16 and second < 32:
			var a: String = "%s.%s.%d.%d" % [n[0], n[1], room.to_int() >> 8, room.to_int() & 255]
			if not a in out:
				out.append(a)
	return out


var _target: int = 0
var _fire: bool = false
var _fire_sent: bool = false

var units: Array[Unit] = []
var me: int = 0
var state: int = -1
var time: float = 0.0
var score: Array[int] = [0, 0]
var money: int = 0
var kills: int = 0
var nuke: float = 0.0
var world: BoxWorld
var linked: bool = false
var full: bool = false
var outdated: bool = false  ## kutuda küçük haritalı eski sürüm var
var message: String = ""
var message_left: float = 0.0
var flash: float = 0.0
var hurt: float = 0.0
var move: Vector2  ## x: yana, y: ileri; HUD ve klavye yazar
var _socket: RefCounted  ## aynı Wi-Fi'de WebSocketPeer, uzakta BoxRelay
var _silence: float = 0.0  ## kutudan son haberden beri geçen süre
var _retry: float = 0.0
var _send: float = 0.0
var _seq: int = -1
var _buttons: int = 0
var _reopen: float = 0.0
var _ash: bool = false
var _jump: float = 0.0
var _slide: float = 0.0
var _slide_dir: Vector2
var _look_left: float = 0.0
var _pitch: float = -0.08
var _back: float = EYE_BACK
var _shake: float = 0.0
var _effects: Dictionary = {}
var _camera: Camera3D


func _ready() -> void:
	Sfx.stop_loops()
	Sfx.music("music_battle")
	_camera = Camera3D.new()
	_camera.fov = 68.0
	_camera.far = 500.0
	add_child(_camera)
	_camera.make_current()
	_camera.position = Vector3(0, 26, 34)
	_camera.look_at(Vector3.ZERO)
	_build(0)
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	var hud: BoxHud = BoxHud.new()
	hud.game = self
	layer.add_child(hud)


func _exit_tree() -> void:
	if _socket:
		_socket.close()


func leave() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _build(map: int) -> void:
	if world:
		world.queue_free()
	for e: Dictionary in _effects.values():
		if is_instance_valid(e["node"]):
			(e["node"] as Node).queue_free()
	_effects.clear()
	world = BoxWorld.new().setup(map)
	add_child(world)
	_ash = false
	units.clear()
	for i: int in 8:
		var u: Unit = Unit.new()
		u.root = Node3D.new()
		u.model = SoldierModel.new().build(SoldierModel.look("blue" if i < 4 else "red", i % 4))
		u.model.hold("rifle")
		u.root.add_child(u.model)
		u.tag = Label3D.new()
		u.tag.text = "▼ OYUNCU"
		u.tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		u.tag.no_depth_test = true
		u.tag.fixed_size = true
		u.tag.pixel_size = 0.0011
		u.tag.font_size = 40
		u.tag.outline_size = 12
		u.tag.position.y = 2.8
		u.root.add_child(u.tag)
		u.root.visible = false
		world.add_child(u.root)
		units.append(u)


# ---------------------------------------------------------------- Bağlantı

func _network(delta: float) -> void:
	if _socket == null:
		_retry -= delta
		if _retry <= 0.0:
			_silence = 0.0
			_retry = 4.0 if far_room == "" else 30.0
			if not _open():
				_socket = null
		return
	_socket.poll()
	match _socket.get_ready_state():
		WebSocketPeer.STATE_CONNECTING:
			_retry -= delta
			if _retry <= 0.0:
				_drop()
		WebSocketPeer.STATE_OPEN:
			_silence += delta
			if _silence > (6.0 if far_room == "" else 12.0):
				_drop()
				return
			while _socket and _socket.get_available_packet_count() > 0:
				_silence = 0.0
				var p: PackedByteArray = _socket.get_packet()
				if p.size() == 1 and p[0] == 0x53:
					full = true
				elif p.size() >= 86 and p[0] == 0x51:
					linked = true
					full = false
					read_state(p)
			_send -= delta
			if state >= 0 and _send <= 0.0:  # maç dışında da: kutu 6 sn ses duymazsa oyuncuyu çıkarır
				_send = 0.05 if far_room == "" else 0.08
				_socket.put_packet(make_input())
		WebSocketPeer.STATE_CLOSED:
			_drop()


func _open() -> bool:
	if far_room == "":
		_socket = WebSocketPeer.new()
		return _socket.connect_to_url("ws://%s/oda" % targets[_target % targets.size()]) == OK
	_socket = BoxRelay.new()
	return _socket.open(far_room) == OK


func _drop() -> void:
	if _socket:
		_socket.close()
	_socket = null
	_retry = 1.0
	if not linked:
		_target += 1
	linked = false
	state = -1


func make_input() -> PackedByteArray:
	var u: Unit = units[me]
	var p: PackedByteArray = PackedByteArray()
	p.resize(10)
	p[0] = 0x52
	p[1] = _seq & 255
	p[2] = int(u.moving) | int(_slide > 0.0) << 1 | int(_fire or _fire_sent) << 2 | clampi(int(u.z * 32), 0, 15) << 4
	p.encode_u16(3, int(u.x * 2048))
	p.encode_u16(5, int(u.y * 2048))
	p.encode_s16(7, int(wrapf(u.angle, -PI, PI) * 10000))
	p[9] = _buttons
	_buttons = 0
	_fire_sent = false
	return p


func read_state(p: PackedByteArray) -> void:
	var old: int = state
	var map: int = (p[2] & 15) - BoxMaps.WIRE
	outdated = map < 0
	if p[1] > 5 or outdated or map >= MapDef.ALL.size():
		return
	var started: bool = p[1] == PLAY and old != PLAY and old != PAUSE
	if map != world.map or (started and old != -1):
		_build(map)
	state = p[1]
	me = p[3] & 7
	time = p.decode_u16(4) / 10.0
	score = [p[6], p[7]]
	nuke = p[8] / 10.0
	_reopen = p[9] / 50.0
	if p[10] and not _ash:
		_ash = true
		world.ash()
	world.set_crates(p.decode_u32(11))
	money = p.decode_u16(15)
	kills = p[17]
	var moved: bool = started or p[18] != _seq
	_seq = p[18]
	var events: int = p.decode_u16(19)
	for i: int in 8:
		_read_unit(i, p, 21 + i * 8, moved)
	_read_effects(p, 85)
	for e: int in 9:
		if events >> e & 1:
			_event(e)
	if started:
		say("MAVİ TAKIMDASIN" if me < 4 else "KIRMIZI TAKIMDASIN")
	if state == END and old == PLAY:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _read_unit(i: int, p: PackedByteArray, o: int, moved: bool) -> void:
	var u: Unit = units[i]
	u.net = Vector3(p.decode_u16(o) / 2048.0, p.decode_u16(o + 2) / 2048.0, p.decode_s16(o + 4) / 10000.0)
	u.hp = mini(100, p[o + 6] & 127)
	u.human = p[o + 6] > 127
	var f: int = p[o + 7]
	var alive: bool = f & 1
	if alive and not u.alive:
		u.model.revive()
		u.root.visible = true
	elif u.alive and not alive:
		u.model.die()
	var jumped: bool = Vector2(u.x - u.net.x, u.y - u.net.y).length() > 2.0 or (alive and not u.alive)
	u.alive = alive
	u.respawn = 0.0 if alive else (f >> 4) / 4.0
	if moved if i == me else jumped:
		u.x = u.net.x
		u.y = u.net.y
		u.angle = u.net.z
	if i != me:
		u.moving = f & 2
		u.slide = f & 4
		u.z = (f >> 4) / 32.0 if alive else 0.0
	if f & 8 and alive:
		u.model.recoil(0.8)
		Fx.muzzle_flash(u.model.muzzle)
		Sfx.play_at("shot", u.root.global_position, -4.0, randf_range(0.9, 1.1))


func _read_effects(p: PackedByteArray, o: int) -> void:
	var seen: Dictionary = {}
	var n: int = p[o] if o < p.size() else 0
	for j: int in n:
		var q: int = o + 1 + j * 11
		if q + 11 > p.size():
			return
		var id: int = p[q] & 15
		var kind: int = p[q] >> 4
		var at: Vector3 = BoxWorld.at(p.decode_u16(q + 2) / 2048.0, p.decode_u16(q + 4) / 2048.0, p[q + 6] / 80.0 * BoxWorld.CELL)
		var t: int = p[q + 9]
		seen[id] = true
		var e: Dictionary = _effects.get(id, {})
		if e.is_empty() or e["kind"] != kind or t < e["t"]:
			_end_effect(e)
			e = {"kind": kind, "node": _start_effect(kind, at, p[q + 10] / 25.0)}
			_effects[id] = e
		e["t"] = t
		e["at"] = at
		e["vel"] = Vector3(p.decode_s8(q + 7), 0, p.decode_s8(q + 8)) / 12.0 * BoxWorld.CELL
	for id: int in _effects.keys():
		if not seen.has(id):
			_end_effect(_effects[id])
			_effects.erase(id)


func _end_effect(e: Dictionary) -> void:
	if not e.is_empty() and is_instance_valid(e["node"]):
		(e["node"] as Node).queue_free()


## 1 patlama, 2 roket, 3 uçak bombası, 4 radyasyon, 5 kıvılcım, 6 mantar bulutu
func _start_effect(kind: int, at: Vector3, life: float) -> Node3D:
	var n: Node3D = null
	match kind:
		1:
			var ground: Vector3 = Vector3(at.x, 0, at.z)
			MushroomCloud.spawn(world, ground, 9.0, 3.5)
			Fx.debris(world, ground + Vector3.UP * 0.5, 14, 9.0, 0.3)
			Sfx.play_at("boom_small", ground, 4.0)
			_shake = maxf(_shake, clampf(1.4 - ground.distance_to(_camera.position) / 45.0, 0.0, 1.0))
		2, 3:
			n = BombModels.create(&"small" if kind == 2 else &"medium")
			n.scale = Vector3.ONE * (0.6 if kind == 2 else 1.0)
			if kind == 2:
				Sfx.play_at("rocket", at)
			else:
				n.rotation.z = -PI / 2
				Sfx.play("jet", -4.0)
			world.add_child(n)
			n.position = at
		4:
			n = Fx.fire(world, Vector3(at.x, 0, at.z), 1.2)
			var glow: OmniLight3D = OmniLight3D.new()
			glow.light_color = Color(0.4, 1.0, 0.25)
			glow.omni_range = 9.0
			glow.light_energy = 3.0
			glow.position.y = 1.2
			n.add_child(glow)
		6:
			MushroomCloud.spawn(world, Vector3(at.x, 0, at.z), 46.0, maxf(8.0, life))
	return n


func _event(e: int) -> void:
	if TEXTS.has(e):
		say(TEXTS[e])
	match e:
		0: Sfx.play("hit")
		5:
			hurt = 0.5
			Sfx.play("hurt", -4.0)
		8:
			flash = 1.6
			_shake = 1.4
			Sfx.play("boom_big", 4.0)


func say(text: String) -> void:
	message = text
	message_left = 2.2


# ---------------------------------------------------------------- Oyuncu

## 0 roket, 1 uçak, 2 nükleer, 3 kay, 4 zıpla
func press(b: int) -> void:
	var u: Unit = units[me]
	if state != PLAY or not u.alive:
		return
	if b == 3:
		if _slide <= 0.0 and _jump <= 0.0:
			_slide = 0.65
			_slide_dir = Vector2.from_angle(u.angle)
			Sfx.play("slide", -4.0)
	elif b == 4:
		if _slide <= 0.0 and _jump <= 0.0:
			_jump = JUMP_TIME
	elif b == 2 and (nuke > 0.0 or _reopen > 0.0):
		say("BOMBA ZATEN YOLDA")
	elif money < PRICES[b]:
		Sfx.play("deny")
		say("PARAN YETMİYOR")
	else:
		_buttons |= 1 << b
		say(["ROKET!", "UÇAK GELİYOR!", "BÜYÜK BOMBA YOLDA!"][b])


## Ateş kutuda hesaplanır, buradan yalnız düğmenin durumu gider. Kısa basış da bir kez gönderilir.
func fire(on: bool) -> void:
	_fire = on
	_fire_sent = _fire_sent or on


func look(relative: Vector2) -> void:
	var s: float = 0.0026 * float(GameData.settings["sensitivity"])
	units[me].angle = wrapf(units[me].angle + relative.x * s, -PI, PI)
	_pitch = clampf(_pitch - relative.y * s, -0.7, 0.5)
	_look_left = 0.35


func can_stand(x: float, y: float, sliding: bool) -> bool:
	for i: int in 4:
		var c: String = world.cell(floori(x + (0.22 if i & 1 else -0.22)), floori(y + (0.22 if i & 2 else -0.22)))
		if BoxWorld.solid(c) or (c == "D" and world.door < (0.12 if sliding else 0.55)):
			return false
	return true


func _walk(u: Unit, step: Vector2) -> void:
	if can_stand(u.x + step.x, u.y, _slide > 0.0):
		u.x += step.x
	if can_stand(u.x, u.y + step.y, _slide > 0.0):
		u.y += step.y


func _control(delta: float) -> void:
	var u: Unit = units[me]
	if not u.alive:
		_slide = 0.0
		_jump = 0.0
		u.z = 0.0
		return
	var keys: Vector2 = Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)), float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S)))
	var want: Vector2 = (move + keys).limit_length(1.0)
	var inside: bool = world.cell(floori(u.x), floori(u.y)) == "b"
	_jump = maxf(0.0, _jump - delta)
	var t: float = _jump / JUMP_TIME
	u.z = 4.0 * (0.12 if inside else 0.42) * t * (1.0 - t)
	if _slide > 0.0:
		_slide -= delta
		_walk(u, _slide_dir * 6.2 * maxf(0.35, _slide / 0.65) * delta)
		if _slide <= 0.0 and world.cell(floori(u.x), floori(u.y)) == "D" and world.door > 0.12:
			_slide = 0.05
		u.moving = false
	else:
		u.moving = want.length() > 0.08
		var f: Vector2 = Vector2.from_angle(u.angle)
		_walk(u, (f * want.y * (2.9 if want.y > 0.0 else 2.0) + f.orthogonal() * -want.x * 2.2) * delta)
	u.slide = _slide > 0.0
	_look_left -= delta
	if _look_left <= 0.0:  # nişan yardımı: kutu, nişan düşmana gelince ateş eder
		var e: Unit = _enemy_ahead(u)
		if e:
			u.angle += wrapf(atan2(e.y - u.y, e.x - u.x) - u.angle, -PI, PI) * minf(1.0, delta * 5.0)


func _enemy_ahead(u: Unit) -> Unit:
	var best: Unit = null
	var near: float = 11.0
	for i: int in 8:
		var e: Unit = units[i]
		var d: Vector2 = Vector2(e.x - u.x, e.y - u.y)
		if (i < 4) == (me < 4) or not e.alive or d.length() > near or absf(wrapf(d.angle() - u.angle, -PI, PI)) > 0.3:
			continue
		var clear: bool = true
		for s: int in ceili(d.length() * 5.0):
			var q: Vector2 = Vector2(u.x, u.y) + d.normalized() * s * 0.2
			clear = clear and not BoxWorld.solid(world.cell(floori(q.x), floori(q.y)))
		if clear:
			best = e
			near = d.length()
	return best


# ---------------------------------------------------------------- Kare

func _process(delta: float) -> void:
	_network(delta)
	message_left -= delta
	flash = maxf(0.0, flash - delta)
	hurt = maxf(0.0, hurt - delta)
	_shake = maxf(0.0, _shake - delta * 1.4)
	var siren: bool = state == PLAY and nuke > 0.0
	Sfx.set_loop("siren", siren, -8.0)
	if state != PLAY:
		return
	time = maxf(0.0, time - delta)
	if nuke > 0.0:
		nuke = maxf(0.01, nuke - delta)
	_reopen = maxf(0.0, _reopen - delta)
	world.door = clampf(nuke / DOOR_TIME, 0.0, 1.0) if nuke > 0.0 else (1.0 - minf(1.0, _reopen) if _reopen > 0.0 else 1.0)
	_control(delta)
	var k: float = minf(1.0, delta * 14.0)
	for i: int in 8:
		var u: Unit = units[i]
		if i != me:
			u.x += (u.net.x - u.x) * k
			u.y += (u.net.y - u.y) * k
			u.angle += wrapf(u.net.z - u.angle, -PI, PI) * k
		u.root.position = u.root.position.lerp(BoxWorld.at(u.x, u.y, u.z * BoxWorld.CELL), 1.0 if i == me else minf(1.0, delta * 25.0))
		u.root.rotation.y = -u.angle - PI / 2
		u.model.move_speed = 6.0 if u.moving else 0.0
		u.model.sliding = u.slide
		u.model.airborne = u.z > 0.03
		var friend: bool = (i < 4) == (me < 4)
		u.tag.visible = u.human and u.alive and i != me and friend
		u.tag.modulate = Color(1.0, 0.82, 0.2)
	units[me].model.aim_pitch = _pitch
	for e: Dictionary in _effects.values():
		if e["kind"] in [2, 3] and is_instance_valid(e["node"]):
			var n: Node3D = e["node"]
			e["at"] += e["vel"] * delta
			n.position = n.position.lerp(e["at"], minf(1.0, delta * 18.0))
			if e["kind"] == 2 and (e["vel"] as Vector3).length() > 0.1:
				n.rotation.y = -atan2(e["vel"].z, e["vel"].x)
	_place_camera(delta)


## Omuz üstü kamera; duvara girmesin diye kareler üzerinden geriye doğru yoklanır.
func _place_camera(delta: float) -> void:
	var u: Unit = units[me]
	var f: Vector2 = Vector2.from_angle(u.angle)
	var want: float = EYE_BACK
	for i: int in 24:
		var d: float = i * 0.15
		var p: Vector2 = Vector2(u.x, u.y) - f * (d + 0.3) / BoxWorld.CELL
		var c: String = world.cell(floori(p.x), floori(p.y))
		if BoxWorld.solid(c) or (c == "D" and world.door < 0.9):
			want = maxf(0.0, d - 0.15)
			break
	_back = want if want < _back else lerpf(_back, want, minf(1.0, delta * 5.0))
	var close: bool = _back < 0.9
	u.root.visible = not close or not u.alive
	var side: Vector2 = f.orthogonal() * -0.55 * clampf(_back / EYE_BACK, 0.0, 1.0)
	var foot: Vector3 = u.root.position
	var height: float = lerpf(1.7, 2.35, clampf(_back / EYE_BACK, 0.0, 1.0)) - (0.8 if u.slide else 0.0)
	var pos: Vector3 = foot + Vector3(-f.x * _back + side.x, height, -f.y * _back + side.y)
	if world.cell(floori(u.x), floori(u.y)) in ["b", "D"]:
		pos.y = minf(pos.y, BoxWorld.BUNKER_H - 0.35)
	_camera.position = pos + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * _shake * 0.5
	_camera.rotation = Vector3(_pitch, -u.angle - PI / 2, 0)
