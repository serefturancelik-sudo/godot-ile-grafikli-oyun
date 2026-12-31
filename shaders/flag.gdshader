shader_type spatial;
render_mode cull_disabled, unshaded;
varying float shade;
// Dalgalanan mavi takım bayrağı; yıldız formülle çizilir.
void vertex() {
	float k = UV.x;
	VERTEX.z += sin(UV.x * 7.0 - TIME * 6.0) * 0.12 * k;
	shade = 0.85 + 0.25 * cos(UV.x * 7.0 - TIME * 6.0) * k;
}
void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.62, 1.0) * 2.6;
	float a = atan(p.x, p.y);
	float s = 6.28318 / 5.0;
	a = abs(mod(a + s * 0.5, s) - s * 0.5);
	float d = length(p) * cos(a + 0.62) - 0.33;
	ALBEDO = mix(vec3(0.03, 0.14, 0.46), vec3(0.9), 1.0 - smoothstep(-0.01, 0.02, d)) * shade;
}
