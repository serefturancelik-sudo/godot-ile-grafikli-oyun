class_name NavGrid
extends RefCounted
## Botların yol bulma ızgarası. A* algoritmasını 1 metrelik karelerde çalıştırır.

var _astar: AStarGrid2D = AStarGrid2D.new()
var _region: Rect2i


func _init(half_x: int, half_z: int) -> void:
	_region = Rect2i(-half_x, -half_z, half_x * 2, half_z * 2)
	_astar.region = _region
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar.update()


## Dikdörtgeni kapatır; kenar payı botların köşeye sürtünmesini önler.
func block(rect: Rect2, solid: bool = true, margin: float = 0.55) -> void:
	var r: Rect2 = rect.grow(margin)
	for x: int in range(floori(r.position.x + 0.5), ceili(r.end.x + 0.5)):
		for y: int in range(floori(r.position.y + 0.5), ceili(r.end.y + 0.5)):
			if _region.has_point(Vector2i(x, y)):
				if r.has_point(Vector2(x, y)):
					_astar.set_point_solid(Vector2i(x, y), solid)


func is_free(p: Vector3) -> bool:
	var c: Vector2i = _cell(p)
	return _region.has_point(c) and not _astar.is_point_solid(c)


func path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	for c: Vector2i in _astar.get_id_path(_nearest_free(from), _nearest_free(to), true):
		out.append(Vector3(c.x, 0, c.y))
	return out


func _cell(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x), roundi(p.z))


func _nearest_free(p: Vector3) -> Vector2i:
	var c: Vector2i = _cell(p).clamp(_region.position, _region.end - Vector2i.ONE)
	if not _astar.is_point_solid(c):
		return c
	for ring: int in range(1, 12):
		var best: Vector2i = c
		var best_d: float = INF
		for x: int in range(-ring, ring + 1):
			for y: int in range(-ring, ring + 1):
				var q: Vector2i = c + Vector2i(x, y)
				if maxi(absi(x), absi(y)) == ring and _region.has_point(q) and not _astar.is_point_solid(q):
					var d: float = Vector2(x, y).length()
					if d < best_d:
						best_d = d
						best = q
		if best_d < INF:
			return best
	return c
