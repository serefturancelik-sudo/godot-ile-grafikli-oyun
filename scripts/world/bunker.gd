class_name Bunker
extends Node3D
## Sığınak: büyük bombadan tek kurtuluş. Patlamadan hemen önce çelik kepenk yukarıdan iner;
## son anda ancak kayarak altından geçilir. Kapı -Z yönündedir.

const W: float = 15.0
const D: float = 12.0
const H: float = 4.6
const DOOR_W: float = 5.0
const DOOR_H: float = 3.5
const PLATES: int = 3
const PLATE_H: float = DOOR_H / PLATES

var closed: bool = false
## Kepengin altındaki açıklık (m).
var gap: float = DOOR_H
var _gap_speed: float = 0.0
var _box: BoxShape3D
var _doors: Array[MeshInstance3D] = []
var _door_shape: CollisionShape3D
var _alarm: OmniLight3D
var _alarm_on: bool = false
var _time: float = 0.0


func _ready() -> void:
	var c: Color = Color(0.72, 0.71, 0.68)
	var k: MeshKit = MeshKit.new()
	k.ground_ao = true
	var side: float = (W - DOOR_W) / 2
	for s: float in [-1.0, 1.0]:
		k.box("concrete", Vector3(s * (DOOR_W + side) / 2, H / 2, -D / 2 + 0.4), Vector3(side, H, 0.8), c)
		k.box("concrete", Vector3(s * (W / 2 - 0.35), H / 2, 0), Vector3(0.7, H, D), c)
		# Yatık payandalar
		k.box("concrete", Vector3(s * 5.6, H * 0.5, -D / 2 - 0.55), Vector3(1.0, H * 1.12, 0.9), c * 0.95, 0.05, Vector3(-0.22, 0, 0))
		k.box("metal", Vector3(s * (DOOR_W / 2 + 0.12), DOOR_H / 2, -D / 2 - 0.02), Vector3(0.5, DOOR_H, 0.26), Color(0.4, 0.41, 0.4), 0.04)
		k.box("metal", Vector3(s * (DOOR_W / 2 - 0.25), DOOR_H - 0.25, -D / 2 - 0.02), Vector3(1.0, 0.45, 0.26), Color(0.4, 0.41, 0.4), 0.04, Vector3(0, 0, -s * 0.78))
		for i: int in 8:
			k.sphere("metal", Vector3(s * (DOOR_W / 2 + 0.14), 0.3 + i * 0.44, -D / 2 - 0.16), 0.055, Color(0.5, 0.5, 0.48), 1.0, 6)
		k.box("hazard", Vector3(s * (DOOR_W / 2 + 0.52), 0.8, -D / 2 - 0.02), Vector3(0.2, 1.6, 0.08), Color.WHITE)
		k.box("metal", Vector3(s * 3.75, 2.5, -D / 2 - 0.05), Vector3(0.34, 0.55, 0.14), Color(0.25, 0.25, 0.24), 0.04)
		k.box("emit", Vector3(s * 3.75, 2.5, -D / 2 - 0.13), Vector3(0.22, 0.4, 0.1), Color(1.0, 0.78, 0.2), 0.04)
	k.box("metal", Vector3(0, DOOR_H + 0.12, -D / 2 - 0.02), Vector3(DOOR_W + 0.7, 0.42, 0.28), Color(0.4, 0.41, 0.4), 0.04)
	for i: int in 11:
		k.sphere("metal", Vector3(-2.5 + i * 0.5, DOOR_H + 0.12, -D / 2 - 0.17), 0.055, Color(0.5, 0.5, 0.48), 1.0, 6)
	k.box("concrete", Vector3(0, DOOR_H + 0.55, -D / 2 + 0.4), Vector3(DOOR_W, H - DOOR_H, 0.8), c)
	k.box("concrete", Vector3(0, H / 2, D / 2 - 0.35), Vector3(W, H, 0.7), c)
	k.box("concrete", Vector3(0, H + 0.2, -0.3), Vector3(W + 0.8, 0.6, D + 1.4), c * 0.9, 0.06)
	k.box("concrete", Vector3(0, 0.03, -0.6), Vector3(W - 1.0, 0.08, D + 2.6), c * 0.85)
	k.box("plain", Vector3(0, H - 0.1, -D / 2 - 1.05), Vector3(6.4, 0.95, 0.1), Color(0.2, 0.21, 0.2), 0.02)
	# İç mekân: borular, ranzalar, sandıklar, tavan lambaları
	for y: float in [3.7, 3.95]:
		k.pipe("metal", Vector3(-6.6, y, 5.4), Vector3(6.6, y, 5.4), 0.09, Color(0.55, 0.3, 0.22))
	for x: float in [-3.4, 0.0, 3.4]:
		k.box("emit", Vector3(x, H - 0.16, 0.5), Vector3(1.6, 0.06, 0.25), Color(0.95, 0.92, 0.8))
	for s: float in [-1.0, 1.0]:
		for y: float in [0.5, 1.6]:
			k.box("metal", Vector3(s * 6.3, y, 3.4), Vector3(1.0, 0.08, 2.4), Color(0.35, 0.38, 0.33))
			k.box("burlap", Vector3(s * 6.3, y + 0.13, 3.4), Vector3(0.95, 0.2, 2.3), Color(0.55, 0.6, 0.42), 0.06)
	add_child(k.node())
	Props.place(self, "crates", Vector3(-3.6, 0.06, 4.7))
	Props.place(self, "crates", Vector3(4.0, 0.06, 4.8), 0.1)

	var mound: MeshKit = MeshKit.new()
	mound.lathe("dirt", Vector3(0, H + 0.2, 0.6), PackedVector2Array([Vector2(0, 2.0), Vector2(3.0, 1.8), Vector2(6.0, 1.0), Vector2(8.2, 0.1)]), 18, Color(0.95, 1.0, 0.8))
	add_child(mound.node())

	var sign_label: Label3D = Label3D.new()
	sign_label.text = "SIĞINAK - BUNKER"
	sign_label.font_size = 96
	sign_label.pixel_size = 0.0068
	sign_label.outline_size = 0
	sign_label.modulate = Color(0.93, 0.92, 0.86)
	sign_label.position = Vector3(0, H - 0.1, -D / 2 - 1.12)
	sign_label.rotation.y = PI
	add_child(sign_label)

	for i: int in PLATES:
		var dk: MeshKit = MeshKit.new()
		var dc: Color = Color(0.40, 0.42, 0.39)
		dk.box("metal", Vector3.ZERO, Vector3(DOOR_W + 0.3, PLATE_H + 0.04, 0.12), dc, 0.03)
		for y: float in [-0.38, 0.38]:
			dk.box("metal", Vector3(0, y, 0), Vector3(DOOR_W + 0.3, 0.14, 0.17), dc * 1.15, 0.02)
			for j: int in 9:
				dk.sphere("metal", Vector3(-2.2 + j * 0.55, y, -0.09), 0.045, dc * 1.35, 1.0, 6)
		if i == 0:  # en alttaki levhanın ağzı tehlike şeritli
			dk.box("hazard", Vector3(0, -PLATE_H / 2 + 0.1, -0.02), Vector3(DOOR_W + 0.3, 0.2, 0.18), Color.WHITE)
		var plate: MeshInstance3D = dk.node()
		add_child(plate)
		_doors.append(plate)
	var body: StaticBody3D = StaticBody3D.new()
	_door_shape = CollisionShape3D.new()
	_box = BoxShape3D.new()
	_door_shape.shape = _box
	body.add_child(_door_shape)
	add_child(body)
	_place_door()

	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.position = Vector3(0, 3.6, 0)
	lamp.omni_range = 12.0
	lamp.light_energy = 2.6
	lamp.light_color = Color(1.0, 0.92, 0.76)
	add_child(lamp)
	_alarm = OmniLight3D.new()
	_alarm.position = Vector3(0, 3.0, -D / 2 - 1.8)
	_alarm.omni_range = 8.5
	_alarm.light_color = Color(1.0, 0.75, 0.3)
	_alarm.light_energy = 0.8
	add_child(_alarm)


## Bir nokta sığınağın içinde mi?
func contains(world_pos: Vector3) -> bool:
	var p: Vector3 = to_local(world_pos)
	return absf(p.x) < W / 2 and p.z > -D / 2 + 0.7 and p.z < D / 2 and p.y < H


func random_inside() -> Vector3:
	return to_global(Vector3(randf_range(-4.8, 4.8), 0, randf_range(-2.4, 3.2)))


func set_alarm(on: bool) -> void:
	_alarm_on = on
	if not on:
		_alarm.light_color = Color(1.0, 0.75, 0.3)
		_alarm.light_energy = 0.8


func set_closed(value: bool, seconds: float = 2.0) -> void:
	closed = value
	_gap_speed = (-1.0 if value else 1.0) * DOOR_H / seconds
	Sfx.play_at("door", global_position + Vector3.UP, 4.0)


## Kepenk iniyor ve altından hâlâ geçilebilir mi?
func closing() -> bool:
	return closed and gap > 0.0


func door_distance(world_pos: Vector3) -> float:
	var p: Vector3 = to_local(world_pos)
	return Vector2(maxf(0.0, absf(p.x) - DOOR_W / 2 + 0.5), p.z + D / 2).length()


## Dışarıdaki noktadan kapının içine doğru yön.
func inward(world_pos: Vector3) -> Vector3:
	return (to_global(Vector3(0, 0, -D / 2 + 4.0)) - world_pos) * Vector3(1, 0, 1)


## Levhalar yukarıda üst üste durur, inerken en alttaki önden iner.
func _place_door() -> void:
	for i: int in PLATES:
		_doors[i].position = Vector3(0, minf(gap + PLATE_H * (i + 0.5), DOOR_H + PLATE_H / 2 - 0.1), -D / 2 + 0.95 + i * 0.14)
	_door_shape.disabled = gap >= DOOR_H - 0.05
	_box.size = Vector3(DOOR_W + 0.2, maxf(0.1, DOOR_H - gap), 0.4)
	_door_shape.position = Vector3(0, gap + _box.size.y / 2, -D / 2 + 1.05)


func _physics_process(delta: float) -> void:
	if _gap_speed == 0.0:
		return
	gap = clampf(gap + _gap_speed * delta, 0.0, DOOR_H)
	if _gap_speed < 0.0:
		_clear_doorway(delta)
	if gap <= 0.0 or gap >= DOOR_H:
		_gap_speed = 0.0
	_place_door()


## Kepengin altında kalan kimseyi ezmez, içeri iter.
func _clear_doorway(delta: float) -> void:
	for n: Node in get_tree().get_nodes_in_group("soldiers"):
		var s: Soldier = n
		var p: Vector3 = to_local(s.global_position)
		var tall: float = Soldier.SLIDE_HEIGHT if s.sliding > 0.0 else Soldier.STAND_HEIGHT
		if s.alive and absf(p.x) < DOOR_W / 2 and absf(p.z + D / 2 - 1.05) < 0.7 and gap < tall + 0.1:
			var into: float = 1.0 if p.z > -D / 2 + 0.75 else -1.0
			s.global_position += global_basis.z * into * delta * 9.0


func _process(delta: float) -> void:
	if _alarm_on:
		_time += delta
		_alarm.light_color = Color(1.0, 0.12, 0.06)
		_alarm.light_energy = 1.7 + sin(_time * 7.0) * 1.3
