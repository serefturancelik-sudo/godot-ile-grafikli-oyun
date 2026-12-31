shader_type sky;
render_mode use_quarter_res_pass;
uniform vec3 top : source_color;
uniform vec3 horizon : source_color;
uniform vec3 sun_col : source_color;
uniform vec3 cloud_lit : source_color;
uniform vec3 cloud_dark : source_color;
uniform float cover = 0.5;
uniform float glow_size = 6.0;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

float clouds(vec2 p) {
	return texture(noise_tex, p).r * 0.62 + texture(noise_tex, p * 2.3 + 0.3).b * 0.26 + texture(noise_tex, p * 5.1).g * 0.12;
}
void sky() {
	vec3 d = EYEDIR;
	float y = max(d.y, 0.0);
	vec3 col = mix(horizon, top, pow(y, 0.55));
	vec3 sun = normalize(LIGHT0_DIRECTION);
	float s = max(dot(d, sun), 0.0);
	col += sun_col * (pow(s, glow_size) * 0.45 + pow(s, 90.0) * 0.6);
	if (d.y > 0.0) {
		vec2 p = d.xz / (d.y + 0.16) * 0.05;
		float c = clouds(p);
		float c2 = clouds(p + sun.xz * 0.012);
		float m = smoothstep(1.0 - cover, 1.0 - cover + 0.28, c) * smoothstep(0.0, 0.14, d.y);
		float lit = clamp(0.55 + (c - c2) * 4.0, 0.0, 1.0);
		vec3 cc = mix(cloud_dark, cloud_lit, lit) + sun_col * pow(s, 4.0) * 0.45;
		col = mix(col, cc, m * 0.92);
	}
	col += sun_col * smoothstep(0.9993, 0.9997, s) * 4.0;
	COLOR = col;
}
