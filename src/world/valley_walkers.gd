class_name ValleyWalkers
extends RefCounted
## What the valley's people do and where they walk: each one goes from one
## thing to the next along the paths, over the bridge to cross the river,
## and does it at a spot of its own (ValleyPlaces). Only where they are and
## what they do; how they look is someone else's.
##
## Someone with a job (their task's place) works there most of the time,
## moving from one spot of it to another, and now and then carries what they
## gathered to the storehouse or rests at home. Who goes to the mountains
## leaves the valley by the gate and comes back carrying. Someone without a
## job does as they please: meditates, strolls, sits by the lake, visits the
## hall, talks at home or sleeps in it. Nobody ever walks inside another: two
## who come too close are pushed apart.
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
## Nobody comes closer to anyone than this (metres between their middles).
const GAP := 0.7
## The jobs: the place each works at and the poses of the work there.
const JOBS := {
	"vein": {"place": "vein", "poses": ["kneel"], "time": Vector2(30, 60), "gathers": true},
	"fields": {"place": "fields", "poses": ["harvest", "water", "plant"], "time": Vector2(20, 45), "gathers": true},
	"gate": {"place": "gate", "poses": [], "time": Vector2(40, 90), "gathers": true},
	"guard": {"place": "guard", "poses": ["arms"], "time": Vector2(30, 60), "gathers": false},
	"hall": {"place": "hall", "poses": ["idle", "talk"], "time": Vector2(20, 40), "gathers": false},
	"house": {"place": "house", "poses": ["talk", "idle"], "time": Vector2(20, 40), "gathers": false},
}
## What someone without a job may do next, and how likely each is.
const PASTIMES := [
	{"place": "meditation", "poses": ["meditate"], "time": Vector2(40, 90), "chance": 0.35},
	{"place": "stroll", "poses": ["idle"], "time": Vector2(4, 10), "chance": 0.18},
	{"place": "lake", "poses": ["crouch", "idle"], "time": Vector2(20, 45), "chance": 0.12},
	{"place": "hall", "poses": ["idle", "talk"], "time": Vector2(10, 25), "chance": 0.1},
	{"place": "house", "poses": ["talk"], "time": Vector2(15, 30), "chance": 0.1},
	{"place": "house", "inside": true, "time": Vector2(40, 90), "chance": 0.1},
	{"place": "storehouse", "poses": ["idle"], "time": Vector2(5, 10), "chance": 0.05},
]
## For someone with a job, once done with a bout of work: how likely they
## carry their gatherings to the storehouse (if they gather), rest at home,
## and how long they stay at either.
const TO_STORE := 0.15
const TO_REST := 0.06
const STORE_TIME := Vector2(4, 8)
const REST_TIME := Vector2(15, 30)
## How much more likely the player is to meditate than anyone else.
const PLAYER_MEDITATES := 2.5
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
## How far apart the lanes are, and how many there are each way. Everyone
## keeps to the right of their way, so two going opposite ways never share a
## lane; on the bridge's narrow deck, one lane each way, by its middle.
const LANE := 0.45
const LANES := 2
const BRIDGE_LANE := 0.4
## How far ahead someone looks for others in their way, how quickly they
## step aside (a share of their pace), and how close they follow someone
## slower going their way.
const LOOK := 2.2
const DODGE := 0.8
const FOLLOW := 1.2
## After this long held up, someone goes on for a moment regardless.
const HELD_UP := 2.0
const PUSH_ON := 1.0


class Walker:
	var at: Vector2
	## The way being walked, and the next point of it.
	var route := PackedVector2Array()
	var next := 0
	var wait := 0.0
	var speed := SPEED
	## Sideways from the path's middle, metres (right of the way walked).
	var lane := 0.0
	var facing := Vector2(0, 1)
	## Their job (a key of JOBS), or "" to do as they please.
	var work := ""
	## Whether this is the player, who meditates more.
	var player := false
	## The place they are at or going to, the spot there (an index of its
	## spots) and what they do there: a pose, or inside a building.
	var place := ""
	var spot := -1
	var pose := "idle"
	var inside := false
	## Whether they carry something as they walk.
	var carrying := false
	# What they do on getting there: [pose, inside, wait].
	var _then: Array = []
	# Back from the mountains: to the storehouse next, carrying.
	var _bringing := false
	# How long they have been held up without moving on, and how long they
	# go on regardless after being held up too long.
	var _held_up := 0.0
	var _pushing_on := 0.0

	func moving() -> bool:
		return next < route.size()


var walkers: Array[Walker] = []
var _graph := AStar2D.new()
var _rng: RandomNumberGenerator
# Which walker holds each spot: {place: {spot: walker}}.
var _held := {}


func _init(rng: RandomNumberGenerator) -> void:
	_rng = rng
	_build_graph()


## Someone already at what they do: their job's work, or their own pastime.
## They go on from there after a while.
func add(work: String = "", player := false) -> Walker:
	var w := Walker.new()
	w.work = work if JOBS.has(work) else ""
	w.player = player
	w.speed = SPEED * _rng.randf_range(0.85, 1.15)
	w.lane = LANE * (1 + _rng.randi_range(0, LANES - 1))
	walkers.append(w)
	var act := _next_activity(w)
	var spot := _take_spot(w, act.place)
	var s: ValleyPlaces.Spot = spots(act.place)[spot]
	w.place = act.place
	w.spot = spot
	w.at = s.entry if act.inside else s.at
	w.facing = s.facing
	w.pose = act.pose
	w.inside = act.inside
	w.wait = _rng.randf_range(0.0, act.wait)
	return w


## The spots of a place.
func spots(place: String) -> Array:
	return ValleyPlaces.spots(place, func(p: Vector2) -> Vector2: return _graph.get_point_position(_graph.get_closest_point(p)))


## The points of the way from one point of the network to another.
func way(from: Vector2, to: Vector2) -> PackedVector2Array:
	return _graph.get_point_path(_graph.get_closest_point(from), _graph.get_closest_point(to))


## Moves everyone on by this many seconds.
func step(delta: float) -> void:
	for w in walkers:
		_step(w, delta)
	_keep_apart()


# Two who come closer than GAP are pushed apart along the line between them
# (sideways if they stand on the very same point): two walking, or two
# standing, each half the way; one walking past one standing, only the one
# walking, so nobody is shoved off what they are doing. A few rounds, so
# that a crowd settles too. Who is inside is not there.
func _keep_apart() -> void:
	for round in 3:
		for i in walkers.size():
			for j in range(i + 1, walkers.size()):
				var a := walkers[i]
				var b := walkers[j]
				if a.inside or b.inside:
					continue
				var d := b.at - a.at
				var n := d.length()
				if n >= GAP:
					continue
				var dir := d / n if n > 0.0001 else Vector2(1, 0).rotated(i * 2.4)
				var gap := GAP - n
				var share_a := 0.5
				if a.moving() != b.moving():
					share_a = 1.0 if a.moving() else 0.0
				# Never pushed onto something they may not stand on.
				var to_a := a.at - dir * gap * share_a
				var to_b := b.at + dir * gap * (1.0 - share_a)
				if ValleyPlaces.walkable(to_a) or not ValleyPlaces.walkable(a.at):
					a.at = to_a
				if ValleyPlaces.walkable(to_b) or not ValleyPlaces.walkable(b.at):
					b.at = to_b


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
			continue
		var dir := to / d
		var pace := left / delta
		var aside := _way_clear(w, dir) if w._pushing_on <= 0.0 else Vector2(0.0, w.speed)
		pace = minf(pace, aside.y)
		# Two waiting for each other would wait for ever: whoever is held up
		# too long goes on a moment regardless.
		w._pushing_on = maxf(0.0, w._pushing_on - delta)
		w._held_up = w._held_up + delta if pace < 0.05 else 0.0
		if w._held_up > HELD_UP:
			w._held_up = 0.0
			w._pushing_on = PUSH_ON
		var move := dir * pace * delta
		if aside.x != 0.0:
			move += Vector2(-dir.y, dir.x) * aside.x * DODGE * w.speed * delta
		# The way itself is always free to walk (paths, and clear lines to
		# the spots); a step aside off it only onto free ground: never into
		# a building, the water, the decor or the bridge's railings.
		w.at += move if ValleyPlaces.walkable(w.at + move) else dir * pace * delta
		left = 0.0
	if not w.moving():
		_arrive(w)


# Who is in w's way going along dir, and what w does about it: Vector2(the
# side to step to, +1 right of the way, -1 left, 0 none; the pace to keep).
# Someone coming the other way, or standing, within LOOK ahead and about as
# wide as two people sideways: step aside, away from them (both to their
# right when head on). Someone slower going the same way: follow at their
# pace, and stop short of them.
func _way_clear(w: Walker, dir: Vector2) -> Vector2:
	var right := Vector2(-dir.y, dir.x)
	var side := 0.0
	var pace := w.speed
	var nearest := LOOK
	for o in walkers:
		if o == w or o.inside:
			continue
		var rel := o.at - w.at
		var ahead := rel.dot(dir)
		if ahead <= 0.0 or ahead > LOOK:
			continue
		var across := rel.dot(right)
		if absf(across) > GAP + 0.15:
			continue
		if o.moving() and o.facing.dot(dir) > 0.85:
			if ahead < FOLLOW:
				pace = minf(pace, 0.0 if ahead < GAP + 0.1 else o.speed * 0.95)
			continue
		if ahead < nearest:
			nearest = ahead
			side = -signf(across) if absf(across) > 0.05 else 1.0
	return Vector2(side, pace)


# Got there: does what they came for.
func _arrive(w: Walker) -> void:
	var s: ValleyPlaces.Spot = spots(w.place)[w.spot]
	w.carrying = false
	w.pose = w._then[0]
	w.inside = w._then[1]
	w.wait = w._then[2]
	w.facing = s.facing
	if w.inside:
		w.at = s.entry


## What someone does next: a Dictionary {place, pose, inside, wait, carry}.
func _next_activity(w: Walker) -> Dictionary:
	if w._bringing:
		w._bringing = false
		return _act("storehouse", "idle", false, STORE_TIME, true)
	if not w.work.is_empty():
		var job: Dictionary = JOBS[w.work]
		var at_work: bool = w.place == job.place
		var roll := _rng.randf()
		if at_work and job.gathers and w.work != "gate" and roll < TO_STORE:
			return _act("storehouse", "idle", false, STORE_TIME, true)
		if at_work and roll > 1.0 - TO_REST and w.work != "house":
			return _act("house", "talk", false, REST_TIME, false)
		if w.work == "gate":
			# Out to the mountains, and back with what they found.
			w._bringing = true
			return _act("gate", "idle", true, job.time, false)
		var poses: Array = job.poses
		return _act(job.place, poses[_rng.randi_range(0, poses.size() - 1)], false, job.time, false)
	var total := 0.0
	for p: Dictionary in PASTIMES:
		total += _weight(w, p)
	var roll := _rng.randf() * total
	var pick: Dictionary = PASTIMES[-1]
	for p: Dictionary in PASTIMES:
		roll -= _weight(w, p)
		if roll <= 0.0:
			pick = p
			break
	var inside: bool = pick.get("inside", false)
	var poses: Array = pick.get("poses", ["idle"])
	return _act(pick.place, poses[_rng.randi_range(0, poses.size() - 1)], inside, pick.time, false)


func _weight(w: Walker, pastime: Dictionary) -> float:
	var c: float = pastime.chance
	return c * PLAYER_MEDITATES if w.player and pastime.place == "meditation" else c


func _act(place: String, pose: String, inside: bool, time: Vector2, carry: bool) -> Dictionary:
	return {"place": place, "pose": pose, "inside": inside, "wait": _rng.randf_range(time.x, time.y), "carry": carry}


# A free spot of the place for w (the one they hold, if at the place and it
# stays theirs), held from now; if all are held, any.
func _take_spot(w: Walker, place: String) -> int:
	_let_go(w)
	var all := spots(place)
	if all.is_empty():
		push_error("no spot at %s" % place)
		return -1
	var held: Dictionary = _held.get(place, {})
	var open: Array[int] = []
	for i in all.size():
		if not held.has(i):
			open.append(i)
	var i: int
	if open.is_empty():
		i = _rng.randi_range(0, all.size() - 1)
	elif ValleyPlaces.fills_from_middle(place):
		i = open[0]
	else:
		i = open[_rng.randi_range(0, open.size() - 1)]
	held[i] = w
	_held[place] = held
	return i


func _let_go(w: Walker) -> void:
	if w.spot != -1 and _held.has(w.place) and _held[w.place].get(w.spot) == w:
		(_held[w.place] as Dictionary).erase(w.spot)


## Who holds a spot of a place, or null.
func holder(place: String, spot: int) -> Walker:
	return _held.get(place, {}).get(spot)


func _set_off(w: Walker) -> void:
	var act := _next_activity(w)
	var from: ValleyPlaces.Spot = spots(w.place)[w.spot] if w.spot != -1 else null
	var spot := _take_spot(w, act.place)
	if spot == -1:
		w.wait = 5.0
		return
	var to: ValleyPlaces.Spot = spots(act.place)[spot]
	var route := PackedVector2Array([w.at])
	if act.place == w.place and ValleyPlaces.clear_line(w.at, to.at):
		# Within one place: straight over to the other spot.
		pass
	else:
		if from != null and w.at.distance_to(from.entry) > 0.01:
			route.append(from.entry)
		var start := from.entry if from != null else w.at
		route.append_array(way(start, to.entry))
		route.append(to.entry)
	route.append(to.at)
	w.route = _without_repeats(route)
	w.next = 1
	w.place = act.place
	w.spot = spot
	w.inside = false
	w.carrying = act.carry
	w._then = [act.pose, act.inside, act.wait]
	if not w.moving():
		_arrive(w)


static func _without_repeats(r: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in r:
		if out.is_empty() or out[-1].distance_to(p) > 0.01:
			out.append(p)
	return out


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
	var lane := w.lane if deck_height(r[i]) == null else minf(w.lane, BRIDGE_LANE)
	# Where the lane would brush something (a wall's corner by the path, a
	# lantern beside it), it narrows, down to the path's middle: the way
	# there from the last point and on to the next stays clear.
	var out := side.normalized()
	while lane > 0.01:
		var p := r[i] + out * lane
		var off := p - r[i]
		if _walkable_line(r[i - 1] + off, p) and _walkable_line(p, r[i + 1] + off):
			return p
		lane -= LANE * 0.5
	return r[i]


# Whether every point of the line from a to b, every half metre, can be walked.
static func _walkable_line(a: Vector2, b: Vector2) -> bool:
	var n := maxi(1, ceili(a.distance_to(b) / 0.5))
	for k in n + 1:
		if not ValleyPlaces.walkable(a.lerp(b, float(k) / n)):
			return false
	return true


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
