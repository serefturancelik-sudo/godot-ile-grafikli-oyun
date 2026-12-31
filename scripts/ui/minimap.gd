class_name Minimap
extends Control
## Oyuncunun yönüne göre dönen mini harita. Arena'nın dikdörtgen listesini çizer.

const VIEW: float = 46.0

var game: MatchManager


func _ready() -> void:
	custom_minimum_size = Vector2(176, 176)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var c: Vector2 = size / 2
	var k: float = size.x / 2 / VIEW
	var pp: Vector2 = Vector2(game.player.global_position.x, game.player.global_position.z)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.25, 0.2, 0.18) if game.arena.ruined_world else game.arena.map["mini"])
	var xf: Transform2D = Transform2D(0.0, c) * Transform2D(game.player.yaw, Vector2.ZERO) * Transform2D(0.0, Vector2(k, k), 0.0, Vector2.ZERO) * Transform2D(0.0, -pp)
	draw_set_transform_matrix(xf)
	for pass_: int in 2:  # önce yollar, sonra binalar
		for r: Array in game.arena.map_rects:
			var road: bool = (r[1] as Color).get_luminance() < 0.4 and (r[1] as Color).s < 0.2
			if road == (pass_ == 0):
				draw_rect(r[0], r[1])
	for p: Arena.Prop in game.arena.props:
		if not p.broken:
			draw_rect(p.rect, Color(0.55, 0.5, 0.36))
	draw_rect(Rect2(-Arena.HALF_X, -Arena.HALF_Z, Arena.HALF_X * 2, Arena.HALF_Z * 2), Color(0.9, 0.9, 0.9, 0.6), false, 0.6)
	for s: Soldier in game.soldiers:
		if s.alive and s != game.player:
			var friend: bool = s.peer != 0 and s.team == game.my_team
			if friend:
				draw_circle(Vector2(s.global_position.x, s.global_position.z), 4.2, Color.BLACK)
				draw_circle(Vector2(s.global_position.x, s.global_position.z), 3.4, FriendMarks.GOLD)
			elif s.team == game.my_team or s.global_position.distance_to(game.player.global_position) < 26.0:
				draw_circle(Vector2(s.global_position.x, s.global_position.z), 1.7, Soldier.TEAM_COLORS[s.team])
	if game.strike_target != Vector3.INF:
		var t: Vector2 = Vector2(game.strike_target.x, game.strike_target.z)
		draw_arc(t, 14.0 + sin(Time.get_ticks_msec() * 0.01) * 1.5, 0, TAU, 32, Color(1, 0.2, 0.15), 1.4)
	if game.danger:
		var b: Vector3 = game.arena.nearest_bunker(game.player.global_position).position
		draw_dashed_line(pp, Vector2(b.x, b.z), Color(1, 0.85, 0.2), 1.0, 3.0)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -9), c + Vector2(7, 8), c + Vector2(0, 4), c + Vector2(-7, 8)]), Color.WHITE)
	draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.25, 0.2) if game.danger else Color(0.13, 0.14, 0.13), false, 6.0)
