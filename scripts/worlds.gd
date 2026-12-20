class_name Worlds
## Every planetoid in the little galaxy (see CLAUDE.md, "Decision: the galaxy"): where its centre is,
## how big its ice is, and where its snow is. Body 0 is the home planet (Planet: centre at the
## origin). A penguin is always on one body (`Skater.body`): down is toward that body's centre.
## Launch stars carry it from one to another (`Launchers`).
##
## Kept in step with tools/build_planetoids.py (centres, radii, islands, ramps).

## name, centre, ice radius, and for the snowy one its islands: [theta, phi, radius m, wobble seed]
## (the same form as Planet.ISLANDS).
const BODIES := [
	{"name": "home", "centre": Vector3.ZERO, "r": 22.0},
	{"name": "rink", "centre": Vector3(46.0, 52.0, -40.0), "r": 8.0},
	{"name": "ridges", "centre": Vector3(-58.0, 40.0, 38.0), "r": 13.0},
	{"name": "garden", "centre": Vector3(34.0, 30.0, 66.0), "r": 12.0,
		"islands": [[0.5, 0.3, 2.6, 1.0], [1.2, 2.4, 3.0, 2.0], [1.9, -1.0, 2.4, 3.0], [2.6, 1.5, 2.8, 4.0],
			[1.4, -2.6, 2.2, 5.0], [0.9, 4.4, 1.8, 6.0]]},
]

## The ridges' kicker ramps: [theta, phi, heading (radians from east toward north)]: each rises over
## 3 m toward its point and drops off there, launching along the heading (build_planetoids.py RAMPS).
const RAMPS := [[0.35, 0.0, 0.0], [1.1, 1.9, 1.2], [1.6, -1.3, 2.6], [2.2, 3.0, 0.4], [2.7, -2.4, 4.0]]

## Phones in a browser (iPhone and Android web, or --lowmem): smaller maps and shadows, so the page
## fits in the memory a phone gives a tab (see CLAUDE.md, "Decision: memory on phones"). Set by main.
static var low_mem := false

## Each body's trails in its ice (set by the scene; IceTrails), by body number.
static var trails: Array = []


static func centre(b: int) -> Vector3:
	return BODIES[b]["centre"]


static func radius(b: int) -> float:
	return BODIES[b]["r"]


## Metres from a world point to the nearest snow's edge on body b: positive on ice.
static func edge(b: int, p: Vector3) -> float:
	if b == 0:
		return Planet.inside_pond(p)
	var isl: Array = BODIES[b].get("islands", [])
	if isl.is_empty():
		return 99.0
	var d := (p - centre(b)).normalized()
	var r := radius(b)
	var best := INF
	for i: Array in isl:
		var c := Planet.dir_of(i[0], i[1])
		best = minf(best, r * c.angle_to(d) - Planet.island_radius(c, i[2], i[3], d))
	return best


## The body whose ground is nearest a world point.
static func nearest(p: Vector3) -> int:
	var best := 0
	var gap := INF
	for b in BODIES.size():
		var g := (p - centre(b)).length() - radius(b)
		if g < gap:
			gap = g
			best = b
	return best
