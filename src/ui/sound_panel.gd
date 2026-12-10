class_name SoundPanel
extends Control
## The settings, in a window over the whole screen: the general volume, the
## music and the effects. Each row has a speaker that silences it, a bar and
## how loud it is. Everything is applied at once; there is nothing to save.
## It closes with the cross, a touch outside the window or Escape.

signal changed

const ROWS: Array[String] = ["general", "music", "effects"]
const ROW_NAMES := {"general": "General", "music": "Música", "effects": "Efectos"}
const OPEN_SECONDS := 0.18
const CLOSE_SECONDS := 0.12
## The window grows from this size as it opens.
const OPEN_FROM := 0.94
const WINDOW_WIDTH := 620.0
const WINDOW_COLOUR := Color("10161a")
const KNOB := 15.0

## Per row: speaker (a toggle: pressed is silenced), bar and number.
var speakers := {}
var bars := {}
var numbers := {}
var names := {}
var close_button: Button
var window: PanelContainer
var shade: ColorRect
var version_label: Label

var _settings: SoundSettings
var _open := false
var _tween: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	shade = ColorRect.new()
	shade.color = Color(Style.NIGHT, 0.72)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.gui_input.connect(_on_shade_input)
	add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	window = PanelContainer.new()
	window.custom_minimum_size = Vector2(WINDOW_WIDTH, 0)
	window.add_theme_stylebox_override("panel", _window_box())
	window.resized.connect(func() -> void: window.pivot_offset = window.size / 2.0)
	center.add_child(window)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	window.add_child(column)

	_header(column)
	_section(column, "Sonido")
	for row in ROWS:
		_row(column, row)

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	column.add_child(gap)
	version_label = Label.new()
	version_label.text = "Linaje Inmortal · versión %s" % ProjectSettings.get_setting("application/config/version", "0.1")
	version_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	version_label.add_theme_font_size_override("font_size", Style.SIZE_TINY)
	version_label.add_theme_color_override("font_color", Style.INK_FAINT)
	column.add_child(version_label)


func is_open() -> bool:
	return _open


## Shows the window with those settings, which it changes as the player
## moves the controls.
func open(settings: SoundSettings) -> void:
	_settings = null
	for row in ROWS:
		(bars[row] as HSlider).value = _volume_of(settings, row)
		(speakers[row] as Button).set_pressed_no_signal(_muted_of(settings, row))
	_settings = settings
	_refresh()
	_open = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_animate(1.0, 1.0, OPEN_SECONDS, Vector2.ONE * OPEN_FROM, 0.0)


func close() -> void:
	if not _open:
		return
	_open = false
	# Fading away it no longer takes touches: what is under it is free.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_animate(0.0, OPEN_FROM, CLOSE_SECONDS, Vector2.ONE, 1.0)


## Whether a row looks silenced: its own speaker, or the general one.
func looks_muted(row: String) -> bool:
	if (speakers[row] as Button).button_pressed:
		return true
	return row != "general" and (speakers["general"] as Button).button_pressed


func _unhandled_input(event: InputEvent) -> void:
	if _open and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func _on_shade_input(event: InputEvent) -> void:
	var touched := false
	if event is InputEventMouseButton:
		touched = (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
	elif event is InputEventScreenTouch:
		touched = (event as InputEventScreenTouch).pressed
	if touched and _open:
		close()


func _animate(alpha: float, scale_to: float, seconds: float, scale_from: Vector2, alpha_from: float) -> void:
	if _tween != null:
		_tween.kill()
	modulate.a = alpha_from
	window.scale = scale_from
	shade.mouse_filter = Control.MOUSE_FILTER_STOP if _open else Control.MOUSE_FILTER_IGNORE
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "modulate:a", alpha, seconds)
	_tween.tween_property(window, "scale", Vector2.ONE * scale_to, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if alpha == 0.0:
		_tween.chain().tween_callback(func() -> void: visible = false)


# The player moved a control: the settings take it and whoever listens is told.
func _took() -> void:
	_refresh()
	if _settings == null:
		return
	_settings.general = (bars["general"] as HSlider).value
	_settings.music = (bars["music"] as HSlider).value
	_settings.effects = (bars["effects"] as HSlider).value
	_settings.muted = (speakers["general"] as Button).button_pressed
	_settings.music_muted = (speakers["music"] as Button).button_pressed
	_settings.effects_muted = (speakers["effects"] as Button).button_pressed
	changed.emit()


## Brings every row to how it should look: numbers, silenced rows greyed
## (never lit up), and the music and effects out of reach while everything
## is silenced.
func _refresh() -> void:
	var all_silent: bool = (speakers["general"] as Button).button_pressed
	for row in ROWS:
		var muted := looks_muted(row)
		var bar: HSlider = bars[row]
		(numbers[row] as Label).text = "%d %%" % roundi(bar.value * 100.0)
		(numbers[row] as Label).add_theme_color_override("font_color", Style.INK_FAINT if muted else Style.DULL_GOLD)
		(names[row] as Label).add_theme_color_override("font_color", Style.INK_DIM if muted else Style.INK)
		bar.add_theme_stylebox_override("grabber_area", _fill(muted))
		bar.add_theme_stylebox_override("grabber_area_highlight", _fill(muted))
		bar.set_meta("muted", muted)
		bar.queue_redraw()
		(speakers[row] as Button).queue_redraw()
		if row != "general":
			bar.editable = not all_silent
			(speakers[row] as Button).disabled = all_silent


# --- Building the window ----------------------------------------------------------

func _header(column: VBoxContainer) -> void:
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	column.add_child(top)
	var balance := Control.new()
	balance.custom_minimum_size = Vector2(56, 56)
	top.add_child(balance)
	top.add_child(_ornament(false))
	var title := Label.new()
	title.text = "Ajustes"
	title.add_theme_font_override("font", Style.display())
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Style.GOLD)
	title.add_theme_color_override("font_outline_color", Color(Style.NIGHT, 0.9))
	title.add_theme_constant_override("outline_size", 6)
	top.add_child(title)
	top.add_child(_ornament(true))
	close_button = Button.new()
	close_button.custom_minimum_size = Vector2(56, 56)
	close_button.focus_mode = Control.FOCUS_ALL
	close_button.tooltip_text = "Cerrar"
	_plain(close_button)
	close_button.draw.connect(_draw_cross)
	close_button.mouse_entered.connect(close_button.queue_redraw)
	close_button.mouse_exited.connect(close_button.queue_redraw)
	close_button.pressed.connect(close)
	top.add_child(close_button)


func _section(column: VBoxContainer, text: String) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	column.add_child(line)
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", Style.display())
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Style.DULL_GOLD)
	line.add_child(label)
	var rule := ColorRect.new()
	rule.color = Color(Style.GOLD_DEEP, 0.4)
	rule.custom_minimum_size = Vector2(0, 1)
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(rule)


func _row(column: VBoxContainer, row: String) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	line.custom_minimum_size = Vector2(0, 64)
	column.add_child(line)

	var speaker := Button.new()
	speaker.toggle_mode = true
	speaker.custom_minimum_size = Vector2(56, 56)
	speaker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	speaker.tooltip_text = "Silenciar"
	_plain(speaker)
	speaker.draw.connect(_draw_speaker.bind(row))
	speaker.toggled.connect(func(_on: bool) -> void: _took())
	line.add_child(speaker)
	speakers[row] = speaker

	var label := Label.new()
	label.text = ROW_NAMES[row]
	label.custom_minimum_size = Vector2(118, 0)
	label.add_theme_font_size_override("font_size", Style.SIZE_BODY)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(label)
	names[row] = label

	var bar := HSlider.new()
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.step = 0.05
	bar.custom_minimum_size = Vector2(0, 52)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_bar(bar)
	bar.draw.connect(_draw_knob.bind(bar))
	bar.value_changed.connect(func(_value: float) -> void: _took())
	if row == "effects":
		# Letting go of the effects bar plays a touch, to hear how loud it is.
		bar.drag_ended.connect(func(moved: bool) -> void:
			if moved:
				SoundBoard.cue("button"))
	line.add_child(bar)
	bars[row] = bar

	var number := Label.new()
	number.custom_minimum_size = Vector2(76, 0)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	number.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	number.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(number)
	numbers[row] = number


## A button that shows only what is drawn on it: no box in any state, so a
## silenced speaker never lights up.
func _plain(button: Button) -> void:
	Style.make_plain(button)
	for state: String in ["hover_pressed", "focus"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())


func _window_box() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = WINDOW_COLOUR
	box.border_color = Style.GOLD_DEEP
	box.set_border_width_all(2)
	box.set_corner_radius_all(14)
	box.shadow_color = Color(0, 0, 0, 0.6)
	box.shadow_size = 24
	box.content_margin_left = 40
	box.content_margin_right = 40
	box.content_margin_top = 28
	box.content_margin_bottom = 30
	return box


## The bar: a dark track, a gold fill (grey when silenced) and no painted
## grabber: the knob is drawn over it, a jade bead.
func _style_bar(bar: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color("05080a")
	track.border_color = Color(Style.GOLD_DEEP, 0.35)
	track.set_border_width_all(1)
	track.set_corner_radius_all(6)
	track.content_margin_top = 6
	track.content_margin_bottom = 6
	bar.add_theme_stylebox_override("slider", track)
	bar.add_theme_stylebox_override("grabber_area", _fill(false))
	bar.add_theme_stylebox_override("grabber_area_highlight", _fill(false))
	var room := Image.create(int(KNOB * 2.0), int(KNOB * 2.0), false, Image.FORMAT_RGBA8)
	var empty := ImageTexture.create_from_image(room)
	for icon: String in ["grabber", "grabber_highlight", "grabber_disabled"]:
		bar.add_theme_icon_override(icon, empty)
	bar.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


func _fill(muted: bool) -> StyleBoxFlat:
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(Style.INK_FAINT, 0.9) if muted else Style.GOLD
	fill.set_corner_radius_all(6)
	fill.content_margin_top = 6
	fill.content_margin_bottom = 6
	return fill


func _ornament(leftward: bool) -> Control:
	var line := Control.new()
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.draw.connect(func() -> void:
		var y := line.size.y / 2.0
		var steps := 24
		for i in steps:
			var along := float(i) / steps
			var fade := 1.0 - along if leftward else along
			line.draw_line(Vector2(line.size.x * along, y), Vector2(line.size.x * (along + 1.0 / steps), y), Color(Style.GOLD_DEEP, fade), 1.5)
		var tip := Vector2(4, y) if leftward else Vector2(line.size.x - 4, y)
		line.draw_colored_polygon(PackedVector2Array([tip + Vector2(0, -5), tip + Vector2(5, 0), tip + Vector2(0, 5), tip + Vector2(-5, 0)]), Style.GOLD))
	return line


# --- Drawing --------------------------------------------------------------------

## Where the knob of a bar sits: the same spot the slider gives its grabber.
static func knob_at(bar: HSlider) -> Vector2:
	var ratio := (bar.value - bar.min_value) / (bar.max_value - bar.min_value)
	return Vector2(KNOB + ratio * (bar.size.x - KNOB * 2.0), bar.size.y / 2.0)


func _draw_knob(bar: HSlider) -> void:
	var muted: bool = bar.get_meta("muted", false)
	var spot := knob_at(bar)
	if not muted:
		Style.draw_glow(bar, spot, 26.0, Style.JADE, 0.35)
	bar.draw_circle(spot, KNOB, Color("2d3a35") if muted else Style.GOLD_DEEP)
	bar.draw_circle(spot, KNOB - 3.0, Color("4a5550") if muted else Style.JADE)
	bar.draw_circle(spot + Vector2(-3, -4), 4.0, Color(1, 1, 1, 0.15 if muted else 0.45))


func _draw_speaker(row: String) -> void:
	var speaker: Button = speakers[row]
	var muted := looks_muted(row)
	var colour := speaker_colour(row)
	var c := speaker.size / 2.0
	speaker.draw_colored_polygon(PackedVector2Array([
		c + Vector2(-14, -6), c + Vector2(-7, -6), c + Vector2(2, -14),
		c + Vector2(2, 14), c + Vector2(-7, 6), c + Vector2(-14, 6)]), colour)
	if muted:
		speaker.draw_line(c + Vector2(7, -7), c + Vector2(19, 7), colour, 3.0, true)
		speaker.draw_line(c + Vector2(19, -7), c + Vector2(7, 7), colour, 3.0, true)
	else:
		speaker.draw_arc(c + Vector2(2, 0), 8.0, -0.9, 0.9, 12, colour, 2.5, true)
		speaker.draw_arc(c + Vector2(2, 0), 15.0, -0.9, 0.9, 16, colour, 2.5, true)


## The colour of a row's speaker: gold when it sounds, grey when silenced.
func speaker_colour(row: String) -> Color:
	return Style.INK_DIM if looks_muted(row) else Style.GOLD


func _draw_cross() -> void:
	var c := close_button.size / 2.0
	var bright := close_button.is_hovered() or close_button.has_focus()
	close_button.draw_circle(c, 24.0, Color(Style.NIGHT, 0.6))
	close_button.draw_arc(c, 24.0, 0, TAU, 40, Style.GOLD if bright else Color(Style.GOLD_DEEP, 0.8), 1.5, true)
	close_button.draw_line(c + Vector2(-9, -9), c + Vector2(9, 9), Style.GOLD, 3.0, true)
	close_button.draw_line(c + Vector2(9, -9), c + Vector2(-9, 9), Style.GOLD, 3.0, true)


static func _volume_of(settings: SoundSettings, row: String) -> float:
	match row:
		"general":
			return settings.general
		"music":
			return settings.music
	return settings.effects


static func _muted_of(settings: SoundSettings, row: String) -> bool:
	match row:
		"general":
			return settings.muted
		"music":
			return settings.music_muted
	return settings.effects_muted
