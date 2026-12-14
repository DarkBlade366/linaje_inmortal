class_name ValleyPeople
extends Node3D
## The people of the valley on the map: each one a figure that stands where
## ValleyWalkers has it, on the ground or the bridge, facing its way, walking
## while it moves (carrying, if it carries something) and in the pose of what
## it does while it stays: meditating, kneeling at the vein, harvesting...
## Who is inside a building or out of the valley is not seen.
##
## How a figure is made and animated is given from outside, so this works
## with any figure: `make` takes a person (a Dictionary) and gives its
## Node3D; `animate` takes that node and "walk" or "idle".

## How quickly a figure turns to face its way (per second).
const TURN := 8.0

var walkers: ValleyWalkers
var figures: Array[Node3D] = []
var _terrain: ValleyTerrain
var _animate: Callable
var _playing: Array[String] = []
# People waiting for their figures (add_people_later), and how to make them.
var _waiting: Array = []
var _make_later: Callable
var _ready_later: Callable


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
		# Each starts already at what they do: their job, or a pastime.
		var w := walkers.add(String(person.get("work", "")), bool(person.get("player", false)))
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


## Adds everyone as add_people does, but one a frame, so the screen never
## stops for long: the valley shows at once and each person steps out in
## turn. With `ready`, nobody steps out until it says true (what they need
## is still being made ready).
func add_people_later(people: Array, make: Callable, ready: Callable = Callable()) -> void:
	finish_loading()
	_waiting = people.duplicate()
	_make_later = make
	_ready_later = ready


## Whether some people are still waiting for their figures.
func loading() -> bool:
	return not _waiting.is_empty()


## Makes the figures of everyone still waiting, now.
func finish_loading() -> void:
	while not _waiting.is_empty():
		_step_out()


# The next one waiting gets their figure.
func _step_out() -> void:
	var person: Dictionary = _waiting.pop_front()
	add_people([person], _make_later)


## Gives someone another job (their task changed): they go to it when done
## with what they are doing.
func set_work(i: int, work: String) -> void:
	if i >= 0 and i < walkers.walkers.size():
		walkers.walkers[i].work = work if ValleyWalkers.JOBS.has(work) else ""


## The index of the figure of the person with that id, or -1.
func index_of(id: int) -> int:
	for i in figures.size():
		if figures[i].get_meta("person_id", -1) == id:
			return i
	return -1


func _process(delta: float) -> void:
	if not _waiting.is_empty() and (not _ready_later.is_valid() or _ready_later.call()):
		_step_out()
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
	f.visible = not w.inside
	var anim := ("carry" if w.carrying else "walk") if w.moving() else w.pose
	if anim != _playing[i]:
		_playing[i] = anim
		_animate.call(f, anim)
