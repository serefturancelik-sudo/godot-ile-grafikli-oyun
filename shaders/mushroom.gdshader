shader_type spatial;
render_mode unshaded, shadows_disabled;
// Mantar bulutu: hücresel gürültüyle kabaran, soğudukça beyazdan turuncuya ve dumana dönen yüzey.
uniform float heat = 1.0;
uniform float dissolve = 0.0;
uniform float swell = 0.32;
uniform float freq = 2.4;
uniform float flow = 0.0;
uniform float under = 0.0;       // 1: şapkanın altını düzleştir
uniform vec3 smoke_light : source_color = vec3(0.80, 0.62, 0.50);
uniform vec3 smoke_dark : source_color = vec3(0.16, 0.10, 0.09);
uniform float bump = 1.0;        // kabartı yüksekliği (metre)
uniform vec3 sun_dir = vec3(0.4, 0.7, 0.5);
varying vec3 v_pos;
varying vec3 v_nrm;

vec3 hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}
// Yakındaki 8 hücreye bakan hızlı hücresel gürültü -> yumuşak kabarcıklar
float cells(vec3 p) {
	vec3 b = floor(p - 0.5);
	float d = 1.0;
	for (int x = 0; x < 2; x++) for (int y = 0; y < 2; y++) for (int z = 0; z < 2; z++) {
		vec3 c = b + vec3(float(x), float(y), float(z));
		vec3 r = c + 0.25 + 0.5 * hash(c + 70.0) - p;
		d = min(d, dot(r, r));
	}
	return 1.0 - sqrt(d);
}
float billow(vec3 p) {
	return cells(p) * 0.62 + cells(p * 2.1 + 5.0) * 0.27 + cells(p * 4.3 + 9.0) * 0.11;
}
vec3 domain(vec3 p, vec3 n) { return p * freq - vec3(0.0, flow, 0.0) + n * flow * 0.35; }

void vertex() {
	vec3 p = VERTEX;
	v_nrm = NORMAL;
	if (under > 0.5 && p.y < 0.0) p.y *= 0.45;
	v_pos = domain(p, NORMAL);
	VERTEX = p + NORMAL * (billow(v_pos) - 0.4) * swell * 1.7;
}

void fragment() {
	float b = billow(v_pos) * 0.86 + cells(v_pos * 8.5) * 0.14;
	if (b - 0.25 < dissolve) discard;
	// Ekran türevlerinden kabartı normali: her kabarcık ayrı ışık alır
	vec3 n = normalize(NORMAL);
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, n);
	vec3 r2 = cross(n, dx);
	float det = dot(dx, r1);
	vec3 grad = sign(det) * (dFdx(b) * r1 + dFdy(b) * r2);
	n = normalize(abs(det) * n - bump * grad);
	float l = clamp(dot(n, normalize((VIEW_MATRIX * vec4(sun_dir, 0.0)).xyz)) * 0.6 + 0.4, 0.0, 1.0);
	float crease = smoothstep(0.28, 0.72, b);
	vec3 smoke = mix(smoke_dark, smoke_light, l) * (0.35 + 0.65 * crease);
	// Kabarıklar sıcak, çukurlar kurumlu; şapkanın altı sapın ateşiyle aydınlanır
	float low = clamp(0.5 - normalize(v_nrm).y * 0.6, 0.0, 1.0);
	float h = heat * (0.42 + 0.95 * crease * (0.55 + 0.45 * l) + 0.4 * low) - (1.0 - min(heat, 1.0)) * 0.35;
	vec3 fire = mix(vec3(0.42, 0.06, 0.01), vec3(1.15, 0.33, 0.04), smoothstep(0.2, 0.6, h));
	fire = mix(fire, vec3(1.6, 0.92, 0.28), smoothstep(0.6, 1.05, h));
	fire = mix(fire, vec3(2.4, 2.1, 1.5), smoothstep(1.15, 1.6, h));
	ALBEDO = mix(smoke, fire, smoothstep(0.1, 0.42, h));
}
