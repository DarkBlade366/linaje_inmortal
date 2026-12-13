extends RefCounted
## Prototype: where everything of the first realm's valley lies, in metres.
## Seen from the camera: x to the right, z towards the viewer (the far side
## of the valley is -z). Taken from art_bases/map/valley_concept_2.jpeg.

## The Hall of Lamps, on a gentle rise at the back.
const HALL := Vector2(0.0, -24.0)
const HALL_RISE := 2.0
## The clearing where the meditation hall will be built, on a shelf to the left.
const SHELF := Vector2(-12.0, -15.0)
const SHELF_RISE := 2.6
## The mouth of the spirit-stone vein, cut into the hill on the left.
const MINE := Vector2(-19.0, -6.0)
## The storehouse, between the hall and the stream.
const STORE := Vector2(6.5, -10.0)
## The family's home: a courtyard closed by three houses and a wall.
const HOME := Vector2(0.0, 13.5)
const HOME_SIZE := Vector2(17.0, 11.0)
## The herb terraces step up towards the back, their stone walls facing the
## viewer: the lowest at TERRACE_Z, each next one TERRACE_STEP further back.
const TERRACE_X := Vector2(12.0, 28.0)
const TERRACE_Z := 16.0
const TERRACE_STEP := 4.5
const TERRACE_RISE := 1.2
const TERRACE_COUNT := 4
## The bridge where the main path crosses the stream.
const BRIDGE := Vector2(-3.4, -1.6)


static func stream() -> PackedVector2Array:
	return PackedVector2Array([Vector2(34, -34), Vector2(26, -24), Vector2(18, -14),
		Vector2(10, -6), Vector2(2, -2.2), Vector2(-6, -1.2), Vector2(-14, 2.5),
		Vector2(-22, 8.5), Vector2(-30, 11), Vector2(-42, 12)])


static func paths() -> Array[PackedVector2Array]:
	return [
		# From the home's back gate, over the bridge, up to the hall's steps.
		PackedVector2Array([Vector2(0, 7.5), Vector2(-1.8, 2.5), BRIDGE, Vector2(-2.6, -6),
			Vector2(-0.8, -11), Vector2(0, -15.5)]),
		# The front gate out of the valley.
		PackedVector2Array([Vector2(0, 19.5), Vector2(-2.5, 25), Vector2(-6, 31), Vector2(-9, 40)]),
		# To the vein.
		PackedVector2Array([Vector2(-2.6, -6), Vector2(-9, -7.2), Vector2(-15.5, -6.2)]),
		# To the meditation shelf.
		PackedVector2Array([Vector2(-0.8, -11), Vector2(-5, -13.5), Vector2(-9, -15)]),
		# To the storehouse.
		PackedVector2Array([Vector2(-0.8, -11), Vector2(4, -10.2)]),
		# To the terraces.
		PackedVector2Array([Vector2(8.5, 9), Vector2(11, 12.5), Vector2(14, 15.5)]),
	]


## Distance from a point to the nearest segment of a line.
static func dist_to(line: PackedVector2Array, p: Vector2) -> float:
	var best := INF
	for i in line.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])
		best = minf(best, p.distance_to(q))
	return best


static var _paths: Array[PackedVector2Array] = paths()
static var _stream: PackedVector2Array = stream()


static func stream_dist(p: Vector2) -> float:
	return dist_to(_stream, p)


static func path_dist(p: Vector2) -> float:
	var best := INF
	for line in _paths:
		best = minf(best, dist_to(line, p))
	return best


static func in_home(p: Vector2, inset: float = 0.0) -> bool:
	var half := HOME_SIZE * 0.5 - Vector2(inset, inset)
	return absf(p.x - HOME.x) < half.x and absf(p.y - HOME.y) < half.y


static func in_terraces(p: Vector2) -> bool:
	return p.x > TERRACE_X.x + 1.0 and p.x < TERRACE_X.y - 1.0 \
		and p.y < TERRACE_Z - 0.6 and p.y > TERRACE_Z - TERRACE_STEP * TERRACE_COUNT


## 0 below a, 1 above b, smooth between (b may be less than a).
static func ss(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
