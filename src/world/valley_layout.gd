class_name ValleyLayout
extends RefCounted
## Where everything of the first realm's valley lies, in metres, in Godot's
## axes seen from the map's camera: x to the right, z towards the viewer
## (the far side of the valley is -z), y up. Follows the painted plan
## art_bases/map/valley_concept_2.jpeg: the Hall of Lamps on a rise at the
## back, the meditation place on a shelf to the left, the vein cut into a hill
## on the left, the storehouse in the middle, the herb fields on the right,
## the family's home at the front; a river runs from the back right to a lake
## at the front left, crossed by the stone bridge on the main path.

## A piece's site: its centre, its footprint as the corners' offsets from the
## centre (measured from the built model, its front facing +z) and the height
## of the flat pad it stands on.
class Site:
	var name: String
	var centre: Vector2
	var lo: Vector2
	var hi: Vector2
	var rise: float

	func _init(p_name: String, p_centre: Vector2, p_lo: Vector2, p_hi: Vector2, p_rise: float = 0.0) -> void:
		name = p_name
		centre = p_centre
		lo = p_lo
		hi = p_hi
		rise = p_rise

	func rect() -> Rect2:
		return Rect2(centre + lo, hi - lo)

	## Distance from a point to the footprint (0 on it or inside).
	func distance(p: Vector2) -> float:
		var r := rect()
		var d := Vector2(maxf(maxf(r.position.x - p.x, 0.0), p.x - r.end.x),
			maxf(maxf(r.position.y - p.y, 0.0), p.y - r.end.y))
		return d.length()


## The bridge is the booth's model made bigger, so its arch spans a real river.
const BRIDGE_SCALE := 1.4
## Its middle; it spans along z (the model spans along x: turn it 90 degrees).
const BRIDGE := Vector2(-2.0, 1.0)
## Half its length with the paved approaches, and half its width.
const BRIDGE_HALF := 6.1 * BRIDGE_SCALE
const BRIDGE_WIDE := 0.95 * BRIDGE_SCALE
## Where the deck meets the ground, from the middle.
const BRIDGE_LAND := 3.9 * BRIDGE_SCALE
## Half the span of the arch's opening.
const ARCH_HALF := 1.45 * BRIDGE_SCALE

## The river's bed is flat out to RIVER_HALF from its line, then the banks
## climb to the ground over RIVER_BANK. The lake is the same around its centre.
const RIVER_HALF := 2.0
const RIVER_BANK := 2.6
const LAKE := Vector2(-30.0, 22.0)
const LAKE_R := 8.0
## The ground along the water is level at 0; the bed lies BED_Y and the
## water's surface WATER_Y below it.
const BED_Y := -1.4
const WATER_Y := -0.7

## The valley's floor: an ellipse; outside it the mountains rise.
const FLOOR_CENTRE := Vector2(0.0, -6.0)
const FLOOR_RADII := Vector2(58.0, 52.0)


static func sites() -> Array[Site]:
	return [
		Site.new("hall", Vector2(0.0, -40.0), Vector2(-6.6, -5.1), Vector2(6.6, 8.1), 2.0),
		Site.new("meditation", Vector2(-24.0, -30.0), Vector2(-9.1, -11.6), Vector2(9.1, 7.1), 2.6),
		Site.new("vein", Vector2(-30.0, -8.0), Vector2(-7.5, -8.1), Vector2(7.5, 5.2)),
		Site.new("storehouse", Vector2(9.0, -21.0), Vector2(-4.6, -3.4), Vector2(4.4, 4.3)),
		Site.new("fields", Vector2(36.0, 4.0), Vector2(-9.6, -12.6), Vector2(10.4, 7.2)),
		Site.new("house", Vector2(0.0, 26.0), Vector2(-10.6, -9.6), Vector2(10.6, 10.4)),
	]


static func site(site_name: String) -> Site:
	for s in sites():
		if s.name == site_name:
			return s
	return null


## The bridge's footprint, as a site (on the level ground at the river).
static func bridge_site() -> Site:
	return Site.new("bridge", BRIDGE, Vector2(-BRIDGE_WIDE, -BRIDGE_HALF), Vector2(BRIDGE_WIDE, BRIDGE_HALF))


## The river's line, from where it comes out of the mountains at the back
## right, past the bridge (level along x there), into the lake and out.
static func river() -> PackedVector2Array:
	return PackedVector2Array([Vector2(52, -48), Vector2(36, -36), Vector2(24, -24), Vector2(18, -10),
		Vector2(12, -2), Vector2(4, 1), Vector2(-8, 1), Vector2(-18, 5), Vector2(-26, 15), LAKE,
		Vector2(-40, 26), Vector2(-62, 30)])


static func paths() -> Array[PackedVector2Array]:
	var south := BRIDGE + Vector2(0, BRIDGE_HALF)
	var north := BRIDGE - Vector2(0, BRIDGE_HALF)
	return [
		# From the home's gate, round its west side, to the bridge.
		PackedVector2Array([Vector2(0, 37.0), Vector2(-8, 38.5), Vector2(-13.5, 33), Vector2(-13.5, 20),
			Vector2(-8, 13), south]),
		# From the bridge up to the Hall's steps.
		PackedVector2Array([north, Vector2(-2.5, -14), Vector2(-1, -24), Vector2(0, -31.6)]),
		# The front gate out of the valley.
		PackedVector2Array([Vector2(0, 37.0), Vector2(3, 46), Vector2(6, 58)]),
		# To the vein's mouth.
		PackedVector2Array([Vector2(-2.3, -11), Vector2(-12, -7), Vector2(-22, -2.4), Vector2(-28, -2.4)]),
		# To the meditation place.
		PackedVector2Array([Vector2(-1.5, -20), Vector2(-9, -21), Vector2(-24, -22.5)]),
		# To the storehouse.
		PackedVector2Array([Vector2(-1.2, -22), Vector2(4, -15.5), Vector2(9, -16.2)]),
		# From the home's east side to the herb fields.
		PackedVector2Array([Vector2(10.9, 22), Vector2(20, 15), Vector2(31, 11.6)]),
	]


## Distance from a point to the nearest segment of a line.
static func dist_to(line: PackedVector2Array, p: Vector2) -> float:
	var best := INF
	for i in line.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])
		best = minf(best, p.distance_to(q))
	return best


static var _river: PackedVector2Array = river()
static var _paths: Array[PackedVector2Array] = paths()


static func river_dist(p: Vector2) -> float:
	return dist_to(_river, p)


## Direction of the river's segment nearest a point (unit, either way).
static func river_tangent(p: Vector2) -> Vector2:
	var best := INF
	var dir := Vector2.ZERO
	for i in _river.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, _river[i], _river[i + 1])
		if p.distance_to(q) < best:
			best = p.distance_to(q)
			dir = (_river[i + 1] - _river[i]).normalized()
	return dir


## How far a point is from the water's bed edge: negative over the flat bed,
## between 0 and RIVER_BANK on the banks, more on dry ground.
static func water_dist(p: Vector2) -> float:
	return minf(river_dist(p) - RIVER_HALF, p.distance_to(LAKE) - lake_radius(p - LAKE))


## The lake's radius towards a direction: LAKE_R give or take a quarter, so
## its shore wanders instead of drawing a circle.
static func lake_radius(dir: Vector2) -> float:
	var a := dir.angle()
	return LAKE_R * (1.0 + 0.16 * sin(3.0 * a + 0.7) + 0.08 * sin(5.0 * a + 2.1))


static func path_dist(p: Vector2) -> float:
	var best := INF
	for line in _paths:
		best = minf(best, dist_to(line, p))
	return best


## How far outside the valley's floor a point is (0 on it).
static func outside(p: Vector2) -> float:
	return maxf(((p - FLOOR_CENTRE) / FLOOR_RADII).length() - 1.0, 0.0)


## 0 below a, 1 above b, smooth between (b may be less than a).
static func ss(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
