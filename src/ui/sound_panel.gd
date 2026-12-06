class_name SoundPanel
extends Control
## The sound settings over the whole screen: how loud the music and the
## effects are, and silence for everything.

signal changed

var music_slider: HSlider
var effects_slider: HSlider
var mute_box: CheckBox
var close_button: Button

var _settings: SoundSettings


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var shade := ColorRect.new()
	shade.color = Color(Style.NIGHT, 0.82)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(600, 0)
	box.add_theme_stylebox_override("panel", Style.sheet())
	center.add_child(box)

	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 36)
	box.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	margin.add_child(column)

	var title := Label.new()
	title.text = "Sonido"
	title.add_theme_font_size_override("font_size", Style.SIZE_HEADING)
	title.add_theme_color_override("font_color", Style.GOLD)
	column.add_child(title)

	music_slider = _slider(column, "Música")
	effects_slider = _slider(column, "Efectos")

	mute_box = CheckBox.new()
	mute_box.text = "Silenciar todo"
	mute_box.add_theme_font_size_override("font_size", Style.SIZE_BODY)
	mute_box.custom_minimum_size = Vector2(0, 64)
	column.add_child(mute_box)

	close_button = Button.new()
	close_button.text = "Cerrar"
	close_button.custom_minimum_size = Vector2(200, 72)
	close_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	close_button.add_theme_font_size_override("font_size", Style.SIZE_BODY)
	close_button.pressed.connect(close)
	column.add_child(close_button)

	music_slider.value_changed.connect(func(_value: float) -> void: _took())
	effects_slider.value_changed.connect(func(_value: float) -> void: _took())
	mute_box.toggled.connect(func(_on: bool) -> void: _took())


func is_open() -> bool:
	return visible


## Shows the panel with those settings, which it changes as the player moves
## the controls.
func open(settings: SoundSettings) -> void:
	_settings = null
	music_slider.value = settings.music
	effects_slider.value = settings.effects
	mute_box.button_pressed = settings.muted
	_settings = settings
	visible = true


func close() -> void:
	visible = false


# The player moved a control: the settings take it and whoever listens is told.
func _took() -> void:
	if _settings == null:
		return
	_settings.music = music_slider.value
	_settings.effects = effects_slider.value
	_settings.muted = mute_box.button_pressed
	changed.emit()


func _slider(column: VBoxContainer, text: String) -> HSlider:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", Style.SIZE_BODY)
	column.add_child(label)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.custom_minimum_size = Vector2(0, 56)
	column.add_child(slider)
	return slider
