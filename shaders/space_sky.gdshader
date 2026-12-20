shader_type sky;
// Space round the planetoid, all in this one shader (CLAUDE.md, "Decision: the sky"):
// - a deep blue-violet night with soft clouds of colour and twinkling stars;
// - two auroral ovals, one round each pole of the sky: tall folded curtains of fine rays, green at
//   the lower edge to red and violet at the top, drifting, with pulses of light running along them;
// - Christmas constellations (data from scripts/space_sky.gd): bright twinkling stars at the
//   figures' points joined by faint thin lines;
// - three moons, painted once into textures/sky/moons.png, lit by the sun (phases);
// - two great comets fixed in the sky: glowing head, long curved dust tail, straight blue ion tail
//   away from the sun.
// The light the shader calls LIGHT0 is the sun (the fill light is kept out of the sky).

uniform vec3 deep : source_color = vec3(0.02, 0.02, 0.08);
uniform vec3 mid : source_color = vec3(0.08, 0.06, 0.22);
uniform vec3 cloud_a : source_color = vec3(0.35, 0.16, 0.48);
uniform vec3 cloud_b : source_color = vec3(0.08, 0.30, 0.45);
uniform vec3 glow : source_color = vec3(1.0, 0.62, 0.38);
uniform float star_amount : hint_range(0.0, 1.0) = 0.6;

// Aurora
uniform int aurora_layers = 3;
uniform float aurora_strength = 1.0;
uniform float aurora_lat = 0.42;
uniform vec3 aurora_green : source_color = vec3(0.25, 1.0, 0.55);
uniform vec3 aurora_red : source_color = vec3(0.85, 0.18, 0.38);
uniform vec3 aurora_violet : source_color = vec3(0.45, 0.20, 0.85);

// Constellations: figure k's middle (xyz; w = cos of how far its stars reach), its right and up
// directions, and which stars and lines are its own (start, end, start, end). Stars are x, y on
// the figure's plane and a brightness; lines are two x, y points.
uniform int con_count = 0;
uniform vec4 con_center[8];
uniform vec3 con_right[8];
uniform vec3 con_up[8];
uniform vec4 con_range[8];
uniform vec3 con_star[128];
uniform vec4 con_seg[128];

// Moons: direction (xyz) and radius in radians (w); each its own turning frame (three rows).
uniform sampler2D moon_tex : source_color, filter_linear, repeat_enable;
uniform vec4 moon[3];
uniform vec3 moon_bx[3];
uniform vec3 moon_by[3];
uniform vec3 moon_bz[3];

// Great comets: two, fixed in the sky on opposite sides (xyz head direction, w dust-tail bend).
uniform vec4 comet[2];


float hash(vec3 p) {
	p = fract(p * vec3(443.897, 441.423, 437.195));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

float hash1(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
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

// Smooth noise round a circle: x in cells, n cells (whole number) so it joins up.
float ring_noise(float x, float n) {
	float i = floor(x);
	float f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash1(mod(i, n));
	float b = hash1(mod(i + 1.0, n));
	return mix(a, b, f);
}

// One hemisphere's auroral oval. el = angle above the sky's equator (toward this pole), az round it.
vec3 aurora(float el, float az, float hemi) {
	vec3 acc = vec3(0.0);
	float t = TIME;
	for (int i = 0; i < aurora_layers; i++) {
		float fi = float(i);
		float ph = fi * 1.9 + hemi * 3.7;
		float sp = 1.0 + 0.35 * fi;
		// The curtain's footprint (Lawlor and Genetti): a lower edge that wanders round the oval.
		// Whole-number frequencies so the ring joins up.
		float base = aurora_lat + fi * 0.035
			+ 0.050 * sin(2.0 * az + t * 0.05 * sp + ph)
			+ 0.030 * sin(5.0 * az - t * 0.09 * sp + ph * 2.0)
			+ 0.022 * sin(9.0 * az - t * 0.15 + ph * 0.7)
			+ 0.012 * sin(13.0 * az + t * 0.21 + ph);
		float y = el - base;
		float hgt = 0.30 + 0.09 * sin(3.0 * az + t * 0.04 + ph) - fi * 0.03;
		if (y < -0.03 || y > hgt * 1.5) {
			continue;
		}
		// Folds: the curtain bunches and spreads along its length; where it bunches we look
		// along more of it, so it is brighter and its rays crowd together.
		float k1 = 4.0, k2 = 9.0;
		float a1 = 0.16, a2 = 0.05;
		float w1 = k1 * az + t * 0.11 * sp + ph;
		float w2 = k2 * az - t * 0.17 * sp + ph * 1.3;
		float along = az + a1 * sin(w1) + a2 * sin(w2);
		float dens = 1.0 + a1 * k1 * cos(w1) + a2 * k2 * cos(w2);
		float fold = clamp(dens, 0.05, 3.0);
		float h = max(y, 0.0) / hgt;
		// Fine rays straight up the curtain, each its own length, drifting slowly.
		float x = along / TAU;
		float r1 = ring_noise(x * 600.0 + t * 0.8 * sp + fi * 31.0, 600.0);
		float r2 = ring_noise(x * 1500.0 - t * 1.6 + fi * 17.0, 1500.0);
		float rays = 0.15 + 0.85 * pow(r1, 2.0) * (0.4 + 0.6 * r2);
		float top = 0.55 + 0.75 * ring_noise(x * 300.0 + t * 0.4 * sp + fi * 13.0, 300.0);
		// Height: a sharp lower edge, then light falling off with height, rays fading at their tops.
		float e = smoothstep(-0.02, 0.012, y) * exp(-1.6 * h) * smoothstep(top, top * 0.45, h);
		// Pulses of light running along the curtain, and a slow surge of the whole oval.
		float pulse = 0.55 + 0.45 * sin(along * 7.0 - t * 0.9 * sp + ph);
		pulse *= 0.75 + 0.25 * sin(along * 3.0 + t * 0.37 + ph * 2.1);
		pulse = pulse * pulse * 1.4;
		float surge = 0.75 + 0.25 * sin(t * 0.13 + ph);
		float lit = e * rays * pulse * surge * (0.35 + 0.65 * fold);
		// Colour by height: a pink-violet fringe at the lower edge, green, then red and violet on top.
		vec3 c = mix(aurora_green, aurora_red, smoothstep(0.25, 0.85, h));
		c = mix(c, aurora_violet, smoothstep(0.75, 1.2, h));
		c = mix(c, aurora_violet * 1.2 + aurora_red * 0.3, smoothstep(0.01, -0.015, y) * 0.6);
		acc += c * lit * (1.0 - fi * 0.22);
		// A faint glow of the whole band.
		acc += aurora_green * 0.025 * smoothstep(-0.03, 0.02, y) * exp(-3.0 * h) * surge;
	}
	return acc * aurora_strength;
}

float seg_dist(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-8), 0.0, 1.0);
	return length(pa - ba * h);
}

vec3 constellations(vec3 d) {
	vec3 acc = vec3(0.0);
	for (int k = 0; k < con_count; k++) {
		float c = dot(d, con_center[k].xyz);
		if (c < con_center[k].w) {
			continue;
		}
		vec2 p = vec2(dot(d, con_right[k]), dot(d, con_up[k])) / c;
		vec4 rg = con_range[k];
		float near = 1.0;
		for (int i = int(rg.x); i < int(rg.y); i++) {
			vec3 s = con_star[i];
			float r = length(p - s.xy);
			near = min(near, r);
			float h = fract(float(i) * 0.6180339);
			float tw = 0.6 + 0.4 * sin(TIME * (1.1 + h * 2.3) + h * 37.0);
			tw *= 0.85 + 0.15 * sin(TIME * (5.0 + h * 4.0) + h * 11.0);
			vec3 sc = mix(vec3(1.0, 0.92, 0.78), vec3(0.80, 0.90, 1.0), h);
			float core = smoothstep(0.0028, 0.0008, r);
			float halo = exp(-r * 260.0) * 0.35;
			acc += sc * s.z * tw * (core * 1.6 + halo);
		}
		float lines = 0.0;
		for (int i = int(rg.z); i < int(rg.w); i++) {
			vec4 sg = con_seg[i];
			float dl = seg_dist(p, sg.xy, sg.zw);
			lines = max(lines, smoothstep(0.0013, 0.0003, dl));
		}
		// Lines stop short of the stars, as on a star chart.
		lines *= smoothstep(0.004, 0.008, near);
		acc += vec3(0.55, 0.70, 1.0) * lines * 0.16;
	}
	return acc;
}

// Moon i, if d falls on it: rgb lit colour, a = covers (1 on the disc).
vec4 moon_at(int i, vec3 d, vec3 L, vec3 behind) {
	vec3 mc = moon[i].xyz;
	float rad = moon[i].w;
	float c = dot(d, mc);
	if (c < cos(rad * 1.05)) {
		return vec4(0.0);
	}
	vec3 ax = abs(mc.y) < 0.95 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	vec3 r = normalize(cross(ax, mc));
	vec3 u = cross(mc, r);
	vec2 q = vec2(dot(d, r), dot(d, u)) / (c * tan(rad));
	float qq = dot(q, q);
	float edge = smoothstep(1.0, 1.0 - 0.0025 / rad, sqrt(qq));
	if (edge <= 0.0) {
		return vec4(0.0);
	}
	vec3 n = r * q.x + u * q.y - mc * sqrt(max(1.0 - qq, 0.0));
	// The texture in the moon's own turning frame.
	vec3 b = vec3(dot(n, moon_bx[i]), dot(n, moon_by[i]), dot(n, moon_bz[i]));
	float lon = atan(b.z, b.x) / TAU + 0.5;
	float lat = 0.5 - asin(clamp(b.y, -1.0, 1.0)) / 3.14159265;
	float v = (float(i) + clamp(lat, 0.004, 0.996)) / 3.0;
	vec3 alb = texture(moon_tex, vec2(lon, v)).rgb;
	float lam = dot(n, L);
	float day = smoothstep(-0.04, 0.22, lam) * (0.35 + 0.65 * max(lam, 0.0));
	vec3 col = alb * (vec3(1.0, 0.95, 0.88) * day * 1.15 + vec3(0.05, 0.055, 0.08));
	// The night side is dark rock against the sky, not a hole: a little of the sky shows through.
	col += behind * 0.3 * (1.0 - min(day, 1.0));
	return vec4(col, edge);
}

// A great comet (comet[k]: head direction xyz, w = which way and how much its dust tail bends).
// Spans tens of degrees: a bright head in a glowing coma, a long wide curved dust tail with faint
// striae, and a straight narrow blue ion tail, both pointing away from the sun.
vec3 great_comet(vec3 d, vec3 L, vec4 cm) {
	vec3 head = cm.xyz;
	float ch = dot(d, head);
	if (ch < 0.62) {
		return vec3(0.0);
	}
	vec3 e1 = normalize(-(L - dot(L, head) * head) + vec3(1e-4, 0.0, 0.0));
	vec3 e2 = cross(head, e1);
	vec2 p = vec2(dot(d, e1), dot(d, e2)) / ch;
	float r = length(p);
	vec3 col = vec3(0.0);
	// Nucleus and coma.
	col += vec3(0.95, 1.0, 1.0) * (exp(-r * r / 0.00003) * 2.5 + exp(-r / 0.012) * 0.9);
	col += vec3(0.55, 0.90, 0.85) * exp(-r / 0.04) * 0.22;
	float x = p.x;
	if (x > 0.0) {
		float grow = smoothstep(0.0, 0.03, x);
		// Ion tail: straight, narrow, blue, thin streaks running along it, slowly shifting.
		float w = 0.006 + x * 0.05;
		float across = p.y / w;
		float streak = 0.6 + 0.4 * sin(across * 6.0 + x * 9.0 - TIME * 0.15)
			* sin(across * 2.3 - x * 4.0 + TIME * 0.07);
		float ion = exp(-across * across) * exp(-x / 0.45) * grow * streak;
		col += vec3(0.30, 0.55, 1.0) * ion * 0.85;
		// Dust tail: wide, warm white, curving off to one side, brightest along its leading edge,
		// with faint striae fanning out.
		float yc = cm.w * 0.55 * x * x;
		float wd = 0.012 + x * 0.30;
		float ad = (p.y - yc) / wd;
		float edge = exp(-pow(ad - 0.35 * sign(cm.w), 2.0) * 6.0) * 0.5;
		float body = exp(-ad * ad * 1.6);
		float striae = 0.85 + 0.15 * sin(ad * 9.0 + x * 3.0);
		float dust = (body + edge) * exp(-x / 0.32) * grow * striae;
		col += vec3(1.0, 0.88, 0.66) * dust * 0.55;
	}
	// Fade the outer reach so the cut-off circle never shows.
	return col * smoothstep(0.62, 0.72, ch);
}

void sky() {
	vec3 d = EYEDIR;
	vec3 col = mix(mid, deep, smoothstep(-0.2, 0.9, d.y));
	float c1 = sin(d.x * 3.1 + sin(d.z * 2.3 + d.y * 1.7) * 1.6) * sin(d.y * 2.7 + d.z * 1.9);
	float c2 = sin(d.z * 3.7 - sin(d.x * 2.1) * 1.4) * sin(d.x * 2.2 - d.y * 3.3);
	col += cloud_a * smoothstep(0.2, 0.95, c1) * 0.55;
	col += cloud_b * smoothstep(0.25, 0.95, c2) * 0.5;
	vec3 L = normalize(LIGHT0_DIRECTION);
	// a warm glow round the sun's side
	float sun = max(dot(d, L), 0.0);
	col += glow * pow(sun, 6.0) * 0.35 + glow * pow(sun, 200.0) * 2.0;
	if (AT_CUBEMAP_PASS) {
		// Nothing reads the sky's light (ambient is a colour, reflections are off): keep it cheap.
		COLOR = col;
	} else {
		vec3 lights = vec3(0.95, 0.95, 1.0)
			* (stars(d, 160.0, 0.06 * star_amount) + stars(d, 70.0, 0.025 * star_amount) * 1.4);
		lights += constellations(d);
		// Moons hide the stars behind them.
		for (int i = 0; i < 3; i++) {
			vec4 m = moon_at(i, d, L, col);
			lights *= 1.0 - m.a;
			col = mix(col, m.rgb, m.a);
		}
		col += lights;
		col += great_comet(d, L, comet[0]) + great_comet(d, L, comet[1]);
		float ay = abs(d.y);
		if (ay > sin(aurora_lat - 0.06)) {
			float el = asin(min(ay, 1.0));
			float az = atan(d.z, d.x);
			col += aurora(el, az, step(d.y, 0.0));
		}
		COLOR = col;
	}
}
