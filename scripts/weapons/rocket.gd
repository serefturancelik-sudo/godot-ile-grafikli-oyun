class_name Rocket
extends Node3D
## Roketatarın attığı küçük nükleer bomba. Çarptığı yerde patlar.

const SPEED: float = 38.0
const MAX_LIFE: float = 5.0

var shooter: Soldier
var bomb: BombType
var velocity: Vector3
var _life: float = 0.0
var _trail: CPUParticles3D


func start(p_shooter: Soldier, from: Vector3, target: Vector3, p_bomb: BombType) -> void:
	shooter = p_shooter
	bomb = p_bomb
	global_position = from
	velocity = (target - from).normalized() * SPEED
	var m: MeshInstance3D = BombModels.create(&"small")
	m.rotation.y = PI / 2
	m.scale = Vector3.ONE * 0.62
	add_child(m)
	var f: CPUParticles3D = Fx.flame(0.35, 3.0)
	f.rotation.x = -PI / 2
	f.position.z = 0.6
	add_child(f)
	_trail = CPUParticles3D.new()
	_trail.amount = 60
	_trail.lifetime = 1.3
	var q: QuadMesh = QuadMesh.new()
	q.size = Vector2.ONE * 0.9
	q.material = Mats.sprite("smoke", false)
	_trail.mesh = q
	_trail.spread = 180.0
	_trail.initial_velocity_max = 0.7
	_trail.gravity = Vector3.ZERO
	_trail.angle_max = 360.0
	_trail.color_ramp = Fx._fade([Color(0.92, 0.9, 0.87, 0.8), Color(0.75, 0.73, 0.7, 0)], [0.0, 1.0])
	_trail.scale_amount_curve = Fx._curve(0.4, 1.7)
	add_child(_trail)
	look_at(global_position + velocity)


func _physics_process(delta: float) -> void:
	_life += delta
	velocity.y -= 3.0 * delta
	var next: Vector3 = global_position + velocity * delta
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(global_position, next, 3, [shooter.get_rid()] if is_instance_valid(shooter) else [])
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	if hit or _life > MAX_LIFE:
		_explode(hit.get("position", next))
		return
	global_position = next
	look_at(next + velocity)


func _explode(pos: Vector3) -> void:
	remove_child(_trail)
	get_parent().add_child(_trail)
	_trail.global_position = global_position
	_trail.emitting = false
	_trail.get_tree().create_timer(1.5).timeout.connect(_trail.queue_free)
	(get_parent() as MatchManager).explode(pos, bomb, shooter)
	queue_free()
