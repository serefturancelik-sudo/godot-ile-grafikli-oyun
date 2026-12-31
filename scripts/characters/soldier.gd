class_name Soldier
extends CharacterBody3D
## Oyuncu ve botların ortak atası: can, hareket, tüfek, ölüm ve yeniden doğuş.
## Player ve Bot bu sınıftan türer; yalnızca KARAR verme biçimleri farklıdır.

enum Hit { NONE, ENEMY, WALL }

const MAX_HP: float = 100.0
const GRAVITY: float = 22.0
const RUN_SPEED: float = 6.2
const RIFLE_RANGE: float = 110.0
const MAG_SIZE: int = 30
const RELOAD_TIME: float = 1.6
## İnsan oyuncunun mermi hasarı.
const HUMAN_DAMAGE: float = 17.0
const SLOT_ITEM: Array[String] = ["rifle", "launcher", "radio", "radio"]
const SLIDE_TIME: float = 0.85
const SLIDE_COOLDOWN: float = 0.7
const SLIDE_FROM: float = 11.5
const SLIDE_TO: float = 5.5
const STAND_HEIGHT: float = 1.95
const SLIDE_HEIGHT: float = 0.95
const TEAM_COLORS: Array[Color] = [Color(0.35, 0.68, 1.0), Color(1.0, 0.36, 0.32)]

var team: int = 0
var display_name: String = "Asker"
var index: int = 0
## Maçtaki numarası (0-11); her cihazda aynıdır.
var id: int = 0
## Askeri yöneten cihaz (0 = bot).
var peer: int = 0
## Kaçıncı doğuşu olduğu; eski konum paketlerini ayıklamaya yarar.
var lives: int = 0
var slot: int = 0
var yaw: float = 0.0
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
var rifle_damage: float = HUMAN_DAMAGE
var fire_interval: float = 0.11
var _cooldown: float = 0.0
var _reload: float = 0.0
var _since_hit: float = 99.0
var _protect: float = 0.0
var _radiation_tick: float = 0.0
var _tag: Label3D
## Kayarken kalan süre (0 = kaymıyor).
var sliding: float = 0.0
## Kayarak öldürmeler ve kafadan vuruşlar için son atışın bilgisi.
var last_head: bool = false
var _slide_dir: Vector3
var _slide_wait: float = 0.0
var _shape: CollisionShape3D
var _mismatch: int = 0


func setup(p_game: MatchManager, p_team: int, p_index: int, p_name: String) -> void:
	game = p_game
	team = p_team
	index = p_index
	display_name = p_name
	collision_layer = 2
	collision_mask = 1
	add_to_group("soldiers")
	var cs: CollisionShape3D = CollisionShape3D.new()
	var cap: CapsuleShape3D = CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = STAND_HEIGHT
	cs.shape = cap
	cs.position.y = 0.98
	_shape = cs
	add_child(cs)
	model = SoldierModel.new().build(SoldierModel.look("blue" if team == 0 else "red", index))
	visual = Node3D.new()
	add_child(visual)
	visual.add_child(model)
	model.hold("rifle")
	respawn()


func _physics_process(delta: float) -> void:
	_cooldown -= delta
	_slide_wait -= delta
	_since_hit += delta
	_protect -= delta
	if _reload > 0.0:
		_reload -= delta
		if _reload <= 0.0:
			ammo = MAG_SIZE
	if not alive:
		velocity = velocity.move_toward(Vector3(0, velocity.y, 0), delta * 12.0)
	elif not game.frozen:
		if game.host:
			_tick_health(delta)
		if sliding > 0.0:
			_tick_slide(delta)
		think(delta)
		if sliding > 0.0:
			velocity.x = _slide_dir.x * _slide_speed()
			velocity.z = _slide_dir.z * _slide_speed()
	else:
		velocity.x = 0.0
		velocity.z = 0.0
	velocity.y -= GRAVITY * delta
	_from = global_position
	move_and_slide()
	_to = global_position
	model.airborne = alive and not is_on_floor() and sliding <= 0.0
	model.move_speed = Vector2(velocity.x, velocity.z).length() if alive and is_on_floor() and sliding <= 0.0 else 0.0
	model.reloading = _reload > 0.0
	model.aim_pitch = pitch


# ---------------------------------------------------------------- Kayma

## dir yönünde yere yatıp kayar. Boyu yarıya iner, alçak yerlerin altından geçer.
func start_slide(dir: Vector3) -> bool:
	if not alive or sliding > 0.0 or _slide_wait > 0.0 or not is_on_floor() or dir.length() < 0.1:
		return false
	_slide_dir = (dir * Vector3(1, 0, 1)).normalized()
	sliding = SLIDE_TIME
	_set_low(true)
	return true


func _slide_speed() -> float:
	return lerpf(SLIDE_TO, SLIDE_FROM, clampf(sliding / SLIDE_TIME, 0.0, 1.0))


func _tick_slide(delta: float) -> void:
	sliding -= delta
	if sliding <= 0.0:
		if _can_stand():
			end_slide()
		else:
			sliding = 0.05  # üstü alçak: ayağa kalkacak yer bulana kadar kaymayı sürdür


func end_slide() -> void:
	sliding = 0.0
	_slide_wait = SLIDE_COOLDOWN
	_set_low(false)


func _can_stand() -> bool:
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.5, global_position + Vector3.UP * 2.05, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Kayma görüntüsü ve çarpışma boyu; ağdan gelen askerlerde de kullanılır.
func _set_low(on: bool) -> void:
	if model.sliding == on:
		return
	model.sliding = on
	var cap: CapsuleShape3D = _shape.shape
	cap.height = SLIDE_HEIGHT if on else STAND_HEIGHT
	_shape.position.y = cap.height / 2 + 0.005
	if on:
		Sfx.play_at("slide", global_position, 2.0, randf_range(0.92, 1.08))
		Fx.slide_dust(self)


## İyileşme ve radyasyon. Yalnızca hakem olan cihazda çalışır.
func _tick_health(delta: float) -> void:
	if _since_hit > 5.0 and hp < MAX_HP:
		hp = minf(MAX_HP, hp + 9.0 * delta)
	_take_radiation(delta)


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
	var victim: Soldier = hit["collider"] as Soldier if hit else null
	var normal: Vector3 = hit.get("normal", Vector3.UP)
	var enemy_hit: bool = victim != null and victim.team != team
	var head: bool = enemy_hit and end.y - victim.global_position.y > 1.55
	var kind: int = Hit.ENEMY if enemy_hit else (Hit.WALL if hit and victim == null else Hit.NONE)
	show_shot(end, normal, kind)
	last_head = head
	Net.shot(self, end, normal, kind, victim.id if enemy_hit else -1, head)
	if enemy_hit:
		victim.take_damage(rifle_damage * (2.0 if head else 1.0), self, "TÜFEK")
		on_hit(victim)
	return true


## Atışın görüntüsü ve sesi (hasar yok); uzaktaki askerler için de kullanılır.
func show_shot(end: Vector3, normal: Vector3, kind: int) -> void:
	model.recoil()
	Fx.muzzle_flash(model.muzzle)
	Fx.tracer(game, model.muzzle.global_position, end)
	Sfx.play_at("shot", eye(), -4.0, randf_range(0.92, 1.08))
	if kind != Hit.NONE:
		Fx.impact(game, end, normal, Color(1.0, 0.75, 0.3) if kind == Hit.ENEMY else Color(0.72, 0.66, 0.58))


func on_hit(_victim: Soldier) -> void:
	pass


func take_damage(amount: float, source: Soldier, weapon: String) -> void:
	if not game.host or not alive or _protect > 0.0 or game.frozen and weapon != "BÜYÜK NÜKLEER":
		return
	hp -= amount
	_since_hit = 0.0
	if hp <= 0.0:
		hp = 0.0
		_die(source, weapon)


func _die(source: Soldier, weapon: String) -> void:
	fall()
	game.on_death(self, source, weapon)


## Yere düşer. Çok oyunculuda her cihazda ayrı ayrı çağrılır.
func fall() -> void:
	alive = false
	sliding = 0.0
	_set_low(false)
	deaths += 1
	collision_layer = 0
	model.die()
	if _tag:
		_tag.visible = false


func respawn() -> void:
	alive = true
	lives += 1
	hp = MAX_HP
	ammo = MAG_SIZE
	_reload = 0.0
	_protect = 2.0
	sliding = 0.0
	_set_low(false)
	velocity = Vector3.ZERO
	collision_layer = 2
	global_position = game.arena.spawn_point(team, index)
	rotation.y = 0.0 if team == 0 else PI
	model.revive()
	if _tag:
		_tag.visible = team == game.my_team and peer == 0  # gerçek oyuncuyu FriendMarks gösterir


## Kurucudan gelen can ve durum. Kaçırılmış bir ölüm veya doğuş varsa düzeltir.
func sync(_pos: Vector3, _p_yaw: float, _p_pitch: float, p_hp: float, flags: int, p_lives: int, p_kills: int) -> void:
	kills = p_kills
	var up: bool = flags & 1
	_mismatch = 0 if up == alive and p_lives == lives else _mismatch + 1
	if _mismatch == 0:
		hp = p_hp
	elif _mismatch > 10:
		_mismatch = 0
		if not up:
			fall()
		else:
			game.respawn(self)
		lives = p_lives


func make_tag() -> void:
	_tag = Label3D.new()
	_tag.text = display_name
	_tag.font_size = 40
	_tag.outline_size = 12
	_tag.pixel_size = 0.0065
	_tag.position.y = 2.45
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.modulate = TEAM_COLORS[team]
	_tag.visible = team == game.my_team and peer == 0  # gerçek oyuncuyu FriendMarks gösterir
	add_child(_tag)


func _take_radiation(delta: float) -> void:
	var dose: float = game.radiation_at(global_position)
	if dose <= 0.0:
		return
	_radiation_tick -= delta
	if _radiation_tick <= 0.0:
		_radiation_tick = 0.5
		take_damage(dose * 0.5, null, "RADYASYON")
