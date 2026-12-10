class_name ChapterCard
extends Control
## A dark card between the opening story and the game: the number and the
## name of the chapter come out of the dark, stay a moment and give way to the
## game. A touch or a click ends it sooner. Until the arrival in the game is
## taught as a first guided start, this keeps the story from cutting straight
## into the game.

signal finished

## How long the words take to come out of the dark.
const RISE_SECONDS := 0.8
## How long the card stays, counting from when it is shown.
const SHOW_SECONDS := 2.6
## How far the name climbs as it comes out.
const RISE := 14.0

var number_text: String = "Capítulo 1"
var name_text: String = "El valle"

var number_label: Label
var name_label: Label
var seconds: float = 0.0
var _words: VBoxContainer
var _centre: CenterContainer
var _done: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dark := ColorRect.new()
	dark.color = Style.NIGHT
	dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dark)

	_centre = CenterContainer.new()
	var centre := _centre
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	_words = VBoxContainer.new()
	_words.custom_minimum_size = Vector2(520, 0)
	_words.add_theme_constant_override("separation", 10)
	_words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centre.add_child(_words)

	number_label = MenuFrame.text(_words, number_text, Style.SIZE_SMALL, Style.DULL_GOLD, Style.display(), true)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_words.add_child(row)
	row.add_child(MenuFrame.ornament(false))
	name_label = MenuFrame.text(row, name_text, Style.SIZE_TITLE, Style.GOLD, Style.display(), true)
	name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(MenuFrame.ornament(true))
	_place()


func _process(delta: float) -> void:
	if _done:
		return
	seconds += delta
	_place()
	if seconds >= SHOW_SECONDS:
		finish()


## How far out of the dark the words are at a time: 0 hidden, 1 fully seen.
static func shown(time: float) -> float:
	var along := clampf(time / RISE_SECONDS, 0.0, 1.0)
	return along * along * (3.0 - 2.0 * along)


func _place() -> void:
	var out := shown(seconds)
	_words.modulate.a = out
	# The words climb a little as they come out of the dark.
	_centre.position.y = RISE * (1.0 - out)


func _gui_input(event: InputEvent) -> void:
	var lifted := false
	if event is InputEventMouseButton:
		var click := event as InputEventMouseButton
		lifted = click.button_index == MOUSE_BUTTON_LEFT and not click.pressed
	elif event is InputEventScreenTouch:
		lifted = not (event as InputEventScreenTouch).pressed
	if lifted:
		accept_event()
		finish()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		finish()


## Ends the card, once.
func finish() -> void:
	if _done:
		return
	_done = true
	finished.emit()
