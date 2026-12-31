class_name NetSoldier
extends Bot
## Başka bir cihazdan yönetilen asker. Gelen konumlar arasında kayarak yürür.
## Bağlantı koparsa remote kapanır ve asker, üst sınıfı olan Bot gibi kendi kendine oynar.

const PACKET_RATE: float = 20.0

var remote: bool = true
var _a: Vector3
var _b: Vector3
var _k: float = 1.0
var _yaw: float = 0.0
var _shots: float = 0.0
var _speed: float = 0.0


func respawn() -> void:
	super.respawn()
	_a = global_position
	_b = global_position
	_k = 1.0
	_yaw = rotation.y


func receive(pos: Vector3, p_yaw: float, p_pitch: float, p_slot: int, p_slide: bool = false) -> void:
	_a = global_position if global_position.distance_to(pos) < 6.0 else pos
	_b = pos
	_k = 0.0
	_yaw = p_yaw
	pitch = p_pitch
	_set_low(p_slide)
	sliding = 0.1 if p_slide else 0.0
	if slot != p_slot:
		slot = p_slot
		model.hold(SLOT_ITEM[slot])


## Saniyede en fazla ~11 atış: hızlı ateş hilesine karşı basit kova.
func may_shoot() -> bool:
	if _shots >= 6.0:
		return false
	_shots += 1.0
	return true


func _physics_process(delta: float) -> void:
	if not remote:
		super._physics_process(delta)
		return
	_shots = maxf(0.0, _shots - delta * 11.0)
	_since_hit += delta
	_protect -= delta
	if game.host and alive and not game.frozen:
		_tick_health(delta)
	if not alive:
		model.move_speed = 0.0
		return
	_k = minf(1.0, _k + delta * PACKET_RATE * 0.95)
	_from = global_position
	global_position = _a.lerp(_b, _k)
	_to = global_position
	_speed = lerpf(_speed, Vector2(_to.x - _from.x, _to.z - _from.z).length() / delta, 0.25)
	velocity = Vector3.ZERO
	rotation.y = lerp_angle(rotation.y, _yaw, 1.0 - exp(-delta * 16.0))
	model.move_speed = _speed if _speed > 0.4 else 0.0
	model.aim_pitch = pitch


## Kurucudan gelen anlık görüntü.
func sync(pos: Vector3, p_yaw: float, p_pitch: float, p_hp: float, flags: int, p_lives: int, p_kills: int) -> void:
	super.sync(pos, p_yaw, p_pitch, p_hp, flags, p_lives, p_kills)
	if alive and flags & 1:
		receive(pos, p_yaw, p_pitch, flags >> 1 & 3, flags & 8)
