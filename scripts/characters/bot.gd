class_name Bot
extends Soldier
## Yapay zekâ askeri. Sonlu durum makinesi (FSM) ile karar verir, A* ile yürür.
##
##   ADVANCE --düşman göründü--> ATTACK --kaybetti--> ADVANCE
##   her durum --büyük bomba--> SHELTER --tehlike geçti--> ADVANCE
##   her durum --hava saldırısı--> EVADE --uzaklaştı--> ADVANCE

enum State { ADVANCE, ATTACK, EVADE, SHELTER }

## Zorluk: sapma, mermi hasarı, tepki süresi (sn), görüş (m), seriler arası bekleme (sn), roket kullanır mı
const LEVELS: Array[Dictionary] = [
	{"spread": 0.062, "damage": 5.5, "react": 0.7, "sight": 40.0, "pause": 1.0, "rockets": false},
	{"spread": 0.045, "damage": 7.0, "react": 0.45, "sight": 46.0, "pause": 0.75, "rockets": false},
	{"spread": 0.036, "damage": 8.0, "react": 0.32, "sight": 52.0, "pause": 0.6, "rockets": true},
]
const LEVEL_NAMES: Array[String] = ["KOLAY", "NORMAL", "ZOR"]
const THINK_EVERY: float = 0.22
const NAMES_BLUE: Array[String] = ["Kaptan_Ege", "Mavi_Kartal", "Deniz07", "BozkurtTR", "Zeynep_X", "Atlas_06"]
const NAMES_RED: Array[String] = ["Ahmet_Pro", "Pro_Gamer", "KızılŞahin", "GeceAvcısı", "Volkan_34", "DemirYumruk"]

var state: State = State.ADVANCE
var enemy: Soldier
var _path: PackedVector3Array = PackedVector3Array()
var _step: int = 0
var _think_in: float = randf() * THINK_EVERY
var _strafe: float = 1.0
var _strafe_in: float = 0.0
var _burst: float = 0.0
var _seen_for: float = 0.0
var _stuck: float = 0.0
var _last_pos: Vector3
var _react: float = 0.45
var _sight: float = 46.0
var _pause: float = 0.75
var _uses_rockets: bool = false
var _rocket_in: float = randf_range(12.0, 30.0)


func setup(p_game: MatchManager, p_team: int, p_index: int, p_name: String) -> void:
	super.setup(p_game, p_team, p_index, p_name)
	var lv: Dictionary = LEVELS[game.bot_level(team)]
	spread = lv["spread"]
	rifle_damage = lv["damage"]
	fire_interval = 0.15
	_react = lv["react"]
	_sight = lv["sight"]
	_pause = lv["pause"]
	_uses_rockets = lv["rockets"]
	make_tag()


func respawn() -> void:
	super.respawn()
	_path.clear()
	enemy = null
	_change(State.SHELTER if game.danger else State.ADVANCE)


func think(delta: float) -> void:
	_think_in -= delta
	if _think_in <= 0.0:
		_think_in = THINK_EVERY
		_decide()
	match state:
		State.ATTACK:
			_attack(delta)
		State.SHELTER:
			if game.arena.is_sheltered(global_position) and _path_done():
				_stop(delta)
				_turn_to(game.arena.nearest_bunker(global_position).position * 0.4, delta)
			else:
				_follow(delta, 1.12)
				# Kapı inerken yakındaysa son anda altından kay
				var b: Bunker = game.arena.nearest_bunker(global_position)
				if b.closing() and b.door_distance(global_position) < 5.0:
					start_slide(b.inward(global_position))
		State.EVADE:
			_follow(delta, 1.15)
		_:
			_follow(delta, 0.85)
	_check_stuck(delta)


func _decide() -> void:
	if game.danger:
		if state != State.SHELTER:
			_change(State.SHELTER)
		return
	if state == State.SHELTER:
		_change(State.ADVANCE)
	var threat: Vector3 = game.strike_target
	if threat != Vector3.INF and global_position.distance_to(threat) < 27.0:
		if state != State.EVADE:
			_change(State.EVADE)
		return
	enemy = _find_enemy()
	if enemy:
		if state != State.ATTACK:
			_change(State.ATTACK)
	elif state == State.ATTACK or state == State.EVADE or _path_done():
		_change(State.ADVANCE)


func _change(next: State) -> void:
	state = next
	match next:
		State.ADVANCE:
			_go(_pick_goal())
		State.SHELTER:
			_go(game.arena.nearest_bunker(global_position).random_inside())
		State.EVADE:
			var away: Vector3 = (global_position - game.strike_target) * Vector3(1, 0, 1)
			_go(game.strike_target + away.normalized() * 34.0 if away.length() > 0.5 else Vector3(30, 0, 30))
		State.ATTACK:
			_path.clear()
			_seen_for = 0.0


## Genelde düşman tarafına ilerler; ara sıra kanatlardan dolaşır.
func _pick_goal() -> Vector3:
	var s: float = 1.0 if team == 0 else -1.0
	var lane: float = [0.0, -31.0, 31.0, 0.0, -10.0, 12.0][index % 6] + randf_range(-6, 6)
	var ahead: float = randf_range(4.0, 34.0) if randf() < 0.75 else randf_range(-28.0, 0.0)
	return Vector3(lane, 0, -ahead * s)


func _find_enemy() -> Soldier:
	var best: Soldier = null
	var best_d: float = _sight
	for s: Soldier in game.soldiers:
		if s.team == team or not s.alive:
			continue
		var d: float = global_position.distance_to(s.global_position)
		if d < best_d and can_see(s):
			best = s
			best_d = d
	return best


func can_see(other: Soldier) -> bool:
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(eye(), other.eye() - Vector3.UP * 0.25, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _attack(delta: float) -> void:
	if enemy == null or not enemy.alive:
		_stop(delta)
		return
	_seen_for += delta
	_turn_to(enemy.global_position, delta)
	var target: Vector3 = enemy.global_position + Vector3.UP * 1.15
	var to: Vector3 = target - eye()
	pitch = lerpf(pitch, atan2(to.y, Vector2(to.x, to.z).length()), 0.2)
	_strafe_in -= delta
	if _strafe_in <= 0.0:
		_strafe_in = randf_range(0.7, 1.8)
		_strafe = [-1.0, 0.0, 1.0].pick_random()
	var side: Vector3 = global_basis.x * _strafe
	var fwd: Vector3 = -global_basis.z * (0.5 if to.length() > 24.0 else (-0.4 if to.length() < 8.0 else 0.0))
	_move((side * 0.45 + fwd) * RUN_SPEED, delta)
	# Tepki süresi + kısa seriler: insan gibi ateş etsin
	_burst -= delta
	if _burst < -_pause:
		_burst = randf_range(0.35, 0.8)
	if _seen_for > _react and _burst > 0.0:
		shoot_at(target)
	_rocket_in -= delta
	if _uses_rockets and _rocket_in <= 0.0 and to.length() > 16.0 and to.length() < 45.0:
		_rocket_in = randf_range(25.0, 45.0)
		game.use_bomb(self, model.muzzle.global_position, target, GameData.bomb(&"small"))


func _go(goal: Vector3) -> void:
	_path = game.arena.nav.path(global_position, goal)
	_step = mini(1, _path.size() - 1)


func _path_done() -> bool:
	return _path.is_empty() or _step >= _path.size()


func _follow(delta: float, speed: float) -> void:
	if _path_done():
		_stop(delta)
		return
	var to: Vector3 = (_path[_step] - global_position) * Vector3(1, 0, 1)
	if to.length() < 0.55:
		_step += 1
		return
	pitch = lerpf(pitch, 0.0, 0.1)
	_turn_to(global_position + to, delta)
	_move(to.normalized() * RUN_SPEED * speed, delta)


func _move(v: Vector3, delta: float) -> void:
	for s: Soldier in game.soldiers:  # takım arkadaşlarına çarpma
		if s != self and s.alive:
			var gap: Vector3 = (global_position - s.global_position) * Vector3(1, 0, 1)
			var d: float = gap.length()
			if d < 1.1 and d > 0.01:
				v += gap / d * (1.1 - d) * 5.0
	velocity.x = move_toward(velocity.x, v.x, delta * 40.0)
	velocity.z = move_toward(velocity.z, v.z, delta * 40.0)


func _stop(delta: float) -> void:
	_move(Vector3.ZERO, delta)


func _turn_to(p: Vector3, delta: float) -> void:
	var d: Vector3 = p - global_position
	if Vector2(d.x, d.z).length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(-d.x, -d.z), 1.0 - exp(-delta * 9.0))


## Bir yere takılırsa yeni rota çizer.
func _check_stuck(delta: float) -> void:
	if state == State.ATTACK or _path_done():
		_stuck = 0.0
	elif global_position.distance_to(_last_pos) < delta * 1.0:
		_stuck += delta
		if _stuck > 0.8:
			_stuck = 0.0
			_go(_path[_path.size() - 1])
	else:
		_stuck = maxf(0.0, _stuck - delta)
	_last_pos = global_position
