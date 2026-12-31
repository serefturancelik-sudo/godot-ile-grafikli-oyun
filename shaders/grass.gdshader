shader_type spatial;
render_mode cull_disabled, shadows_disabled, specular_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform float burn = 0.0;
varying vec3 tint;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float s = sin(TIME * 1.7 + w.x * 0.45 + w.z * 0.3) * 0.12 * (1.0 - UV.y);
	VERTEX.x += s;
	NORMAL = vec3(0.0, 1.0, 0.0);
	tint = COLOR.rgb * mix(0.45, 1.15, 1.0 - UV.y);
}
void fragment() {
	vec4 c = texture(tex, UV);
	ALBEDO = mix(c.rgb, vec3(0.13, 0.11, 0.09), burn) * tint;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
