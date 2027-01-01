class_name BoxWorld
extends Node3D
## Kutunun kare haritasını orijinal oyunun binaları, dokuları ve ışığıyla kurar.

const CELL: float = 3.2  ## Kutudaki bir karenin metre karşılığı
const N: int = BoxMaps.SIZE
const BUNKER_H: float = 3.5
## Haritaların iki cephesi; kutunun duvar resimleri de bunlardan çekildi (tests/esp32_resim.gd)
const FACES: Array = [
	[["brick", Color(0.95, 0.9, 0.86)], ["plaster", Color(0.86, 0.80, 0.68)]],
	[["plaster", Color(0.96, 0.78, 0.55)], ["plaster", Color(0.93, 0.74, 0.52)]],
	[["brick", Color(0.82, 0.8, 0.84)], ["concrete", Color(0.72, 0.77, 0.84)]]]

var map: int = 0
var door: float = 1.0  ## 1 açık, 0 kapalı
var crates: Array[MeshInstance3D] = []
var mood: Mood
var _cells: PackedByteArray = []
var _crate_cells: Array[Vector2i] = []
var _doors: Array[MeshInstance3D] = []
var _ground: ShaderMaterial


static func at(x: float, y: float, h: float = 0.0) -> Vector3:
	return Vector3((x - N / 2.0) * CELL, h, (y - N / 2.0) * CELL)


func setup(p_map: int) -> BoxWorld:
	map = p_map
	return self


func cell(x: int, y: int) -> String:
	if x < 0 or y < 0 or x >= N or y >= N:
		return "#"
	return char(_cells[y * N + x])


static func solid(c: String) -> bool:
	return c in ["#", "W", "C", "K", "B"]


func set_crates(bits: int) -> void:
	for i: int in _crate_cells.size():
		var on: bool = bits >> i & 1
		if crates[i].visible != on:
			crates[i].visible = on
			var c: Vector2i = _crate_cells[i]
			_cells[c.y * N + c.x] = 67 if on else 46  # C veya .
			if not on:
				Fx.debris(self, crates[i].position + Vector3.UP, 10, 6.0, 0.25)


func ash() -> void:
	mood.go("ash", 1.5)
	_ground.set_shader_parameter("burn", 1.0)


func _ready() -> void:
	var def: Dictionary = MapDef.ALL[map]
	_cells = "".join(PackedStringArray(BoxMaps.ALL[map])).to_ascii_buffer()
	mood = Mood.new()
	add_child(mood)
	mood.setup(def["mood"], def["sun"], 70.0)
	_make_ground(def)
	_make_roads()
	_make_buildings()
	_make_props()
	_make_bunkers()
	_make_trees(def)


func _make_ground(def: Dictionary) -> void:
	_ground = ShaderMaterial.new()
	_ground.shader = load("res://shaders/ground.gdshader")
	for t: String in ["grass", "dirt"]:
		_ground.set_shader_parameter(t + "_tex", Mats.tex(t))
		_ground.set_shader_parameter(t + "_n", Mats.tex(t + "_n"))
	_ground.set_shader_parameter("noise_tex", Mats.tex("noise"))
	var cover: Color = def["cover"]
	_ground.set_shader_parameter("grass_bias", def["grass_bias"])
	_ground.set_shader_parameter("cover_color", Vector3(cover.r, cover.g, cover.b))
	_ground.set_shader_parameter("cover_amount", cover.a)
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = Vector2(400, 400)
	pm.material = _ground
	var m: MeshInstance3D = MeshInstance3D.new()
	m.mesh = pm
	add_child(m)


## Haritanın ortasından geçen iki yol ve kesik çizgileri
func _make_roads() -> void:
	var k: MeshKit = MeshKit.new()
	var long: float = N * CELL + 120.0
	k.box("asphalt", Vector3(0, 0.01, 0), Vector3(CELL * 2, 0.04, long), Color(0.95, 0.94, 0.92))
	k.box("asphalt", Vector3(0, 0.012, 0), Vector3(long, 0.04, CELL * 2), Color(0.95, 0.94, 0.92))
	for i: int in range(-6, N + 6):
		var c: float = (i + 0.26 - N / 2.0) * CELL
		k.box("plain", Vector3(0, 0.02, c), Vector3(0.2, 0.04, CELL * 0.52), Color(0.9, 0.9, 0.88))
		k.box("plain", Vector3(c, 0.02, 0), Vector3(CELL * 0.52, 0.04, 0.2), Color(0.9, 0.9, 0.88))
	add_child(k.node())


static func _hash(v: int) -> int:
	v = ((v ^ 61) ^ (v >> 16)) * 9 & 0xFFFFFFFF
	v ^= v >> 4
	v = v * 0x27d4eb2d & 0xFFFFFFFF
	return v ^ (v >> 15)


## Yan yana bina kareleri tek binadır, hepsi en küçük numarayı alır. Boy ve cephe o numaradan çıkar:
## kutudaki hd_load ile aynı hesap, böylece iki ekranda aynı binalar görünür.
func _building_ids() -> PackedInt32Array:
	var id: PackedInt32Array = []
	id.resize(N * N)
	for i: int in N * N:
		var x: int = i % N
		var y: int = i / N
		if x > 0 and y > 0 and x < N - 1 and y < N - 1 and cell(x, y) in ["#", "W"]:
			id[i] = i
	for turn: int in 12:
		for i: int in range(N, N * (N - 1)):
			if id[i]:
				for n: int in [i - 1, i + 1, i - N, i + N]:
					if id[n] and id[n] < id[i]:
						id[i] = id[n]
	return id


## Dolu kareleri en büyük dikdörtgenlere toplar; ortası boş binaların içi de dolu sayılır.
func _make_buildings() -> void:
	var ids: PackedInt32Array = _building_ids()
	var open: Dictionary = {}
	var stack: Array[Vector2i] = [Vector2i(1, 1)]
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		if open.has(c) or cell(c.x, c.y) in ["#", "W", "B"]:
			continue
		open[c] = true
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			stack.append(c + d)
	var full: Callable = func(x: int, y: int) -> bool:
		return x > 0 and y > 0 and x < N - 1 and y < N - 1 and not open.has(Vector2i(x, y)) and not cell(x, y) in ["B", "b", "K", "C", "D"]
	var used: Dictionary = {}
	var n: int = 0
	for y: int in N:
		for x: int in N:
			if used.has(Vector2i(x, y)) or not full.call(x, y):
				continue
			var w: int = 1
			while full.call(x + w, y) and not used.has(Vector2i(x + w, y)):
				w += 1
			var h: int = 1
			while range(x, x + w).all(func(i: int) -> bool: return full.call(i, y + h) and not used.has(Vector2i(i, y + h))):
				h += 1
			for j: int in h:
				for i: int in w:
					used[Vector2i(x + i, y + j)] = true
			var v: int = _hash(ids[y * N + x] + 7)
			var face: Array = FACES[map][v >> 4 & 1]
			var ruined: bool = map == 0 and (v >> 8) % 3 == 0
			var floors: int = 1 + v % (2 if map == 1 else 3)
			var b: Building = Building.new().setup(Vector2(w, h) * CELL, maxi(2, floors) if ruined else floors, face[0], face[1], 0.35 if ruined else 0.0, 40 + n)
			b.position = at(x + w / 2.0, y + h / 2.0)
			add_child(b)
			n += 1
	for i: int in N:  # haritanın çevresi kum torbası
		for e: Array in [[i, 0, 0.0], [i, N - 1, 0.0], [0, i, PI / 2], [N - 1, i, PI / 2]]:
			for side: float in [-0.44, 0.44]:
				var spot: Vector2 = Vector2(e[0] + 0.5, e[1] + 0.5) + Vector2(0, side).rotated(-float(e[2]))
				var m: MeshInstance3D = Props.place(self, "sandbags", at(spot.x, spot.y), e[2])
				var box: AABB = m.mesh.get_aabb()
				m.scale = Vector3(CELL * 1.02 / box.size.x, 1.15 / box.size.y, 1.0)


func _make_props() -> void:
	var k: MeshKit = MeshKit.new()
	k.ground_ao = true
	var cols: Array[Color] = [Color(0.78, 0.24, 0.18), Color(0.18, 0.42, 0.72), Color(0.86, 0.56, 0.16)]
	for y: int in N:
		for x: int in N:
			match cell(x, y):
				"C":
					var m: MeshInstance3D = Props.place(self, "crates", at(x + 0.5, y + 0.5), (x + y) % 4 * PI / 2)
					var box: AABB = m.mesh.get_aabb()
					var big: float = maxf(box.size.x, box.size.z)
					m.scale = Vector3(CELL * 0.92 / big, 2.0 / box.size.y, CELL * 0.92 / big)
					crates.append(m)
					_crate_cells.append(Vector2i(x, y))
				"K":
					var c: Color = cols[(x / 5 + y / 4) % 3]
					var p: Vector3 = at(x + 0.5, y + 0.5, 1.32)
					k.box("metal", p, Vector3(CELL, 2.64, CELL), c)
					for i: int in 6:
						for s: float in [-1.0, 1.0]:
							var o: float = (i - 2.5) * CELL / 6
							k.box("metal", p + Vector3(o, 0, s * CELL / 2), Vector3(0.16, 2.5, 0.1), c * 0.86)
							k.box("metal", p + Vector3(s * CELL / 2, 0, o), Vector3(0.1, 2.5, 0.16), c * 0.86)
	add_child(k.node())


func _make_bunkers() -> void:
	var c: Color = Color(0.72, 0.71, 0.68)
	var k: MeshKit = MeshKit.new()
	k.ground_ao = true
	for y: int in N:
		for x: int in N:
			var v: String = cell(x, y)
			if not v in ["B", "b", "D"]:
				continue
			k.box("concrete", at(x + 0.5, y + 0.5, BUNKER_H + 0.2), Vector3(CELL, 0.4, CELL), c * 0.9)
			if v == "B":
				k.box("concrete", at(x + 0.5, y + 0.5, BUNKER_H / 2), Vector3(CELL, BUNKER_H, CELL), c)
				k.box("hazard", at(x + 0.5, y + 0.5, 2.9), Vector3(CELL + 0.06, 0.34, CELL + 0.06), Color.WHITE)
				continue
			k.box("concrete", at(x + 0.5, y + 0.5, 0.03), Vector3(CELL, 0.06, CELL), c * 0.85)
			if v == "D":
				var side: float = -1.0 if cell(x + 1, y) == "b" else 1.0
				for s: float in [-1.0, 1.0]:
					k.box("hazard", at(x + 0.5, y + 0.5, 1.6) + Vector3(side * 1.64, 0, s * 1.5), Vector3(0.08, 3.2, 0.3), Color.WHITE)
				var d: MeshKit = MeshKit.new()
				d.box("metal", Vector3(0, BUNKER_H / 2, 0), Vector3(0.2, BUNKER_H, CELL), Color(0.40, 0.42, 0.39))
				d.box("hazard", Vector3(0, 0.14, 0), Vector3(0.24, 0.28, CELL), Color.WHITE)
				var plate: MeshInstance3D = d.node()
				plate.position = at(x + 0.5, y + 0.5) + Vector3(side * 1.45, 0, 0)
				add_child(plate)
				_doors.append(plate)
				var sign_label: Label3D = Label3D.new()
				sign_label.text = "SIĞINAK"
				sign_label.font_size = 96
				sign_label.pixel_size = 0.006
				sign_label.position = at(x + 0.5, y + 0.5, BUNKER_H + 0.75) + Vector3(side * 1.7, 0, 0)
				sign_label.rotation.y = side * PI / 2
				add_child(sign_label)
				var lamp: OmniLight3D = OmniLight3D.new()
				lamp.position = at(x + 0.5 - side * 2, y + 0.5, 2.8)
				lamp.omni_range = 9.0
				lamp.light_energy = 2.4
				lamp.light_color = Color(1.0, 0.92, 0.76)
				add_child(lamp)
	add_child(k.node())


func _make_trees(def: Dictionary) -> void:
	for i: int in N * 4:  # sınırın hemen ardındaki ağaç ve araçlar: kutudaki hd_add_things ile aynı yerler
		var v: int = _hash(i * 31 + map * 977)
		var along: int = i % N
		if along == N / 2 - 1 or along == N / 2:
			continue
		var out: float = 1.4 + (v >> 8 & 15) * 0.08
		var p: Vector2 = [Vector2(along + 0.5, 1 - out), Vector2(N - 1 + out, along + 0.5), Vector2(along + 0.5, N - 1 + out), Vector2(1 - out, along + 0.5)][i / N]
		if v % 5 < 2:
			var t: MeshInstance3D = Props.place(self, ["tree", "palm", "snowpine"][map], at(p.x, p.y), v % 7)
			t.scale = Vector3.ONE * (1.6 + (v >> 12 & 3) * 0.15) * CELL / t.mesh.get_aabb().size.y
		elif v % 23 == 5:
			Props.place(self, ["humvee", "truck"][v >> 5 & 1], at(p.x, p.y), PI / 2 * (i / N))
	var kinds: Array = (def["wild"] as Dictionary).keys()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7 + map
	for i: int in 60:
		var a: float = rng.randf() * TAU
		var r: float = rng.randf_range(78.0, 125.0)
		Props.place(self, kinds[i % kinds.size()], Vector3(cos(a) * r, 0, sin(a) * r), rng.randf() * TAU, rng.randf_range(0.9, 1.5))


func _process(_delta: float) -> void:
	for d: MeshInstance3D in _doors:  # kepenk yukarıdan iner
		d.position.y = door * BUNKER_H
