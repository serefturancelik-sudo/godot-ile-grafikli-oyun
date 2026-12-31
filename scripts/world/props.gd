class_name Props
extends RefCounted
## Tekrar kullanılan sahne eşyalarının modelleri. Her tür bir kez üretilir (Factory + önbellek).

const OLIVE: Color = Color(0.38, 0.42, 0.27)
const TIRE: Color = Color(0.09, 0.09, 0.09)
const GREY: Color = Color(0.45, 0.46, 0.47)

static var _cache: Dictionary = {}


static func mesh(kind: String) -> Mesh:
	if not _cache.has(kind):
		var k: MeshKit = MeshKit.new()
		k.ground_ao = true
		match kind:
			"barrier": _barrier(k)
			"sandbags": sandbag_row(k, Vector3.ZERO, 4.0, 5, 1)
			"nest": _nest(k)
			"truck": _truck(k)
			"humvee": _humvee(k)
			"crates": _crates(k)
			"tower": _tower(k)
			"radar": _radar(k)
			"pole": _pole(k)
			"table": _table(k)
			"bombcart": _bombcart(k)
			"pine": _pine(k)
			"tree": _tree(k)
			"deadtree": _deadtree(k)
			"rock": _rock(k)
			"watertower": _watertower(k)
			"tank": _tank(k)
			"boulder": _boulder(k)
			"palm": _palm(k)
			"snowpine": _pine(k, true)
			"cont_red": _container(k, 0.0, Color(0.78, 0.24, 0.18))
			"cont_blue": _container(k, 0.0, Color(0.18, 0.42, 0.72))
			"cont_green": _container(k, 0.0, Color(0.22, 0.52, 0.36))
			"cont_stack":
				_container(k, 0.0, Color(0.86, 0.56, 0.16))
				_container(k, 2.6, Color(0.55, 0.6, 0.66))
		_cache[kind] = k.commit()
	return _cache[kind]


static func place(parent: Node3D, kind: String, pos: Vector3, yaw: float = 0.0, scl: float = 1.0) -> MeshInstance3D:
	var m: MeshInstance3D = MeshInstance3D.new()
	m.mesh = mesh(kind)
	m.position = pos
	m.rotation.y = yaw
	m.scale = Vector3.ONE * scl
	parent.add_child(m)
	return m


static func _bag(k: MeshKit, pos: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	var t: float = rng.randf_range(0.78, 1.05)
	k.box("burlap", pos, Vector3(0.78, 0.29, 0.46), Color(0.92 * t, 0.84 * t, 0.68 * t), 0.125, Vector3(rng.randf_range(-0.05, 0.05), yaw + rng.randf_range(-0.07, 0.07), rng.randf_range(-0.05, 0.05)))


## X ekseni boyunca çuval duvar.
static func sandbag_row(k: MeshKit, center: Vector3, length: float, rows: int, sd: int) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = sd
	for r: int in rows:
		var n: int = int(length / 0.72) - (r % 2)
		for i: int in n:
			var x: float = (i - (n - 1) / 2.0) * 0.72
			_bag(k, center + Vector3(x, 0.13 + r * 0.235, rng.randf_range(-0.04, 0.04)), 0.0, rng)
			if r < 2:
				_bag(k, center + Vector3(x + 0.2, 0.13 + r * 0.235, 0.4), 0.0, rng)


static func sandbag_ring(k: MeshKit, center: Vector3, radius: float, rows: int, gap: float, sd: int) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = sd
	var n: int = int(TAU * radius / 0.74)
	for r: int in rows:
		for i: int in n:
			var a: float = (i + 0.5 * (r % 2)) * TAU / n
			if absf(wrapf(a - PI, -PI, PI)) < gap:
				continue
			_bag(k, center + Vector3(sin(a) * radius, 0.13 + r * 0.235, cos(a) * radius), a, rng)


static func _barrier(k: MeshKit) -> void:
	var c: Color = Color(0.86, 0.85, 0.82)
	k.box("concrete", Vector3(0, 0.1, 0), Vector3(3.0, 0.2, 0.72), c, 0.03)
	k.box("concrete", Vector3(0, 0.32, 0.12), Vector3(2.98, 0.42, 0.3), c, 0.03, Vector3(-0.6, 0, 0))
	k.box("concrete", Vector3(0, 0.32, -0.12), Vector3(2.98, 0.42, 0.3), c, 0.03, Vector3(0.6, 0, 0))
	k.box("concrete", Vector3(0, 0.68, 0), Vector3(3.0, 0.85, 0.27), c, 0.035)
	for x: float in [-0.8, 0.8]:
		k.box("plain", Vector3(x, 0.05, 0), Vector3(0.5, 0.1, 0.735), Color(0.12, 0.11, 0.1))


static func _nest(k: MeshKit) -> void:
	sandbag_ring(k, Vector3.ZERO, 2.7, 5, 0.42, 5)
	for x: float in [-1.7, 1.7]:
		for z: float in [-1.7, 1.7]:
			k.box("wood", Vector3(x, 1.35, z), Vector3(0.14, 2.7, 0.14), Color.WHITE, 0.02)
	for i: int in 9:
		k.box("wood", Vector3(-2.2 + i * 0.55, 2.76 + (i % 2) * 0.02, 0), Vector3(0.52, 0.06, 4.5), Color(0.85, 0.82, 0.78), 0.01)
	k.box("wood", Vector3(0, 2.66, 1.75), Vector3(4.4, 0.13, 0.1), Color(0.8, 0.8, 0.8))
	k.box("wood", Vector3(0, 2.66, -1.75), Vector3(4.4, 0.13, 0.1), Color(0.8, 0.8, 0.8))
	_crate(k, Vector3(1.1, 0.3, 0.9), Vector3(1.1, 0.55, 0.6))


static func _wheel(k: MeshKit, p: Vector3, r: float, w: float, col: Color = OLIVE) -> void:
	k.lathe("plain", p, PackedVector2Array([Vector2(r * 0.55, w / 2), Vector2(r * 0.93, w / 2), Vector2(r, w * 0.35), Vector2(r, -w * 0.35), Vector2(r * 0.93, -w / 2), Vector2(r * 0.55, -w / 2)]), 20, TIRE, Vector3(0, 0, PI / 2))
	k.cyl("metal", p, r * 0.56, w * 0.8, col * 0.8, Vector3(0, 0, PI / 2), 14)
	k.cyl("metal", p, r * 0.2, w * 1.04, col * 0.6, Vector3(0, 0, PI / 2), 8)


## Araçların burnu -Z yönüne bakar.
static func _truck(k: MeshKit) -> void:
	k.box("metal", Vector3(0, 0.95, 0.3), Vector3(1.0, 0.25, 6.6), OLIVE * 0.5, 0.03)
	k.box("metal", Vector3(0, 1.45, -2.75), Vector3(1.5, 0.85, 1.5), OLIVE, 0.1)
	k.box("plain", Vector3(0, 1.42, -3.52), Vector3(1.0, 0.62, 0.05), Color(0.08, 0.08, 0.07))
	for i: int in 7:
		k.box("metal", Vector3(-0.42 + i * 0.14, 1.42, -3.55), Vector3(0.045, 0.62, 0.05), OLIVE * 0.9)
	k.box("metal", Vector3(0, 0.85, -3.65), Vector3(2.3, 0.24, 0.18), OLIVE * 0.7, 0.04)
	k.box("metal", Vector3(0, 1.75, -1.35), Vector3(2.1, 1.5, 1.4), OLIVE, 0.1)
	k.box("metal", Vector3(0, 2.52, -1.3), Vector3(1.95, 0.12, 1.35), OLIVE * 0.9, 0.05)
	k.box("glass", Vector3(0, 2.08, -2.045), Vector3(1.8, 0.6, 0.05), Color(0.3, 0.38, 0.42))
	k.box("metal", Vector3(0, 2.08, -2.07), Vector3(0.07, 0.6, 0.04), OLIVE)
	for s: float in [-1.0, 1.0]:
		k.box("glass", Vector3(s * 1.04, 2.08, -1.4), Vector3(0.04, 0.52, 0.85), Color(0.3, 0.38, 0.42))
		k.box("metal", Vector3(s * 0.95, 1.36, -2.85), Vector3(0.5, 0.1, 1.3), OLIVE, 0.04)
		k.cyl("metal", Vector3(s * 0.92, 1.55, -3.45), 0.17, 0.18, OLIVE, Vector3(PI / 2, 0, 0))
		k.cyl("emit", Vector3(s * 0.92, 1.55, -3.55), 0.12, 0.03, Color(0.55, 0.5, 0.36), Vector3(PI / 2, 0, 0))
		_wheel(k, Vector3(s * 0.95, 0.55, -2.8), 0.55, 0.36)
		for z: float in [1.2, 2.45]:
			_wheel(k, Vector3(s * 0.95, 0.55, z), 0.55, 0.46)
		k.box("metal", Vector3(s * 1.13, 1.55, 1.5), Vector3(0.07, 0.75, 4.1), OLIVE * 0.95, 0.02)
		k.box("metal", Vector3(s * 1.22, 1.05, -1.3), Vector3(0.3, 0.07, 0.8), OLIVE * 0.6)
	k.box("wood", Vector3(0, 1.2, 1.5), Vector3(2.3, 0.1, 4.2), Color(0.6, 0.6, 0.5))
	k.box("burlap", Vector3(0, 2.4, 1.5), Vector3(2.36, 1.65, 4.15), Color(0.52, 0.55, 0.36), 0.42)
	for i: int in 5:
		k.box("burlap", Vector3(0, 2.4, -0.3 + i * 0.9), Vector3(2.42, 1.7, 0.09), Color(0.45, 0.48, 0.3), 0.04)
	k.box("plain", Vector3(0, 2.3, 3.58), Vector3(1.75, 1.2, 0.03), Color(0.07, 0.07, 0.06))


static func _humvee(k: MeshKit) -> void:
	k.box("metal", Vector3(0, 0.95, 0), Vector3(2.0, 0.6, 4.4), OLIVE, 0.09)
	k.box("metal", Vector3(0, 1.3, -1.5), Vector3(1.75, 0.22, 1.35), OLIVE, 0.08, Vector3(-0.06, 0, 0))
	k.box("metal", Vector3(0, 1.62, 0.45), Vector3(1.85, 0.8, 2.35), OLIVE, 0.12)
	k.box("glass", Vector3(0, 1.66, -0.76), Vector3(1.55, 0.46, 0.06), Color(0.25, 0.32, 0.36), 0.0, Vector3(0.12, 0, 0))
	for i: int in 7:
		k.box("plain", Vector3(-0.42 + i * 0.14, 1.0, -2.21), Vector3(0.07, 0.34, 0.03), Color(0.06, 0.06, 0.06))
	k.box("metal", Vector3(0, 0.68, -2.3), Vector3(2.0, 0.2, 0.18), OLIVE * 0.6, 0.04)
	for s: float in [-1.0, 1.0]:
		k.cyl("emit", Vector3(s * 0.75, 1.05, -2.22), 0.12, 0.04, Color(0.55, 0.5, 0.38), Vector3(PI / 2, 0, 0))
		for z: float in [-1.35, 1.45]:
			_wheel(k, Vector3(s * 0.98, 0.5, z), 0.5, 0.36)
			k.box("metal", Vector3(s * 0.98, 1.08, z), Vector3(0.42, 0.1, 1.2), OLIVE * 0.9, 0.04)
		for z: float in [0.0, 0.95]:
			k.box("glass", Vector3(s * 0.925, 1.68, z), Vector3(0.05, 0.4, 0.7), Color(0.25, 0.32, 0.36))
	k.cyl("metal", Vector3(0, 2.08, 0.5), 0.48, 0.12, OLIVE * 0.8)
	k.box("metal", Vector3(0, 2.4, 0.3), Vector3(0.75, 0.42, 0.05), OLIVE * 0.9, 0.02)
	k.box("metal", Vector3(0, 2.36, 0.25), Vector3(0.14, 0.16, 0.7), Color(0.1, 0.1, 0.1), 0.03)
	k.cyl("metal", Vector3(0, 2.38, -0.5), 0.035, 0.95, Color(0.1, 0.1, 0.1), Vector3(PI / 2, 0, 0), 8)
	k.pipe("plain", Vector3(0.85, 1.4, 2.0), Vector3(0.9, 3.4, 2.1), 0.015, Color(0.1, 0.1, 0.1))


static func _tank(k: MeshKit) -> void:
	for s: float in [-1.0, 1.0]:
		k.box("plain", Vector3(s * 1.35, 0.5, 0), Vector3(0.6, 0.95, 5.6), Color(0.12, 0.12, 0.11), 0.28)
		for i: int in 6:
			_wheel(k, Vector3(s * 1.5, 0.42, -2.0 + i * 0.8), 0.36, 0.4)
		k.box("metal", Vector3(s * 1.35, 1.0, 0), Vector3(0.75, 0.12, 5.9), OLIVE, 0.03)
	k.box("metal", Vector3(0, 0.95, 0), Vector3(2.3, 0.8, 5.7), OLIVE, 0.15)
	k.box("metal", Vector3(0, 1.65, 0.3), Vector3(2.1, 0.7, 2.8), OLIVE * 1.05, 0.25)
	k.cyl("metal", Vector3(0, 1.7, -2.7), 0.09, 3.6, OLIVE * 0.9, Vector3(PI / 2, 0, 0))
	k.cyl("metal", Vector3(0, 1.7, -4.4), 0.14, 0.4, OLIVE * 0.8, Vector3(PI / 2, 0, 0))
	k.cyl("metal", Vector3(0.45, 2.08, 0.6), 0.35, 0.18, OLIVE * 0.85)


static func _crate(k: MeshKit, p: Vector3, s: Vector3) -> void:
	var g: Color = Color(0.48, 0.55, 0.35)
	k.box("wood", p, s, g, 0.02)
	for x: float in [-1.0, 1.0]:
		k.box("wood", p + Vector3(x * s.x * 0.36, 0, 0), Vector3(0.09, s.y + 0.05, s.z + 0.05), g * 0.75, 0.01)
	k.box("metal", p + Vector3(0, s.y * 0.18, s.z / 2 + 0.02), Vector3(0.13, 0.1, 0.03), Color(0.2, 0.2, 0.18), 0.01)


static func _crates(k: MeshKit) -> void:
	_crate(k, Vector3(-0.65, 0.35, 0), Vector3(1.25, 0.7, 0.9))
	_crate(k, Vector3(0.7, 0.35, 0.05), Vector3(1.25, 0.7, 0.9))
	_crate(k, Vector3(0.0, 1.05, 0), Vector3(1.25, 0.7, 0.85))


static func _table(k: MeshKit) -> void:
	k.box("metal", Vector3(0, 0.88, 0), Vector3(2.6, 0.07, 1.0), Color(0.5, 0.45, 0.42), 0.02)
	for x: float in [-1.05, 1.05]:
		for z: float in [-0.4, 0.4]:
			k.pipe("metal", Vector3(x * 0.8, 0.85, z), Vector3(x * 1.1, 0.03, z), 0.03, GREY * 0.8)
	_crate(k, Vector3(-0.8, 1.08, 0.1), Vector3(0.75, 0.32, 0.45))
	k.base = Transform3D(Basis(Vector3.UP, 0.5).scaled(Vector3.ONE * 0.6), Vector3(0.45, 1.16, 0))
	BombModels._small(k, false)
	k.base = Transform3D.IDENTITY


static func _bombcart(k: MeshKit) -> void:
	k.box("metal", Vector3(0, 0.42, 0), Vector3(1.7, 0.06, 0.9), GREY, 0.02)
	for x: float in [-0.65, 0.65]:
		for z: float in [-0.4, 0.4]:
			_wheel(k, Vector3(x, 0.17, z), 0.17, 0.09, GREY)
	k.pipe("metal", Vector3(0.85, 0.4, 0.4), Vector3(1.05, 1.15, 0.4), 0.025, GREY)
	k.pipe("metal", Vector3(0.85, 0.4, -0.4), Vector3(1.05, 1.15, -0.4), 0.025, GREY)
	k.pipe("metal", Vector3(1.05, 1.15, -0.4), Vector3(1.05, 1.15, 0.4), 0.025, GREY)
	for i: int in 3:
		k.base = Transform3D(Basis(Vector3.UP, PI / 2).scaled(Vector3.ONE * 0.52), Vector3(-0.5 + i * 0.48, 0.67, 0.1))
		BombModels._small(k, false)
	k.base = Transform3D.IDENTITY


static func _tower(k: MeshKit) -> void:
	var w: Color = Color(0.7, 0.62, 0.55)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			k.pipe("wood", Vector3(x * 1.7, 0, z * 1.7), Vector3(x * 1.25, 6.5, z * 1.25), 0.12, w)
	for i: int in 3:
		var y: float = 0.4 + i * 2.0
		var a: float = 1.67 - i * 0.14
		var b: float = a - 0.13
		for s: float in [-1.0, 1.0]:
			k.pipe("wood", Vector3(-a, y, s * a), Vector3(b, y + 1.9, s * b), 0.06, w)
			k.pipe("wood", Vector3(s * a, y, -a), Vector3(s * b, y + 1.9, b), 0.06, w)
	k.box("wood", Vector3(0, 6.55, 0), Vector3(3.6, 0.16, 3.6), w, 0.02)
	for s: float in [-1.0, 1.0]:
		k.box("wood", Vector3(0, 7.1, s * 1.7), Vector3(3.5, 0.9, 0.1), w)
		k.box("wood", Vector3(s * 1.7, 7.1, 0), Vector3(0.1, 0.9, 3.5), w)
		for t: float in [-1.0, 1.0]:
			k.box("wood", Vector3(s * 1.6, 7.9, t * 1.6), Vector3(0.12, 2.6, 0.12), w)
	k.lathe("metal", Vector3(0, 9.7, 0), PackedVector2Array([Vector2(0, 0.55), Vector2(3.0, -0.55), Vector2(0, -0.5)]), 4, Color(0.4, 0.42, 0.36), Vector3(0, PI / 4, 0))


static func _radar(k: MeshKit) -> void:
	var c: Color = Color(0.55, 0.42, 0.36)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			k.pipe("metal", Vector3(x * 1.8, 0, z * 1.8), Vector3(x * 0.9, 14, z * 0.9), 0.1, c)
	for i: int in 7:
		var a: float = 1.8 - i * 0.128
		var b: float = a - 0.128
		for s: float in [-1.0, 1.0]:
			k.pipe("metal", Vector3(-a, i * 2.0, s * a), Vector3(b, i * 2.0 + 2.0, s * b), 0.05, c)
			k.pipe("metal", Vector3(s * a, i * 2.0, a), Vector3(s * b, i * 2.0 + 2.0, -b), 0.05, c)
			k.pipe("metal", Vector3(-a, i * 2.0, s * a), Vector3(a, i * 2.0, s * a), 0.05, c)
	k.box("metal", Vector3(0, 14.1, 0), Vector3(2.8, 0.2, 2.8), c * 0.8)
	for i: int in 9:
		var y: float = -1.6 + i * 0.4
		var bend: float = 0.5 - 0.18 * y * y
		k.pipe("metal", Vector3(-2.4, 16.4 + y, -bend), Vector3(2.4, 16.4 + y, -bend), 0.05, Color(0.75, 0.68, 0.62))
	for i: int in 9:
		k.pipe("metal", Vector3(-2.4 + i * 0.6, 14.8, 0), Vector3(-2.4 + i * 0.6, 18.0, 0), 0.05, Color(0.75, 0.68, 0.62))
	k.cyl("metal", Vector3(0, 15.2, 0), 0.25, 2.2, c)


static func _pole(k: MeshKit) -> void:
	k.cyl("wood", Vector3(0, 4.0, 0), 0.16, 8.0, Color(0.55, 0.48, 0.42), Vector3.ZERO, 8, 0.11)
	for y: float in [7.3, 6.5]:
		k.box("wood", Vector3(0, y, 0), Vector3(2.4, 0.14, 0.14), Color(0.55, 0.48, 0.42))
		for x: float in [-1.05, -0.5, 0.5, 1.05]:
			k.cyl("gloss", Vector3(x, y + 0.16, 0), 0.05, 0.18, Color(0.3, 0.4, 0.4), Vector3.ZERO, 6)


## Yük konteyneri: oluklu yan duvarlar, köşe direkleri ve kapı kolları.
static func _container(k: MeshKit, y: float, col: Color) -> void:
	k.box("metal", Vector3(0, y + 1.3, 0), Vector3(2.36, 2.44, 5.96), col * 0.82)
	for s: float in [-1.0, 1.0]:
		for i: int in 14:
			k.box("metal", Vector3(s * 1.19, y + 1.3, -2.7 + i * 0.415), Vector3(0.09, 2.2, 0.2), col, 0.02)
		for i: int in 5:
			k.box("metal", Vector3(-0.92 + i * 0.46, y + 1.3, s * 2.99), Vector3(0.2, 2.2, 0.08), col, 0.02)
		for z: float in [-1.0, 1.0]:
			k.box("metal", Vector3(s * 1.17, y + 1.3, z * 2.97), Vector3(0.18, 2.6, 0.18), col * 0.62, 0.02)
		k.box("metal", Vector3(s * 1.17, y + 2.52, 0), Vector3(0.16, 0.16, 6.0), col * 0.62)
		k.box("metal", Vector3(s * 1.17, y + 0.1, 0), Vector3(0.16, 0.18, 6.0), col * 0.62)
	for x: float in [-0.25, 0.25]:
		k.pipe("metal", Vector3(x, y + 0.2, 3.07), Vector3(x, y + 2.4, 3.07), 0.035, Color(0.8, 0.8, 0.82))


## Siper olacak kadar büyük kaya kümesi.
static func _boulder(k: MeshKit) -> void:
	var c: Color = Color(0.95, 0.72, 0.52)
	k.sphere("concrete", Vector3(-0.5, 0.9, 0), 1.75, c, 0.95, 7)
	k.sphere("concrete", Vector3(1.1, 0.6, 0.4), 1.3, c * 0.92, 0.9, 6)
	k.sphere("concrete", Vector3(0.5, 0.35, -1.0), 0.95, c * 0.85, 0.8, 6)
	k.sphere("concrete", Vector3(-1.5, 0.2, 1.1), 0.7, c * 0.9, 0.8, 5)


static func _palm(k: MeshKit) -> void:
	var p: Vector3 = Vector3.ZERO
	for i: int in 8:  # hafif eğik, boğumlu gövde
		var q: Vector3 = p + Vector3(0.05 + i * 0.022, 0.68, 0.03)
		k.pipe("wood", p, q, 0.2 - i * 0.011, Color(0.72, 0.55, 0.38) * (1.0 if i % 2 else 0.86), 8)
		p = q
	for i: int in 9:
		var a: float = i * TAU / 9
		var d: Vector3 = Vector3(sin(a), 0, cos(a))
		var from: Vector3 = p
		for j: int in 4:
			var to: Vector3 = p + d * (0.75 * (j + 1)) + Vector3.UP * (0.42 * (j + 1) - 0.23 * (j + 1) * (j + 1))
			var mid: Vector3 = (from + to) / 2
			var slope: float = atan2(to.y - from.y, 0.75)
			k.box("leaf", mid, Vector3(0.62 - j * 0.12, 0.05, (to - from).length() + 0.08), Color(0.36, 0.5, 0.2) * (1.0 - j * 0.07), 0.0, Vector3(-slope, a, 0))
			from = to
	k.sphere("wood", p + Vector3(0.1, -0.15, 0.12), 0.17, Color(0.4, 0.26, 0.16), 1.0, 7)
	k.sphere("wood", p + Vector3(-0.12, -0.18, 0.05), 0.17, Color(0.4, 0.26, 0.16), 1.0, 7)


static func _pine(k: MeshKit, snow: bool = false) -> void:
	k.cyl("wood", Vector3(0, 0.7, 0), 0.24, 1.5, Color(0.5, 0.36, 0.26), Vector3.ZERO, 7, 0.18)
	for i: int in 5:
		var r: float = 1.9 - i * 0.34
		var g: Color = Color(0.16, 0.31, 0.17).lerp(Color(0.29, 0.46, 0.23), i / 4.0)
		if snow:  # dalların üstünde kar
			k.lathe("plaster", Vector3(0, 1.52 + i * 0.98, 0), PackedVector2Array([Vector2(0, 1.6), Vector2(r * 0.42, 0.66), Vector2(r * 0.8, 0.14), Vector2(r * 0.6, 0.1)]), 9, Color(1.15, 1.2, 1.28), Vector3(0, i * 0.5, 0.03 * (i % 2)))
		k.lathe("dirt", Vector3(0, 1.4 + i * 0.98, 0), PackedVector2Array([Vector2(0, 1.55), Vector2(r * 0.45, 0.6), Vector2(r, -0.12), Vector2(r * 0.35, 0.05)]), 9, g * 2.3, Vector3(0, i * 0.5, 0.03 * (i % 2)))


static func _tree(k: MeshKit) -> void:
	k.cyl("wood", Vector3(0, 1.2, 0), 0.26, 2.4, Color(0.5, 0.38, 0.28), Vector3.ZERO, 8, 0.17)
	var blobs: Array[Vector4] = [Vector4(0, 3.5, 0, 1.45), Vector4(0.95, 3.0, 0.3, 1.0), Vector4(-0.85, 3.1, 0.5, 1.05), Vector4(0.1, 2.9, -0.95, 1.05), Vector4(0.2, 4.4, 0.2, 0.95)]
	for b: Vector4 in blobs:
		k.sphere("leaf", Vector3(b.x, b.y, b.z), b.w, Color(0.30, 0.44, 0.18) * (0.75 + b.y * 0.09), 0.82, 10)


static func _deadtree(k: MeshKit) -> void:
	var c: Color = Color(0.16, 0.13, 0.11)
	k.cyl("wood", Vector3(0, 1.6, 0), 0.24, 3.2, c, Vector3(0.05, 0, 0.06), 7, 0.1)
	for i: int in 6:
		var a: float = i * 1.9
		k.pipe("wood", Vector3(0, 1.5 + i * 0.28, 0), Vector3(sin(a) * 1.0, 2.2 + i * 0.35, cos(a) * 1.0), 0.05, c)


static func _rock(k: MeshKit) -> void:
	k.sphere("concrete", Vector3(0, 0.3, 0), 1.2, Color(0.62, 0.6, 0.56), 0.7, 7)
	k.sphere("concrete", Vector3(1.0, 0.1, 0.4), 0.75, Color(0.55, 0.54, 0.5), 0.75, 6)


static func _watertower(k: MeshKit) -> void:
	for i: int in 6:
		var a: float = i * TAU / 6
		k.pipe("metal", Vector3(sin(a) * 3.4, 0, cos(a) * 3.4), Vector3(sin(a) * 2.6, 13, cos(a) * 2.6), 0.16, GREY * 1.3)
	k.lathe("metal", Vector3(0, 13, 0), PackedVector2Array([Vector2(0, 7.6), Vector2(2.4, 6.9), Vector2(4.2, 5.2), Vector2(4.2, 1.5), Vector2(2.6, 0), Vector2(0, -0.6)]), 24, Color(0.72, 0.74, 0.76))
	k.cyl("metal", Vector3(0, 6.5, 0), 0.5, 13, GREY * 1.3)
