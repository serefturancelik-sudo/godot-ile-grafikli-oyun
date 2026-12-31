class_name Soldier
extends CharacterBody3D
## Oyuncu ve botların ortak atası: can, hareket, tüfek, ölüm ve yeniden doğuş.
## Player ve Bot bu sınıftan türer; yalnızca KARAR verme biçimleri farklıdır.

const MAX_HP: float = 100.0
const GRAVITY: float = 22.0
const RUN_SPEED: float = 6.2
const RIFLE_RANGE: float = 110.0
const MAG_SIZE: int = 30
const RELOAD_TIME: float = 1.6
const TEAM_COLORS: Array[Color] = [Color(0.35, 0.68, 1.0), Color(1.0, 0.36, 0.32)]

var team: int = 0
var display_name: String = "Asker"
var index: int = 0
var hp: float = MAX_HP
var alive: bool = true
var kills: int = 0
var deaths: int = 0
var ammo: int = MAG_SIZE
var game: MatchManager
var model: SoldierModel
## Modelin taşıyıcısı. Fizik adımları arasında kaydırılır ki hareket her ekran hızında akıcı görünsün.
var visual: Node3D
var _from: Vector3
var _to: Vector3
var pitch: float = 0.0
## Mermi sapması (radyan).
var spread: float = 0.012
var rifle_damage: float = 17.0
var fire_interval: float = 0.11
var _cooldown: float = 0.0
var _reload: float = 0.0
var _since_hit: float = 99.0
var _protect: float = 0.0
var _radiation_tick: float = 0.0


func setup(p_game: MatchManager, p_team: int, p_index: int, p_name: String) -> void:
	game = p_game
	team = p_team
	index = p_index
	display_name = p_name
	collision_layer = 2
	collision_mask = 1
	var cs: CollisionShape3D = CollisionShape3D.new()
	var cap: CapsuleShape3D = CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.95
	cs.shape = cap
	cs.position.y = 0.98
	add_child(cs)
	model = SoldierModel.new().build(SoldierModel.look("blue" if team == 0 else "red", index))
	visual = Node3D.new()
	add_child(visual)
	visual.add_child(model)
	model.hold("rifle")
	respawn()


func _physics_process(delta: float) -> void:
	_cooldown -= delta
	_since_hit += delta
	_protect -= delta
	if _reload > 0.0:
		_reload -= delta
		if _reload <= 0.0:
			ammo = MAG_SIZE
	if not alive:
		velocity = velocity.move_toward(Vector3(0, velocity.y, 0), delta * 12.0)
	elif not game.frozen:
		if _since_hit > 5.0 and hp < MAX_HP:
			hp = minf(MAX_HP, hp + 9.0 * delta)
		_take_radiation(delta)
		think(delta)
	else:
		velocity.x = 0.0
		velocity.z = 0.0
	velocity.y -= GRAVITY * delta
	_from = global_position
	move_and_slide()
	_to = global_position
	model.move_speed = Vector2(velocity.x, velocity.z).length() if alive and is_on_floor() else 0.0
	model.aim_pitch = pitch


func _process(_delta: float) -> void:
	visual.global_position = smooth_position()


## İki fizik adımı arasındaki ara konum. Işınlanma (yeniden doğuş) kaydırılmaz.
func smooth_position() -> Vector3:
	if not global_position.is_equal_approx(_to) or _from.distance_to(_to) > 1.0:
		return global_position
	return _from.lerp(_to, Engine.get_physics_interpolation_fraction())


## Alt sınıflar burada karar verir (Template Method deseni).
func think(_delta: float) -> void:
	pass


func eye() -> Vector3:
	return global_position + Vector3.UP * 1.72


func is_reloading() -> bool:
	return _reload > 0.0


func reload() -> void:
	if ammo < MAG_SIZE and _reload <= 0.0:
		_reload = RELOAD_TIME


## Tüfekle target noktasına ateş eder. Atış yapıldıysa true döner.
func shoot_at(target: Vector3) -> bool:
	if _cooldown > 0.0 or _reload > 0.0:
		return false
	if ammo <= 0:
		reload()
		return false
	ammo -= 1
	_cooldown = fire_interval
	var from: Vector3 = eye()
	var dir: Vector3 = (target - from).normalized()
	dir = (dir + Vector3(randfn(0, spread), randfn(0, spread), randfn(0, spread))).normalized()
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, from + dir * RIFLE_RANGE, 3, [get_rid()])
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	var end: Vector3 = hit.get("position", from + dir * RIFLE_RANGE)
	model.recoil()
	Fx.muzzle_flash(model.muzzle)
	Fx.tracer(game, model.muzzle.global_position, end)
	Sfx.play_at("shot", from, -4.0, randf_range(0.92, 1.08))
	if hit:
		var victim: Soldier = hit["collider"] as Soldier
		if victim:
			if victim.team != team:
				Fx.impact(game, end, hit["normal"], Color(1.0, 0.75, 0.3))
				var head: bool = end.y - victim.global_position.y > 1.55
				victim.take_damage(rifle_damage * (2.0 if head else 1.0), self, "TÜFEK")
				on_hit(victim)
		else:
			Fx.impact(game, end, hit["normal"], Color(0.72, 0.66, 0.58))
	return true


func on_hit(_victim: Soldier) -> void:
	pass


func take_damage(amount: float, source: Soldier, weapon: String) -> void:
	if not alive or _protect > 0.0 or game.frozen and weapon != "BÜYÜK NÜKLEER":
		return
	hp -= amount
	_since_hit = 0.0
	if hp <= 0.0:
		hp = 0.0
		_die(source, weapon)


func _die(source: Soldier, weapon: String) -> void:
	alive = false
	deaths += 1
	collision_layer = 0
	model.die()
	game.on_death(self, source, weapon)


func respawn() -> void:
	alive = true
	hp = MAX_HP
	ammo = MAG_SIZE
	_reload = 0.0
	_protect = 2.0
	velocity = Vector3.ZERO
	collision_layer = 2
	global_position = game.arena.spawn_point(team, index)
	rotation.y = 0.0 if team == 0 else PI
	model.revive()


func _take_radiation(delta: float) -> void:
	var dose: float = game.radiation_at(global_position)
	if dose <= 0.0:
		return
	_radiation_tick -= delta
	if _radiation_tick <= 0.0:
		_radiation_tick = 0.5
		take_damage(dose * 0.5, null, "RADYASYON")
