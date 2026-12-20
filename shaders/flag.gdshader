shader_type spatial;
render_mode cull_disabled;

// The slalom gates' little pennants (tools/build_props.py gate_flag: UV.x 0 at the pole .. 1 at
// the tip). Only the ripple is live; colour is a plain uniform (one per gate's material), lit up
// gold once the gate is passed.

uniform vec3 colour : source_color = vec3(0.86, 0.16, 0.18);
uniform vec3 lit_colour : source_color = vec3(1.0, 0.82, 0.25);
uniform float lit : hint_range(0.0, 1.0) = 0.0;
// How fast and how far it ripples (metres at the tip).
uniform float speed = 7.0;
uniform float amount = 0.07;

void vertex() {
	float x = UV.x;
	float phase = NODE_POSITION_WORLD.x * 1.7 + NODE_POSITION_WORLD.z * 1.3;
	VERTEX.z += sin(TIME * speed - x * 6.0 + phase) * amount * x;
	VERTEX.y += sin(TIME * speed * 0.7 - x * 4.0 + phase) * amount * 0.3 * x;
}

void fragment() {
	vec3 c = mix(colour, lit_colour, lit);
	ALBEDO = c;
	EMISSION = lit_colour * lit * 0.9;
	ROUGHNESS = 0.8;
}
