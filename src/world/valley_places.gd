class_name ValleyPlaces
extends RefCounted
## Where in the valley people do things: the spots they stand, sit or kneel
## at for each place, and the point of the paths each spot is reached from.
## Only free ground makes a spot: never inside a building, the vein's mound,
## the water, on the bridge or on a tree, rock or lantern. A spot is reached
## in a straight line from its point of the paths, and that line is free too.

const L := preload("res://src/world/valley_layout.gd")

## The buildings nobody stands in, and how far off their walls they keep.
const SOLID := ["hall", "storehouse", "house", "vein"]
const WALL_GAP := 0.8
## How far from the water and from a piece of decor's middle.
const WATER_GAP := 0.8
const DECOR_GAP := 1.1
## How far apart two spots of one place are.
const STEP := 1.6
## How far off the paths' middle a spot is (but a stroll's stops, on them):
## who stands still does not stand where others walk.
const PATH_GAP := 1.6

## Each place: where it is reached from (a door of ValleyWalkers, or "" for
## the nearest point of the paths), how its spots are laid ("area" over its
## open ground, "front" in a band before its door, "ring" round a point,
## "shore" along the lake, "paths" on the paths themselves, "door" the door
## alone) and which way people there face ("site" its middle, "lake" the
## lake, or a fixed direction).
const PLACES := {
	"meditation": {"door": "meditation", "lay": "area", "face": Vector2(0, -1), "fill": "middle"},
	"fields": {"door": "fields", "lay": "area", "face": "rows"},
	"vein": {"door": "vein", "lay": "front", "face": "site"},
	"hall": {"door": "hall", "lay": "front", "face": "site"},
	"house": {"door": "house", "lay": "front", "face": "site"},
	"storehouse": {"door": "storehouse", "lay": "front", "face": "site"},
	"guard": {"door": "guard", "lay": "ring", "face": Vector2(0, 1)},
	"lake": {"door": "", "lay": "shore", "face": "lake"},
	"stroll": {"door": "", "lay": "paths", "face": "way"},
	"gate": {"door": "gate", "lay": "door", "face": Vector2(0, 1)},
}

static var _spots := {}
static var _decor: Array = []


## A spot: where to stand, the point of the paths it is reached from, and
## which way to face there.
class Spot:
	var at: Vector2
	var entry: Vector2
	var facing: Vector2

	func _init(p_at: Vector2, p_entry: Vector2, p_facing: Vector2) -> void:
		at = p_at
		entry = p_entry
		facing = p_facing


## Whether someone may stand at p.
static func open_ground(p: Vector2) -> bool:
	if L.outside(p) > 0.0 or L.water_dist(p) < WATER_GAP:
		return false
	var b := p - L.BRIDGE
	if absf(b.x) < L.BRIDGE_WIDE + 0.4 and absf(b.y) < L.BRIDGE_HALF:
		return false
	for s: String in SOLID:
		if L.site(s).rect().grow(WALL_GAP).has_point(p):
			return false
	for d: Vector2 in _decor_points():
		if d.distance_to(p) < DECOR_GAP:
			return false
	return true


## How far a walker's middle keeps from a piece of decor's middle, from a
## building's walls and from the bridge's railings.
const DECOR_BODY := 0.55
const WALL_BODY := 0.15
const RAIL_BODY := 0.3
# Whether each quarter-metre cell can be walked, worked out when first asked.
static var _walkable := {}


## Whether someone may take a step onto p: the valley's floor (the gate's way
## out a little past it), off the water but on the bridge's deck between its
## railings, out of the buildings and clear of the decor.
static func walkable(p: Vector2) -> bool:
	var cell := Vector2i(floori(p.x * 4.0), floori(p.y * 4.0))
	if not _walkable.has(cell):
		_walkable[cell] = _walkable_at((Vector2(cell) + Vector2(0.5, 0.5)) / 4.0)
	return _walkable[cell]


static func _walkable_at(p: Vector2) -> bool:
	if L.outside(p) > 0.12:
		return false
	var b := p - L.BRIDGE
	if absf(b.y) < L.BRIDGE_HALF and absf(b.x) < L.BRIDGE_WIDE + 0.6:
		# On the deck between its railings; over the railings, where the
		# water is under them, nobody (beside the approaches is plain land).
		if absf(b.x) < L.BRIDGE_WIDE - RAIL_BODY:
			return true
		if L.water_dist(p) < 1.5:
			return false
	if L.water_dist(p) < 0.2:
		return false
	for s: String in SOLID:
		if L.site(s).rect().grow(WALL_BODY).has_point(p):
			return false
	for d: Vector2 in _decor_points():
		if d.distance_to(p) < DECOR_BODY:
			return false
	return true


## Whether the straight line from a to b crosses nothing (its first metre,
## at a door on a building's edge, aside).
static func clear_line(a: Vector2, b: Vector2) -> bool:
	var n := ceili(a.distance_to(b) / 0.4)
	for k in range(1, n + 1):
		var p := a.lerp(b, float(k) / n)
		if p.distance_to(a) > 1.0 and not open_ground(p):
			return false
	return true


## The spots of a place, worked out once. `paths` gives the closest point of
## the paths to a point (for the places reached from the nearest one).
static func spots(place: String, paths: Callable) -> Array:
	if not _spots.has(place):
		_spots[place] = _lay(place, paths)
	return _spots[place]


static func _decor_points() -> Array:
	if _decor.is_empty():
		for p in ValleyPieces.decor():
			_decor.append(p.at)
	return _decor


static func _lay(place: String, paths: Callable) -> Array:
	var info: Dictionary = PLACES[place]
	var door: Vector2 = ValleyWalkers.DOORS.get(info.door, Vector2.ZERO)
	var points: Array[Vector2] = []
	match info.lay:
		"area":
			var r := L.site(place).rect().grow(-1.0)
			var x := r.position.x
			while x <= r.end.x:
				var z := r.position.y
				while z <= r.end.y:
					points.append(Vector2(x, z))
					z += STEP
				x += STEP
		"front":
			var out := (door - L.site(place).rect().get_center()).normalized()
			var side := out.orthogonal()
			for a: float in [1.2, 2.6, 4.0, 5.4]:
				for b: float in [-4.8, -3.2, -1.6, 0.0, 1.6, 3.2, 4.8]:
					points.append(door + out * a + side * b)
		"ring":
			for r: float in [2.0, 3.0]:
				for k in 12:
					points.append(door + Vector2(r, 0).rotated(TAU * k / 12.0))
		"shore":
			for k in 24:
				var dir := Vector2(1, 0).rotated(TAU * k / 24.0)
				points.append(L.LAKE + dir * (L.lake_radius(dir) + 1.6))
		"paths":
			points = _path_points(paths)
		"door":
			return [Spot.new(door, door, _facing(place, door, door))]
	var out: Array = []
	for p in points:
		if not open_ground(p):
			continue
		if info.lay != "paths" and L.path_dist(p) < PATH_GAP:
			continue
		var entry: Vector2 = door if not info.door.is_empty() else paths.call(p)
		if entry.distance_to(p) > 0.01 and not clear_line(entry, p):
			continue
		out.append(Spot.new(p, entry, _facing(place, p, entry)))
	if info.get("fill", "") == "middle":
		# Taken from the middle out (ValleyWalkers takes the first open one),
		# so those there sit together.
		var mid := L.site(place).centre
		out.sort_custom(func(a: Spot, b: Spot) -> bool: return a.at.distance_to(mid) < b.at.distance_to(mid))
	return out


## Whether a place's spots are taken from the first (the middle) on.
static func fills_from_middle(place: String) -> bool:
	return PLACES[place].get("fill", "") == "middle"


# Points along the paths, a stroll's stops: away from the doors, free.
static func _path_points(paths: Callable) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for line in L.paths():
		var walked := 0.0
		for k in line.size() - 1:
			var a := line[k]
			var b := line[k + 1]
			var d := a.distance_to(b)
			var t := 6.0 - walked
			while t < d:
				var p := a.lerp(b, t / d)
				var near_door := false
				for door: Vector2 in ValleyWalkers.DOORS.values():
					if door.distance_to(p) < 6.0:
						near_door = true
				if not near_door:
					out.append(paths.call(p))
				t += 6.0
			walked = fmod(walked + d, 6.0)
	return out


static func _facing(place: String, p: Vector2, entry: Vector2) -> Vector2:
	var face: Variant = PLACES[place].face
	if face is Vector2:
		return face
	match face:
		"site":
			return (L.site(place).rect().get_center() - p).normalized()
		"lake":
			return (L.LAKE - p).normalized()
		"rows":
			return Vector2(1, 0) if int(floor(p.x / STEP)) % 2 == 0 else Vector2(-1, 0)
	var way := p - entry
	return way.normalized() if way.length() > 0.01 else Vector2(0, 1)
