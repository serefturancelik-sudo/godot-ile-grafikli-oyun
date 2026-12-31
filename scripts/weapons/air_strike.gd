class_name AirStrike
extends Node3D
## Orta bomba: bombardıman uçağı hedefin üstünden geçer, bombayı paraşütle bırakır.

const PLANE_HEIGHT: float = 44.0
const APPROACH: float = 3.0
const FALL_TIME: float = 4.2

var shooter: Soldier
var bomb: BombType
var target: Vector3
var time_left: float = APPROACH + FALL_TIME
var plane: Node3D
var _drop: Node3D
var _t: float = 0.0
var _dir: Vector3


func start(p_shooter: Soldier, p_target: Vector3, p_bomb: BombType) -> void:
	shooter = p_shooter
	target = p_target
	bomb = p_bomb
	_dir = Vector3(0.45, 0, -1.0 if shooter.team == 0 else 1.0).normalized()
	plane = make_plane()
	add_child(plane)
	plane.look_at_from_position(target - _dir * 130.0 + Vector3.UP * PLANE_HEIGHT, target + Vector3.UP * PLANE_HEIGHT)
	var m: TargetMarker = TargetMarker.create(bomb.blast_radius * 0.6, "HEDEF ALANI:\nORTA NÜKLEER BOMBA")
	add_child(m)
	m.global_position = target
	_drop = Node3D.new()
	_drop.visible = false
	add_child(_drop)
	var b: MeshInstance3D = BombModels.create(&"medium")
	b.scale = Vector3.ONE * 1.15
	b.rotation.z = -0.35
	_drop.add_child(b)
	var k: MeshKit = MeshKit.new()
	var canopy: PackedVector2Array = PackedVector2Array()
	for i: int in 8:
		var a: float = i / 7.0 * 1.5
		canopy.append(Vector2(sin(a) * 2.6, 3.2 + cos(a) * 1.7))
	k.lathe("camo_green", Vector3.ZERO, canopy, 20)
	canopy.reverse()
	k.lathe("camo_green", Vector3.ZERO, canopy, 20, Color(0.55, 0.55, 0.5))
	for i: int in 8:
		var a2: float = i * TAU / 8
		k.pipe("plain", Vector3(sin(a2) * 2.55, 3.3, cos(a2) * 2.55), Vector3(0, 0.7, 0), 0.02, Color(0.85, 0.83, 0.75), 4)
	_drop.add_child(k.node())
	Sfx.play("jet", 2.0)


func _process(delta: float) -> void:
	_t += delta
	time_left = maxf(0.0, APPROACH + FALL_TIME - _t)
	plane.global_position = target + _dir * (_t - APPROACH) * 43.0 + Vector3.UP * PLANE_HEIGHT
	if _t > APPROACH:
		if not _drop.visible:
			_drop.visible = true
			Events.chat.emit("Hava Kuvvetleri", "Bomba bırakıldı! Sığınağa geçin!", Color(0.45, 0.75, 1.0))
		var f: float = (_t - APPROACH) / FALL_TIME
		_drop.global_position = target + Vector3.UP * lerpf(PLANE_HEIGHT - 3.0, 1.0, f * f * 0.35 + f * 0.65)
		_drop.rotation = Vector3(sin(_t * 2.0) * 0.08, _t * 0.25, cos(_t * 1.7) * 0.08)
		if f >= 1.0 and is_inside_tree():
			(get_parent() as MatchManager).explode(target, bomb, shooter)
			queue_free()


## Sekiz motorlu ağır bombardıman uçağı. Burnu -Z yönündedir.
static func make_plane() -> Node3D:
	var k: MeshKit = MeshKit.new()
	var g: Color = Color(0.44, 0.47, 0.5)
	k.lathe("metal", Vector3.ZERO, PackedVector2Array([Vector2(0, 17.5), Vector2(0.9, 17.0), Vector2(1.6, 15.6), Vector2(1.95, 13.5), Vector2(2.0, 0), Vector2(1.9, -8), Vector2(1.2, -14), Vector2(0.5, -18), Vector2(0, -18.3)]), 24, g, Vector3(-PI / 2, 0, 0))
	k.box("glass", Vector3(0, 1.45, -14.6), Vector3(2.0, 0.7, 1.4), Color(0.12, 0.15, 0.18), 0.25, Vector3(0.35, 0, 0))
	k.box("plain", Vector3(0, -1.95, -1.0), Vector3(1.9, 0.2, 7.0), Color(0.13, 0.13, 0.14))
	for s: float in [-1.0, 1.0]:
		for i: int in 9:
			var x: float = 1.5 + i * 2.35
			k.box("metal", Vector3(s * (x + 1.0), 1.1 - i * 0.03, -3.5 + i * 1.32), Vector3(2.7, 0.5 - i * 0.035, 6.2 - i * 0.42), g * 0.95, 0.12, Vector3(0, -s * 0.5, 0))
		for x: float in [7.5, 14.0]:
			for d: float in [-0.62, 0.62]:
				var z: float = -4.6 + (x - 1.5) * 0.56
				k.cyl("metal", Vector3(s * x + d, -0.55, z), 0.62, 3.6, g * 0.85, Vector3(PI / 2, 0, 0), 16, 0.5)
				k.cyl("plain", Vector3(s * x + d, -0.55, z - 1.82), 0.45, 0.05, Color(0.05, 0.05, 0.05), Vector3(PI / 2, 0, 0), 16)
			k.box("metal", Vector3(s * x, 0.3, -3.6 + (x - 1.5) * 0.56), Vector3(0.25, 1.3, 2.6), g * 0.85, 0.05)
		for i: int in 4:
			k.box("metal", Vector3(s * (1.2 + i * 1.7), 0.6, 13.6 + i * 0.85), Vector3(2.0, 0.28, 3.4 - i * 0.4), g * 0.95, 0.08, Vector3(0, -s * 0.45, 0))
	for i: int in 5:
		k.box("metal", Vector3(0, 1.9 + i * 1.25, 13.2 + i * 0.6), Vector3(0.35, 1.5, 4.6 - i * 0.5), g * 0.95, 0.08)
	k.sphere("emit", Vector3(23, 0.9, 8.5), 0.2, Color(1, 0.1, 0.1), 1.0, 6)
	k.sphere("emit", Vector3(-23, 0.9, 8.5), 0.2, Color(0.1, 1, 0.2), 1.0, 6)
	return k.node()
