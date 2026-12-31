class_name Mood
extends Node3D
## Gökyüzü, güneş, sis ve parıltı. go() ile bir havadan diğerine yumuşak geçer.

const MOODS: Dictionary = {
	"sunset": {"top": Color(0.42, 0.45, 0.66), "horizon": Color(1.0, 0.70, 0.42), "sun_col": Color(1.0, 0.62, 0.25), "lit": Color(1.0, 0.82, 0.62), "dark": Color(0.62, 0.42, 0.48), "cover": 0.62, "light": Color(1.0, 0.80, 0.56), "energy": 1.35, "ambient": Color(0.62, 0.56, 0.74), "amb_e": 0.58, "fog": Color(0.95, 0.68, 0.48), "fog_d": 0.0022},
	"day": {"top": Color(0.24, 0.47, 0.78), "horizon": Color(0.76, 0.84, 0.90), "sun_col": Color(1.0, 0.88, 0.66), "lit": Color(1.0, 0.99, 0.96), "dark": Color(0.66, 0.71, 0.78), "cover": 0.46, "light": Color(1.0, 0.94, 0.82), "energy": 1.2, "ambient": Color(0.58, 0.68, 0.84), "amb_e": 0.5, "fog": Color(0.66, 0.73, 0.80), "fog_d": 0.0022},
	"desert": {"top": Color(0.26, 0.50, 0.80), "horizon": Color(0.98, 0.86, 0.66), "sun_col": Color(1.0, 0.86, 0.58), "lit": Color(1.0, 0.97, 0.9), "dark": Color(0.86, 0.76, 0.66), "cover": 0.24, "light": Color(1.0, 0.90, 0.72), "energy": 1.3, "ambient": Color(0.74, 0.68, 0.70), "amb_e": 0.5, "fog": Color(0.93, 0.78, 0.58), "fog_d": 0.0034},
	"snow": {"top": Color(0.52, 0.62, 0.76), "horizon": Color(0.86, 0.90, 0.96), "sun_col": Color(1.0, 0.93, 0.84), "lit": Color(0.94, 0.96, 1.0), "dark": Color(0.62, 0.68, 0.78), "cover": 0.72, "light": Color(1.0, 0.93, 0.86), "energy": 0.85, "ambient": Color(0.60, 0.70, 0.88), "amb_e": 0.55, "fog": Color(0.78, 0.84, 0.92), "fog_d": 0.0075},
	"alarm": {"top": Color(0.13, 0.05, 0.06), "horizon": Color(0.72, 0.16, 0.08), "sun_col": Color(1.0, 0.28, 0.10), "lit": Color(0.42, 0.13, 0.10), "dark": Color(0.10, 0.05, 0.06), "cover": 0.70, "light": Color(1.0, 0.76, 0.62), "energy": 0.8, "ambient": Color(0.66, 0.54, 0.54), "amb_e": 0.8, "fog": Color(0.36, 0.13, 0.10), "fog_d": 0.005},
	"ash": {"top": Color(0.20, 0.18, 0.17), "horizon": Color(0.52, 0.40, 0.32), "sun_col": Color(0.55, 0.34, 0.2), "lit": Color(0.42, 0.37, 0.34), "dark": Color(0.16, 0.14, 0.14), "cover": 0.85, "light": Color(0.88, 0.74, 0.62), "energy": 0.75, "ambient": Color(0.56, 0.50, 0.47), "amb_e": 0.85, "fog": Color(0.33, 0.27, 0.24), "fog_d": 0.008},
	"studio": {"top": Color(0.93, 0.95, 0.98), "horizon": Color(1.0, 1.0, 1.0), "sun_col": Color(0, 0, 0), "lit": Color.WHITE, "dark": Color.WHITE, "cover": 0.0, "light": Color(1.0, 0.98, 0.95), "energy": 1.35, "ambient": Color(0.92, 0.95, 1.0), "amb_e": 0.62, "fog": Color.WHITE, "fog_d": 0.0},
}

var env: Environment
var sun: DirectionalLight3D
var _sky_mat: ShaderMaterial
var _current: Dictionary = {}
var _tween: Tween


func setup(mood: String, sun_angles: Vector3 = Vector3(-38, 35, 0), shadow_range: float = 90.0) -> void:
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = load("res://shaders/sky.gdshader")
	_sky_mat.set_shader_parameter("noise_tex", Mats.tex("noise"))
	var sky: Sky = Sky.new()
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 5.0
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.0
	env.fog_enabled = mood != "studio"
	env.fog_sky_affect = 0.12
	env.fog_aerial_perspective = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.07
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = sun_angles
	var quality: int = int(GameData.settings["quality"])  # düşük kalitede gölge ve parıltı kapalı
	sun.shadow_enabled = quality > 0
	env.glow_enabled = quality > 0
	sun.shadow_blur = 1.2
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.4
	sun.directional_shadow_max_distance = shadow_range if quality == 2 else shadow_range * 0.6
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.22
	add_child(sun)
	_apply(MOODS[mood])


func go(mood: String, seconds: float) -> void:
	if _tween:
		_tween.kill()
	var from: Dictionary = _current.duplicate()
	var to: Dictionary = MOODS[mood]
	_tween = create_tween()
	_tween.tween_method(func(t: float) -> void:
		var m: Dictionary = {}
		for key: String in to:
			m[key] = lerp(from[key], to[key], t)
		_apply(m), 0.0, 1.0, seconds)


func _apply(m: Dictionary) -> void:
	_current = m
	_sky_mat.set_shader_parameter("top", m["top"])
	_sky_mat.set_shader_parameter("horizon", m["horizon"])
	_sky_mat.set_shader_parameter("sun_col", m["sun_col"])
	_sky_mat.set_shader_parameter("cloud_lit", m["lit"])
	_sky_mat.set_shader_parameter("cloud_dark", m["dark"])
	_sky_mat.set_shader_parameter("cover", m["cover"])
	sun.light_color = m["light"]
	sun.light_energy = m["energy"]
	env.ambient_light_color = m["ambient"]
	env.ambient_light_energy = m["amb_e"]
	env.fog_light_color = m["fog"]
	env.fog_density = m["fog_d"]
