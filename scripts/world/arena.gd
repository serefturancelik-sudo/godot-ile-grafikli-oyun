class_name Arena
extends Node3D
## Savaş alanı: iki üs, yıkık kasaba, sığınaklar ve silo.
## Haritanın yarısı tarif edilir, diğer yarısı 180 derece döndürülür; iki takım da eşit şartta oynar.

const HALF_X: float = 58.0
const HALF_Z: float = 78.0

## Patlamayla kırılabilen eşya.
class Prop:
	var kind: String
	var node: MeshInstance3D
	var shape: CollisionShape3D
	var rect: Rect2
	var broken: bool = false

const SOLID: Dictionary = {  # tür -> genişlik, yükseklik, derinlik
	"barrier": Vector3(3.0, 1.1, 0.7), "sandbags": Vector3(4.0, 1.25, 0.9), "truck": Vector3(2.5, 3.0, 7.2), "humvee": Vector3(2.4, 2.2, 4.8),
	"crates": Vector3(2.6, 1.4, 1.0), "tower": Vector3(3.6, 7.0, 3.6), "pole": Vector3(0.4, 6.0, 0.4), "table": Vector3(2.6, 1.0, 1.0),
	"bombcart": Vector3(1.8, 0.9, 0.9), "tank": Vector3(3.4, 2.2, 5.9),
}

var nav: NavGrid = NavGrid.new(int(HALF_X), int(HALF_Z))
var props: Array[Prop] = []
var buildings: Array[Building] = []
var bunkers: Array[Bunker] = []
var silo: Silo
var mood: Mood
var ruined_world: bool = false
## Mini haritanın çizdiği dikdörtgenler: [Rect2, renk]
var map_rects: Array = []
var _body: StaticBody3D
var _ground_mat: ShaderMaterial
var _grass_mat: ShaderMaterial
var _grass: MultiMeshInstance3D
var _trees: Array[MultiMeshInstance3D] = []


func _ready() -> void:
	mood = Mood.new()
	add_child(mood)
	mood.setup("day", Vector3(-40, 38, 0))
	_body = StaticBody3D.new()
	add_child(_body)
	_make_ground()
	_make_roads()
	for side: int in 2:
		_make_half(side)
	_make_center()
	_make_border()
	_make_surroundings()
	_make_grass()


func _solid(center: Vector3, size: Vector3, yaw: float = 0.0, block: bool = true) -> CollisionShape3D:
	var cs: CollisionShape3D = CollisionShape3D.new()
	var b: BoxShape3D = BoxShape3D.new()
	b.size = size
	cs.shape = b
	cs.position = center
	cs.rotation.y = yaw
	_body.add_child(cs)
	if block:
		nav.block(_rect(center, size, yaw))
	return cs


func _rect(center: Vector3, size: Vector3, yaw: float) -> Rect2:
	var ex: float = absf(cos(yaw)) * size.x + absf(sin(yaw)) * size.z
	var ez: float = absf(sin(yaw)) * size.x + absf(cos(yaw)) * size.z
	return Rect2(center.x - ex / 2, center.z - ez / 2, ex, ez)


func _prop(kind: String, x: float, z: float, yaw: float, side: int) -> void:
	var s: float = 1.0 if side == 0 else -1.0
	var p: Prop = Prop.new()
	p.kind = kind
	var a: float = yaw + (PI if side == 1 else 0.0)
	var pos: Vector3 = Vector3(x * s, 0, z * s)
	p.node = Props.place(self, kind, pos, a)
	var size: Vector3 = SOLID[kind]
	p.shape = _solid(pos + Vector3.UP * size.y / 2, size, a)
	p.rect = _rect(pos, size, a)
	props.append(p)


func _building(x: float, z: float, size: Vector2, floors: int, style: String, tint: Color, ruin: float, side: int) -> void:
	var s: float = 1.0 if side == 0 else -1.0
	var b: Building = Building.new().setup(size, floors, style, tint, ruin, int(x * 7 + z * 13) + side * 5)
	b.position = Vector3(x * s, 0, z * s)
	b.rotation.y = PI if side == 0 else 0.0
	add_child(b)
	buildings.append(b)
	var h: float = floors * Building.FLOOR_H * (1.0 - ruin * 0.6)
	_solid(b.position + Vector3.UP * h / 2, Vector3(size.x, h, size.y))
	map_rects.append([Rect2(b.position.x - size.x / 2, b.position.z - size.y / 2, size.x, size.y), Color(0.72, 0.72, 0.7)])


func _make_half(side: int) -> void:
	var s: float = 1.0 if side == 0 else -1.0
	var beige: Color = Color(0.86, 0.80, 0.68)
	var grey: Color = Color(0.76, 0.75, 0.72)
	_building(-19, 18, Vector2(18, 12), 3, "plaster", beige, 0.55, side)
	_building(19, 19, Vector2(15, 13), 4, "concrete", grey, 0.0 if side else 0.4, side)
	_building(-45, 17, Vector2(15, 14), 2, "brick", Color(0.95, 0.9, 0.86), 0.0, side)
	_building(44, 16, Vector2(16, 12), 3, "plaster", Color(0.8, 0.74, 0.66), 0.7, side)
	_building(-24, 38, Vector2(13, 9), 2, "concrete", grey, 0.0, side)
	_building(42, 38, Vector2(14, 10), 2, "brick", Color(0.95, 0.88, 0.82), 0.5, side)
	_hangar(Vector3(31 * s, 0, 62 * s), side)
	var bunker: Bunker = Bunker.new()
	bunker.position = Vector3(-31 * s, 0, 63 * s)
	bunker.rotation.y = 0.0 if side == 0 else PI
	add_child(bunker)
	bunkers.append(bunker)
	for r: Array in [[-5.0, -5.6, 5.0, 0.8], [5.0, -5.6, 5.0, 0.8], [-7.15, 0.0, 0.7, 12.0], [7.15, 0.0, 0.7, 12.0], [0.0, 5.65, 15.0, 0.7]]:
		_solid(bunker.position + Vector3(float(r[0]) * s, 2.3, float(r[1]) * s), Vector3(r[2], 4.6, r[3]))
	map_rects.append([Rect2(bunker.position.x - 7.5, bunker.position.z - 6, 15, 12), Color(0.95, 0.8, 0.25)])
	for p: Array in [
		["barrier", -3.0, 9.5, 0.12], ["barrier", 3.4, 24.0, -0.08], ["barrier", -3.2, 40.0, 0.0], ["barrier", 3.2, 52.0, 0.0], ["barrier", -3.4, 53.0, 0.05],
		["sandbags", 10.0, 9.0, 0.0], ["sandbags", -8.0, 27.5, 0.0], ["sandbags", 9.5, 30.0, 0.0], ["sandbags", -31.0, 9.0, 0.0], ["sandbags", 31.5, 10.0, 0.0],
		["sandbags", -9.0, 48.0, 0.0], ["sandbags", 12.0, 47.0, 0.0], ["sandbags", 28.0, 30.0, 0.0], ["sandbags", -42.0, 32.0, 0.0],
		["truck", 9.5, 38.5, 0.0], ["truck", 44.0, 56.0, 0.0], ["truck", -53.0, 43.0, 0.0], ["humvee", -8.6, 36.0, 0.06], ["humvee", 14.5, 53.0, PI / 2], ["tank", 27.0, 45.0, 0.0],
		["crates", -14.0, 29.0, 0.0], ["crates", 30.0, 22.0, PI / 2], ["crates", -32.0, 24.0, 0.0], ["crates", -12.0, 58.0, 0.0], ["crates", 11.0, 66.0, PI / 2],
		["tower", 51.0, 47.0, 0.0], ["tower", -52.0, 55.0, 0.0], ["pole", 7.6, 14.0, 0.0], ["pole", 7.6, 36.0, 0.0], ["pole", 7.6, 58.0, 0.0],
	]:
		_prop(p[0], p[1], p[2], p[3], side)


func _hangar(pos: Vector3, side: int) -> void:
	var s: float = 1.0 if side == 0 else -1.0
	var k: MeshKit = MeshKit.new()
	k.ground_ao = true
	var wall: Color = Color(0.80, 0.75, 0.62)
	k.box("concrete", Vector3(0, 0.03, 0), Vector3(22, 0.08, 15), Color(0.7, 0.68, 0.65))
	for x: float in [-1.0, 1.0]:
		k.box("metal", Vector3(x * 10.8, 2.6, 0), Vector3(0.4, 5.2, 14), wall, 0.03)
		k.box("concrete", Vector3(x * 10.75, 0.5, 0), Vector3(0.6, 1.0, 14.1), Color(0.6, 0.6, 0.6), 0.04)
	k.box("metal", Vector3(0, 2.6, 6.8), Vector3(22, 5.2, 0.4), wall, 0.03)
	for i: int in 28:
		k.box("metal", Vector3(-10.4 + i * 0.77, 4.6, -6.95), Vector3(0.12, 1.3, 0.1), wall * 0.85)
	k.box("metal", Vector3(0, 4.6, -6.8), Vector3(22, 1.3, 0.3), wall, 0.03)
	k.box("metal", Vector3(0, 2.0, -6.8), Vector3(0.9, 4.0, 0.5), wall * 0.9, 0.04)
	for x: float in [-5.5, 5.5]:
		k.cyl("metal", Vector3(x, 4.15, -6.75), 0.32, 9.6, Color(0.45, 0.45, 0.46), Vector3(0, 0, PI / 2), 14)
		k.box("emit", Vector3(x, 5.0, 0), Vector3(3.2, 0.08, 0.3), Color(0.95, 0.93, 0.8))
	for i: int in 5:
		var z: float = -6 + i * 3.0
		k.box("metal", Vector3(0, 5.25, z), Vector3(21.5, 0.12, 0.14), Color(0.3, 0.29, 0.28))
		for j: int in 14:
			k.pipe("metal", Vector3(-10.5 + j * 1.5, 5.25, z), Vector3(-9.75 + j * 1.5, 5.75, z), 0.04, Color(0.3, 0.29, 0.28))
	# Kemerli çatı
	for i: int in 15:
		var a: float = lerpf(-0.95, 0.95, i / 14.0)
		k.box("metal", Vector3(sin(a) * 13.6, cos(a) * 13.6 - 2.65, 0), Vector3(1.95, 0.16, 15), Color(0.66, 0.66, 0.6) * (1.0 if i % 2 else 0.9), 0.0, Vector3(0, 0, -a))
	for z: float in [-6.9, 6.9]:
		for i: int in 13:
			var a2: float = lerpf(-0.85, 0.85, i / 12.0)
			var top: float = cos(a2) * 13.6 - 2.7
			k.box("metal", Vector3(sin(a2) * 13.6, (5.2 + top) / 2, z), Vector3(1.9, maxf(0.1, top - 5.2), 0.2), wall * 0.95)
	var m: MeshInstance3D = k.node()
	m.position = pos
	m.rotation.y = PI if side == 1 else 0.0
	add_child(m)
	var lbl: Label3D = Label3D.new()
	lbl.text = "MAVİ ÜS - CEPHANELİK" if side == 0 else "KIRMIZI ÜS - CEPHANELİK"
	lbl.font_size = 110
	lbl.pixel_size = 0.007
	lbl.modulate = Color(0.4, 0.7, 1.0) if side == 0 else Color(1.0, 0.4, 0.35)
	lbl.outline_modulate = Color(0.08, 0.08, 0.1)
	lbl.position = pos + Vector3(0, 6.6, -7.15 * s)
	lbl.rotation.y = PI if side == 0 else 0.0
	add_child(lbl)
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.position = pos + Vector3(0, 4.4, 0)
	lamp.omni_range = 15.0
	lamp.light_energy = 1.2
	lamp.light_color = Color(1, 0.95, 0.85)
	add_child(lamp)
	for w: Array in [[-10.8, 0.0, 0.5, 14.0], [10.8, 0.0, 0.5, 14.0], [0.0, 6.8, 22.0, 0.5], [0.0, -6.8, 0.9, 0.6]]:
		_solid(pos + Vector3(float(w[0]) * s, 3, float(w[1]) * s), Vector3(w[2], 6, w[3]))
	var lx: float = pos.x * s
	var lz: float = pos.z * s
	for p: Array in [["table", -8.4, 1.0, PI / 2], ["table", 8.4, 0.0, PI / 2], ["bombcart", -3.0, 2.2, 0.3], ["bombcart", 3.6, 3.0, -0.2], ["table", 0.0, 5.4, 0.0], ["crates", 7.6, 5.2, 0.0], ["crates", -7.6, 5.4, 0.0]]:
		_prop(p[0], lx + float(p[1]), lz + float(p[2]), p[3], side)
	map_rects.append([Rect2(pos.x - 11, pos.z - 7, 22, 14), Color(0.35, 0.6, 1.0) if side == 0 else Color(1.0, 0.42, 0.36)])


func _make_center() -> void:
	var nest: Prop = Prop.new()
	nest.kind = "nest"
	nest.node = Props.place(self, "nest", Vector3.ZERO, PI / 2)
	nest.rect = Rect2(-2.9, -2.9, 5.8, 5.8)
	nest.shape = _solid(Vector3(0, 0.6, 0), Vector3(5.4, 1.2, 5.4))
	props.append(nest)
	for p: Array in [[Vector3(-18, 3.0, 20), 1.6], [Vector3(20, 3.0, -17), 1.6], [Vector3(47, 0.5, 4.5), 1.2], [Vector3(-49, 0.5, -4.5), 1.2], [Vector3(-46, 3, -17), 1.4]]:
		Fx.fire(self, p[0], p[1])


func _make_ground() -> void:
	_ground_mat = ShaderMaterial.new()
	_ground_mat.shader = load("res://shaders/ground.gdshader")
	for t: String in ["grass", "dirt"]:
		_ground_mat.set_shader_parameter(t + "_tex", Mats.tex(t))
		_ground_mat.set_shader_parameter(t + "_n", Mats.tex(t + "_n"))
	_ground_mat.set_shader_parameter("noise_tex", Mats.tex("noise"))
	# Oyun alanı düz, çevresi tepelik
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.frequency = 0.011
	var n: int = 72
	var step: float = 9.0
	for z: int in n + 1:
		for x: int in n + 1:
			var p: Vector2 = Vector2(x - n / 2.0, z - n / 2.0) * step
			var d: float = maxf(maxf(absf(p.x) - 112.0, absf(p.y) - 100.0), 0.0)
			var rise: float = smoothstep(0.0, 170.0, d)
			var h: float = rise * (18.0 + 34.0 * (noise.get_noise_2dv(p) + 0.35))
			st.set_uv(p)
			st.set_color(Color.WHITE)
			st.add_vertex(Vector3(p.x, h, p.y))
	for z: int in n:
		for x: int in n:
			var i: int = z * (n + 1) + x
			for q: int in [i, i + 1, i + n + 1, i + 1, i + n + 2, i + n + 1]:
				st.add_index(q)
	st.generate_normals()
	st.generate_tangents()
	var m: MeshInstance3D = MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = _ground_mat
	add_child(m)
	var floor_shape: CollisionShape3D = CollisionShape3D.new()
	floor_shape.shape = WorldBoundaryShape3D.new()
	_body.add_child(floor_shape)


func _make_roads() -> void:
	var k: MeshKit = MeshKit.new()
	var a: Color = Color(0.92, 0.9, 0.88)
	k.box("asphalt", Vector3(0, -0.07, 0), Vector3(11, 0.2, 164), a)
	k.box("asphalt", Vector3(0, -0.075, 0), Vector3(190, 0.2, 11), a)
	for z: float in [-54.0, 54.0]:
		k.box("asphalt", Vector3(0, -0.08, z), Vector3(108, 0.2, 9), a)
	for i: int in 26:
		var z2: float = -75 + i * 6.0
		if absf(z2) > 7.0 and absf(absf(z2) - 54.0) > 5.0:
			k.box("plaster", Vector3(0, 0.0, z2), Vector3(0.2, 0.08, 2.8), Color(0.9, 0.9, 0.86))
	for i: int in 30:
		var x: float = -87 + i * 6.0
		if absf(x) > 7.0:
			k.box("plaster", Vector3(x, 0.0, 0), Vector3(2.8, 0.08, 0.2), Color(0.9, 0.9, 0.86))
	for s: float in [-1.0, 1.0]:
		for t: float in [-1.0, 1.0]:
			k.box("concrete", Vector3(s * 6.4, 0.03, t * 27.5), Vector3(1.6, 0.14, 43), Color(0.78, 0.77, 0.74), 0.03)
			k.box("concrete", Vector3(s * 32, 0.03, t * 6.4), Vector3(50, 0.14, 1.6), Color(0.78, 0.77, 0.74), 0.03)
	# Yola saçılmış moloz
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 11
	for i: int in 170:
		var sz: float = rng.randf_range(0.08, 0.32)
		k.box("concrete" if i % 3 else "brick", Vector3(rng.randf_range(-50, 50), sz * 0.3, rng.randf_range(-46, 46)), Vector3(sz, sz * 0.7, sz * 1.3), Color(0.7, 0.67, 0.62), sz * 0.1, Vector3(rng.randf(), rng.randf() * 6.0, 0))
	add_child(k.node())
	map_rects.append([Rect2(-5.5, -78, 11, 156), Color(0.32, 0.33, 0.34)])
	map_rects.append([Rect2(-58, -5.5, 116, 11), Color(0.32, 0.33, 0.34)])


func _make_border() -> void:
	var k: MeshKit = MeshKit.new()
	var g: Color = Color(0.55, 0.57, 0.58)
	for s: float in [-1.0, 1.0]:
		_solid(Vector3(s * HALF_X, 4, 0), Vector3(1, 14, HALF_Z * 2), 0.0)
		_solid(Vector3(0, 4, s * HALF_Z), Vector3(HALF_X * 2, 14, 1), 0.0)
		for i: int in 40:
			k.box("metal", Vector3(s * HALF_X, 1.5, -HALF_Z + i * 4.0), Vector3(0.1, 3.0, 0.1), g)
		for i: int in 30:
			k.box("metal", Vector3(-HALF_X + i * 4.0, 1.5, s * HALF_Z), Vector3(0.1, 3.0, 0.1), g)
		for w: int in 7:
			k.box("metal", Vector3(s * HALF_X, 0.3 + w * 0.42, 0), Vector3(0.025, 0.025, HALF_Z * 2), g)
			k.box("metal", Vector3(0, 0.3 + w * 0.42, s * HALF_Z), Vector3(HALF_X * 2, 0.025, 0.025), g)
	add_child(k.node())


func _make_surroundings() -> void:
	silo = Silo.new()
	silo.position = Vector3(-86, 0, 0)
	add_child(silo)
	Props.place(self, "watertower", Vector3(82, 0, -48))
	Props.place(self, "radar", Vector3(74, 0, 46))
	Props.place(self, "radar", Vector3(-76, 0, -52))
	# Uzak şehir silueti
	var k: MeshKit = MeshKit.new()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4
	for i: int in 64:
		var a: float = rng.randf_range(-0.9, 0.9) + (0.0 if i % 2 else PI)
		var r: float = rng.randf_range(150, 215)
		var h: float = rng.randf_range(12, 46) if rng.randf() < 0.45 else rng.randf_range(7, 16)
		var w: float = rng.randf_range(9, 17)
		var c: Color = Color(0.62, 0.62, 0.63) * rng.randf_range(0.7, 1.1)
		var p: Vector3 = Vector3(cos(a) * r, h / 2 + 2.0, sin(a) * r)
		var yaw: float = rng.randf_range(-0.3, 0.3)
		k.box("concrete", p, Vector3(w, h, w * 0.8), c, 0.0, Vector3(0, yaw, 0))
		for f: int in int(h / 3.2):
			k.box("glass", Vector3(p.x, 3.4 + f * 3.2, p.z), Vector3(w + 0.1, 1.3, w * 0.8 + 0.1), Color(0.2, 0.25, 0.3), 0.0, Vector3(0, yaw, 0))
	add_child(k.node())
	_scatter("pine", 170, 3, true)
	_scatter("tree", 90, 8, true)
	for t: Array in [["tree", [Vector3(-34, 0, 30), Vector3(34, 0, 33), Vector3(-14, 0, 46), Vector3(20, 0, 34), Vector3(-52, 0, 33), Vector3(53, 0, 27), Vector3(15, 0, 60), Vector3(-15, 0, 66)]],
			["pine", [Vector3(-55, 0, 28), Vector3(-36, 0, 47), Vector3(54, 0, 66), Vector3(-55, 0, 70), Vector3(13, 0, 73), Vector3(-13, 0, 74), Vector3(55, 0, 32)]]]:
		var xfs: Array[Transform3D] = []
		for p: Vector3 in t[1]:
			for s: float in [-1.0, 1.0]:
				xfs.append(Transform3D(Basis(Vector3.UP, p.x), p * s))
				_solid(p * s + Vector3.UP * 1.5, Vector3(0.6, 3, 0.6))
		_multi(t[0], xfs)


func _scatter(kind: String, count: int, sd: int, _outside: bool) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = sd
	var xfs: Array[Transform3D] = []
	while xfs.size() < count:
		var p: Vector3 = Vector3(rng.randf_range(-135, 135), 0, rng.randf_range(-125, 125))
		if absf(p.x) < HALF_X + 4 and absf(p.z) < HALF_Z + 5:
			continue
		if absf(p.z) < 9 or p.distance_to(silo.position) < 27 or absf(p.x) > 112 or absf(p.z) > 100:
			continue
		xfs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.6)), p))
	_multi(kind, xfs)


func _multi(kind: String, xfs: Array[Transform3D]) -> void:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = Props.mesh(kind)
	mm.instance_count = xfs.size()
	for i: int in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mi.multimesh = mm
	add_child(mi)
	_trees.append(mi)


func _make_grass() -> void:
	var count: int = [500, 2200, 5200][int(GameData.settings["quality"])]
	_grass_mat = ShaderMaterial.new()
	_grass_mat.shader = load("res://shaders/grass.gdshader")
	_grass_mat.set_shader_parameter("tex", Mats.tex("tuft"))
	_grass = make_grass_patch(count, _grass_mat, func(rng: RandomNumberGenerator) -> Vector3:
		var p: Vector3 = Vector3(rng.randf_range(-70, 70), 0, rng.randf_range(-90, 90))
		var on_road: bool = absf(p.x) < 7.6 or absf(p.z) < 7.6 or absf(absf(p.z) - 54.0) < 5.0
		for r: Array in map_rects:  # bina ve sığınak içinde çim bitmesin
			if (r[0] as Rect2).grow(0.6).has_point(Vector2(p.x, p.z)):
				return Vector3.INF
		return Vector3.INF if on_road or (not nav.is_free(p) and absf(p.x) < HALF_X - 1 and absf(p.z) < HALF_Z - 1) else p)
	add_child(_grass)


## Çapraz iki yapraktan oluşan çim kümelerini MultiMesh ile tek çağrıda çizer.
static func make_grass_patch(count: int, mat: Material, sampler: Callable) -> MultiMeshInstance3D:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r: int in 3:
		var d: Vector3 = Vector3(cos(r * PI / 3), 0, sin(r * PI / 3)) * 0.5
		var v: Array[Vector3] = [-d + Vector3.UP * 0.8, d + Vector3.UP * 0.8, -d, d]
		for i: int in [0, 1, 2, 1, 3, 2]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(i % 2, i / 2))
			st.add_vertex(v[i])
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, mat)
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 21
	for i: int in count:
		var p: Vector3 = Vector3.INF
		while p == Vector3.INF:
			p = sampler.call(rng)
		var s: float = rng.randf_range(0.6, 1.35)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.6, 1.1), s)), p))
		var t: float = rng.randf_range(0.7, 1.1)
		mm.set_instance_color(i, Color(t, t * rng.randf_range(0.88, 1.0), t * 0.85))
	var mi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Herhangi bir sığınağın içinde mi?
func is_sheltered(p: Vector3) -> bool:
	for b: Bunker in bunkers:
		if b.contains(p):
			return true
	return false


func nearest_bunker(p: Vector3) -> Bunker:
	return bunkers[0] if p.distance_to(bunkers[0].position) < p.distance_to(bunkers[1].position) else bunkers[1]


## Takım doğuş noktaları (0 mavi, 1 kırmızı).
func spawn_point(team: int, index: int) -> Vector3:
	var s: float = 1.0 if team == 0 else -1.0
	return Vector3((index - 2.5) * 2.4 * s, 0.05, (68.0 + (index % 2) * 2.5) * s)


## Yarıçaptaki eşyaları kırar, binaları yıkar.
func destroy_in_radius(center: Vector3, radius: float) -> void:
	for p: Prop in props:
		if not p.broken and p.node.position.distance_to(center) < radius * 0.85:
			_break(p)
	for b: Building in buildings:
		var q: Vector3 = b.position - center
		var edge: float = Vector2(maxf(0, absf(q.x) - b.size.x / 2), maxf(0, absf(q.z) - b.size.y / 2)).length()
		if edge < radius * 0.6 and radius > 15.0 and b.ruin < 0.75:
			b.set_ruin(minf(0.9, b.ruin + 0.5))
			Fx.debris(self, b.position + Vector3.UP * 3, 24, 9.0, 0.7)


func _break(p: Prop) -> void:
	p.broken = true
	if p.kind in ["truck", "humvee", "tank", "tower"]:
		var burnt: StandardMaterial3D = StandardMaterial3D.new()
		burnt.albedo_color = Color(0.09, 0.08, 0.075)
		burnt.roughness = 0.9
		p.node.material_override = burnt
		p.node.rotate_object_local(Vector3.FORWARD, randf_range(-0.12, 0.12))
		Fx.fire(self, p.node.position + Vector3.UP * 1.2, 1.1, props.find(p) % 3 == 0)
		return
	p.node.visible = false
	p.shape.disabled = true
	nav.block(p.rect, false)
	Fx.debris(self, p.node.position + Vector3.UP * 0.5, 14, 6.0, 0.35)


## Büyük bomba sonrası: her şey kül.
func apocalypse() -> void:
	ruined_world = true
	mood.go("ash", 0.6)
	destroy_in_radius(Vector3.ZERO, 34.0)
	for b: Building in buildings:
		if b.ruin < 0.6:
			b.set_ruin(randf_range(0.6, 0.85))
	for t: MultiMeshInstance3D in _trees:
		t.multimesh.mesh = Props.mesh("deadtree")
	_ground_mat.set_shader_parameter("burn", 1.0)
	_grass_mat.set_shader_parameter("burn", 1.0)
	_grass.multimesh.visible_instance_count = _grass.multimesh.instance_count / 5
	Fx.scorch(self, Vector3.ZERO, 40.0)
	# Krater: kızgın kor ve kenarda yığılan toprak
	var k: MeshKit = MeshKit.new()
	k.lathe("dirt", Vector3.ZERO, PackedVector2Array([Vector2(3.0, 0.02), Vector2(6.5, 1.0), Vector2(8.2, 0.9), Vector2(13.0, 0.0)]), 26, Color(0.42, 0.36, 0.33))
	k.lathe("emit", Vector3(0, 0.05, 0), PackedVector2Array([Vector2(0, 0.0), Vector2(4.0, 0.0)]), 20, Color(0.75, 0.2, 0.03))
	for i: int in 40:
		var a: float = i * 2.4
		k.box("concrete", Vector3(sin(a) * (2.0 + i * 0.22), 0.3 + (i % 3) * 0.25, cos(a) * (2.0 + i * 0.22)), Vector3.ONE * (0.5 + (i % 4) * 0.25), Color(0.2, 0.17, 0.16), 0.05, Vector3(i, i * 2, i))
	add_child(k.node())
	nav.block(Rect2(-7, -7, 14, 14))
	var cs: CollisionShape3D = CollisionShape3D.new()
	var cyl: CylinderShape3D = CylinderShape3D.new()
	cyl.radius = 6.5
	cyl.height = 2.0
	cs.shape = cyl
	_body.add_child(cs)
	for i: int in 6:
		Fx.fire(self, Vector3(sin(i * 1.05) * 6.0, 0.7, cos(i * 1.05) * 6.0), 1.5, i % 2 == 0)
