shader_type spatial;
// The frozen pond's ice, see-through to what is frozen under it (see CLAUDE.md, "Decision: the
// ice"). The ice is a thin clear shell over real models (the bed, fish, weed, the mitten);
// this shader only draws the shell: its tint, a fresnel sheen, and the markings painted once
// into ice_marks.png (cracks, bubbles, frost, powder), read at several depths along the view
// ray, so bubbles hang just under the surface and cracks sit deeper and slide with parallax.
// Works on the curved pond: depths go along the planet's normal and every read goes through
// the pond's own map (Planet.ice_uv). Cloudy and clear patches come from a painted fog map;
// the feet's trails from a live render target (IceTrails) that fades them over time.

render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform sampler2D marks : filter_linear_mipmap, repeat_disable;
uniform sampler2D scratches : filter_linear, repeat_disable;
// How milky the ice is, painted once (tools/make_ice_textures.gd): 0 clear, 1 cloudy.
uniform sampler2D fog_map : filter_linear_mipmap, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

group_uniforms Colour;
uniform vec3 clear_ice : source_color = vec3(0.08, 0.46, 0.95);
uniform vec3 deep_ice : source_color = vec3(0.01, 0.16, 0.62);
// The colour of cloudy ice, and how much the fog map clouds it (0 none, 1 fully milky).
uniform vec3 milky_col : source_color = vec3(0.74, 0.87, 0.98);
uniform float milkiness : hint_range(0.0, 1.0) = 0.85;
// The trails' groove colour: pale where the ice is cut.
uniform vec3 groove_col : source_color = vec3(0.88, 0.95, 1.0);
uniform vec3 frost_col : source_color = vec3(0.93, 0.97, 1.0);
uniform vec3 crack_col : source_color = vec3(0.86, 0.96, 1.0);
uniform vec3 sheen_low : source_color = vec3(1.0, 0.74, 0.52);
uniform vec3 sheen_high : source_color = vec3(0.55, 0.62, 0.95);

group_uniforms Clearness;
// How see-through the ice is looking straight down (0 clear, 1 solid), and at a glancing look.
uniform float straight_down : hint_range(0.0, 1.0) = 0.5;
uniform float glancing : hint_range(0.0, 1.0) = 0.8;
// How strong the sky's sheen is at a glancing look.
uniform float sheen : hint_range(0.0, 2.0) = 0.55;

group_uniforms Depths;
// How far under the surface each layer sits (metres).
uniform float bubble_depth = 0.08;
uniform float crack_depth = 0.32;
uniform float deep_depth = 0.85;
uniform float crack_strength : hint_range(0.0, 1.0) = 0.75;
uniform float bubble_strength : hint_range(0.0, 1.0) = 0.85;
uniform float scratch_strength : hint_range(0.0, 4.0) = 1.6;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 pond_uv(vec3 p) {
	float t = acos(clamp(p.y / length(p), -1.0, 1.0));
	float f = atan(p.z, p.x);
	return vec2(0.5) + 0.5 * t * vec2(cos(f), sin(f));
}

// Where the view ray through this point is, depth metres under the surface, in the map.
vec2 under(vec3 p, vec3 to_cam, vec3 n, float depth) {
	float c = max(dot(to_cam, n), 0.2);
	return pond_uv(p - to_cam * (depth / c));
}

void fragment() {
	vec3 cam = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 to_cam = normalize(cam - wpos);
	vec3 n = normalize(wpos);
	float facing = clamp(dot(to_cam, n), 0.0, 1.0);
	float fres = pow(1.0 - facing, 3.0);

	vec2 uv = pond_uv(wpos);
	vec4 top = texture(marks, uv);
	float bub = texture(marks, under(wpos, to_cam, n, bubble_depth)).g;
	float crack = texture(marks, under(wpos, to_cam, n, crack_depth)).r;
	float deep = texture(marks, vec2(1.0) - under(wpos, to_cam, n, deep_depth)).r;   // a second set, turned round
	float scratch = clamp(texture(scratches, uv).r * scratch_strength, 0.0, 1.0);
	float grain = texture(noise_tex, uv * 9.0).r;
	// cloudy patches, read a little under the surface so they sit inside the ice
	float fog = texture(fog_map, under(wpos, to_cam, n, 0.15)).r * milkiness;

	vec3 col = mix(clear_ice, deep_ice, 0.35 + 0.35 * grain);
	// clear patches: a deep blue you see down through; cloudy ones: milky and near solid
	float a = mix(straight_down, glancing, fres);
	col = mix(col, milky_col, fog);
	a = mix(a, 0.92, fog * 0.85);
	col = mix(col, crack_col * 0.8, deep * 0.45);
	a = max(a, deep * 0.4);
	col = mix(col, crack_col, crack * crack_strength);
	a = max(a, crack * crack_strength * 0.9);
	col = mix(col, vec3(1.0), bub * bubble_strength);
	a = max(a, bub * bubble_strength);
	float frost = clamp(top.b + top.a * 0.3, 0.0, 1.0);
	col = mix(col, frost_col, frost);
	a = mix(a, 1.0, frost * 0.95);
	// the feet's trails: pale cut lines, a touch rough
	col = mix(col, groove_col, scratch * 0.85);
	a = mix(a, 1.0, scratch * 0.7);
	frost = max(frost, scratch * 0.5);

	// the sky's glow in the ice: warm low down, cool overhead, strongest at a glancing look
	vec3 r = reflect(-to_cam, n);
	vec3 sky = mix(sheen_low, sheen_high, smoothstep(0.0, 0.7, dot(r, n)));
	ALBEDO = col;
	EMISSION = sky * fres * sheen * (1.0 - frost);
	ALPHA = clamp(a, 0.0, 1.0);
	ROUGHNESS = mix(0.06, 0.75, frost);
	SPECULAR = 0.65;
	METALLIC = 0.0;
}
