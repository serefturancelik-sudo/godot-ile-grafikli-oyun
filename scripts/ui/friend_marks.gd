class_name FriendMarks
extends Control
## Çok oyunculuda gerçek oyuncuların yerini gösterir. Takım arkadaşı duvarın arkasında da görünür;
## ekran dışındaysa kenarda ok çıkar. Rakip oyuncu yalnız görüş alanındaysa işaretlenir.

const GOLD: Color = Color(1.0, 0.82, 0.2)
const EDGE: float = 70.0

var game: MatchManager


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


## Dünyadaki noktanın ekrandaki yeri; ekran dışındaysa kenara çekilir. {"at", "inside", "dir"}
static func place(cam: Camera3D, point: Vector3, area: Vector2) -> Dictionary:
	var local: Vector3 = cam.global_transform.affine_inverse() * point
	var center: Vector2 = area / 2
	if local.z < -0.1:
		var p: Vector2 = cam.unproject_position(point)
		if Rect2(Vector2(EDGE, EDGE), area - Vector2(EDGE, EDGE) * 2).has_point(p):
			return {"at": p, "inside": true, "dir": Vector2.DOWN}
	var dir: Vector2 = Vector2(local.x, -local.y)
	if local.z > 0.0:
		dir.y = absf(dir.y) + 0.2 * absf(local.z)  # arkadaysa alt kenar
	dir = dir.normalized() if dir.length() > 0.01 else Vector2.DOWN
	var half: Vector2 = center - Vector2(EDGE, EDGE)
	var k: float = minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
	return {"at": center + dir * k, "inside": false, "dir": dir}


func _draw() -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null or cam != game.player.camera:
		return
	var font: Font = UiKit.black()
	for s: Soldier in game.soldiers:
		if s.peer == 0 or s == game.player or not s.alive:
			continue
		var friend: bool = s.team == game.my_team
		var head: Vector3 = s.smooth_position() + Vector3.UP * 2.75
		var m: Dictionary = place(cam, head, size)
		if not friend and (not m["inside"] or not _in_sight(cam, head)):
			continue
		var at: Vector2 = m["at"]
		var dir: Vector2 = m["dir"]
		var side: Vector2 = dir.orthogonal() * 11.0
		var col: Color = GOLD if friend else Color(1.0, 0.4, 0.3)
		var tri: PackedVector2Array = [at + dir * 13.0, at - dir * 6.0 + side, at - dir * 6.0 - side]
		draw_colored_polygon(tri, col)
		draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Color.BLACK, 2.5, true)
		var text: String = "%s  %d m" % [s.display_name, roundi(s.global_position.distance_to(game.player.global_position))]
		var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		var pos: Vector2 = Vector2(clampf(at.x - w / 2, 12, size.x - w - 12), at.y - 16 if dir.y > -0.5 else at.y + 34)
		draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 7, Color.BLACK)
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, col)


func _in_sight(cam: Camera3D, point: Vector3) -> bool:
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(cam.global_position, point, 1)
	return game.get_world_3d().direct_space_state.intersect_ray(q).is_empty()
