class_name BombModels
extends RefCounted
## Üç bombanın 3B modelleri (Factory deseni). Burun +X yönüne, çıkartmalar +Z yönüne bakar.

const GREEN: Color = Color(0.23, 0.42, 0.2)
const STEEL: Color = Color(0.56, 0.58, 0.61)
const YELLOW: Color = Color(1.0, 0.77, 0.08)
const RED: Color = Color(0.82, 0.08, 0.07)
const LAY: Vector3 = Vector3(0, 0, -PI / 2)

static var _cache: Dictionary = {}


static func create(id: StringName, with_cart: bool = false) -> MeshInstance3D:
	var key: String = "%s%s" % [id, with_cart]
	if not _cache.has(key):
		var k: MeshKit = MeshKit.new()
		match id:
			&"small": _small(k, with_cart)
			&"medium": _medium(k, with_cart)
			_: _big(k, with_cart)
		_cache[key] = k.commit()
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = _cache[key]
	return mi


static func _body(r: float, half: float, nose: float, tail: float) -> PackedVector2Array:
	var p: PackedVector2Array = PackedVector2Array()
	for i: int in 9:
		var a: float = i / 8.0 * PI / 2
		p.append(Vector2(sin(a) * r, half + cos(a) * nose))
	for i: int in range(1, 8):
		var t: float = i / 7.0
		p.append(Vector2(r * (1.0 - 0.62 * t * t), -half - tail * t))
	p.append(Vector2(0, -half - tail))
	return p


static func _fins(k: MeshKit, x: float, reach: float, chord: float, th: float, col: Color, ring: bool) -> void:
	var saved: Transform3D = k.base
	for i: int in 4:
		k.base = saved * Transform3D(Basis(Vector3.RIGHT, PI / 4 + i * PI / 2), Vector3.ZERO)
		k.box("metal", Vector3(x, reach * 0.62, 0), Vector3(chord, reach * 0.75, th), col, th * 0.4, Vector3(0, 0, 0.38))
	k.base = saved
	if ring:
		var q: float = chord * 0.24
		k.lathe("metal", Vector3(x - chord * 0.2, 0, 0), PackedVector2Array([Vector2(reach * 0.80, q), Vector2(reach * 0.86, q), Vector2(reach * 0.86, -q), Vector2(reach * 0.80, -q), Vector2(reach * 0.80, q)]), 32, col, LAY)


static func _cart(k: MeshKit, length: float, width: float, top: float, wheel: float, col: Color) -> void:
	k.box("metal", Vector3(0, top, 0), Vector3(length, 0.09, width), col, 0.02)
	for z: float in [-1.0, 1.0]:
		k.box("metal", Vector3(0, top - 0.08, z * width * 0.42), Vector3(length * 1.02, 0.12, 0.08), col * 0.85, 0.02)
	for x: float in [-1.0, 1.0]:
		k.box("metal", Vector3(x * length * 0.3, top + 0.12, 0), Vector3(length * 0.09, 0.3, width * 0.86), col, 0.03)
		for z: float in [-1.0, 1.0]:
			var c: Vector3 = Vector3(x * length * 0.36, wheel, z * width * 0.55)
			k.lathe("plain", c, PackedVector2Array([Vector2(wheel * 0.5, wheel * 0.36), Vector2(wheel * 0.9, wheel * 0.36), Vector2(wheel, wheel * 0.2), Vector2(wheel, -wheel * 0.2), Vector2(wheel * 0.9, -wheel * 0.36), Vector2(wheel * 0.5, -wheel * 0.36)]), 22, Color(0.09, 0.09, 0.1), Vector3(PI / 2, 0, 0))
			k.cyl("metal", c, wheel * 0.55, wheel * 0.62, Color(0.62, 0.64, 0.66), Vector3(PI / 2, 0, 0), 18)
			k.cyl("metal", c, wheel * 0.18, wheel * 0.74, Color(0.4, 0.42, 0.44), Vector3(PI / 2, 0, 0), 10)


static func _rivets(k: MeshKit, x: float, r: float, n: int, s: float, col: Color) -> void:
	for i: int in n:
		var a: float = i * TAU / n
		k.sphere("metal", Vector3(x, sin(a) * r, cos(a) * r), s, col, 1.0, 6)


static func _small(k: MeshKit, cart: bool) -> void:
	if cart:
		_cart(k, 1.15, 0.62, 0.32, 0.14, STEEL)
		k.base = Transform3D(Basis(), Vector3(0.1, 0.78, 0))
	k.lathe("gloss", Vector3.ZERO, _body(0.4, 0.32, 0.38, 0.62), 36, GREEN, LAY)
	k.lathe("gloss", Vector3.ZERO, PackedVector2Array([Vector2(0.4, 0.35), Vector2(0.415, 0.34), Vector2(0.415, 0.3), Vector2(0.4, 0.29)]), 36, GREEN * 0.8, LAY)
	_fins(k, -0.92, 0.55, 0.36, 0.05, GREEN * 0.92, true)
	for x: float in [-0.17, 0.13]:
		k.box("metal", Vector3(x, 0.45, 0), Vector3(0.07, 0.16, 0.09), STEEL, 0.02)
	k.box("metal", Vector3(-0.02, 0.55, 0), Vector3(0.38, 0.07, 0.1), STEEL, 0.03)
	k.lathe("rad_tri", Vector3.ZERO, PackedVector2Array([Vector2(0.405, 0.24), Vector2(0.405, -0.3)]), 14, Color.WHITE, LAY, -0.68, 0.68, true)


static func _medium(k: MeshKit, cart: bool) -> void:
	if cart:
		_cart(k, 2.5, 1.15, 0.52, 0.27, YELLOW)
		k.base = Transform3D(Basis(), Vector3(0.1, 1.32, 0))
	k.lathe("gloss", Vector3.ZERO, _body(0.7, 0.72, 0.62, 0.85), 44, GREEN, LAY)
	for x: float in [-0.6, 0.62]:
		k.lathe("hazard", Vector3(x, 0, 0), PackedVector2Array([Vector2(0.7, 0.14), Vector2(0.725, 0.12), Vector2(0.725, -0.12), Vector2(0.7, -0.14)]), 44, Color.WHITE, LAY)
	k.cyl("metal", Vector3(1.3, 0, 0), 0.32, 0.16, STEEL * 0.7, LAY, 28)
	k.lathe("gloss", Vector3(1.38, 0, 0), PackedVector2Array([Vector2(0, 0.24), Vector2(0.17, 0.23), Vector2(0.23, 0.17), Vector2(0.23, 0)]), 28, RED, LAY)
	_fins(k, -1.45, 0.98, 0.62, 0.07, GREEN * 0.85, false)
	for i: int in 4:
		var a: float = i * PI / 2 + PI / 4
		k.box("metal", Vector3(-1.62, sin(a) * 0.92, cos(a) * 0.92), Vector3(0.42, 0.34, 0.34), GREEN * 0.8, 0.03, Vector3(-a, 0, 0))
	k.lathe("rad_round", Vector3.ZERO, PackedVector2Array([Vector2(0.706, 0.36), Vector2(0.706, -0.36)]), 16, Color.WHITE, LAY, -0.52, 0.52, true)


static func _big(k: MeshKit, cart: bool) -> void:
	if cart:
		_cart(k, 3.7, 1.9, 0.72, 0.36, STEEL)
		k.base = Transform3D(Basis(), Vector3(0, 2.12, 0))
	k.lathe("metal", Vector3.ZERO, _body(1.22, 1.05, 0.72, 1.0), 56, STEEL, LAY)
	for x: float in [-0.78, 0.62]:
		k.lathe("gloss", Vector3(x, 0, 0), PackedVector2Array([Vector2(1.22, 0.12), Vector2(1.26, 0.1), Vector2(1.26, -0.1), Vector2(1.22, -0.12)]), 56, RED, LAY)
		_rivets(k, x - 0.24, 1.22, 22, 0.035, STEEL * 1.15)
		_rivets(k, x + 0.24, 1.22, 22, 0.035, STEEL * 1.15)
	k.cyl("metal", Vector3(1.62, 0, 0), 0.72, 0.16, STEEL * 0.92, LAY, 36, 0.68)
	k.cyl("metal", Vector3(1.75, 0, 0), 0.2, 0.18, STEEL * 0.75, LAY, 6)
	_rivets(k, 1.7, 0.55, 10, 0.045, STEEL * 1.2)
	_fins(k, -1.95, 1.55, 0.85, 0.12, STEEL * 0.95, true)
	# Parlayan sarı halka: gövde yüzeyine dizilmiş kısa çubuklar
	for i: int in 36:
		var f: float = i / 36.0 * TAU
		var a: float = sin(f) * 0.42
		k.box("emit", Vector3(-0.08 + cos(f) * 0.36, -sin(a) * 1.235, cos(a) * 1.235), Vector3(0.1, 0.1, 0.05), Color(1, 0.86, 0.1), 0.02, Vector3(a, 0, 0) + Vector3(0, 0, -f))
