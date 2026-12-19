shader_type sky;
// Space round the planetoid: a deep blue-violet night, soft clouds of colour, and stars in two
// sizes that twinkle slowly. Everything from the view direction: no textures.

uniform vec3 deep : source_color = vec3(0.02, 0.02, 0.08);
uniform vec3 mid : source_color = vec3(0.08, 0.06, 0.22);
uniform vec3 cloud_a : source_color = vec3(0.35, 0.16, 0.48);
uniform vec3 cloud_b : source_color = vec3(0.08, 0.30, 0.45);
uniform vec3 glow : source_color = vec3(1.0, 0.62, 0.38);
uniform float star_amount : hint_range(0.0, 1.0) = 0.6;

float hash(vec3 p) {
	p = fract(p * vec3(443.897, 441.423, 437.195));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

float stars(vec3 d, float scale, float keep) {
	vec3 p = d * scale;
	vec3 cell = floor(p);
	float h = hash(cell);
	vec3 f = fract(p) - 0.5;
	vec3 jitter = vec3(hash(cell + 1.7), hash(cell + 3.1), hash(cell + 5.3)) - 0.5;
	float s = smoothstep(0.16, 0.0, length(f - jitter * 0.6));
	float twinkle = 0.7 + 0.3 * sin(TIME * (1.0 + h * 3.0) + h * 40.0);
	return step(1.0 - keep, h) * s * twinkle;
}

void sky() {
	vec3 d = EYEDIR;
	vec3 col = mix(mid, deep, smoothstep(-0.2, 0.9, d.y));
	float c1 = sin(d.x * 3.1 + sin(d.z * 2.3 + d.y * 1.7) * 1.6) * sin(d.y * 2.7 + d.z * 1.9);
	float c2 = sin(d.z * 3.7 - sin(d.x * 2.1) * 1.4) * sin(d.x * 2.2 - d.y * 3.3);
	col += cloud_a * smoothstep(0.2, 0.95, c1) * 0.55;
	col += cloud_b * smoothstep(0.25, 0.95, c2) * 0.5;
	// a warm glow round the sun's side
	float sun = max(dot(d, normalize(LIGHT0_DIRECTION)), 0.0);
	col += glow * pow(sun, 6.0) * 0.35 + glow * pow(sun, 200.0) * 2.0;
	float st = stars(d, 160.0, 0.06 * star_amount) + stars(d, 70.0, 0.025 * star_amount) * 1.4;
	col += vec3(0.95, 0.95, 1.0) * st;
	COLOR = col;
}
