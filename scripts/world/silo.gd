class_name Silo
extends Node3D
## Büyük bombanın fırlatma silosu: kapak açılır, kollar ayrılır, füze ateşlenip göğe yükselir.

var _hatch: Node3D
var _arms: Array[Node3D] = []
var _missile: Node3D
var _flames: Array[CPUParticles3D] = []
var _smoke: CPUParticles3D
var _light: OmniLight3D


func _ready() -> void:
	var c: Color = Color(0.68, 0.67, 0.65)
	var k: MeshKit = MeshKit.new()
	k.lathe("concrete", Vector3.ZERO, PackedVector2Array([Vector2(4.6, 1.0), Vector2(6.4, 1.0), Vector2(7.6, 0.45), Vector2(7.6, 0)]), 12, c)
	k.lathe("metal", Vector3.ZERO, PackedVector2Array([Vector2(4.2, 1.05), Vector2(4.65, 1.05), Vector2(4.65, 0.9)]), 40, Color(0.35, 0.35, 0.36))
	k.lathe("plain", Vector3.ZERO, PackedVector2Array([Vector2(0, 0.95), Vector2(4.3, 0.96)]), 32, Color(0.05, 0.05, 0.055))
	for i: int in 12:
		var a: float = i * TAU / 12
		k.box("hazard", Vector3(sin(a) * 5.5, 1.01, cos(a) * 5.5), Vector3(1.3, 0.04, 0.4), Color.WHITE, 0.0, Vector3(0, a, 0))
	# Çevre duvarı (+X tarafı seyir için açık)
	for i: int in 13:
		var a2: float = PI / 2 + 0.75 + i * (TAU - 1.5) / 12.0
		var p: Vector3 = Vector3(sin(a2) * 19, 2.2, cos(a2) * 19)
		k.box("concrete", p, Vector3(8.4, 4.4, 1.0), c, 0.05, Vector3(0, a2, 0))
		k.box("concrete", p + Vector3(-sin(a2), -0.3, -cos(a2)) * 0.8, Vector3(1.0, 4.2, 0.9), c * 0.9, 0.05, Vector3(0, a2, 0))
		for w: int in 3:
			k.box("metal", p + Vector3(0, 2.6 + w * 0.45, 0), Vector3(8.4, 0.05, 0.05), Color(0.4, 0.4, 0.42), 0.0, Vector3(0, a2, 0))
		k.box("metal", p + Vector3(0, 2.9, 0), Vector3(0.1, 1.6, 0.1), Color(0.4, 0.4, 0.42))
	add_child(k.node())

	_hatch = Node3D.new()
	_hatch.position = Vector3(0, 1.1, -5.2)
	add_child(_hatch)
	k = MeshKit.new()
	k.lathe("metal", Vector3(0, 0.3, 5.2), PackedVector2Array([Vector2(0, 0.45), Vector2(3.6, 0.42), Vector2(4.9, 0.1), Vector2(4.9, -0.25), Vector2(0, -0.25)]), 12, Color(0.5, 0.49, 0.46))
	for i: int in 6:
		var a3: float = i * TAU / 6
		k.box("metal", Vector3(sin(a3) * 2.3, 0.05, 5.2 + cos(a3) * 2.3), Vector3(0.3, 0.2, 3.8), Color(0.38, 0.37, 0.36), 0.03, Vector3(0, a3, 0))
	_hatch.add_child(k.node())

	for i: int in 4:
		var pivot: Node3D = Node3D.new()
		var a4: float = PI / 4 + i * PI / 2
		pivot.position = Vector3(sin(a4) * 5.4, 1.0, cos(a4) * 5.4)
		pivot.rotation.y = a4
		add_child(pivot)
		k = MeshKit.new()
		var g: Color = Color(0.36, 0.37, 0.38)
		k.cyl("metal", Vector3(0, 0.3, 0), 0.6, 0.9, g, Vector3(0, 0, PI / 2), 14)
		for s: float in [-0.35, 0.35]:
			k.pipe("metal", Vector3(s, 0.3, 0.3), Vector3(s, 6.4, 1.3), 0.11, g)
			k.pipe("metal", Vector3(s, 0.3, -0.3), Vector3(s, 6.4, 0.6), 0.11, g)
			for j: int in 6:
				k.pipe("metal", Vector3(s, 0.6 + j, 0.33 + j * 0.16), Vector3(s, 1.6 + j, -0.1 + j * 0.15), 0.06, g)
			k.pipe("metal", Vector3(s, 6.4, 1.0), Vector3(s, 8.4, -2.2), 0.12, g)
		k.cyl("metal", Vector3(0, 6.4, 0.95), 0.5, 1.0, g * 1.2, Vector3(0, 0, PI / 2), 14)
		k.box("metal", Vector3(0, 8.4, -2.4), Vector3(1.0, 0.6, 0.4), g * 0.8, 0.05)
		pivot.add_child(k.node())
		pivot.scale = Vector3.ONE * 0.001
		pivot.visible = false
		_arms.append(pivot)

	_missile = Node3D.new()
	_missile.position.y = -9.0
	_missile.visible = false
	add_child(_missile)
	var bomb: MeshInstance3D = BombModels.create(&"big")
	bomb.rotation = Vector3(0, -PI / 2, PI / 2)
	bomb.scale = Vector3.ONE * 2.0
	bomb.position.y = 5.6
	_missile.add_child(bomb)
	k = MeshKit.new()
	for i: int in 4:
		var a5: float = i * PI / 2
		k.cyl("metal", Vector3(sin(a5) * 1.0, 0.9, cos(a5) * 1.0), 0.75, 1.3, Color(0.2, 0.2, 0.21), Vector3.ZERO, 18, 0.45)
	k.cyl("metal", Vector3(0, 1.6, 0), 1.7, 1.2, Color(0.5, 0.52, 0.54), Vector3.ZERO, 28, 1.3)
	_missile.add_child(k.node())
	for i: int in 3:
		var f: CPUParticles3D = Fx.flame(1.3, 5.0)
		f.position = Vector3((i - 1) * 1.1, 0.2, 0)
		f.emitting = false
		_missile.add_child(f)
		_flames.append(f)
	_light = OmniLight3D.new()
	_light.light_color = Color(1, 0.6, 0.25)
	_light.omni_range = 40.0
	_light.light_energy = 0.0
	_missile.add_child(_light)
	_smoke = Fx.smoke_burst(90, 7.0, 4.0, Color(0.86, 0.83, 0.8, 0.8))
	_smoke.position.y = 1.2
	_smoke.emitting = false
	add_child(_smoke)


## Fırlatma sahnesi. Füze gözden kaybolunca durur.
func launch() -> void:
	_missile.visible = true
	_missile.position.y = -9.0
	Sfx.play_at("launch", global_position + Vector3.UP * 5, 14.0, 0.95)
	var t: Tween = create_tween()
	t.tween_property(_hatch, "rotation:x", -1.75, 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for a: Node3D in _arms:
		a.visible = true
		t.parallel().tween_property(a, "scale", Vector3.ONE, 0.7)
	t.parallel().tween_property(_missile, "position:y", 0.5, 1.0).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	t.tween_callback(func() -> void:
		for f: CPUParticles3D in _flames:
			f.emitting = true
		_smoke.emitting = true
		_light.light_energy = 10.0
		Events.shake.emit(0.5, 3.0))
	t.tween_property(_missile, "position:y", 11.0, 2.8).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	t.tween_property(_missile, "position:y", 260.0, 3.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	t.tween_callback(func() -> void:
		_missile.visible = false
		_light.light_energy = 0.0
		_smoke.emitting = false
		for f: CPUParticles3D in _flames:
			f.emitting = false)
	t.tween_property(_hatch, "rotation:x", 0.0, 2.0)
	for a: Node3D in _arms:
		t.parallel().tween_property(a, "scale", Vector3.ONE * 0.001, 1.6)
