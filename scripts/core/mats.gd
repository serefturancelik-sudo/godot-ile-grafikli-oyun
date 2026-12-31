class_name Mats
extends RefCounted
## Malzeme deposu (Flyweight deseni): her malzeme bir kez üretilir, herkes paylaşır.
## Renk, köşe renginden gelir; böylece tek malzeme yüzlerce farklı renkte parçayı çizer.

## anahtar -> [doku, metre başına tekrar, pürüzlülük, metalik, normal gücü]
const TEXTURED: Dictionary = {
	"concrete": ["concrete", 0.25, 0.92, 0.0, 0.9], "plaster": ["plaster", 0.25, 0.95, 0.0, 0.8],
	"brick": ["brick", 0.42, 0.93, 0.0, 1.0], "asphalt": ["asphalt", 0.16, 0.95, 0.0, 1.0],
	"dirt": ["dirt", 0.22, 1.0, 0.0, 1.0], "metal": ["metal", 0.5, 0.42, 0.35, 0.7],
	"leaf": ["grass", 0.6, 1.0, 0.0, 1.0],
	"wood": ["wood", 0.6, 0.85, 0.0, 1.0], "burlap": ["burlap", 1.1, 1.0, 0.0, 0.8],
	"camo_green": ["camo_green", 0.75, 0.95, 0.0, 0.6], "camo_desert": ["camo_desert", 0.75, 0.95, 0.0, 0.6],
}
const DECALS: Array[String] = ["rad_round", "rad_tri", "face_smile", "face_grin", "face_angry", "face_shades"]

static var _cache: Dictionary = {}


static func tex(tex_name: String) -> Texture2D:
	return load("res://assets/textures/%s.png" % tex_name) as Texture2D


static func get_mat(key: String) -> Material:
	if not _cache.has(key):
		_cache[key] = _create(key)
	return _cache[key]


static func _create(key: String) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.75
	if TEXTURED.has(key):
		var d: Array = TEXTURED[key]
		m.albedo_texture = tex(d[0])
		m.normal_enabled = true
		m.normal_texture = tex(d[0] + "_n")
		m.normal_scale = d[4]
		m.uv1_scale = Vector3.ONE * float(d[1])
		m.roughness = d[2]
		m.metallic = d[3]
	elif key in DECALS:
		m.albedo_texture = tex(key)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.45
		m.roughness = 0.6
	elif key == "hazard":
		m.albedo_texture = tex("hazard")
		m.roughness = 0.5
	elif key == "gloss":
		m.roughness = 0.24
		m.metallic = 0.1
		m.clearcoat_enabled = true
	elif key == "glass":
		m.roughness = 0.08
		m.metallic = 0.6
	elif key == "emit":
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(2.2, 2.2, 2.2)
	if key == "leaf":
		m.albedo_color = Color(2.4, 2.1, 2.4)
	return m


## Parçacık ve ışıma dokuları için saydam, ışıktan etkilenmeyen malzeme.
static func sprite(tex_name: String, additive: bool) -> StandardMaterial3D:
	var key: String = "sprite_%s_%s" % [tex_name, additive]
	if not _cache.has(key):
		var m: StandardMaterial3D = StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_texture = tex(tex_name)
		m.vertex_color_use_as_albedo = true
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		if additive:
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_cache[key] = m
	return _cache[key]
