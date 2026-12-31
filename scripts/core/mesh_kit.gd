class_name MeshKit
extends RefCounted
## Kodla 3B model üretici (Builder deseni).
## Kutu ve torna (lathe) parçalarını malzemeye göre biriktirir, commit() ile tek ağa çevirir.
## Aynı malzemeyi kullanan yüzlerce parça TEK çizim çağrısı olur; oyunun akıcı kalmasının sırrı budur.

## Bir malzemeye ait ham üçgen verisi.
class Buffer:
	var v: PackedVector3Array = PackedVector3Array()
	var n: PackedVector3Array = PackedVector3Array()
	var t: PackedFloat32Array = PackedFloat32Array()
	var uv: PackedVector2Array = PackedVector2Array()
	var c: PackedColorArray = PackedColorArray()
	var i: PackedInt32Array = PackedInt32Array()

const FACE_N: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]
const FACE_U: Array[Vector3] = [Vector3.BACK, Vector3.BACK, Vector3.RIGHT, Vector3.RIGHT, Vector3.RIGHT, Vector3.RIGHT]
const FACE_V: Array[Vector3] = [Vector3.UP, Vector3.UP, Vector3.BACK, Vector3.BACK, Vector3.UP, Vector3.UP]

static var _plain_idx: PackedInt32Array = PackedInt32Array()
static var _bevel_idx: PackedInt32Array = PackedInt32Array()

## Eklenen her parçaya uygulanan ana dönüşüm.
var base: Transform3D = Transform3D.IDENTITY
## true ise zemine yakın köşeler koyulaşır (ucuz ortam gölgesi).
var ground_ao: bool = false
var _buffers: Dictionary = {}


func _buf(mat: String) -> Buffer:
	if not _buffers.has(mat):
		_buffers[mat] = Buffer.new()
	return _buffers[mat]


func _ao(col: Color, y: float) -> Color:
	if not ground_ao:
		return col
	var k: float = lerpf(0.55, 1.0, clampf(y / 1.6, 0.0, 1.0))
	return Color(col.r * k, col.g * k, col.b * k, col.a)


## Pahlı kutu. bevel > 0 ise kenarlar yuvarlatılmış gibi ışık alır.
func box(mat: String, pos: Vector3, size: Vector3, col: Color = Color.WHITE, bevel: float = 0.0, rot: Vector3 = Vector3.ZERO) -> void:
	if _plain_idx.is_empty():
		_make_box_tables()
	var b: Buffer = _buf(mat)
	var xf: Transform3D = base * Transform3D(Basis.from_euler(rot), pos)
	var h: Vector3 = size * 0.5
	bevel = minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.98)
	var start: int = b.v.size()
	for f: int in 6:
		var n: Vector3 = FACE_N[f]
		var u: Vector3 = FACE_U[f]
		var w: Vector3 = FACE_V[f]
		var hu: float = absf(u.dot(h))
		var hv: float = absf(w.dot(h))
		var hn: float = absf(n.dot(h))
		var wn: Vector3 = (xf.basis * n).normalized()
		var wt: Vector3 = (xf.basis * u).normalized()
		var sgn: float = signf(n.cross(u).dot(w))
		for k: int in 4:
			var su: float = 1.0 if k & 1 else -1.0
			var sv: float = 1.0 if k & 2 else -1.0
			var p: Vector3 = xf * (n * hn + u * su * (hu - bevel) + w * sv * (hv - bevel))
			b.v.append(p)
			b.n.append(wn)
			b.t.append_array([wt.x, wt.y, wt.z, sgn])
			b.uv.append(Vector2(su * hu + pos.dot(u), -sv * hv - pos.dot(w)))
			b.c.append(_ao(col, p.y))
	for i: int in (_bevel_idx if bevel > 0.0 else _plain_idx):
		b.i.append(start + i)


## Profili Y ekseni etrafında döndürür: silindir, küre, bomba gövdesi, koni...
## profile: (yarıçap, yükseklik) noktaları, yukarıdan aşağıya.
func lathe(mat: String, pos: Vector3, profile: PackedVector2Array, seg: int = 24, col: Color = Color.WHITE, rot: Vector3 = Vector3.ZERO, a0: float = 0.0, a1: float = TAU, unit_uv: bool = false) -> void:
	var b: Buffer = _buf(mat)
	var xf: Transform3D = base * Transform3D(Basis.from_euler(rot), pos)
	var normals: Array[Vector2] = []
	var r_max: float = 0.0
	var total: float = 0.0
	for i: int in profile.size() - 1:
		var d: Vector2 = profile[i + 1] - profile[i]
		normals.append(Vector2(-d.y, d.x).normalized())
		total += d.length()
	for p: Vector2 in profile:
		r_max = maxf(r_max, p.x)
	var run: float = 0.0
	for i: int in profile.size() - 1:
		var seg_len: float = profile[i].distance_to(profile[i + 1])
		var n0: Vector2 = normals[i]
		var n1: Vector2 = normals[i]
		if i > 0 and normals[i - 1].dot(n0) > 0.72:
			n0 = (n0 + normals[i - 1]).normalized()
		if i < normals.size() - 1 and normals[i + 1].dot(n1) > 0.72:
			n1 = (n1 + normals[i + 1]).normalized()
		var start: int = b.v.size()
		for s: int in seg + 1:
			var f: float = float(s) / seg
			var a: float = lerpf(a0, a1, f)
			var dir: Vector3 = Vector3(sin(a), 0, cos(a))
			var tan_w: Vector3 = (xf.basis * Vector3(cos(a), 0, -sin(a))).normalized()
			for e: int in 2:
				var pr: Vector2 = profile[i + e]
				var nn: Vector2 = n1 if e else n0
				var p: Vector3 = xf * (dir * pr.x + Vector3.UP * pr.y)
				var along: float = run + seg_len * e
				b.v.append(p)
				b.n.append((xf.basis * (dir * nn.x + Vector3.UP * nn.y)).normalized())
				b.t.append_array([tan_w.x, tan_w.y, tan_w.z, 1.0])
				b.uv.append(Vector2(1.0 - along / total, f) if unit_uv else Vector2(f * absf(a1 - a0) * r_max, along))
				b.c.append(_ao(col, p.y))
		for s: int in seg:
			var q: int = start + s * 2
			b.i.append_array([q, q + 2, q + 1, q + 2, q + 3, q + 1])
		run += seg_len


func cyl(mat: String, pos: Vector3, r: float, h: float, col: Color = Color.WHITE, rot: Vector3 = Vector3.ZERO, seg: int = 16, r_top: float = -1.0) -> void:
	var rt: float = r if r_top < 0.0 else r_top
	lathe(mat, pos, PackedVector2Array([Vector2(0, h / 2), Vector2(rt, h / 2), Vector2(r, -h / 2), Vector2(0, -h / 2)]), seg, col, rot)


func sphere(mat: String, pos: Vector3, r: float, col: Color = Color.WHITE, squash: float = 1.0, seg: int = 16, from: float = 0.0, to: float = PI) -> void:
	var pr: PackedVector2Array = PackedVector2Array()
	var rows: int = maxi(3, seg / 2)
	for i: int in rows + 1:
		var a: float = lerpf(from, to, float(i) / rows)
		pr.append(Vector2(sin(a) * r, cos(a) * r * squash))
	lathe(mat, pos, pr, seg, col)


## İki nokta arasına ince boru (direk, kablo, korkuluk).
func pipe(mat: String, a: Vector3, b: Vector3, r: float, col: Color, seg: int = 6) -> void:
	var d: Vector3 = b - a
	var saved: Transform3D = base
	var up: Vector3 = d.normalized()
	var side: Vector3 = up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.UP).normalized()
	base = saved * Transform3D(Basis(side, up, side.cross(up)), (a + b) / 2.0)
	cyl(mat, Vector3.ZERO, r, d.length(), col, Vector3.ZERO, seg)
	base = saved


func commit() -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	for key: String in _buffers:
		var b: Buffer = _buffers[key]
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = b.v
		arr[Mesh.ARRAY_NORMAL] = b.n
		arr[Mesh.ARRAY_TANGENT] = b.t
		arr[Mesh.ARRAY_TEX_UV] = b.uv
		arr[Mesh.ARRAY_COLOR] = b.c
		arr[Mesh.ARRAY_INDEX] = b.i
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(mesh.get_surface_count() - 1, Mats.get_mat(key))
	return mesh


func node() -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = commit()
	return mi


## Kutunun yüz, kenar ve köşe üçgenlerini bir kez hesaplar.
static func _make_box_tables() -> void:
	var pts: Array[Vector3] = []
	for f: int in 6:
		for k: int in 4:
			pts.append(FACE_N[f] + FACE_U[f] * (0.8 if k & 1 else -0.8) + FACE_V[f] * (0.8 if k & 2 else -0.8))
	for f: int in 6:
		_quad(_plain_idx, pts, f * 4, f * 4 + 1, f * 4 + 2, f * 4 + 3)
	_bevel_idx = _plain_idx.duplicate()
	for f: int in 6:
		for g: int in range(f + 1, 6):
			if absf(FACE_N[f].dot(FACE_N[g])) > 0.5:
				continue
			var mid: Vector3 = FACE_N[f] + FACE_N[g]
			var a: Array[int] = _near(pts, f, mid)
			var c: Array[int] = _near(pts, g, mid)
			if pts[a[0]].distance_to(pts[c[0]]) > pts[a[0]].distance_to(pts[c[1]]):
				c.reverse()
			_quad(_bevel_idx, pts, a[0], a[1], c[0], c[1])
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				var tri: Array[int] = []
				for i: int in 24:
					if pts[i].distance_to(Vector3(x, y, z)) < 0.4:
						tri.append(i)
				_tri(_bevel_idx, pts, tri[0], tri[1], tri[2])


static func _near(pts: Array[Vector3], face: int, mid: Vector3) -> Array[int]:
	var out: Array[int] = []
	for k: int in 4:
		if pts[face * 4 + k].dot(mid) > 1.5:
			out.append(face * 4 + k)
	return out


static func _quad(idx: PackedInt32Array, pts: Array[Vector3], a: int, b: int, c: int, d: int) -> void:
	_tri(idx, pts, a, b, c)
	_tri(idx, pts, b, d, c)


## Godot'ta ön yüz saat yönündedir; ters üçgenleri düzeltir.
static func _tri(idx: PackedInt32Array, pts: Array[Vector3], a: int, b: int, c: int) -> void:
	if (pts[b] - pts[a]).cross(pts[c] - pts[a]).dot(pts[a] + pts[b] + pts[c]) > 0.0:
		idx.append_array([a, c, b])
	else:
		idx.append_array([a, b, c])
