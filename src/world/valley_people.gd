class_name ValleyPeople
extends Node3D
## The people of the valley on the map: each one a figure that stands where
## ValleyWalkers has it, on the ground or the bridge, facing its way, walking
## while it moves and idle while it waits.
##
## How a figure is made and animated is given from outside, so this works
## with any figure: `make` takes a person (a Dictionary) and gives its
## Node3D; `animate` takes that node and "walk" or "idle".

## The people are put at these doors, in turn, when they are added.
const START := ["house", "hall", "fields", "vein", "storehouse", "meditation"]
## How quickly a figure turns to face its way (per second).
const TURN := 8.0

var walkers: ValleyWalkers
var figures: Array[Node3D] = []
var _terrain: ValleyTerrain
var _animate: Callable
var _playing: Array[String] = []


func _init(terrain: ValleyTerrain, rng: RandomNumberGenerator, animate: Callable) -> void:
	name = "People"
	_terrain = terrain
	_animate = animate
	walkers = ValleyWalkers.new(rng)


## Adds everyone: one figure each, made by `make`. A person `make` gives no
## figure for is left out.
func add_people(people: Array, make: Callable) -> void:
	for person: Dictionary in people:
		var figure: Node3D = make.call(person)
		if figure == null:
			continue
		# Someone with a work place starts there; anyone else at the next door.
		var work: String = person.get("work", "")
		var w := walkers.add(work if ValleyWalkers.DOORS.has(work) else START[figures.size() % START.size()], work)
		if person.has("id"):
			figure.set_meta("person_id", person.id)
		# A figure that says how fast its walk goes is moved at that pace, so
		# its feet do not slide.
		if figure.has_meta("walk_speed"):
			w.speed = float(figure.get_meta("walk_speed"))
		figures.append(figure)
		_playing.append("")
		add_child(figure)
		_place(figures.size() - 1, 0.0, true)


## Sends someone to another work place (their task changed).
func set_work(i: int, work: String) -> void:
	if i >= 0 and i < walkers.walkers.size():
		walkers.walkers[i].work = work if ValleyWalkers.DOORS.has(work) else ""


## The index of the figure of the person with that id, or -1.
func index_of(id: int) -> int:
	for i in figures.size():
		if figures[i].get_meta("person_id", -1) == id:
			return i
	return -1


func _process(delta: float) -> void:
	advance(delta)


## Moves everyone on by this many seconds.
func advance(delta: float) -> void:
	walkers.step(delta)
	for i in figures.size():
		_place(i, delta, false)


func _place(i: int, delta: float, at_once: bool) -> void:
	var w: ValleyWalkers.Walker = walkers.walkers[i]
	var f := figures[i]
	f.position = Vector3(w.at.x, ValleyWalkers.ground_height(w.at, _terrain), w.at.y)
	# Facing +z at no turn, as every figure is made.
	var want := atan2(w.facing.x, w.facing.y)
	f.rotation.y = want if at_once else lerp_angle(f.rotation.y, want, minf(1.0, TURN * delta))
	var anim := "walk" if w.moving() else "idle"
	if anim != _playing[i]:
		_playing[i] = anim
		_animate.call(f, anim)
