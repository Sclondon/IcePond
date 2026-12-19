class_name Planet
## The little round world: its size, where the frozen pond is on it, and the map from a point on
## it to the ice textures. Shared with tools/build_pond.py (keep the numbers the same).
##
## The planet's centre is the origin. The pond is centred on the +Y pole. theta is the angle
## from +Y, phi = atan2(z, x).

const R_ICE := 22.0
## Gravity towards the centre (m/s^2). Floaty, for big cartoon jumps.
const GRAVITY := 22.0


static func theta_of(p: Vector3) -> float:
	return acos(clampf(p.y / maxf(p.length(), 0.0001), -1.0, 1.0))


static func phi_of(p: Vector3) -> float:
	return atan2(p.z, p.x)


## The pond's edge, as an angle from the pole, in the direction phi.
static func pond_angle(phi: float) -> float:
	var e := 1.0 / sqrt(pow(cos(phi) / 0.85, 2.0) + pow(sin(phi) / 0.65, 2.0))
	return e * (1.0 + 0.06 * sin(3.0 * phi + 0.7) + 0.04 * sin(5.0 * phi + 2.1))


## Metres inside the pond's edge (negative outside).
static func inside_pond(p: Vector3) -> float:
	return (pond_angle(phi_of(p)) - theta_of(p)) * R_ICE


## Where a point is in the ice textures (0..1 over theta < 1 radian).
static func ice_uv(p: Vector3) -> Vector2:
	var t := theta_of(p)
	var f := phi_of(p)
	return Vector2(0.5 + 0.5 * t * cos(f), 0.5 + 0.5 * t * sin(f))
