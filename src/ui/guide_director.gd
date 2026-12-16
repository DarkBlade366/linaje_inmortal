class_name GuideDirector
extends Control
## The guide spark on top of the game: it tells the lessons the book has
## waiting (GuideBook), one at a time and never over a panel, the story or a
## sheet. For each line it flies to what the line is about, rings it with a
## soft pulsing light and speaks; a touch anywhere moves on (that touch does
## not press what is underneath), "Saltar ›" ends the lesson. A line that asks
## the player to do something waits for it without catching touches. A
## whisper is a single line that goes on its own. Time keeps passing.
##
## The opening (GuideLessons.opening) leads: while it is told the player can
## only touch what a line asks for, inside its ring; everything else waits
## until it ends, and "Saltar ›" skips the whole of it. A line of it that shows
## something the player can try waits until it is tried. To move the valley
## (HANDED) every touch is caught and handed to the map (hand_on), so the
## valley moves from anywhere but nothing on it opens.

signal lesson_started(id: String)
signal lesson_ended(id: String)
## The opening began or ended leading the game (see leading()).
signal leading_changed(on: bool)

## Free time left between two lessons that do not follow one another.
const GAP_SECONDS := 20.0
## A first wait after the game opens, so the place settles first.
const FIRST_WAIT := 1.2
## The wait before a lesson about what was just shown.
const SOON := 0.4
## How long a line that asks for something waits before going on alone.
const ACTION_WAIT := 20.0
## Where the spark floats beside what it points at, and how fast it flies.
const CLEAR := 110.0
## Under something, far enough that the spark's line (beside it, as tall as
## two or three lines of words) does not cover the row it points at.
const CLEAR_BELOW := 110.0
const FLIGHT := 0.8
## The soft shade behind the spark: how wide, how dark at its heart, in how
## many steps it fades.
const SHADE_RADIUS := 64.0
const SHADE_ALPHA := 0.55
const SHADE_RINGS := 8
## The rest of the screen is darkened this much during the very first lesson.
const VEIL := Color(0.0, 0.0, 0.0, 0.35)
## What a target may cover of the screen and still be ringed: anything bigger
## (the map, the path opened) is not ringed, the spark floats high, and while
## a line asks for something the whole of it answers.
const WHOLE_SHARE := 0.6
## What lines can ask for with every touch caught and handed on (hand_on).
const HANDED: Array[String] = ["map:move"]

var book: GuideBook
## Gives the numbers of the lines (Game.guide_values).
var values: Callable = Callable()
## Finds what a line points at: target -> Rect2 in this node's space, or an
## empty Rect2 when it is not on screen.
var finder: Callable = Callable()
## Says whether the spark may speak now (no panel, story or sheet over the game).
var may_speak: Callable = Callable()
## Says whether a lesson can be told now (lesson id -> bool); those that
## cannot keep waiting.
var fits: Callable = Callable()
## Off: only the lessons that ask for a decision are told (Ajustes).
var enabled := true
## Says whether the player already is in a place (place -> bool, as in
## "enter:<place>"): a line asking to go there is passed over.
var is_at: Callable = Callable()
## Takes the touches of a line that asks for something of HANDED while the
## opening leads (InputEvent, in this node's space): the map's camera.
var hand_on: Callable = Callable()

var spark: GuideSpark
var mark: GuideMark
var skip_button: Button

var _id := ""
var _lesson: GuideLessons.Lesson
var _line := -1
var _wait := FIRST_WAIT
var _action_left := 0.0
var _veil := false
var _leading := false
# Whether what the line speaks of is on screen, and where a touch may go
# through to it while the line asks for something.
var _shown := false
var _hole := Rect2()


func _init() -> void:
	name = "GuideDirector"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark = GuideMark.new()
	add_child(mark)
	spark = GuideSpark.new()
	spark.visible = false
	add_child(spark)
	spark.hushed.connect(_on_hushed)
	skip_button = Button.new()
	skip_button.name = "Skip"
	skip_button.text = "Saltar ›"
	skip_button.focus_mode = Control.FOCUS_NONE
	# On the same dark glass as the spark's line, so it reads over any ground.
	for state: String in ["normal", "hover", "pressed"]:
		var glass := StyleBoxFlat.new()
		glass.bg_color = GuideSpark.GLASS if state != "pressed" else GuideSpark.GLASS.lightened(0.1)
		glass.set_corner_radius_all(14)
		glass.content_margin_left = 14
		glass.content_margin_right = 14
		glass.content_margin_top = 6
		glass.content_margin_bottom = 6
		skip_button.add_theme_stylebox_override(state, glass)
	skip_button.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		skip_button.add_theme_color_override(state, Color(Style.CREAM_GOLD, 0.85))
	skip_button.visible = false
	skip_button.pressed.connect(skip)
	add_child(skip_button)


## The lesson being told, or "".
func telling() -> String:
	return _id


## Which line of it is said, from 0.
func line_index() -> int:
	return _line


## What the spark says now, or "".
func line_text() -> String:
	return spark.line_label.text if spark.speaking else ""


## What the light rings now (empty when it rings nothing).
func marked_rect() -> Rect2:
	return mark.target if mark.visible else Rect2()


## Whether the rest of the screen is darkened.
func veiled() -> bool:
	return _veil


## Whether the opening is being told: nothing but what it asks can be touched.
func leading() -> bool:
	return _leading


## While the opening leads, the building of the map a touch may open: the one
## its line asks for ("map:<site>"), or "-" for none; "" when it does not lead.
func asked_site() -> String:
	if not _leading:
		return ""
	if not _id.is_empty() and _asks_something():
		for one in _lesson.targets[_line].split("|"):
			if one.begins_with("map:"):
				return one.trim_prefix("map:")
	return "-"


## Tells a lesson now, whatever waits (the menu asks to hear one again).
func tell(id: String) -> void:
	var told := book.lessons.lesson(id) if book != null else null
	if told == null:
		return
	if not _id.is_empty():
		_end(false)
	_id = id
	_lesson = told
	_veil = id == "inicio.valle"
	# Heard again from the menu, it does not lead: the player asked for it.
	_lead(_leads(id) and not book.was_heard(id))
	# It waits until heard whole: a game closed halfway tells it again.
	book.state.lessons_waiting.erase(id)
	if not book.was_heard(id):
		book.state.lessons_waiting.push_front(id)
	lesson_started.emit(id)
	spark.visible = true
	spark.place_at(_corner())
	_line = -1
	_next_line()


## A touch while a line waits for one: the next line, or the end.
func touch() -> void:
	if _id.is_empty() or _lesson.kind == GuideLessons.Kind.WHISPER or _asks_something():
		return
	_next_line()


## The player did something a line may be waiting for ("circuit:touch",
## "enter:cultivation"...): that line goes on.
func done(action: String) -> void:
	if not _id.is_empty() and _asks_something() and _lesson.actions[_line] == action:
		_next_line()


## Speaks as soon as it may (something was just shown that a lesson is about).
func soon() -> void:
	if _id.is_empty():
		_wait = minf(_wait, SOON)


## Ends the lesson at once; it is taken as heard. In the opening, the rest
## of it is skipped too.
func skip() -> void:
	if _id.is_empty():
		return
	if _leading:
		for id in book.lessons.tour_of(_id):
			if id != _id and not book.was_heard(id):
				book.done(id)
	_end(true)
	_lead(false)


func _process(delta: float) -> void:
	if book == null:
		return
	if not _id.is_empty():
		_follow()
		_place_skip()
		queue_redraw()
		# In the opening, a line that asks waits for the player as long as
		# what it asks for is on screen.
		if _asks_something() and not (_leading and _shown):
			_action_left -= delta
			if _action_left <= 0.0:
				_next_line()
		return
	# Between two lessons of the opening it keeps leading: a lesson of it
	# waits and can be told now.
	_lead(_can_speak() and _opening_waits())
	mouse_filter = Control.MOUSE_FILTER_STOP if _leading else Control.MOUSE_FILTER_IGNORE
	# While a tour waits to go on, nothing else can be touched: it goes on soon.
	if _leading:
		_wait = minf(_wait, SOON)
	_wait -= delta
	if _wait > 0.0 or not _can_speak():
		return
	var next := book.take(not enabled, fits)
	if not next.is_empty():
		tell(next)


func _gui_input(event: InputEvent) -> void:
	var lifted := false
	if event is InputEventMouseButton:
		var click := event as InputEventMouseButton
		lifted = click.button_index == MOUSE_BUTTON_LEFT and not click.pressed
	elif event is InputEventScreenTouch:
		lifted = not (event as InputEventScreenTouch).pressed
	if _hands_on():
		hand_on.call(event)
		accept_event()
		return
	if event is InputEventMouseButton or event is InputEventScreenTouch:
		accept_event()
	if lifted:
		touch()


# While the opening leads, a line that asks for something lets through only
# the touches inside its ring; every other touch is caught here.
func _has_point(point: Vector2) -> bool:
	if _leading and not _id.is_empty() and _asks_something() and _shown and not _hands_on():
		return not _hole.has_point(point)
	return Rect2(Vector2.ZERO, size).has_point(point)


# Whether the line asks for something of HANDED while the opening leads: the
# touches are caught and handed on.
func _hands_on() -> bool:
	return _leading and _asks_something() and hand_on.is_valid() and _lesson.actions[_line] in HANDED


func _draw() -> void:
	if _id.is_empty():
		return
	if _veil:
		draw_rect(Rect2(Vector2.ZERO, size), VEIL)
	# A soft dusk behind the spark: it is made of light, and over a bright
	# sky it would be lost.
	var at := spark.drawn_point()
	for ring in range(SHADE_RINGS, 0, -1):
		var share := float(ring) / SHADE_RINGS
		draw_circle(at, SHADE_RADIUS * share, Color(0.04, 0.02, 0.0, SHADE_ALPHA / SHADE_RINGS))


func _can_speak() -> bool:
	return not may_speak.is_valid() or bool(may_speak.call())


func _asks_something() -> bool:
	return _line >= 0 and _line < _lesson.actions.size() and not _lesson.actions[_line].is_empty()


func _next_line() -> void:
	_line += 1
	# A line asking to go where the player already is has nothing to ask.
	while _line < _lesson.lines.size() and _already_there(_lesson.actions[_line]):
		_line += 1
	if _line >= _lesson.lines.size():
		_end(true)
		return
	var words := GuideLessons.fill(_lesson.lines[_line], values.call() if values.is_valid() else {})
	var whisper := _lesson.kind == GuideLessons.Kind.WHISPER
	_aim(_lesson.targets[_line])
	spark.say(words, -1.0 if whisper else INF)
	_action_left = ACTION_WAIT
	# A line read at ease catches the touch that moves it on; one that asks
	# for something, or a whisper, leaves the game to the player, but for
	# the opening, which lets through only what its line asks for.
	var free := whisper or (_asks_something() and not _leading)
	mouse_filter = Control.MOUSE_FILTER_IGNORE if free else Control.MOUSE_FILTER_STOP
	skip_button.visible = not whisper
	_place_skip()
	queue_redraw()


func _already_there(action: String) -> bool:
	return action.begins_with("enter:") and is_at.is_valid() and bool(is_at.call(action.trim_prefix("enter:")))


func _on_hushed() -> void:
	# Only a whisper goes on its own; the lines of a lesson are hushed here.
	if not _id.is_empty() and _lesson.kind == GuideLessons.Kind.WHISPER:
		_end(true)


func _end(heard: bool) -> void:
	var id := _id
	var chained := not _lesson.then.is_empty()
	if heard:
		book.done(id)
	_id = ""
	_lesson = null
	_line = -1
	_veil = false
	if spark.speaking:
		spark.hush()
	spark.visible = false
	spark.keep_clear = Rect2()
	mark.visible = false
	_shown = false
	_hole = Rect2()
	skip_button.visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wait = 0.0 if chained and heard else GAP_SECONDS
	# The opening keeps leading until its last lesson is heard.
	if _leading and not (chained and heard and _leads(book.lessons.lesson(id).then)):
		_lead(false)
	queue_redraw()
	lesson_ended.emit(id)


# Whether a lesson that leads (the opening, a stage's tour) waits and can be
# told now. With the guide off only the urgent ones are told, so a tour
# does not lead then.
func _opening_waits() -> bool:
	for id in book.state.lessons_waiting:
		if _leads(id) and not book.was_heard(id) and (not fits.is_valid() or bool(fits.call(id))) \
				and (enabled or book.lessons.lesson(id).priority <= 2):
			return true
	return false


func _leads(id: String) -> bool:
	return book.lessons.lesson(id) != null and book.lessons.leads(id)


func _lead(on: bool) -> void:
	if _leading != on:
		_leading = on
		leading_changed.emit(on)


# Flies to what the line is about and rings it; with nothing to point at, the
# spark floats high in the middle.
func _aim(target: String) -> void:
	var rect := _find(target)
	_show(rect)
	if rect.has_area() and not _whole(rect):
		spark.fly_to(_beside(rect), FLIGHT)
	else:
		spark.fly_to(_corner(), FLIGHT)


# What the line speaks of is at [param rect] (empty: not on screen): ringed
# unless it covers most of the screen.
func _show(rect: Rect2) -> void:
	_shown = rect.has_area()
	_hole = rect.grow(GuideMark.GROW) if _shown else Rect2()
	if _shown and not _whole(rect):
		mark.show_around(rect)
		spark.keep_clear = _hole
	else:
		mark.visible = false
		spark.keep_clear = Rect2()


# Whether [param rect] covers most of the screen.
func _whole(rect: Rect2) -> bool:
	return rect.get_area() >= size.x * size.y * WHOLE_SHARE


# Keeps the ring on what it points at while it moves (the map's camera), and
# finds it once it comes into view.
func _follow() -> void:
	if _line < 0:
		return
	var rect := _find(_lesson.targets[_line])
	if not rect.has_area():
		return
	if _whole(rect):
		if not _shown or mark.visible:
			_show(rect)
			spark.fly_to(_corner(), FLIGHT)
		return
	if rect == mark.target and mark.visible:
		return
	# What it speaks of came into view (the map's camera reached it).
	var arrived := not mark.visible
	_show(rect)
	if arrived:
		spark.fly_to(_beside(rect), FLIGHT)
	elif not spark.flying:
		spark.place_at(_beside(rect))


# "a|b": the first of them that is on screen.
func _find(target: String) -> Rect2:
	if target.is_empty() or not finder.is_valid():
		return Rect2()
	for one in target.split("|"):
		var found: Variant = finder.call(one)
		if found is Rect2 and (found as Rect2).has_area():
			return found
	return Rect2()


func _beside(rect: Rect2) -> Vector2:
	# Never over what it speaks of: under it when it is high on the screen
	# (the top bar), above it otherwise, and below if there is no room above.
	var at := Vector2(rect.get_center().x, rect.end.y + CLEAR_BELOW)
	if rect.position.y > size.y * 0.2:
		at.y = rect.position.y - CLEAR
		if at.y < 60.0:
			at.y = rect.end.y + CLEAR_BELOW
	return Vector2(clampf(at.x, 40.0, size.x - 40.0), clampf(at.y, 60.0, size.y - 60.0))


func _corner() -> Vector2:
	return Vector2(size.x * 0.5, size.y * 0.28)


# "Saltar ›" under the spark's line, inside the screen.
func _place_skip() -> void:
	if not skip_button.visible:
		return
	skip_button.reset_size()
	var box := spark.line_box
	var at := box.position + Vector2(box.size.x - skip_button.size.x, box.size.y + 8.0)
	skip_button.position = Vector2(clampf(at.x, 8.0, size.x - skip_button.size.x - 8.0),
		clampf(at.y, 8.0, size.y - skip_button.size.y - 8.0))
