class_name Planet
## The little round world: its size, where the snow islands are on it (everything else is ice,
## the user, 2026-12-19: "Theres too much snow most of the planet should be ice"), and the map
## from a point on it to the ice textures (an octahedral map of the whole sphere). Shared with
## tools/build_pond.py and tools/make_ice_textures.gd: keep ISLANDS and the formulas the same.
##
## The planet's centre is the origin. The penguin starts near the +Y pole.

const R_ICE := 22.0
## Gravity towards the centre (m/s^2). Floaty, for big cartoon jumps.
const GRAVITY := 22.0

## The snow islands: [theta (from +Y), phi (atan2(z, x)), radius in metres of arc, wobble seed].
## The first eight carry the trees; the rest are bare drifts.
const ISLANDS := [
	[0.62, 2.30, 4.6, 1.0], [0.80, -0.55, 5.0, 2.0], [1.38, 0.95, 4.0, 3.0], [1.52, 3.55, 5.4, 4.0],
	[1.92, -1.95, 4.2, 5.0], [2.30, 1.75, 4.5, 6.0], [2.62, -0.25, 3.6, 7.0], [2.95, 3.30, 4.0, 8.0],
	[0.42, -2.45, 1.7, 9.0], [1.05, 2.95, 2.1, 10.0], [1.15, -1.20, 1.5, 11.0], [1.85, -3.95, 1.9, 12.0],
	[2.05, 4.95, 1.6, 13.0], [2.70, 1.05, 1.5, 14.0],
]


static func dir_of(theta: float, phi: float) -> Vector3:
	return Vector3(sin(theta) * cos(phi), cos(theta), sin(theta) * sin(phi))


## An island's edge radius (metres of arc) in the direction `d` from its centre `c` (both unit).
static func island_radius(c: Vector3, radius: float, s: float, d: Vector3) -> float:
	var east := Vector3.UP.cross(c)
	if east.length() < 0.001:
		east = Vector3.RIGHT
	east = east.normalized()
	var north := c.cross(east)
	var a := atan2(d.dot(north), d.dot(east))
	return radius * (1.0 + 0.10 * sin(3.0 * a + s) + 0.06 * sin(5.0 * a + 2.0 * s))


## Metres from a point to the nearest island's edge: positive out on the ice, negative on snow.
## (The name is from when the ice was one pond; skater.gd and the bots read it as "inside the ice".)
static func inside_pond(p: Vector3) -> float:
	var d := p.normalized()
	var best := INF
	for isl: Array in ISLANDS:
		var c := dir_of(isl[0], isl[1])
		var dist := R_ICE * c.angle_to(d)
		if dist - isl[2] * 1.2 > best:
			continue
		best = minf(best, dist - island_radius(c, isl[2], isl[3], d))
	return best


## Where a point is in the ice textures: an octahedral map of the whole sphere into 0..1
## (the +Y half is the middle diamond, the -Y half folded into the corners).
static func ice_uv(p: Vector3) -> Vector2:
	var d := p / (absf(p.x) + absf(p.y) + absf(p.z) + 1e-9)
	var uv := Vector2(d.x, d.z)
	if d.y < 0.0:
		uv = Vector2((1.0 - absf(uv.y)) * signf(uv.x), (1.0 - absf(uv.x)) * signf(uv.y))
	return uv * 0.5 + Vector2(0.5, 0.5)


## The direction (unit) a point in the ice textures stands for: ice_uv's inverse.
static func uv_dir(uv: Vector2) -> Vector3:
	var f := uv * 2.0 - Vector2.ONE
	var n := Vector3(f.x, 1.0 - absf(f.x) - absf(f.y), f.y)
	if n.y < 0.0:
		var x := n.x
		n.x = (1.0 - absf(n.z)) * signf(x)
		n.z = (1.0 - absf(x)) * signf(n.z)
	return n.normalized()


## Texture pixels per metre on the ice around a point, for a map `size` pixels across.
static func px_per_m(p: Vector3, size: float) -> float:
	var d := p.normalized()
	var t := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
	var b := d.cross(t)
	var e := 0.05 / R_ICE
	var u0 := ice_uv(d)
	var du := (ice_uv(d + t * e) - u0).length() + (ice_uv(d + b * e) - u0).length()
	return du * 0.5 * size / 0.05
