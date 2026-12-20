shader_type spatial;
render_mode cull_disabled, diffuse_burley;

// Packed snow for everything that isn't ice: matte and bright where ice is deep and glassy,
// so the two read apart at once. Copied from Fish & Slips; changed for the planetoid: the
// noise is read three ways and blended by the surface's facing (triplanar), so it doesn't
// smear down the sides of a round world. Cheap enough for a phone: six reads of one small
// noise texture.

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

// Grooves a belly slide leaves in the snow: the ice trails map (octahedral, round the origin),
// read only near the home planet's snow (within groove_band of groove_r from the middle).
group_uniforms Grooves;
uniform sampler2D grooves : filter_linear, repeat_disable;
uniform float groove = 0.0;
uniform float groove_r = 22.3;
uniform float groove_band = 0.9;

group_uniforms Colour;
uniform vec3 snow_lit : source_color = vec3(1.0, 0.97, 0.92);
uniform vec3 snow_shade : source_color = vec3(0.62, 0.68, 0.85);

group_uniforms Surface;
// Noise repeats per metre.
uniform float noise_scale = 0.06;
// Contrast of the drifts.
uniform float drift_amount : hint_range(0.0, 2.0) = 0.8;
uniform float roughness_amount : hint_range(0.0, 1.0) = 0.9;
// Brightens the snow a little.
uniform float glow : hint_range(0.0, 1.0) = 0.0;
// Glints: tiny sparkles that catch the light as the view moves.
uniform float sparkle : hint_range(0.0, 2.0) = 0.6;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec2 oct_uv(vec3 p) {
	vec3 d = p / (abs(p.x) + abs(p.y) + abs(p.z) + 1e-9);
	vec2 uv = d.xz;
	if (d.y < 0.0) {
		uv = (vec2(1.0) - abs(uv.yx)) * vec2(uv.x >= 0.0 ? 1.0 : -1.0, uv.y >= 0.0 ? 1.0 : -1.0);
	}
	return uv * 0.5 + vec2(0.5);
}

float tri(vec3 p, vec3 w, float s) {
	return texture(noise_tex, p.yz * s).r * w.x + texture(noise_tex, p.zx * s).r * w.y + texture(noise_tex, p.xy * s).r * w.z;
}

void fragment() {
	vec3 w = pow(abs(wnrm), vec3(4.0));
	w /= (w.x + w.y + w.z);
	float drift = tri(wpos, w, noise_scale) * 0.65 + tri(wpos + 0.21, w, noise_scale * 4.3) * 0.35;
	vec3 albedo = mix(snow_shade, snow_lit, clamp((drift - 0.5) * drift_amount * 2.0 + 0.65, 0.0, 1.0));
	vec3 cam = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float g = tri(wpos * 1.0 + normalize(cam - wpos) * 0.35, w, 2.7);
	float cut = 0.0;
	if (groove > 0.0 && abs(length(wpos) - groove_r) < groove_band) {
		vec2 t = texture(grooves, oct_uv(wpos)).rg;
		cut = smoothstep(0.25, 0.6, t.r) * clamp(t.g / max(t.r, 0.05) * 1.5, 0.0, 1.0) * groove;
		albedo = mix(albedo, snow_shade * 0.78, cut * 0.7);
		g *= 1.0 - cut;
	}
	ALBEDO = albedo;
	ROUGHNESS = roughness_amount;
	METALLIC = 0.0;
	SPECULAR = 0.2;
	EMISSION = albedo * glow + vec3(1.0) * smoothstep(0.78, 0.86, g) * sparkle * 0.6;
}
