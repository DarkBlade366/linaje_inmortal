extends GutTest
## The settings window on its own: rows, silence, closing and how it looks.

var panel: SoundPanel
var settings: SoundSettings
var told := 0


func before_each() -> void:
	panel = SoundPanel.new()
	panel.size = Vector2(720, 1280)
	add_child_autofree(panel)
	panel.changed.connect(func() -> void: told += 1)
	settings = SoundSettings.new()
	told = 0


func _speaker(row: String) -> Button:
	return panel.speakers[row]


func _bar(row: String) -> HSlider:
	return panel.bars[row]


func _number(row: String) -> String:
	return (panel.numbers[row] as Label).text


# --- What it shows ----------------------------------------------------------------

func test_it_starts_closed() -> void:
	assert_false(panel.is_open())
	assert_false(panel.visible)


func test_it_has_a_row_for_the_general_volume_the_music_and_the_effects() -> void:
	assert_eq(SoundPanel.ROWS, ["general", "music", "effects"] as Array[String])
	for row in SoundPanel.ROWS:
		assert_not_null(panel.speakers.get(row), row)
		assert_not_null(panel.bars.get(row), row)
		assert_not_null(panel.numbers.get(row), row)
	assert_eq((panel.names["music"] as Label).text, "Música")


func test_opening_shows_the_settings_and_how_loud_each_row_is() -> void:
	settings.general = 0.9
	settings.music = 0.6
	settings.effects = 0.8
	settings.music_muted = true
	panel.open(settings)
	assert_true(panel.is_open())
	assert_true(panel.visible)
	assert_eq(_bar("general").value, 0.9)
	assert_eq(_bar("music").value, 0.6)
	assert_eq(_number("general"), "90 %")
	assert_eq(_number("music"), "60 %")
	assert_eq(_number("effects"), "80 %")
	assert_true(_speaker("music").button_pressed)
	assert_false(_speaker("effects").button_pressed)
	assert_eq(told, 0, "opening changes nothing by itself")


func test_it_shows_the_version_of_the_game() -> void:
	assert_string_contains(panel.version_label.text, "versión 0.1")


# --- Moving the controls ----------------------------------------------------------

func test_moving_a_bar_changes_the_settings_and_its_number_at_once() -> void:
	panel.open(settings)
	_bar("general").value = 0.45
	assert_eq(settings.general, 0.45)
	assert_eq(_number("general"), "45 %")
	assert_eq(told, 1)
	_bar("effects").value = 0.0
	assert_eq(settings.effects, 0.0)
	assert_eq(_number("effects"), "0 %")


func test_the_speaker_silences_its_row_and_gives_it_back_where_it_was() -> void:
	settings.music = 0.35
	panel.open(settings)
	_speaker("music").button_pressed = true
	assert_true(settings.music_muted)
	assert_eq(settings.music, 0.35, "the bar keeps its volume")
	assert_eq(_bar("music").value, 0.35)
	assert_false(settings.effects_muted, "only that row")
	_speaker("music").button_pressed = false
	assert_false(settings.music_muted)
	assert_eq(settings.music, 0.35)
	assert_eq(told, 2)


func test_silencing_everything_greys_the_other_rows_and_takes_them_out_of_reach() -> void:
	panel.open(settings)
	_speaker("general").button_pressed = true
	assert_true(settings.muted)
	for row: String in ["music", "effects"]:
		assert_true(panel.looks_muted(row), row + " looks silenced")
		assert_true(_speaker(row).disabled, row + " cannot be touched")
		assert_false(_bar(row).editable, row)
	assert_false(settings.music_muted, "their own silence is not touched")
	_speaker("general").button_pressed = false
	for row: String in ["music", "effects"]:
		assert_false(panel.looks_muted(row), row)
		assert_false(_speaker(row).disabled, row)
		assert_true(_bar(row).editable, row)


func test_a_row_silenced_on_its_own_stays_so_when_everything_comes_back() -> void:
	panel.open(settings)
	_speaker("effects").button_pressed = true
	_speaker("general").button_pressed = true
	_speaker("general").button_pressed = false
	assert_true(panel.looks_muted("effects"))
	assert_false(panel.looks_muted("music"))


func test_opening_again_shows_the_settings_given_not_the_last_ones() -> void:
	panel.open(settings)
	_speaker("general").button_pressed = true
	panel.close()
	var other := SoundSettings.new()
	panel.open(other)
	assert_false(_speaker("general").button_pressed)
	assert_false(_speaker("music").disabled, "nothing left out of reach")
	assert_true(_bar("music").editable)


# --- How it looks: silence is greyed, never lit up ----------------------------------

func test_a_silenced_row_is_grey_and_a_sounding_one_is_gold() -> void:
	panel.open(settings)
	assert_eq(panel.speaker_colour("music"), Style.GOLD)
	_speaker("music").button_pressed = true
	assert_eq(panel.speaker_colour("music"), Style.INK_DIM)
	var number := panel.numbers["music"] as Label
	assert_eq(number.get_theme_color("font_color"), Style.INK_FAINT)
	var fill := _bar("music").get_theme_stylebox("grabber_area") as StyleBoxFlat
	assert_ne(fill.bg_color, Style.GOLD, "the bar is not gold")
	assert_lt(fill.bg_color.get_luminance(), Style.GOLD.get_luminance())


func test_no_speaker_and_not_the_cross_has_a_box_in_any_state() -> void:
	var buttons: Array[Button] = [panel.close_button]
	for row in SoundPanel.ROWS:
		buttons.append(_speaker(row))
	for button in buttons:
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			assert_is(button.get_theme_stylebox(state), StyleBoxEmpty, "%s %s" % [button.tooltip_text, state])


func test_the_knob_sits_where_the_bar_says() -> void:
	panel.open(settings)
	await wait_process_frames(2)
	var bar := _bar("music")
	bar.value = 0.0
	assert_almost_eq(SoundPanel.knob_at(bar).x, SoundPanel.KNOB, 0.01)
	bar.value = 1.0
	assert_almost_eq(SoundPanel.knob_at(bar).x, bar.size.x - SoundPanel.KNOB, 0.01)
	bar.value = 0.5
	assert_almost_eq(SoundPanel.knob_at(bar).x, bar.size.x / 2.0, 0.01)


# --- Closing ------------------------------------------------------------------------

func test_the_cross_closes_it() -> void:
	panel.open(settings)
	panel.close_button.pressed.emit()
	assert_false(panel.is_open())


func test_a_touch_outside_the_window_closes_it() -> void:
	panel.open(settings)
	var touch := InputEventMouseButton.new()
	touch.button_index = MOUSE_BUTTON_LEFT
	touch.pressed = true
	panel.shade.gui_input.emit(touch)
	assert_false(panel.is_open())


func test_a_finger_outside_the_window_closes_it_but_not_when_lifted() -> void:
	panel.open(settings)
	var lifted := InputEventScreenTouch.new()
	lifted.pressed = false
	panel.shade.gui_input.emit(lifted)
	assert_true(panel.is_open(), "lifting a finger is not a touch")
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	panel.shade.gui_input.emit(touch)
	assert_false(panel.is_open())


func test_escape_closes_it() -> void:
	panel.open(settings)
	var escape := InputEventAction.new()
	escape.action = "ui_cancel"
	escape.pressed = true
	panel._unhandled_input(escape)
	assert_false(panel.is_open())


func test_escape_does_nothing_while_it_is_closed() -> void:
	var escape := InputEventAction.new()
	escape.action = "ui_cancel"
	escape.pressed = true
	panel._unhandled_input(escape)
	assert_false(panel.is_open())
	assert_false(panel.visible)


func test_closing_twice_is_harmless() -> void:
	panel.open(settings)
	panel.close()
	panel.close()
	assert_false(panel.is_open())


func test_it_fades_in_and_out_and_lets_touches_through_while_it_goes() -> void:
	panel.open(settings)
	assert_lt(panel.modulate.a, 1.0, "it fades in")
	await wait_seconds(SoundPanel.OPEN_SECONDS + 0.1)
	assert_almost_eq(panel.modulate.a, 1.0, 0.01)
	assert_almost_eq(panel.window.scale, Vector2.ONE, Vector2.ONE * 0.01, "it grows to its size")
	panel.close()
	assert_true(panel.visible, "still fading away")
	assert_eq(panel.mouse_filter, Control.MOUSE_FILTER_IGNORE, "but no longer in the way")
	assert_eq(panel.shade.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	await wait_seconds(SoundPanel.CLOSE_SECONDS + 0.1)
	assert_false(panel.visible)


func test_opening_while_it_fades_away_brings_it_back_whole() -> void:
	panel.open(settings)
	panel.close()
	panel.open(settings)
	await wait_seconds(SoundPanel.CLOSE_SECONDS + SoundPanel.OPEN_SECONDS + 0.1)
	assert_true(panel.visible, "the fading away does not hide it after all")
	assert_true(panel.is_open())
	assert_eq(panel.mouse_filter, Control.MOUSE_FILTER_STOP)
	assert_eq(panel.shade.mouse_filter, Control.MOUSE_FILTER_STOP)
