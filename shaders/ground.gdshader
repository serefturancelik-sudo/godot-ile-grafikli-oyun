shader_type spatial;
// Zemin: çim ve toprağı büyük lekelerle karıştırır; burn arttıkça kül olur.
uniform sampler2D grass_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D dirt_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grass_n : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D dirt_n : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float burn : hint_range(0.0, 1.0) = 0.0;
uniform float grass_bias = 0.0;
// Üst örtü: çöl haritasında kum, kış haritasında kar.
uniform vec3 cover_color : source_color = vec3(1.0);
uniform float cover_amount = 0.0;
varying vec3 w;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = w.xz;
	float n = texture(noise_tex, p * 0.012).r * 0.7 + texture(noise_tex, p * 0.07).g * 0.3;
	float far_ = smoothstep(52.0, 75.0, max(abs(p.x), abs(p.y) * 0.72));
	float g = smoothstep(0.42, 0.6, n + far_ * 0.4 + grass_bias) * (1.0 - burn);
	vec3 gc = texture(grass_tex, p * 0.3).rgb * mix(0.8, 1.25, texture(noise_tex, p * 0.03).b);
	vec3 dc = texture(dirt_tex, p * 0.2).rgb * mix(0.75, 1.12, texture(noise_tex, p * 0.045).r);
	vec3 ash = vec3(dot(dc, vec3(0.45))) * mix(vec3(0.5, 0.45, 0.42), vec3(0.95, 0.88, 0.8), n);
	float cov = cover_amount * smoothstep(0.18, 0.46, n) * (1.0 - burn);
	vec3 top = cover_color * mix(0.82, 1.06, texture(noise_tex, p * 0.05).g) * mix(0.9, 1.08, dot(dc, vec3(0.6)));
	ALBEDO = mix(mix(mix(dc, ash, burn), gc, g), top, cov) * COLOR.rgb;
	NORMAL_MAP = mix(texture(dirt_n, p * 0.2).rgb, texture(grass_n, p * 0.3).rgb, g);
	NORMAL_MAP_DEPTH = 1.1;
	ROUGHNESS = 1.0;
	SPECULAR = 0.15;
}
