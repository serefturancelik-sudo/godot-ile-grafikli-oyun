class_name SoldierModel
extends Node3D
## Blok askerin görseli ve kodla yapılan animasyonları. Oyun kuralı içermez.
## Yüzü -Z yönüne bakar. Boyu yaklaşık 2 metredir.

enum Pose { IDLE, AIM, SHOULDER, RADIO, WAVE, POINT, CHEER, FLAG }

const HIP: float = 0.82
const SHOULDER_Y: float = 1.47
const NECK: float = 1.57

static var _cache: Dictionary = {}

var pose: Pose = Pose.IDLE
var move_speed: float = 0.0
var aim_pitch: float = 0.0
## Hareket durumu; asker her fizik adımında yazar.
var sliding: bool = false
var airborne: bool = false
var reloading: bool = false
var _low: float = 0.0
var _air: float = 0.0
var _load: float = 0.0
var _swap: float = 0.0
var _land: float = 0.0
var muzzle: Marker3D
var torso: Node3D
var head: Node3D
var arm_l: Node3D
var arm_r: Node3D
var leg_l: Node3D
var leg_r: Node3D
var held: Dictionary = {}
var _aim: Node3D
var _phase: float = 0.0
var _time: float = randf() * 9.0
var _recoil: float = 0.0
var _dead: bool = false


## look: camo, vest, skin, hat(helmet|cap|goggles), face, band, dress(tören üniforması)
func build(look: Dictionary) -> SoldierModel:
	var key: String = str(look)
	if not _cache.has(key):
		_cache[key] = _make_parts(look)
	var parts: Dictionary = _cache[key]
	torso = _part(self, parts["torso"], Vector3(0, HIP, 0))
	head = _part(torso, parts["head"], Vector3(0, NECK - HIP, 0))
	arm_l = _part(torso, parts["arm_l"], Vector3(-0.56, SHOULDER_Y - HIP, 0))
	arm_r = _part(torso, parts["arm_r"], Vector3(0.56, SHOULDER_Y - HIP, 0))
	leg_l = _part(self, parts["leg_l"], Vector3(-0.2, HIP, 0))
	leg_r = _part(self, parts["leg_r"], Vector3(0.2, HIP, 0))
	_aim = Node3D.new()
	_aim.position = Vector3(0.36, SHOULDER_Y - HIP - 0.03, 0)
	torso.add_child(_aim)
	for item: String in ["rifle", "launcher", "radio"]:
		if not _cache.has(item):
			_cache[item] = _make_item(item)
		var n: Node3D = _part(_aim, _cache[item], Vector3.ZERO)
		n.visible = false
		held[item] = n
	muzzle = Marker3D.new()
	muzzle.position = Vector3(0, 0.02, -1.35)
	_aim.add_child(muzzle)
	return self


func hold(item: String) -> void:
	_swap = 1.0  # yeni silah aşağıdan yukarı kalkar
	for k: String in held:
		held[k].visible = k == item
	pose = {"rifle": Pose.AIM, "launcher": Pose.SHOULDER, "radio": Pose.RADIO}.get(item, Pose.IDLE)


func recoil(amount: float = 1.0) -> void:
	_recoil = amount


func die() -> void:
	_dead = true
	var t: Tween = create_tween().set_parallel()
	t.tween_property(self, "rotation:x", PI / 2 * (1 if randf() > 0.5 else -1), 0.45).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "position:y", 0.25, 0.45)


func revive() -> void:
	_dead = false
	rotation.x = 0.0
	position.y = 0.0


func _process(delta: float) -> void:
	if torso == null:
		return
	_time += delta
	_recoil = move_toward(_recoil, 0.0, delta * 9.0)
	if _dead:
		return
	_low = lerpf(_low, float(sliding), 1.0 - exp(-delta * 18.0))
	if _air > 0.5 and not airborne:
		_land = 1.0  # yere iniş: dizler bükülür
	_air = lerpf(_air, float(airborne), 1.0 - exp(-delta * 14.0))
	_load = lerpf(_load, float(reloading), 1.0 - exp(-delta * 12.0))
	_swap = move_toward(_swap, 0.0, delta * 4.0)
	_land = move_toward(_land, 0.0, delta * 5.0)
	var sink: float = sin(_land * PI) * 0.14
	_phase += delta * move_speed * 1.75
	var swing: float = sin(_phase) * clampf(move_speed / 5.0, 0.0, 1.0)
	var k: float = 1.0 - exp(-delta * 16.0)
	leg_l.rotation.x = lerpf(swing * 0.95 + _air * 0.75 + sink * 3.0, 1.52, _low)
	leg_r.rotation.x = lerpf(-swing * 0.95 - _air * 0.35 - sink * 2.0, 1.15 + sin(_time * 26.0) * 0.03, _low)
	leg_l.position.y = lerpf(HIP - sink, 0.24, _low)
	leg_r.position.y = leg_l.position.y
	var lean: float = _low * 0.85  # kayarken gövde arkaya yatar
	var breathe: float = sin(_time * 2.0) * 0.012
	torso.position.y = HIP + breathe + absf(cos(_phase)) * 0.05 * clampf(move_speed / 5.0, 0.0, 1.0)
	torso.position.y = lerpf(torso.position.y - sink, 0.2, _low)
	torso.rotation.z = lerpf(torso.rotation.z, 0.16 * _low, k)
	torso.rotation.x = lean if _low > 0.05 else lerpf(torso.rotation.x, -0.035 * move_speed * 0.5 if pose == Pose.IDLE else -0.05, k)
	var l: Vector3 = Vector3(-swing * 0.9, 0, -0.04)
	var r: Vector3 = Vector3(swing * 0.9, 0, 0.04)
	# Silah her duruşta nişangâha bakar; doldururken ve silah değişirken aşağı iner
	var dip: float = _load * 0.55 + sin(_swap * PI * 0.5) * 0.9
	var up: float = PI / 2 + aim_pitch - lean - dip
	match pose:
		Pose.AIM:
			l = Vector3(up - 0.05, -0.8, 0)
			r = Vector3(up - 0.35, 0.22, 0)
		Pose.SHOULDER:
			l = Vector3(up + 0.05, -0.8, 0)
			r = Vector3(up - 0.1, 0.14, 0)
		Pose.RADIO:
			r = Vector3(up - 0.12, 0.2, 0)
		Pose.WAVE:
			r = Vector3(0, 0, 2.5 + sin(_time * 7.0) * 0.3)
		Pose.POINT:
			r = Vector3(1.25 + sin(_time * 1.5) * 0.05, -0.75, 0)
		Pose.CHEER:
			l = Vector3(0, 0, -2.6 - sin(_time * 8.0) * 0.25)
			r = Vector3(0, 0, 2.6 + sin(_time * 8.0 + 1.0) * 0.25)
			position.y = absf(sin(_time * 5.0)) * 0.16
		Pose.FLAG:
			r = Vector3(0.5, 0, 2.2 + sin(_time * 2.5) * 0.12)
	if _load > 0.05 and pose == Pose.AIM:  # sol el şarjörü çekip takar
		l += Vector3(sin(_time * 9.0) * 0.45, 0.25, 0) * _load
	arm_l.rotation = arm_l.rotation.lerp(l, k)
	arm_r.rotation = arm_r.rotation.lerp(r, k)
	_aim.rotation.x = aim_pitch + _recoil * 0.07 - lean - dip
	_aim.position.z = _recoil * 0.09
	head.rotation.x = clampf(aim_pitch * 0.6, -0.5, 0.5) - lean * 0.8
	if pose == Pose.IDLE or pose >= Pose.WAVE:
		head.rotation.y = sin(_time * 0.7) * 0.16


static func _part(parent: Node3D, mesh: Mesh, pos: Vector3) -> Node3D:
	var m: MeshInstance3D = MeshInstance3D.new()
	m.mesh = mesh
	m.position = pos
	parent.add_child(m)
	return m


static func _make_parts(look: Dictionary) -> Dictionary:
	var cloth: String = look.get("camo", "camo_green")
	var dress: bool = look.get("dress", false)
	var tint: Color = Color.WHITE
	if dress:
		cloth = "burlap"
		tint = Color(0.27, 0.32, 0.26)
	var vest: Color = look.get("vest", Color(0.29, 0.33, 0.2))
	var skin: Color = look.get("skin", Color(0.95, 0.76, 0.60))
	var band: Color = look.get("band", Color(0, 0, 0, 0))
	var boot: Color = Color(0.13, 0.11, 0.1) if dress else look.get("boot", Color(0.2, 0.16, 0.12))
	var out: Dictionary = {}

	var k: MeshKit = MeshKit.new()
	k.box(cloth, Vector3(0, 0.38, 0), Vector3(0.78, 0.76, 0.42), tint, 0.045)
	k.box("plain", Vector3(0, 0.05, 0), Vector3(0.8, 0.09, 0.45), Color(0.16, 0.15, 0.12), 0.02)
	k.box("metal", Vector3(0, 0.05, -0.23), Vector3(0.12, 0.08, 0.03), Color(0.75, 0.63, 0.3), 0.01)
	if dress:
		k.box("plain", Vector3(0, 0.6, -0.212), Vector3(0.22, 0.28, 0.02), Color(0.93, 0.93, 0.88), 0.0)
		k.box("plain", Vector3(0, 0.57, -0.226), Vector3(0.06, 0.3, 0.02), Color(0.08, 0.08, 0.08), 0.0)
		for s: float in [-1.0, 1.0]:
			k.box(cloth, Vector3(s * 0.13, 0.58, -0.222), Vector3(0.1, 0.38, 0.03), tint * 0.8, 0.01, Vector3(0, 0, s * -0.3))
			k.box("metal", Vector3(s * 0.32, 0.77, 0), Vector3(0.18, 0.03, 0.2), Color(0.85, 0.68, 0.25), 0.01)
			k.box("metal", Vector3(s * 0.045, 0.32, -0.22), Vector3(0.035, 0.035, 0.03), Color(0.9, 0.72, 0.3), 0.01)
			k.box("metal", Vector3(s * 0.045, 0.2, -0.22), Vector3(0.035, 0.035, 0.03), Color(0.9, 0.72, 0.3), 0.01)
		var cols: Array[Color] = [Color(0.8, 0.2, 0.2), Color(0.2, 0.4, 0.8), Color(0.9, 0.75, 0.2), Color(0.25, 0.6, 0.35), Color(0.9, 0.9, 0.9), Color(0.6, 0.25, 0.6)]
		for i: int in 6:
			k.box("plain", Vector3(0.19 + (i % 3) * 0.062, 0.55 + (i / 3) * 0.05, -0.215), Vector3(0.056, 0.042, 0.02), cols[i], 0.0)
	else:
		k.box("burlap", Vector3(0, 0.42, 0), Vector3(0.68, 0.6, 0.54), vest, 0.05)
		for s: float in [-1.0, 1.0]:
			k.box("burlap", Vector3(s * 0.25, 0.75, 0), Vector3(0.15, 0.07, 0.5), vest * 0.85, 0.03)
		for i: int in 4:
			var x: float = -0.24 + i * 0.16
			k.box("burlap", Vector3(x, 0.26, -0.31), Vector3(0.14, 0.24, 0.11), vest * 1.12, 0.03)
			k.box("plain", Vector3(x, 0.345, -0.325), Vector3(0.145, 0.07, 0.1), vest * 0.62, 0.02)
			k.box("plain", Vector3(x, 0.305, -0.378), Vector3(0.03, 0.03, 0.012), Color(0.1, 0.1, 0.1), 0.0)
		for i: int in 5:
			k.box("plain", Vector3(0, 0.2 + i * 0.1, 0.272), Vector3(0.6, 0.035, 0.015), vest * 0.6, 0.0)
			k.box("plain", Vector3(0, 0.46 + i * 0.045, -0.272), Vector3(0.42, 0.018, 0.012), vest * 0.65, 0.0)
		k.box("burlap", Vector3(0, 0.38, 0.34), Vector3(0.46, 0.42, 0.14), vest * 0.92, 0.05)
		k.box("plain", Vector3(-0.27, 0.62, -0.29), Vector3(0.09, 0.18, 0.07), Color(0.12, 0.13, 0.12), 0.02)
		k.cyl("plain", Vector3(-0.29, 0.8, -0.29), 0.011, 0.24, Color(0.1, 0.1, 0.1), Vector3.ZERO, 6)
	out["torso"] = k.commit()

	k = MeshKit.new()
	k.cyl("plain", Vector3(0, 0.0, 0), 0.15, 0.12, skin * 0.9)
	k.box("plain", Vector3(0, 0.25, 0), Vector3(0.46, 0.44, 0.44), skin, 0.13)
	_face_quad(k, "face_" + str(look.get("face", "smile")))
	var hat: String = look.get("hat", "helmet")
	if hat == "cap":
		k.lathe("burlap", Vector3(0, 0.40, 0.0), PackedVector2Array([Vector2(0, 0.24), Vector2(0.2, 0.25), Vector2(0.37, 0.2), Vector2(0.385, 0.16), Vector2(0.29, 0.07), Vector2(0.28, 0)]), 28, Color(0.27, 0.32, 0.26))
		k.lathe("gloss", Vector3(0, 0.40, 0), PackedVector2Array([Vector2(0.286, 0.07), Vector2(0.29, 0.0)]), 28, Color(0.62, 0.48, 0.18))
		k.box("gloss", Vector3(0, 0.395, -0.3), Vector3(0.4, 0.03, 0.2), Color(0.05, 0.05, 0.05), 0.013, Vector3(-0.28, 0, 0))
		k.cyl("metal", Vector3(0, 0.535, -0.325), 0.065, 0.03, Color(0.95, 0.76, 0.3), Vector3(PI / 2 - 0.3, 0, 0), 12)
	else:
		k.lathe(cloth, Vector3(0, 0.27, 0.015), PackedVector2Array([Vector2(0, 0.32), Vector2(0.13, 0.31), Vector2(0.235, 0.255), Vector2(0.3, 0.16), Vector2(0.32, 0.06), Vector2(0.335, 0.03), Vector2(0.35, 0.02), Vector2(0.31, 0.02)]), 28, Color.WHITE)
		k.lathe("burlap", Vector3(0, 0.27, 0.015), PackedVector2Array([Vector2(0.322, 0.1), Vector2(0.332, 0.06)]), 28, band if band.a > 0.0 else vest * 0.7)
		for s: float in [-1.0, 1.0]:
			k.box("plain", Vector3(s * 0.24, 0.17, -0.03), Vector3(0.025, 0.28, 0.05), Color(0.14, 0.13, 0.1), 0.0)
			k.box(cloth, Vector3(s * 0.285, 0.23, 0.06), Vector3(0.07, 0.17, 0.2), Color.WHITE * 0.9, 0.03)
		k.box("plain", Vector3(0, 0.035, -0.12), Vector3(0.44, 0.035, 0.2), Color(0.14, 0.13, 0.1), 0.01)
		if hat == "goggles":
			k.lathe("plain", Vector3(0, 0.27, 0.015), PackedVector2Array([Vector2(0.325, 0.15), Vector2(0.34, 0.1)]), 28, Color(0.07, 0.07, 0.07))
			for s: float in [-1.0, 1.0]:
				k.box("plain", Vector3(s * 0.1, 0.42, -0.3), Vector3(0.19, 0.14, 0.08), Color(0.08, 0.08, 0.08), 0.04)
				k.box("glass", Vector3(s * 0.1, 0.42, -0.335), Vector3(0.14, 0.095, 0.03), Color(0.75, 0.5, 0.2), 0.013)
	out["head"] = k.commit()

	for side: String in ["l", "r"]:
		var s: float = -1.0 if side == "l" else 1.0
		k = MeshKit.new()
		k.box(cloth, Vector3(0, -0.22, 0), Vector3(0.33, 0.6, 0.36), tint, 0.05)
		if band.a > 0.0:
			k.box("burlap", Vector3(0, -0.13, 0), Vector3(0.345, 0.11, 0.375), band, 0.02)
		elif not dress:
			k.box("plain", Vector3(s * 0.165, -0.1, 0), Vector3(0.02, 0.13, 0.17), vest * 0.6, 0.0)
		k.box(cloth, Vector3(0, -0.5, 0), Vector3(0.345, 0.08, 0.375), tint * 0.75, 0.03)
		k.box("plain", Vector3(0, -0.61, 0), Vector3(0.29, 0.2, 0.32), skin if (dress or look.get("bare", false)) else Color(0.17, 0.16, 0.13), 0.06)
		out["arm_" + side] = k.commit()
		k = MeshKit.new()
		k.box(cloth, Vector3(0, -0.32, 0), Vector3(0.375, 0.64, 0.4), tint, 0.04)
		if not dress:
			k.box("plain", Vector3(0, -0.4, -0.195), Vector3(0.25, 0.2, 0.08), vest * 0.6, 0.035)
			k.box(cloth, Vector3(s * 0.19, -0.24, 0.02), Vector3(0.06, 0.22, 0.24), Color.WHITE * 0.92, 0.02)
			k.box("plain", Vector3(s * 0.2, -0.16, 0.02), Vector3(0.06, 0.05, 0.25), vest * 0.6, 0.01)
		k.box("plain", Vector3(0, -0.7, -0.02), Vector3(0.385, 0.19, 0.44), boot, 0.05)
		k.box("plain", Vector3(0, -0.79, -0.04), Vector3(0.4, 0.06, 0.5), boot * 0.45, 0.015)
		out["leg_" + side] = k.commit()
	return out


static func _face_quad(k: MeshKit, mat: String) -> void:
	var b: MeshKit.Buffer = k._buf(mat)
	var start: int = b.v.size()
	for i: int in 4:
		var x: float = 1.0 if i & 1 else 0.0
		var y: float = 1.0 if i & 2 else 0.0
		b.v.append(Vector3(0.16 - x * 0.32, 0.38 - y * 0.32, -0.2235))
		b.n.append(Vector3.FORWARD)
		b.t.append_array([-1.0, 0.0, 0.0, 1.0])
		b.uv.append(Vector2(x, y))
		b.c.append(Color.WHITE)
	b.i.append_array([start, start + 1, start + 2, start + 1, start + 3, start + 2])


static func _make_item(item: String) -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	var black: Color = Color(0.13, 0.13, 0.14)
	match item:
		"rifle":
			k.box("metal", Vector3(0, 0.0, -0.45), Vector3(0.075, 0.12, 0.42), black, 0.02)
			k.box("metal", Vector3(0, 0.01, -0.82), Vector3(0.085, 0.09, 0.36), black * 1.4, 0.02)
			k.cyl("metal", Vector3(0, 0.02, -1.13), 0.018, 0.34, black, Vector3(PI / 2, 0, 0), 10)
			k.cyl("metal", Vector3(0, 0.02, -1.28), 0.03, 0.1, black, Vector3(PI / 2, 0, 0), 10)
			k.box("plain", Vector3(0, -0.03, -0.12), Vector3(0.06, 0.12, 0.28), black, 0.02)
			k.box("plain", Vector3(0, -0.05, 0.02), Vector3(0.065, 0.18, 0.05), black, 0.015)
			k.box("metal", Vector3(0, -0.18, -0.5), Vector3(0.05, 0.26, 0.1), black * 1.2, 0.015, Vector3(0.22, 0, 0))
			k.box("plain", Vector3(0, -0.14, -0.29), Vector3(0.05, 0.18, 0.07), black, 0.015, Vector3(-0.3, 0, 0))
			k.box("metal", Vector3(0, 0.09, -0.42), Vector3(0.05, 0.06, 0.2), black, 0.015)
			k.cyl("glass", Vector3(0, 0.12, -0.42), 0.035, 0.16, Color(0.2, 0.3, 0.4), Vector3(PI / 2, 0, 0), 12)
			k.box("metal", Vector3(0, 0.09, -0.97), Vector3(0.015, 0.08, 0.02), black, 0.0)
		"launcher":
			var wood: Color = Color(0.75, 0.4, 0.22)
			k.cyl("metal", Vector3(0, 0.12, -0.25), 0.07, 1.7, Color(0.24, 0.25, 0.24), Vector3(PI / 2, 0, 0), 18)
			k.cyl("wood", Vector3(0, 0.12, -0.2), 0.098, 0.62, wood, Vector3(PI / 2, 0, 0), 18)
			k.cyl("metal", Vector3(0, 0.12, 0.68), 0.075, 0.3, Color(0.2, 0.21, 0.2), Vector3(-PI / 2, 0, 0), 18, 0.17)
			k.cyl("metal", Vector3(0, 0.12, -1.08), 0.095, 0.1, Color(0.2, 0.21, 0.2), Vector3(PI / 2, 0, 0), 18)
			k.box("plain", Vector3(0, -0.06, -0.55), Vector3(0.05, 0.22, 0.07), black, 0.015)
			k.box("wood", Vector3(0, -0.05, -0.25), Vector3(0.05, 0.18, 0.07), wood, 0.015)
			k.box("metal", Vector3(0, 0.24, -0.62), Vector3(0.03, 0.14, 0.03), black, 0.0)
			k.box("metal", Vector3(-0.09, 0.25, -0.4), Vector3(0.05, 0.09, 0.24), black, 0.015)
		"radio":
			k.box("plain", Vector3(0.05, 0.05, -0.72), Vector3(0.17, 0.32, 0.12), Color(0.16, 0.18, 0.15), 0.025)
			k.box("emit", Vector3(0.05, 0.11, -0.655), Vector3(0.11, 0.09, 0.01), Color(0.25, 0.75, 0.3), 0.0)
			k.cyl("plain", Vector3(0.1, 0.4, -0.72), 0.012, 0.42, black, Vector3.ZERO, 6)
			for i: int in 6:
				k.box("plain", Vector3(0.015 + (i % 3) * 0.035, 0.0 - (i / 3) * 0.04, -0.657), Vector3(0.025, 0.025, 0.01), Color(0.55, 0.55, 0.5), 0.0)
			k.cyl("emit", Vector3(-0.02, 0.23, -0.74), 0.015, 0.05, Color(1, 0.1, 0.05), Vector3(PI / 2, 0, 0), 8)
	return k.commit()


## Hazır görünümler.
static func look(kind: String, variant: int = 0) -> Dictionary:
	var skins: Array[Color] = [Color(0.95, 0.76, 0.60), Color(0.80, 0.58, 0.42), Color(0.55, 0.37, 0.26), Color(0.98, 0.83, 0.28)]
	var faces: Array[String] = ["smile", "grin", "angry"]
	match kind:
		"officer":
			return {"dress": true, "hat": "cap", "face": "shades"}
		"special":
			return {"camo": "camo_desert", "vest": Color(0.62, 0.50, 0.33), "hat": "goggles", "face": "grin", "boot": Color(0.45, 0.34, 0.22)}
		"rookie":
			return {"skin": Color(1.0, 0.82, 0.12), "face": "smile", "bare": true}
		"blue":
			return {"skin": skins[variant % 4], "face": faces[variant % 3], "band": Color(0.12, 0.42, 1.0), "hat": "goggles" if variant % 3 == 1 else "helmet"}
	return {"camo": "camo_desert", "vest": Color(0.55, 0.42, 0.28), "skin": skins[(variant + 1) % 4], "face": "angry", "band": Color(1.0, 0.12, 0.08), "hat": "goggles" if variant % 3 == 0 else "helmet"}
