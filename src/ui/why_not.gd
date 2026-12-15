class_name WhyNot
extends Control
## Why a dimmed button cannot be pressed. A dimmed button still listens: a
## touch on it makes a short line rise over the foot of the screen saying
## why ("Faltan piedras: tienes 5 de 15."), stay a moment and fade.
##
## Buttons are joined to it with [method attach] and a callable that gives
## the reason at the moment of the touch; the line itself is one for the
## whole game, found by its group, so the screens need not know the shell.

const GROUP := "why_not"

## A reason was told (the guide spark says, the first time, that it will be).
signal told(words: String)
## Seconds the line stays, and how long it takes to come and go.
const STAY := 2.6
const FADE := 0.2
## How far above the bottom it rests: clear of the round buttons there.
const LIFT := NavBar.MENU_DISC + NavBar.MARGIN + 24.0
const SIDE := 24.0

var line: Label
var strip: PanelContainer
var _left := 0.0


## Makes the dimmed [param button] tell its reason when touched. The reason
## is asked only then, so it always says how things stand.
static func attach(button: BaseButton, reason: Callable) -> void:
	button.gui_input.connect(func(event: InputEvent) -> void:
		if button.disabled and _is_release(event):
			tell(button, String(reason.call())))


## Shows those words on the game's line (when there is one and words to say).
static func tell(from: Node, words: String) -> void:
	if words.is_empty() or from == null or not from.is_inside_tree():
		return
	var shown := from.get_tree().get_first_node_in_group(GROUP) as WhyNot
	if shown != null:
		shown.say(words)


static func _is_release(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var click := event as InputEventMouseButton
		return click.button_index == MOUSE_BUTTON_LEFT and not click.pressed
	if event is InputEventScreenTouch:
		return not (event as InputEventScreenTouch).pressed
	return false


# --- reasons the game gives, in words ------------------------------------------

## "Faltan piedras: tienes 5 de 15."
static func short_of(what: String, have: float, need: float) -> String:
	return "Faltan %s: tienes %s de %s." % [what, Format.whole(floorf(have)), Format.whole(ceilf(need))]


## Why a task, a cure or a bath cannot be given; herbs say how many are
## missing when that is why.
static func task(game: Game, why: TaskRules.Refusal, herbs: float) -> String:
	if why == TaskRules.Refusal.NOT_ENOUGH_HERBS:
		return short_of("hierbas", game.state.herbs, herbs)
	return Words.refusal(why)


## Why something of the Shen cannot be done; stones say how many are missing.
static func chapter(game: Game, why: Chapter.Refusal, stones: float) -> String:
	match why:
		Chapter.Refusal.NOT_ENOUGH_STONES:
			return short_of("piedras", game.state.stones, stones)
		Chapter.Refusal.CLOSED:
			return "Todavía no ha llegado el momento."
		Chapter.Refusal.NOT_NOW:
			return "Ahora no hace falta."
		Chapter.Refusal.NOTHING_OWED:
			return "No les debes nada."
		Chapter.Refusal.NOTHING_TO_RECOVER:
			return "No hay nada que recuperar."
	return ""


# --- the line --------------------------------------------------------------------

func _init() -> void:
	name = "WhyNot"
	add_to_group(GROUP)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	strip = PanelContainer.new()
	strip.name = "Strip"
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color(Color("1a0f08"), 0.92)
	box.border_color = Color(Style.EMBER, 0.8)
	box.set_border_width_all(2)
	box.set_corner_radius_all(18)
	box.content_margin_left = 18
	box.content_margin_right = 18
	box.content_margin_top = 12
	box.content_margin_bottom = 12
	strip.add_theme_stylebox_override("panel", box)
	strip.anchor_left = 0.0
	strip.anchor_right = 1.0
	strip.anchor_top = 1.0
	strip.anchor_bottom = 1.0
	strip.offset_left = SIDE
	strip.offset_right = -SIDE
	strip.offset_bottom = -LIFT
	strip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(strip)
	line = Label.new()
	line.name = "Line"
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	line.add_theme_color_override("font_color", Style.CREAM)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(line)
	visible = false
	set_process(false)


## Shows the words now, in place of any shown before.
func say(words: String) -> void:
	told.emit(words)
	line.text = words
	_left = STAY
	modulate.a = 0.0
	visible = true
	set_process(true)
	SoundBoard.cue("touch_miss")


## Takes the line away at once.
func hush() -> void:
	visible = false
	set_process(false)


## The words shown, or "" when nothing is.
func words() -> String:
	return line.text if visible else ""


func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		visible = false
		set_process(false)
		return
	modulate.a = clampf(minf((STAY - _left) / FADE, _left / FADE), 0.0, 1.0)
