class_name NoticeToast
extends Control
## The notices that drop down on their own: a strip of dark glass just under
## the resources, one at a time, that stays a few seconds and goes back up.
## Touching it opens that notice; sliding it up sends it away. When many come
## at once, one strip says how many, and opens the list.

## Asks to open a notice whole, or the list when null.
signal opened(notice: Notice)

## How long each stays down, and how long it takes to come and go.
const STAY := 4.0
const SLIDE := 0.25
## More than this at once are told together.
const MANY := 3
const HEIGHT := 64.0
const MARGIN := 16.0
## How far below the resources the strip rests, clear of the round buttons' rims.
const DROP := 14.0
## How far up a finger must slide it to send it away.
const SEND_AWAY := 24.0
const FILL := Color(Color("1a0f08"), 0.82)
const RIM := Color(Color("fff4de"), 0.35)

## What waits to drop, oldest first. A null stands for "several at once".
var queue: Array = []
## The notice shown now (null for several at once), while showing.
var current: Notice
var showing := false
var count_shown := 0
var line: Label
var strip: PanelContainer

var _time := 0.0
var _press_y := -1.0
var _state: GameState
var _game: Game


func _init(game: Game) -> void:
	_game = game
	_state = game.state
	name = "NoticeToast"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	offset_top = ResourceBar.HEIGHT
	offset_bottom = ResourceBar.HEIGHT + HEIGHT + DROP + 4.0
	clip_contents = true
	strip = PanelContainer.new()
	strip.name = "Strip"
	strip.mouse_filter = Control.MOUSE_FILTER_STOP
	var box := StyleBoxFlat.new()
	box.bg_color = FILL
	box.border_color = RIM
	box.set_border_width_all(2)
	box.set_corner_radius_all(int(HEIGHT / 2.0))
	box.content_margin_left = 22
	box.content_margin_right = 22
	box.shadow_color = Color(0, 0, 0, 0.35)
	box.shadow_size = 6
	strip.add_theme_stylebox_override("panel", box)
	strip.custom_minimum_size = Vector2(0, HEIGHT)
	strip.gui_input.connect(_on_strip_input)
	add_child(strip)
	line = Label.new()
	line.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	line.add_theme_color_override("font_color", Style.CREAM)
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.clip_text = true
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(line)
	strip.visible = false


## Puts what came in the queue: more than MANY at once are told together.
func add(drops: Array[Notice]) -> void:
	if drops.is_empty():
		return
	if drops.size() > MANY:
		queue.append(drops.size())
	else:
		queue.append_array(drops)


## Moves on by delta. held: something else is over the screen (a page of the
## story, a window, the list itself); nothing new drops meanwhile.
func step(delta: float, held: bool) -> void:
	if not showing:
		if held or queue.is_empty():
			return
		_show_next()
		return
	_time += delta
	if _time >= SLIDE + STAY + SLIDE:
		_finish()
		return
	_place()


## Sends the one shown away now.
func dismiss() -> void:
	if showing:
		_finish()


## Opens what the one shown tells, and sends it away.
func open_shown() -> void:
	if not showing:
		return
	var notice := current
	_finish()
	opened.emit(notice)


func _show_next() -> void:
	var next: Variant = queue.pop_front()
	current = null
	count_shown = 0
	if next is Notice:
		current = next
		line.text = NoticeWords.line(current, _state, _game)
	else:
		count_shown = int(next)
		line.text = "Tienes %d avisos nuevos" % count_shown
	showing = true
	_time = 0.0
	strip.visible = true
	_place()


func _finish() -> void:
	showing = false
	current = null
	strip.visible = false
	_press_y = -1.0


# Slides in, stays, slides out.
func _place() -> void:
	var down := 1.0
	if _time < SLIDE:
		down = _time / SLIDE
	elif _time > SLIDE + STAY:
		down = 1.0 - (_time - SLIDE - STAY) / SLIDE
	down = clampf(down, 0.0, 1.0)
	strip.size = Vector2(size.x - MARGIN * 2.0, HEIGHT)
	strip.position = Vector2(MARGIN, lerpf(-HEIGHT - 8.0, DROP, down))


func _on_strip_input(event: InputEvent) -> void:
	var pressed := (event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT) or event is InputEventScreenTouch
	if pressed and event.is_pressed():
		_press_y = (event.get("position") as Vector2).y
		strip.accept_event()
	elif pressed and not event.is_pressed() and _press_y >= 0.0:
		var moved := _press_y - (event.get("position") as Vector2).y
		_press_y = -1.0
		strip.accept_event()
		if moved > SEND_AWAY:
			dismiss()
		else:
			open_shown()
