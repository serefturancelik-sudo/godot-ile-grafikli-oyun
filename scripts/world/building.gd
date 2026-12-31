class_name Building
extends Node3D
## Kat kat örülen bina. İki hâli vardır: sağlam ve yıkık. Bomba isabet edince yıkık hâline geçer.

const FLOOR_H: float = 3.2

var size: Vector2 = Vector2(14, 10)
var floors: int = 3
var style: String = "plaster"
var tint: Color = Color.WHITE
var ruin: float = 0.0
var seed_value: int = 1
var _mesh: MeshInstance3D


func setup(p_size: Vector2, p_floors: int, p_style: String, p_tint: Color, p_ruin: float, p_seed: int) -> Building:
	size = p_size
	floors = p_floors
	style = p_style
	tint = p_tint
	seed_value = p_seed
	_mesh = MeshInstance3D.new()
	add_child(_mesh)
	set_ruin(p_ruin)
	return self


func height() -> float:
	return floors * FLOOR_H


## 0 sağlam, 1 yerle bir.
func set_ruin(amount: float) -> void:
	ruin = amount
	_mesh.mesh = _build()


func _build() -> ArrayMesh:
	var k: MeshKit = MeshKit.new()
	k.ground_ao = true
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	var sides: Array = [[size.x, size.y / 2, 0.0], [size.y, size.x / 2, PI / 2], [size.x, size.y / 2, PI], [size.y, size.x / 2, -PI / 2]]
	for s: Array in sides:
		k.base = Transform3D(Basis(Vector3.UP, s[2]), Vector3.ZERO) * Transform3D(Basis(), Vector3(0, 0, float(s[1])))
		if ruin > 0.0:
			_ruined_wall(k, s[0], rng)
		else:
			_wall(k, s[0], rng)
	k.base = Transform3D.IDENTITY
	if ruin > 0.0:
		_ruined_inside(k, rng)
	else:
		k.box("concrete", Vector3(0, height() + 0.05, 0), Vector3(size.x + 0.5, 0.3, size.y + 0.5), tint * 0.85, 0.04)
		for z: float in [-1.0, 1.0]:
			k.box(style, Vector3(0, height() + 0.5, z * (size.y / 2 - 0.05)), Vector3(size.x + 0.1, 0.8, 0.25), tint, 0.03)
		for x: float in [-1.0, 1.0]:
			k.box(style, Vector3(x * (size.x / 2 - 0.05), height() + 0.5, 0), Vector3(0.25, 0.8, size.y), tint, 0.03)
		for i: int in 3:
			k.box("metal", Vector3(rng.randf_range(-0.3, 0.3) * size.x, height() + 0.7, rng.randf_range(-0.3, 0.3) * size.y), Vector3(1.4, 1.0, 1.1), Color(0.6, 0.61, 0.62), 0.04)
	return k.commit()


func _wall(k: MeshKit, length: float, rng: RandomNumberGenerator) -> void:
	var bays: int = maxi(1, int(length / 3.0))
	var bw: float = length / bays
	for f: int in floors:
		var y: float = f * FLOOR_H
		k.box(style, Vector3(0, y + 0.45, -0.15), Vector3(length, 0.9, 0.3), tint)
		k.box(style, Vector3(0, y + 2.78, -0.15), Vector3(length, 0.84, 0.3), tint)
		k.box("concrete", Vector3(0, y + FLOOR_H - 0.08, 0.03), Vector3(length + 0.16, 0.2, 0.22), tint * 0.82, 0.03)
		for b: int in bays + 1:
			var edge: bool = b == 0 or b == bays
			var pw: float = (bw - 1.5) * (0.5 if edge else 1.0)
			var px: float = -length / 2 + b * bw + (pw / 2 if b == 0 else (-pw / 2 if b == bays else 0.0))
			k.box(style, Vector3(px, y + 1.63, -0.15), Vector3(pw, 1.5, 0.3), tint)
		for b: int in bays:
			var x: float = -length / 2 + (b + 0.5) * bw
			if f == 0 and b == bays / 2:
				k.box("wood", Vector3(x, 1.15, -0.02), Vector3(1.3, 2.3, 0.12), Color(0.5, 0.42, 0.36), 0.02)
				k.box("concrete", Vector3(x, 2.45, 0.2), Vector3(1.9, 0.14, 0.7), tint * 0.75, 0.03)
				continue
			_window(k, x, y, rng)


func _window(k: MeshKit, x: float, y: float, rng: RandomNumberGenerator) -> void:
	var lit: float = rng.randf_range(0.12, 0.3)
	k.box("glass", Vector3(x, y + 1.63, -0.2), Vector3(1.5, 1.5, 0.05), Color(lit * 0.75, lit * 0.95, lit * 1.1))
	k.box("concrete", Vector3(x, y + 0.88, 0.05), Vector3(1.75, 0.11, 0.24), tint * 0.88, 0.02)
	for q: float in [-0.72, 0.0, 0.72]:
		k.box("plain", Vector3(x + q, y + 1.63, -0.15), Vector3(0.07, 1.5, 0.08), Color(0.32, 0.29, 0.26))
	k.box("plain", Vector3(x, y + 1.8, -0.15), Vector3(1.5, 0.07, 0.08), Color(0.32, 0.29, 0.26))


func _ruined_wall(k: MeshKit, length: float, rng: RandomNumberGenerator) -> void:
	var bays: int = maxi(1, int(length / 3.0))
	var bw: float = length / bays
	var top: float = floors * (1.0 - ruin * 0.75)
	var burnt: Color = tint * 0.82
	for b: int in bays:
		var x: float = -length / 2 + (b + 0.5) * bw
		var h: float = clampf(top + rng.randf_range(-1.1, 1.0) + (0.5 if b == 0 or b == bays - 1 else 0.0), 0.35, floors)
		for f: int in floors:
			var y: float = f * FLOOR_H
			if f + 1 <= h + 0.15:
				k.box(style, Vector3(x, y + 0.45, -0.15), Vector3(bw, 0.9, 0.3), burnt)
				k.box(style, Vector3(x, y + 2.78, -0.15), Vector3(bw, 0.84, 0.3), burnt)
				k.box("concrete", Vector3(x, y + FLOOR_H - 0.08, 0.03), Vector3(bw, 0.2, 0.22), burnt * 0.82, 0.03)
				for s: float in [-1.0, 1.0]:
					k.box(style, Vector3(x + s * (bw + 1.5) / 4, y + 1.63, -0.15), Vector3((bw - 1.5) / 2, 1.5, 0.3), burnt)
				k.box("concrete", Vector3(x, y + 0.88, 0.05), Vector3(1.75, 0.11, 0.24), burnt * 0.88, 0.02)
				# pencere üstündeki yanık izi
				k.box("plain", Vector3(x, y + 2.6, 0.006), Vector3(1.4, 0.5, 0.02), Color(0.14, 0.12, 0.11))
			elif float(f) < h:
				# kırık üst kenar: basamaklı tuğla kümeleri
				var n: int = 6
				for i: int in n:
					var bh: float = (h - f) * FLOOR_H * rng.randf_range(0.35, 1.0)
					k.box("brick" if rng.randf() < 0.3 else style, Vector3(x + (i - (n - 1) / 2.0) * bw / n, y + bh / 2, -0.15), Vector3(bw / n, bh, 0.3), burnt)
	for i: int in int(length * 1.3):
		_rubble(k, Vector3(rng.randf_range(-0.5, 0.5) * length, 0, absf(rng.randfn(0.0, 0.8)) - 0.2), rng)


func _rubble(k: MeshKit, p: Vector3, rng: RandomNumberGenerator) -> void:
	var s: float = rng.randf_range(0.15, 0.65)
	k.box("brick" if rng.randf() < 0.3 else "concrete", p + Vector3(0, s * 0.25, 0), Vector3(s, s * rng.randf_range(0.4, 0.8), s * rng.randf_range(0.6, 1.3)), tint * rng.randf_range(0.55, 0.9), 0.03, Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5)))


func _ruined_inside(k: MeshKit, rng: RandomNumberGenerator) -> void:
	for f: int in range(1, floors):
		if f < floors * (1.0 - ruin * 0.6):
			var cut: float = rng.randf_range(0.45, 0.8)
			k.box("concrete", Vector3(-size.x * (1.0 - cut) / 2, f * FLOOR_H - 0.1, 0), Vector3(size.x * cut - 0.6, 0.22, size.y - 0.6), tint * 0.5)
			for i: int in 5:
				k.pipe("metal", Vector3(size.x * (cut - 0.5) - 0.3, f * FLOOR_H - 0.1, (i - 2) * size.y * 0.17), Vector3(size.x * (cut - 0.5) + rng.randf_range(0.3, 1.1), f * FLOOR_H - rng.randf_range(0.0, 0.7), (i - 2) * size.y * 0.17), 0.03, Color(0.35, 0.2, 0.14))
	k.box("dirt", Vector3(0, 0.1, 0), Vector3(size.x - 0.5, 0.2, size.y - 0.5), Color(0.35, 0.33, 0.31))
	for i: int in 26:
		_rubble(k, Vector3(rng.randf_range(-0.42, 0.42) * size.x, 0.15, rng.randf_range(-0.42, 0.42) * size.y), rng)
	k.box("concrete", Vector3(size.x * 0.12, 1.0, 0), Vector3(size.x * 0.5, 0.22, size.y * 0.5), tint * 0.55, 0.02, Vector3(0.1, 0.2, 0.38))
