class_name TitleScreen
extends Control
## The first thing seen: the name of the game and a menu of words, wide at the
## top and narrower below: "Continuar" with where the player is just under
## it, then "Nueva partida" and "Ajustes".

signal continue_pressed
signal new_game_pressed
signal settings_pressed

enum Mode {
	## No game to continue.
	NEW,
	## There is a game to continue.
	CONTINUE,
	## The game of this slot is from a newer version: it cannot be continued,
	## but a game can be started in another slot.
	BLOCKED,
}

const GAME_NAME := "Linaje Inmortal"
## How long the letters of the name take to light, one after another.
const REVEAL_SECONDS := 2.4
const REVEAL_DELAY := 0.4

## The name of the game in fire: white-hot at the top, gold, ember below,
## trembling. A glint crosses it now and then, and at first the letters light
## one by one, from the left.
const NAME_SHADER := "
shader_type canvas_item;
uniform vec2 box = vec2(600.0, 90.0);
uniform float reveal = 2.0;
uniform float glint_every = 5.0;
uniform vec4 hot : source_color;
uniform vec4 gold : source_color;
uniform vec4 ember : source_color;
varying vec2 at;

void vertex() { at = VERTEX; }

void fragment() {
	vec4 letter = texture(TEXTURE, UV);
	float x = at.x / box.x;
	float y = clamp(at.y / box.y, 0.0, 1.0);
	float flicker = 0.06 * sin(TIME * 3.0 + x * 9.0) + 0.04 * sin(TIME * 5.1 - x * 15.0);
	float h = y + flicker;
	vec3 colour = h < 0.5 ? mix(hot.rgb, gold.rgb, smoothstep(0.1, 0.5, h)) : mix(gold.rgb, ember.rgb, smoothstep(0.5, 1.0, h));
	float phase = mod(TIME, glint_every) / glint_every * 2.2 - 0.6;
	float glint = exp(-pow((x - phase - (y - 0.5) * 0.25) * 9.0, 2.0));
	colour = mix(colour, hot.rgb, glint * 0.75);
	float edge = reveal * 1.2 - 0.1;
	float lit = 1.0 - smoothstep(edge - 0.08, edge, x);
	float spark = exp(-pow((x - edge) * 22.0, 2.0)) * step(reveal, 1.0);
	colour += hot.rgb * spark;
	COLOR = vec4(colour, letter.a * COLOR.a * max(lit, spark));
}
"
## How a word of the menu answers: it grows under the pointer and sinks
## while pressed.
const HOVER_SCALE := 1.08
const PRESS_SCALE := 0.9
const HOVER_LIGHT := Color(1.3, 1.25, 1.15)
const PRESS_LIGHT := Color(1.7, 1.6, 1.4)
const ANSWER_SECONDS := 0.12
const SIZE_CONTINUE := 46
const SIZE_NEW_GAME := 30
const SIZE_SETTINGS := 25
## Who you are and how far you got, just under "Continuar": light, with a dark
## edge, to read over the mist.
const SIZE_SUMMARY := 21
const SUMMARY_COLOUR := Style.INK
const SUMMARY_EDGE := 8
## Between that line and "Nueva partida".
const GAP_AFTER_SUMMARY := 14.0

var mode: Mode = Mode.NEW
## Who and where, shown just under "Continuar".
var summary: String = ""

## The word at the top of the menu: "Continuar", or "Nueva partida" when there
## is nothing to continue.
var main_button: Button
## Null unless there is a game to continue.
var continue_button: Button
var new_game_button: Button
var settings_button: Button
var summary_label: Label
var notice_label: Label
var name_label: Label
var motto_label: Label
var scenery: TitleScenery
## Lights the letters of the name; 1 once they are all lit.
var reveal: float = 0.0:
	set(value):
		reveal = value
		if _name_material != null:
			_name_material.set_shader_parameter("reveal", value)
var _name_material: ShaderMaterial
var _menu: Control
var _intro: Array[Tween] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scenery = TitleScenery.new()
	add_child(scenery)
	var halo := _Halo.new()
	add_child(halo)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	margin.add_theme_constant_override("margin_top", 110)
	margin.add_theme_constant_override("margin_bottom", 90)
	add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	margin.add_child(column)

	name_label = _label(column, GAME_NAME, 60, Style.GOLD, Style.display())
	_light_the_name()
	# A deep bell as the name begins to light.
	SoundBoard.cue("title_bell")
	halo.target = name_label
	motto_label = _label(column, "El talento se agota; la llama no.", Style.SIZE_BODY, Style.OLD_FLAME, Style.italic())
	# A dark edge, so it reads over the sky and the clouds.
	motto_label.add_theme_constant_override("outline_size", 8)
	motto_label.add_theme_color_override("font_outline_color", Color(Style.NIGHT, 0.85))

	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(gap)

	var menu := VBoxContainer.new()
	menu.add_theme_constant_override("separation", 0)
	column.add_child(menu)
	if mode == Mode.BLOCKED:
		notice_label = _label(menu, "La partida de esta ranura es de una versión más nueva del juego. Actualiza el juego para continuarla, o empieza otra en una ranura distinta.", Style.SIZE_SMALL, Style.INK, Style.regular())
		_space(menu, 24)
	if mode == Mode.CONTINUE:
		continue_button = _word(menu, "Continuar", SIZE_CONTINUE, Style.GOLD)
		continue_button.pressed.connect(func() -> void: continue_pressed.emit())
		# Just under "Continuar": it belongs to it.
		summary_label = _label(menu, summary, SIZE_SUMMARY, SUMMARY_COLOUR, Style.regular())
		summary_label.add_theme_constant_override("outline_size", SUMMARY_EDGE)
		summary_label.add_theme_color_override("font_outline_color", Color(Style.NIGHT, 0.95))
		_space(menu, GAP_AFTER_SUMMARY)
	new_game_button = _word(menu, "Nueva partida", SIZE_NEW_GAME if mode == Mode.CONTINUE else SIZE_CONTINUE - 6, Style.INK if mode == Mode.CONTINUE else Style.GOLD)
	new_game_button.pressed.connect(func() -> void: new_game_pressed.emit())
	settings_button = _word(menu, "Ajustes", SIZE_SETTINGS, Style.INK_DIM)
	settings_button.pressed.connect(func() -> void: settings_pressed.emit())
	main_button = continue_button if continue_button != null else new_game_button
	for button: Button in menu_buttons():
		_answer_touches(button)
	# The name lights first; the motto and the menu come after it. The menu
	# can be touched while it fades in, and a touch anywhere shows it at once.
	_menu = menu
	for part: Control in [motto_label, menu]:
		part.modulate.a = 0.0
	_intro.append(create_tween())
	_intro.back().tween_property(motto_label, "modulate:a", 1.0, 1.0).set_delay(REVEAL_DELAY + REVEAL_SECONDS * 0.75)
	_intro.append(create_tween())
	_intro.back().tween_property(menu, "modulate:a", 1.0, 0.8).set_delay(REVEAL_DELAY + REVEAL_SECONDS)


func _input(event: InputEvent) -> void:
	var touched: bool = (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed) or (event is InputEventKey and event.pressed)
	if touched and is_introducing():
		skip_intro()


## Whether the name is still lighting or the menu still appearing.
func is_introducing() -> bool:
	for tween in _intro:
		if tween.is_valid() and tween.is_running():
			return true
	return false


## Shows everything at once: the name lit, the motto and the menu.
func skip_intro() -> void:
	for tween in _intro:
		tween.kill()
	_intro.clear()
	reveal = 1.0
	motto_label.modulate.a = 1.0
	_menu.modulate.a = 1.0


## The words of the menu that can be touched, top to bottom.
func menu_buttons() -> Array[Button]:
	var buttons: Array[Button] = []
	for button: Button in [continue_button, new_game_button, settings_button]:
		if button != null:
			buttons.append(button)
	return buttons


## A word grows and lights under the pointer (or when chosen with the keys)
## and sinks while pressed, so a touch is always seen.
func _answer_touches(button: Button) -> void:
	button.pivot_offset = button.size / 2.0
	button.resized.connect(func() -> void: button.pivot_offset = button.size / 2.0)
	button.mouse_entered.connect(func() -> void: _answer(button, HOVER_SCALE, HOVER_LIGHT))
	button.mouse_exited.connect(func() -> void: _answer(button, 1.0, Color.WHITE))
	button.focus_entered.connect(func() -> void: _answer(button, HOVER_SCALE, HOVER_LIGHT))
	button.focus_exited.connect(func() -> void: _answer(button, 1.0, Color.WHITE))
	button.button_down.connect(func() -> void: _answer(button, PRESS_SCALE, PRESS_LIGHT))
	button.button_up.connect(func() -> void:
		var over := button.get_global_rect().has_point(button.get_global_mouse_position())
		_answer(button, HOVER_SCALE if over else 1.0, HOVER_LIGHT if over else Color.WHITE))


func _answer(button: Button, to_scale: float, light: Color) -> void:
	var tween := button.create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(button, "scale", Vector2.ONE * to_scale, ANSWER_SECONDS)
	tween.tween_property(button, "self_modulate", light, ANSWER_SECONDS)


func _light_the_name() -> void:
	var shader := Shader.new()
	shader.code = NAME_SHADER
	_name_material = ShaderMaterial.new()
	_name_material.shader = shader
	_name_material.set_shader_parameter("hot", Style.PULSE)
	_name_material.set_shader_parameter("gold", Style.GOLD)
	_name_material.set_shader_parameter("ember", Style.EMBER)
	name_label.material = _name_material
	name_label.resized.connect(func() -> void: _name_material.set_shader_parameter("box", name_label.size))
	reveal = 0.0
	_intro.append(create_tween())
	_intro.back().tween_property(self, "reveal", 1.0, REVEAL_SECONDS).set_delay(REVEAL_DELAY)


## Words that are a button, with a dark edge so they read over the picture.
func _word(parent: Control, text: String, font_size: int, color: Color) -> Button:
	var button := Style.word_button(text, font_size, color, true)
	parent.add_child(button)
	return button


func _label(parent: Control, text: String, font_size: int, color: Color, font: Font) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _space(parent: Control, height: float) -> void:
	var space := Control.new()
	space.custom_minimum_size = Vector2(0, height)
	parent.add_child(space)


# A warm light behind the name, breathing slowly.
class _Halo:
	extends Control
	var target: Label
	var seconds := 0.0

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		seconds += delta
		queue_redraw()

	func _draw() -> void:
		if target == null:
			return
		Style.draw_glow(self, target.global_position + target.size * 0.5, 330, Style.GOLD, 0.35 + 0.05 * sin(seconds * 1.1))
