class_name ValleyWalkers
extends RefCounted
## Where the valley's people go: from building to building along the paths,
## over the bridge to cross the river, stopping a while at each. Only where
## they are; how they look is someone else's.
##
## The paths of ValleyLayout make one network: a branch that starts beside
## another path is joined to it, and LINKS join what the drawn paths leave
## apart. Everyone walks a little to one side of the path's middle, on its
## own lane, so two people on one path do not walk inside each other.

const L := preload("res://src/world/valley_layout.gd")

## Where each building is reached: the end of its path.
const DOORS := {
	"hall": Vector2(0, -31.6),
	"meditation": Vector2(-24, -22.5),
	"vein": Vector2(-28, -2.4),
	"storehouse": Vector2(9, -16.2),
	"fields": Vector2(31, 11.6),
	"house": Vector2(0, 37.0),
}
## Ways walked that are not drawn as paths: round the home's east side, from
## its gate to where the fields' path starts.
const LINKS := [
	[Vector2(0, 37.0), Vector2(12.2, 38.0), Vector2(12.4, 24.0), Vector2(10.9, 22)],
]
## A branch starting this close to another path joins it there.
const JOIN := 4.0
## Two path points this close are one.
const SAME := 0.3
const SPEED := 1.1
## How far apart the lanes are, and how many there are each way.
const LANE := 0.45
const LANES := 2
const WAIT := Vector2(4.0, 12.0)


class Walker:
	var at: Vector2
	## The way being walked, and the next point of it.
	var route := PackedVector2Array()
	var next := 0
	var going_to := ""
	var stands_at := ""
	var wait := 0.0
	var speed := SPEED
	## Sideways from the path's middle, metres (right of the way walked).
	var lane := 0.0
	var facing := Vector2(0, 1)

	func moving() -> bool:
		return next < route.size()


var walkers: Array[Walker] = []
var _graph := AStar2D.new()
var _rng: RandomNumberGenerator


func _init(rng: RandomNumberGenerator) -> void:
	_rng = rng
	_build_graph()


## Someone standing at a building's door, who will set off after a while.
func add(at_door: String) -> Walker:
	var w := Walker.new()
	w.at = DOORS[at_door]
	w.stands_at = at_door
	w.wait = _rng.randf_range(0.0, WAIT.y)
	w.speed = SPEED * _rng.randf_range(0.85, 1.15)
	w.lane = LANE * (1 + _rng.randi_range(0, LANES - 1)) * (1.0 if _rng.randf() < 0.5 else -1.0)
	walkers.append(w)
	return w


## The points of the way from one point of the network to another.
func way(from: Vector2, to: Vector2) -> PackedVector2Array:
	return _graph.get_point_path(_graph.get_closest_point(from), _graph.get_closest_point(to))


## Moves everyone on by this many seconds.
func step(delta: float) -> void:
	for w in walkers:
		_step(w, delta)


func _step(w: Walker, delta: float) -> void:
	if not w.moving():
		w.wait -= delta
		if w.wait <= 0.0:
			_set_off(w)
		return
	var left := w.speed * delta
	while left > 0.0 and w.moving():
		var target := _lane_point(w, w.next)
		var to := target - w.at
		var d := to.length()
		if d > 0.0001:
			w.facing = to / d
		if d <= left:
			w.at = target
			left -= d
			w.next += 1
		else:
			w.at += to / d * left
			left = 0.0
	if not w.moving():
		w.stands_at = w.going_to
		w.going_to = ""
		w.wait = _rng.randf_range(WAIT.x, WAIT.y)


func _set_off(w: Walker) -> void:
	var choices: Array = DOORS.keys().filter(func(d: String) -> bool: return d != w.stands_at)
	w.going_to = choices[_rng.randi_range(0, choices.size() - 1)]
	var route := way(DOORS[w.stands_at], DOORS[w.going_to])
	if route.size() < 2:
		# No way there: it stays and tries again later.
		push_error("no way from %s to %s" % [w.stands_at, w.going_to])
		w.going_to = ""
		w.wait = WAIT.x
		return
	w.route = route
	w.next = 1
	w.stands_at = ""


## Point i of a walker's way, moved sideways onto its lane: right of the way
## walked, along the bisector at a bend. The ends stay at the doors.
func _lane_point(w: Walker, i: int) -> Vector2:
	var r := w.route
	if i <= 0 or i >= r.size() - 1:
		return r[i]
	var a := (r[i] - r[i - 1]).normalized()
	var b := (r[i + 1] - r[i]).normalized()
	var side := Vector2(-a.y, a.x) + Vector2(-b.y, b.x)
	if side.length() < 0.001:
		side = Vector2(-a.y, a.x)
	return r[i] + side.normalized() * w.lane


## How high the ground a walker stands on is: the terrain's, or the bridge's
## deck while on it.
static func ground_height(p: Vector2, terrain: ValleyTerrain) -> float:
	var deck: Variant = deck_height(p)
	return deck if deck != null else terrain.height(p)


## The bridge deck's walking surface under a point, or null off the bridge.
## The deck's shape is the one build_bridge.py gives it, times the scale.
static func deck_height(p: Vector2) -> Variant:
	var d := p - L.BRIDGE
	if absf(d.x) > L.BRIDGE_WIDE or absf(d.y) > L.BRIDGE_HALF:
		return null
	var half := 3.9 * L.BRIDGE_SCALE
	var t := minf(absf(d.y) / half, 1.0)
	return L.BRIDGE_SCALE * (0.02 + (1.15 - 0.02) * 0.5 * (1.0 + cos(PI * t)))


func _build_graph() -> void:
	var lines: Array[PackedVector2Array] = []
	lines.append_array(L.paths())
	for link: Array in LINKS:
		lines.append(PackedVector2Array(link))
	# Over the bridge, from one bank's path to the other's.
	lines.append(PackedVector2Array([L.BRIDGE + Vector2(0, L.BRIDGE_HALF), L.BRIDGE - Vector2(0, L.BRIDGE_HALF)]))
	# Every branch start or end lying beside another line joins it there: that
	# point is added to the other line.
	for i in lines.size():
		for end in [0, lines[i].size() - 1]:
			var p: Vector2 = lines[i][end]
			for j in lines.size():
				if j == i:
					continue
				var joined := _join(lines[j], p)
				if not joined.is_empty():
					lines[j] = joined
	for line in lines:
		var prev := -1
		for p in line:
			var id := _point(p)
			if prev != -1 and prev != id:
				_graph.connect_points(prev, id)
			prev = id
	_connect_spurs()


## The line with the point nearest p put into it, if p is within JOIN of it
## (and not already one of its points); else empty.
func _join(line: PackedVector2Array, p: Vector2) -> PackedVector2Array:
	var best := INF
	var at := -1
	var q := Vector2.ZERO
	for k in line.size() - 1:
		var c := Geometry2D.get_closest_point_to_segment(p, line[k], line[k + 1])
		if c.distance_to(p) < best:
			best = c.distance_to(p)
			at = k
			q = c
	if best > JOIN:
		return PackedVector2Array()
	for v in line:
		if v.distance_to(q) < SAME:
			# Already a point of it: the start joins there through _point().
			var out := line.duplicate()
			return out if v.distance_to(p) < SAME else _with_spur(out, v, p)
	var out := line.duplicate()
	out.insert(at + 1, q)
	return _with_spur(out, q, p)


# The line keeps its shape; the join from q to p is a separate spur made
# when the graph is built, by noting it here.
var _spurs: Array = []


func _with_spur(line: PackedVector2Array, q: Vector2, p: Vector2) -> PackedVector2Array:
	if q.distance_to(p) >= SAME:
		_spurs.append([q, p])
	return line


func _point(p: Vector2) -> int:
	if _graph.get_point_count() > 0:
		var near := _graph.get_closest_point(p)
		if _graph.get_point_position(near).distance_to(p) < SAME:
			return near
	var id := _graph.get_available_point_id()
	_graph.add_point(id, p)
	return id


## Joins the spurs noted while building (called once the lines are in).
func _connect_spurs() -> void:
	for s: Array in _spurs:
		var a := _point(s[0])
		var b := _point(s[1])
		if a != b:
			_graph.connect_points(a, b)
