shader_type sky;
// Space round the planetoid (CLAUDE.md, "Decision: the sky"). The still sky is painted ONCE into
// two panoramas by tools/make_sky_texture.gd: sky_color (the violet night, clouds of colour, the
// two great comets' comae and tails) and sky_stars (the Christmas constellations as a grey mask:
// lines up to LINE_TOP, stars above STAR_FROM). Here only what moves or must be brighter than a
// texture holds, with no loops over the screen but the aurora's 2-3 layers inside its band:
// - the fine star field, twinkling (two hashed cells);
// - the constellations' stars twinkling, each its own rate and warm or cool tint;
// - the comets' bright heads and the sun's glow;
// - two auroral ovals, one round each pole of the sky: tall folded curtains of fine rays, green at
//   the lower edge to red and violet at the top, drifting, with pulses of light running along them.
// The moons are not drawn here: they are spheres out in space (scripts/space_sky.gd).
// The light the shader calls LIGHT0 is the sun (the fill light is kept out of the sky).

uniform sampler2D sky_color : source_color, filter_linear, repeat_enable;
uniform sampler2D sky_stars : filter_linear, repeat_enable;
uniform vec3 glow : source_color = vec3(1.0, 0.62, 0.38);
uniform float star_amount : hint_range(0.0, 1.0) = 0.6;
// The comets' heads (xyz; w is the painter's tail bend).
uniform vec4 comet[2];

// Aurora
uniform int aurora_layers = 3;
uniform float aurora_strength = 1.0;
uniform float aurora_lat = 0.42;
uniform vec3 aurora_green : source_color = vec3(0.25, 1.0, 0.55);
uniform vec3 aurora_red : source_color = vec3(0.85, 0.18, 0.38);
uniform vec3 aurora_violet : source_color = vec3(0.45, 0.20, 0.85);

const float LINE_TOP = 0.28;
const float STAR_FROM = 0.32;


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

// A comet's head: a bright nucleus in a small glow (its coma and tails are painted).
vec3 comet_head(vec3 d, vec3 head) {
	float c = dot(d, head);
	if (c < 0.995) {
		return vec3(0.0);
	}
	float r2 = max(2.0 - 2.0 * c, 0.0);      // squared distance on the sky, near enough
	return vec3(0.95, 1.0, 1.0) * (exp(-r2 / 0.00003) * 2.5 + exp(-sqrt(r2) / 0.012) * 0.3);
}

void sky() {
	vec3 d = EYEDIR;
	float az = atan(d.z, d.x);
	vec2 uv = vec2(az / TAU + 0.5, 0.5 - asin(clamp(d.y, -1.0, 1.0)) / PI);
	vec3 col = texture(sky_color, uv).rgb;
	vec3 L = normalize(LIGHT0_DIRECTION);
	// a warm glow round the sun's side
	float sun = max(dot(d, L), 0.0);
	col += glow * pow(sun, 6.0) * 0.35 + glow * pow(sun, 200.0) * 2.0;
	if (AT_CUBEMAP_PASS) {
		// Nothing reads the sky's light (ambient is a colour, reflections are off): keep it cheap.
		COLOR = col;
	} else {
		col += vec3(0.95, 0.95, 1.0)
			* (stars(d, 160.0, 0.06 * star_amount) + stars(d, 70.0, 0.025 * star_amount) * 1.4);
		// The constellations: stars twinkle (each by its own cell of the sky), lines stay faint.
		float m = texture(sky_stars, uv).r;
		if (m > 0.004) {
			float h = hash(floor(d * 90.0));
			float tw = 0.6 + 0.4 * sin(TIME * (1.1 + h * 2.3) + h * 37.0);
			tw *= 0.85 + 0.15 * sin(TIME * (5.0 + h * 4.0) + h * 11.0);
			vec3 sc = mix(vec3(1.0, 0.92, 0.78), vec3(0.80, 0.90, 1.0), h);
			float star = clamp((m - STAR_FROM) / (1.0 - STAR_FROM), 0.0, 1.0);
			float line = m < STAR_FROM ? min(m / LINE_TOP, 1.0) : 0.0;
			col += sc * tw * star * star * 1.8 + vec3(0.55, 0.70, 1.0) * line * 0.09;
		}
		col += comet_head(d, comet[0].xyz) + comet_head(d, comet[1].xyz);
		float ay = abs(d.y);
		if (ay > sin(aurora_lat - 0.06)) {
			col += aurora(asin(min(ay, 1.0)), az, step(d.y, 0.0));
		}
		COLOR = col;
	}
}
