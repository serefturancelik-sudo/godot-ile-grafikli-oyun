class_name MushroomCloud
extends Node3D
## Nükleer patlama görseli. Tüm ölçüler tek bir "height" değerinden türer,
## böylece aynı sınıf üç bombayı da çizer.

var height: float = 14.0
var life: float = 6.0
var _t: float = 0.0
var _parts: Array[MeshInstance3D] = []
var _mats: Array[ShaderMaterial] = []
var _rings: Array[MeshInstance3D] = []
var _light: OmniLight3D
var _flash: MeshInstance3D


static func spawn(parent: Node3D, pos: Vector3, p_height: float, p_life: float) -> MushroomCloud:
	var c: MushroomCloud = MushroomCloud.new()
	c.height = p_height
	c.life = p_life
	parent.add_child(c)
	c.global_position = pos
	return c


func _ready() -> void:
	var low: bool = int(GameData.settings["quality"]) == 0
	var seg: int = 48 if low else 120
	# 0 şapka, 1 iç yaka, 2 sap, 3 taban bulutu, 4 yer ateşi
	var dome: SphereMesh = SphereMesh.new()
	dome.radial_segments = seg
	dome.rings = seg / 2
	_add(dome, {"swell": 0.34, "freq": 3.3, "under": 1.0})
	var collar: TorusMesh = TorusMesh.new()
	collar.inner_radius = 0.25
	collar.outer_radius = 1.0
	collar.rings = seg
	collar.ring_segments = seg / 3
	_add(collar, {"swell": 0.24, "freq": 3.9})
	var k: MeshKit = MeshKit.new()
	var prof: PackedVector2Array = PackedVector2Array()
	for i: int in 29:
		var y: float = 1.0 - i / 28.0
		prof.append(Vector2(0.42 + 0.5 * pow(1.0 - y, 5.0) + 0.42 * pow(y, 4.0), y))
	k.lathe("plain", Vector3.ZERO, prof, seg / 2)
	_add(k.commit(), {"swell": 0.17, "freq": 4.4})
	_add(collar, {"swell": 0.3, "freq": 5.0, "smoke_light": Color(0.80, 0.66, 0.52), "smoke_dark": Color(0.34, 0.25, 0.2)})
	_add(dome, {"swell": 0.42, "freq": 3.4})
	for i: int in 4:
		var q: PlaneMesh = PlaneMesh.new()
		q.size = Vector2(2, 2)
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = load("res://shaders/shock_ring.gdshader")
		m.set_shader_parameter("noise_tex", Mats.tex("noise"))
		m.set_shader_parameter("inner", [0.70, 0.80, 0.80, 0.86][i])
		q.material = m
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = q
		add_child(mi)
		_rings.append(mi)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.62, 0.28)
	_light.omni_range = height * 5.0
	_light.omni_attenuation = 0.8
	_light.position.y = height * 0.5
	add_child(_light)
	_flash = MeshInstance3D.new()
	var fq: QuadMesh = QuadMesh.new()
	fq.size = Vector2.ONE * height * 3.6
	var fm: StandardMaterial3D = Mats.sprite("glow", true).duplicate()
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fm.no_depth_test = true
	fq.material = fm
	_flash.mesh = fq
	_flash.position.y = height * 0.35
	add_child(_flash)
	Fx.debris(get_parent(), global_position + Vector3.UP * height * 0.06, 26 if low else 60, height * 0.45 + 6.0, 0.35 + height * 0.012)
	_process(0.0)


func _add(mesh: Mesh, params: Dictionary) -> void:
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = load("res://shaders/mushroom.gdshader")
	for p: String in params:
		m.set_shader_parameter(p, params[p])
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = height
	add_child(mi)
	_parts.append(mi)
	_mats.append(m)


func _process(delta: float) -> void:
	_t += delta
	var f: float = _t / life
	if f >= 1.0:
		queue_free()
		return
	var rise: float = 1.0 - pow(1.0 - minf(1.0, f * 2.4), 3.0)
	var grow: float = 1.0 - exp(-f * 9.0)
	var h: float = height
	var cap_r: float = h * (0.12 + 0.24 * grow + 0.07 * f)
	var cap_y: float = h * (0.12 + 0.66 * rise + 0.06 * f)
	var gone: float = clampf((f - 0.68) / 0.32, 0.0, 1.0)
	_parts[0].position.y = cap_y
	_parts[0].scale = Vector3(cap_r, cap_r * 0.74, cap_r)
	_parts[1].position.y = cap_y - cap_r * 0.24
	_parts[1].scale = Vector3(cap_r * 1.02, cap_r * 0.95, cap_r * 1.02)
	var stem: float = h * (0.075 + 0.045 * grow)
	_parts[2].scale = Vector3(stem * 1.9, maxf(0.1, cap_y - cap_r * 0.1), stem * 1.9)
	var skirt: float = h * (0.12 + 0.34 * (1.0 - exp(-f * 5.0)))
	_parts[3].scale = Vector3(skirt, h * 0.17 * minf(1.0, f * 8.0) + 0.01, skirt)
	_parts[3].position.y = h * 0.02
	_parts[4].scale = Vector3(h * 0.24, h * 0.13, h * 0.24) * minf(1.0, 0.4 + f * 9.0) * (1.0 - gone * 0.4)
	var sizes_m: Array[float] = [cap_r, cap_r, stem * 2.0, skirt * 0.7, h * 0.2]
	var heat: float = exp(-f * 1.25) * 1.15
	var heats: Array[float] = [heat, heat * 0.95, heat * 1.12, heat * 0.32, heat * 1.3]
	for i: int in 5:
		_mats[i].set_shader_parameter("heat", heats[i])
		_mats[i].set_shader_parameter("flow", _t * (0.55 if i != 3 else 0.2) * 10.0 / life * 0.35)
		_mats[i].set_shader_parameter("dissolve", (gone if i != 3 else clampf((f - 0.5) / 0.35, 0.0, 1.0)) * 0.85 - 0.05)
		_mats[i].set_shader_parameter("bump", sizes_m[i] * 0.42)
	# Halkalar: 0-1 yerde yayılan şok, 2-3 gökte yoğuşma halkası
	var s0: float = h * (0.2 + 1.5 * (1.0 - exp(-f * 4.0)))
	var sizes: Array[float] = [s0, s0 * 0.62, h * (0.3 + 0.75 * rise), h * (0.2 + 0.42 * rise)]
	var ys: Array[float] = [0.25 + h * 0.012, 0.35 + h * 0.03, h * 0.63 * rise + 0.4, h * 0.36 * rise + 0.4]
	var alphas: Array[float] = [0.75 * (1.0 - smoothstep(0.15, 0.5, f)), 0.6 * (1.0 - smoothstep(0.12, 0.45, f)), 0.65 * smoothstep(0.1, 0.25, f) * (1.0 - gone), 0.6 * smoothstep(0.1, 0.25, f) * (1.0 - gone)]
	for i: int in 4:
		_rings[i].scale = Vector3(sizes[i], 1, sizes[i])
		_rings[i].position.y = ys[i]
		((_rings[i].mesh as PlaneMesh).material as ShaderMaterial).set_shader_parameter("strength", maxf(0.0, alphas[i]))
	_light.light_energy = 8.0 * exp(-f * 5.0) + 2.0 * (1.0 - f)
	var fl: float = exp(-_t * 4.5)
	_flash.visible = fl > 0.02
	((_flash.mesh as QuadMesh).material as StandardMaterial3D).albedo_color = Color(1.6 * fl, 1.2 * fl, 0.75 * fl)
