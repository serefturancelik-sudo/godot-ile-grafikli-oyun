class_name Snowfall
extends CPUParticles3D
## Kameranın çevresinde yağan kar. Büyük bombadan sonra yerini küle bırakır.


func _init() -> void:
	amount = [160, 420, 800][int(GameData.settings["quality"])]
	lifetime = 5.0
	preprocess = 5.0
	local_coords = false
	emission_shape = EMISSION_SHAPE_BOX
	emission_box_extents = Vector3(24, 1, 24)
	direction = Vector3(0.4, -1, 0.15)
	spread = 14.0
	gravity = Vector3.ZERO
	initial_velocity_min = 2.6
	initial_velocity_max = 4.2
	scale_amount_min = 0.5
	scale_amount_max = 1.3
	var q: QuadMesh = QuadMesh.new()
	q.size = Vector2.ONE * 0.085
	q.material = Mats.sprite("glow", false)
	mesh = q
	cast_shadow = SHADOW_CASTING_SETTING_OFF


func _process(_delta: float) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam:
		global_position = cam.global_position + Vector3.UP * 11.0
	if (get_parent() as Arena).ruined_world:
		emitting = false
