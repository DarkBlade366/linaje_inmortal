class_name ValleyWalkers
extends RefCounted
## Where the valley's people go: from building to building along the paths,
## over the bridge to cross the river, stopping a while at each. Only where
## they are; how they look is someone else's.
##
## Someone with a work place (their task's building) goes there and stays,
## now and then taking what they gather to the storehouse or going home a
## while, and back. Someone without one wanders from door to door. Each
## stands at their own spot by a door, and nobody ever walks inside another:
## two who come too close are pushed apart.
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
	# Out of the valley by the front gate, to the mountains.
	"gate": Vector2(3, 46),
	# The bridge's north end, where the guard stands.
	"guard": Vector2(-2, -7.6),
}
## The building each door belongs to, to stand off its walls.
const DOOR_SITES := {
	"hall": "hall", "meditation": "meditation", "vein": "vein",
	"storehouse": "storehouse", "fields": "fields", "house": "house",
}
## Nobody comes closer to anyone than this (metres between their middles).
const GAP := 0.7
## How long someone stays at their work before thinking of going somewhere,
## and the chances then of taking their harvest to the storehouse (for
## those who gather) or of going home a while.
const WORK_WAIT := Vector2(25.0, 70.0)
const TO_STORE := 0.3
const TO_HOME := 0.15
## Who gathers something to carry to the storehouse.
const GATHERERS := ["vein", "fields", "gate"]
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
	## The door of their work, or "" to wander.
	var work := ""
	## Where they stand at a door, from its point: their own spot.
	var spot := Vector2.ZERO

	func moving() -> bool:
		return next < route.size()


var walkers: Array[Walker] = []
var _graph := AStar2D.new()
var _rng: RandomNumberGenerator


func _init(rng: RandomNumberGenerator) -> void:
	_rng = rng
	_build_graph()


## Someone standing at a building's door, who will set off after a while.
## With a work door they keep to it (see the class); without, they wander.
func add(at_door: String, work: String = "") -> Walker:
	var w := Walker.new()
	w.work = work if DOORS.has(work) else ""
	w.spot = _spot_for(walkers.size())
	w.at = DOORS[at_door] + _spot_offset(at_door, w.spot)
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
	_keep_apart()


# Two who come closer than GAP are pushed apart, each half the way, along
# the line between them (sideways if they stand on the very same point).
# A few rounds, so that a crowd at a door settles too.
func _keep_apart() -> void:
	for round in 3:
		for i in walkers.size():
			for j in range(i + 1, walkers.size()):
				var a := walkers[i]
				var b := walkers[j]
				var d := b.at - a.at
				var n := d.length()
				if n >= GAP:
					continue
				var dir := d / n if n > 0.0001 else Vector2(1, 0).rotated(i * 2.4)
				var push := (GAP - n) * 0.5
				a.at -= dir * push
				b.at += dir * push


## A spot of its own for the k-th person at a door: on rings round it, so up
## to six stand on the first ring, twelve on the second...
static func _spot_for(k: int) -> Vector2:
	var ring := 1 + k / 6
	var angle := TAU * float(k % 6) / 6.0 + ring * 0.5
	return Vector2(cos(angle), sin(angle)) * (0.4 + 0.9 * ring)


## The spot moved off the building's wall: a door on a building's edge has
## its people stand in front of it, not inside.
static func _spot_offset(door: String, spot: Vector2) -> Vector2:
	if not DOOR_SITES.has(door):
		return spot
	var site := L.site(DOOR_SITES[door])
	var out: Vector2 = ((DOORS[door] as Vector2) - site.rect().get_center()).normalized()
	# Half the ring turned to face out of the building.
	return out * (spot.length() + 0.6) + out.orthogonal() * spot.dot(out.orthogonal())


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
		var at_work := not w.work.is_empty() and w.stands_at == w.work
		w.wait = _rng.randf_range(WORK_WAIT.x, WORK_WAIT.y) if at_work else _rng.randf_range(WAIT.x, WAIT.y)


func _set_off(w: Walker) -> void:
	w.going_to = _next_door(w)
	if w.going_to == w.stands_at:
		# Staying a while longer at work.
		w.going_to = ""
		w.wait = _rng.randf_range(WORK_WAIT.x, WORK_WAIT.y)
		return
	var route := way(DOORS[w.stands_at], DOORS[w.going_to])
	if route.size() < 2:
		# No way there: it stays and tries again later.
		push_error("no way from %s to %s" % [w.stands_at, w.going_to])
		w.going_to = ""
		w.wait = WAIT.x
		return
	# From where they stand to the way, and at the end to their own spot.
	route[0] = w.at
	route.append(DOORS[w.going_to] + _spot_offset(w.going_to, w.spot))
	w.route = route
	w.next = 1
	w.stands_at = ""


## Where someone goes next: to their work if away from it; from their work,
## now and then to the storehouse with what they gathered or home a while,
## else they stay; wandering, any other door.
func _next_door(w: Walker) -> String:
	if not w.work.is_empty():
		if w.stands_at != w.work:
			return w.work
		var roll := _rng.randf()
		if w.work in GATHERERS and roll < TO_STORE:
			return "storehouse"
		if roll > 1.0 - TO_HOME and w.work != "house":
			return "house"
		return w.work
	var choices: Array = DOORS.keys().filter(func(d: String) -> bool: return d != w.stands_at)
	return choices[_rng.randi_range(0, choices.size() - 1)]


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
