shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;
// Yere yayılan şok dalgası ve gökteki yoğuşma halkaları.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0, 0.86, 0.62, 1.0);
uniform float strength = 1.0;
uniform float inner = 0.72;
void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float r = length(c);
	float a = atan(c.y, c.x) / 6.28318;
	float n = texture(noise_tex, vec2(a * 6.0, r * 0.6)).r;
	float band = smoothstep(inner, 0.95, r) * smoothstep(1.0, 0.965, r);
	ALBEDO = tint.rgb;
	ALPHA = clamp(band * (0.35 + 0.9 * n), 0.0, 1.0) * strength;
}
