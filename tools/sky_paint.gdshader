shader_type canvas_item;
// Paints the still parts of the sky ONCE into panoramas (tools/make_sky_texture.gd); not in the game.
// The picture is a whole-sky panorama: x is the azimuth round the sky's +Y, y the elevation from
// +90 at the top to -90 at the bottom (the same mapping the sky shader reads with).
// mode 0: colour (the violet night, soft clouds of colour, the two great comets' comae and tails);
// mode 1: the constellations as a grey mask: lines up to LINE_TOP, stars above STAR_FROM.

uniform int mode = 0;
uniform vec3 deep = vec3(0.02, 0.02, 0.08);
uniform vec3 mid = vec3(0.08, 0.06, 0.22);
uniform vec3 cloud_a = vec3(0.35, 0.16, 0.48);
uniform vec3 cloud_b = vec3(0.08, 0.30, 0.45);
uniform vec3 sun_dir = vec3(0.73, 0.54, 0.44);
uniform vec4 comet[2];

uniform int con_count = 0;
uniform vec4 con_center[8];
uniform vec3 con_right[8];
uniform vec3 con_up[8];
uniform vec4 con_range[8];
uniform vec3 con_star[128];
uniform vec4 con_seg[128];

const float LINE_TOP = 0.28;
const float STAR_FROM = 0.32;

// The sky shader's colour uniforms (source_color) arrive there converted to linear; the same here.
vec3 lin(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

vec3 dir_of(vec2 uv) {
	float az = (uv.x - 0.5) * TAU;
	float el = (0.5 - uv.y) * PI;
	return vec3(cos(el) * cos(az), sin(el), cos(el) * sin(az));
}

// A great comet without its nucleus (the sky shader adds that live, brighter than a texture holds).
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
	col += vec3(0.95, 1.0, 1.0) * exp(-r / 0.012) * 0.6;
	col += vec3(0.55, 0.90, 0.85) * exp(-r / 0.04) * 0.22;
	float x = p.x;
	if (x > 0.0) {
		float grow = smoothstep(0.0, 0.03, x);
		// Ion tail: straight, narrow, blue, thin streaks along it.
		float w = 0.006 + x * 0.05;
		float across = p.y / w;
		float streak = 0.6 + 0.4 * sin(across * 6.0 + x * 9.0) * sin(across * 2.3 - x * 4.0);
		float ion = exp(-across * across) * exp(-x / 0.45) * grow * streak;
		col += vec3(0.30, 0.55, 1.0) * ion * 0.85;
		// Dust tail: wide, warm white, curving off to one side, brightest along its leading edge,
		// with faint striae fanning out.
		float yc = cm.w * 0.55 * x * x;
		float wd = 0.012 + x * 0.30;
		float ad = (p.y - yc) / wd;
		float e = ad - 0.35 * sign(cm.w);
		float edge = exp(-e * e * 6.0) * 0.5;
		float body = exp(-ad * ad * 1.6);
		float striae = 0.85 + 0.15 * sin(ad * 9.0 + x * 3.0);
		float dust = (body + edge) * exp(-x / 0.32) * grow * striae;
		col += vec3(1.0, 0.88, 0.66) * dust * 0.55;
	}
	return col * smoothstep(0.62, 0.72, ch);
}

float seg_dist(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-8), 0.0, 1.0);
	return length(pa - ba * h);
}

// The constellations as a mask value (see the top).
float constellations(vec3 d) {
	float out_v = 0.0;
	for (int k = 0; k < con_count; k++) {
		float c = dot(d, con_center[k].xyz);
		if (c < con_center[k].w) {
			continue;
		}
		vec2 p = vec2(dot(d, con_right[k]), dot(d, con_up[k])) / c;
		vec4 rg = con_range[k];
		float near = 1.0;
		float star = 0.0;
		for (int i = int(rg.x); i < int(rg.y); i++) {
			vec3 s = con_star[i];
			float r = length(p - s.xy);
			near = min(near, r);
			float core = smoothstep(0.0034, 0.0012, r);
			float halo = exp(-r * 300.0) * 0.30;
			star = max(star, s.z * (core + halo) / 1.15);
		}
		float lines = 0.0;
		for (int i = int(rg.z); i < int(rg.w); i++) {
			vec4 sg = con_seg[i];
			lines = max(lines, smoothstep(0.0021, 0.0007, seg_dist(p, sg.xy, sg.zw)));
		}
		// Lines stop short of the stars, as on a star chart; the stars own the ground round them.
		if (near < 0.0075) {
			out_v = max(out_v, STAR_FROM + (1.0 - STAR_FROM) * clamp(star, 0.0, 1.0));
		} else {
			out_v = max(out_v, LINE_TOP * lines * smoothstep(0.0075, 0.0095, near));
		}
	}
	return out_v;
}

void fragment() {
	vec3 d = dir_of(UV);
	if (mode == 1) {
		COLOR = vec4(vec3(constellations(d)), 1.0);
	} else {
		vec3 col = mix(lin(mid), lin(deep), smoothstep(-0.2, 0.9, d.y));
		float c1 = sin(d.x * 3.1 + sin(d.z * 2.3 + d.y * 1.7) * 1.6) * sin(d.y * 2.7 + d.z * 1.9);
		float c2 = sin(d.z * 3.7 - sin(d.x * 2.1) * 1.4) * sin(d.x * 2.2 - d.y * 3.3);
		col += lin(cloud_a) * smoothstep(0.2, 0.95, c1) * 0.55;
		col += lin(cloud_b) * smoothstep(0.25, 0.95, c2) * 0.5;
		vec3 L = normalize(sun_dir);
		col += great_comet(d, L, comet[0]) + great_comet(d, L, comet[1]);
		// stored sRGB-encoded (8 bits keep the dark night smooth); the sky shader reads it as a colour
		col = min(col, vec3(1.0));
		COLOR = vec4(mix(col * 12.92, 1.055 * pow(col, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, col)), 1.0);
	}
}
