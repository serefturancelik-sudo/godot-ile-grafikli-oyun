class_name Fx
extends RefCounted
## Küçük görsel efektler: namlu ateşi, izli mermi, kıvılcım, duman, uçuşan parçalar.

static var _curves: Dictionary = {}


static func _fade(colors: Array[Color], points: Array[float]) -> Gradient:
	var g: Gradient = Gradient.new()
	g.colors = PackedColorArray(colors)
	g.offsets = PackedFloat32Array(points)
	return g


static func _curve(a: float, b: float) -> Curve:
	var key: String = "%s/%s" % [a, b]
	if not _curves.has(key):
		var c: Curve = Curve.new()
		c.max_value = maxf(1.0, maxf(a, b))
		c.add_point(Vector2(0, a))
		c.add_point(Vector2(1, b))
		_curves[key] = c
	return _curves[key]


static func _quad(size: float, mat: Material) -> QuadMesh:
	var q: QuadMesh = QuadMesh.new()
	q.size = Vector2.ONE * size
	q.material = mat
	return q


static func _emitter(n: int, life: float, size: float, tex: String, additive: bool) -> CPUParticles3D:
	var p: CPUParticles3D = CPUParticles3D.new()
	p.amount = n
	p.lifetime = life
	p.mesh = _quad(size, Mats.sprite(tex, additive))
	p.angle_min = -180.0
	p.angle_max = 180.0
	return p


## Aşağı doğru roket alevi.
static func flame(size: float, speed: float) -> CPUParticles3D:
	var p: CPUParticles3D = _emitter(36, 0.45, size * 1.6, "glow", true)
	p.direction = Vector3.DOWN
	p.spread = 7.0
	p.initial_velocity_min = speed * 1.6
	p.initial_velocity_max = speed * 2.6
	p.gravity = Vector3.ZERO
	p.scale_amount_curve = _curve(1.0, 0.25)
	p.color_ramp = _fade([Color(1, 0.95, 0.75), Color(1, 0.6, 0.15), Color(0.9, 0.2, 0.05, 0)], [0.0, 0.35, 1.0])
	p.local_coords = true
	return p


static func smoke_burst(n: int, size: float, speed: float, col: Color) -> CPUParticles3D:
	var p: CPUParticles3D = _emitter(n, 3.2, size, "smoke", false)
	p.direction = Vector3.UP
	p.spread = 85.0
	p.initial_velocity_min = speed * 0.8
	p.initial_velocity_max = speed * 2.2
	p.damping_min = 1.0
	p.damping_max = 2.5
	p.gravity = Vector3(0, 0.8, 0)
	p.angular_velocity_min = -25.0
	p.angular_velocity_max = 25.0
	p.scale_amount_curve = _curve(0.35, 1.3)
	p.color_ramp = _fade([Color(col, 0.0), col, Color(col, 0.0)], [0.0, 0.15, 1.0])
	return p


## Sürekli tüten yangın (duman sütunu ve alev).
static func fire(parent: Node3D, pos: Vector3, size: float, smoke: bool = true) -> Node3D:
	var root: Node3D = Node3D.new()
	root.position = pos
	parent.add_child(root)
	var f: CPUParticles3D = _emitter(14, 0.8, size * 1.1, "glow", true)
	f.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	f.emission_sphere_radius = size * 0.45
	f.direction = Vector3.UP
	f.spread = 12.0
	f.initial_velocity_min = size * 1.2
	f.initial_velocity_max = size * 2.4
	f.gravity = Vector3.ZERO
	f.scale_amount_curve = _curve(1.0, 0.1)
	f.color_ramp = _fade([Color(1, 0.75, 0.3, 0.9), Color(1, 0.4, 0.08, 0.9), Color(0.7, 0.1, 0.02, 0)], [0.0, 0.4, 1.0])
	root.add_child(f)
	if smoke:
		var s: CPUParticles3D = _emitter(16, 6.0, size * 2.6, "smoke", false)
		s.position.y = size * 0.8
		s.direction = Vector3(0.18, 1, 0)
		s.spread = 6.0
		s.initial_velocity_min = 1.6
		s.initial_velocity_max = 2.4
		s.gravity = Vector3(0.15, 0.05, 0)
		s.angular_velocity_min = -14.0
		s.angular_velocity_max = 14.0
		s.scale_amount_curve = _curve(0.45, 2.0)
		s.color_ramp = _fade([Color(0.12, 0.11, 0.11, 0.0), Color(0.14, 0.13, 0.13, 0.75), Color(0.3, 0.29, 0.29, 0)], [0.0, 0.12, 1.0])
		s.preprocess = 6.0
		root.add_child(s)
	return root


static func _once(parent: Node, p: CPUParticles3D, pos: Vector3) -> void:
	p.one_shot = true
	p.explosiveness = 0.95
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.finished.connect(p.queue_free)


static func muzzle_flash(at: Node3D, size: float = 0.7) -> void:
	var m: MeshInstance3D = MeshInstance3D.new()
	var mat: StandardMaterial3D = Mats.sprite("flash", true).duplicate()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = Color(3.0, 2.0, 0.9)
	m.mesh = _quad(size * randf_range(0.8, 1.3), mat)
	at.add_child(m)
	m.create_tween().tween_property(m, "scale", Vector3.ONE * 0.2, 0.06)
	m.get_tree().create_timer(0.06).timeout.connect(m.queue_free)


static func tracer(parent: Node3D, a: Vector3, b: Vector3) -> void:
	var d: float = a.distance_to(b)
	if d < 2.0:
		return
	var m: MeshInstance3D = MeshInstance3D.new()
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(0.035, 0.035, minf(4.0, d * 0.5))
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(2.6, 1.8, 0.8)
	box.material = mat
	m.mesh = box
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	m.global_position = a
	m.look_at(b, Vector3.UP if absf((b - a).normalized().y) < 0.98 else Vector3.RIGHT)
	var t: Tween = m.create_tween()
	t.tween_property(m, "global_position", b, d / 220.0)
	t.tween_callback(m.queue_free)


static func impact(parent: Node3D, pos: Vector3, normal: Vector3, col: Color) -> void:
	var p: CPUParticles3D = _emitter(8, 0.5, 0.35, "smoke", false)
	p.direction = normal
	p.spread = 30.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 3.0
	p.gravity = Vector3(0, -3, 0)
	p.color_ramp = _fade([Color(col, 0.9), Color(col, 0.0)], [0.0, 1.0])
	_once(parent, p, pos)


## Kayan askerin arkasında kalkan toz.
static func slide_dust(at: Node3D) -> void:
	var p: CPUParticles3D = smoke_burst(16, 0.9, 0.9, Color(0.78, 0.7, 0.58, 0.55))
	p.lifetime = 0.8
	p.local_coords = false
	at.add_child(p)
	p.position = Vector3(0, 0.15, 0)
	p.emitting = true
	at.get_tree().create_timer(0.7).timeout.connect(func() -> void:
		if is_instance_valid(p):
			p.emitting = false)
	at.get_tree().create_timer(1.7).timeout.connect(func() -> void:
		if is_instance_valid(p):
			p.queue_free())


## Patlamada savrulan beton ve tahta parçaları.
static func debris(parent: Node3D, pos: Vector3, n: int, speed: float, size: float) -> void:
	for group: int in 2:
		var p: CPUParticles3D = CPUParticles3D.new()
		p.amount = maxi(4, n / 2)
		p.lifetime = 2.6
		var k: MeshKit = MeshKit.new()
		if group == 0:
			k.box("concrete", Vector3.ZERO, Vector3(size, size * 0.7, size * 0.9), Color(0.7, 0.68, 0.64), size * 0.08)
		else:
			k.box("wood", Vector3.ZERO, Vector3(size * 0.3, size * 0.2, size * 2.0), Color(0.45, 0.36, 0.3), 0.0)
		p.mesh = k.commit()
		p.direction = Vector3.UP
		p.spread = 62.0
		p.initial_velocity_min = speed * 0.5
		p.initial_velocity_max = speed * 1.3
		p.gravity = Vector3(0, -14, 0)
		p.particle_flag_rotate_y = true
		p.angular_velocity_min = -400.0
		p.angular_velocity_max = 400.0
		p.scale_amount_min = 0.35
		p.scale_amount_max = 1.2
		p.scale_amount_curve = _curve(1.0, 0.5)
		_once(parent, p, pos)
	var s: CPUParticles3D = _emitter(n, 1.1, size * 0.45, "glow", true)
	s.direction = Vector3.UP
	s.spread = 75.0
	s.initial_velocity_min = speed
	s.initial_velocity_max = speed * 2.0
	s.gravity = Vector3(0, -12, 0)
	s.color_ramp = _fade([Color(1, 0.9, 0.5), Color(1, 0.4, 0.1), Color(1, 0.1, 0, 0)], [0.0, 0.5, 1.0])
	_once(parent, s, pos)


## Yere yapışan yanık izi.
static func scorch(parent: Node3D, pos: Vector3, radius: float) -> void:
	var m: MeshInstance3D = MeshInstance3D.new()
	var q: PlaneMesh = PlaneMesh.new()
	q.size = Vector2.ONE * radius * 2.0
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = Mats.tex("glow")
	mat.albedo_color = Color(0.05, 0.04, 0.035, 0.95)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 1.0
	q.material = mat
	m.mesh = q
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	m.global_position = Vector3(pos.x, 0.07 + randf() * 0.02, pos.z)


## Kameranın çevresinde süzülen kül.
static func ash(parent: Node3D) -> CPUParticles3D:
	var p: CPUParticles3D = _emitter(170, 6.0, 0.09, "glow", false)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(16, 7, 16)
	p.direction = Vector3(0.4, -1, 0.1)
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 1.3
	p.gravity = Vector3.ZERO
	p.color = Color(0.85, 0.82, 0.78, 0.85)
	p.preprocess = 6.0
	parent.add_child(p)
	return p
