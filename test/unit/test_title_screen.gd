extends GutTest
## The title on its own: its menu of words, the name in fire and the picture.

var pressed: Array[String] = []


func before_each() -> void:
	pressed.clear()


func test_with_nothing_to_continue_the_menu_is_new_game_and_settings() -> void:
	var title := _title(TitleScreen.Mode.NEW)
	assert_null(title.continue_button)
	assert_null(title.summary_label)
	assert_eq(title.main_button, title.new_game_button)
	assert_eq(title.new_game_button.text, "Nueva partida")
	assert_eq(title.settings_button.text, "Ajustes")
	assert_null(title.notice_label)


func test_with_a_game_continue_comes_first_and_is_the_largest() -> void:
	var title := _title(TitleScreen.Mode.CONTINUE, "Zhao Mei · Temple del Cuerpo, etapa 4")
	assert_eq(title.main_button, title.continue_button)
	assert_eq(title.continue_button.text, "Continuar")
	var sizes: Array[int] = []
	for button: Button in [title.continue_button, title.new_game_button, title.settings_button]:
		sizes.append(button.get_theme_font_size("font_size"))
	assert_true(sizes[0] > sizes[1] and sizes[1] > sizes[2], "narrower at each step, like a cone: %s" % [sizes])
	assert_lt(title.continue_button.get_index(), title.new_game_button.get_index())
	assert_lt(title.new_game_button.get_index(), title.settings_button.get_index())


func test_where_the_player_is_sits_right_under_continue() -> void:
	var title := _title(TitleScreen.Mode.CONTINUE, "Zhao Mei · Temple del Cuerpo, etapa 4")
	assert_eq(title.summary_label.text, "Zhao Mei · Temple del Cuerpo, etapa 4")
	assert_eq(title.summary_label.get_parent(), title.continue_button.get_parent())
	assert_eq(title.summary_label.get_index(), title.continue_button.get_index() + 1, "nothing between them")
	assert_eq(title.summary_label.get_parent().get_theme_constant("separation"), 0, "and no gap")


func test_where_the_player_is_reads_over_the_mist() -> void:
	var title := _title(TitleScreen.Mode.CONTINUE, "Zhao Mei · Temple del Cuerpo, etapa 4")
	var label := title.summary_label
	assert_gt(label.get_theme_color("font_color").get_luminance(), 0.8, "light letters")
	assert_gte(label.get_theme_constant("outline_size"), 8, "with a dark edge")
	assert_lt(label.get_theme_color("font_outline_color").get_luminance(), 0.1)
	assert_gte(label.get_theme_font_size("font_size"), 20, "not small")
	assert_eq(label.get_theme_font("font"), Style.regular(), "upright, not italic")


func test_new_game_and_settings_sit_close_under_continue() -> void:
	var title := _title(TitleScreen.Mode.CONTINUE, "Zhao Mei · Temple del Cuerpo, etapa 4")
	var menu := title.summary_label.get_parent()
	var gap := menu.get_child(title.summary_label.get_index() + 1) as Control
	assert_eq(gap.get_index() + 1, title.new_game_button.get_index(), "only a small gap before \"Nueva partida\"")
	assert_lte(gap.custom_minimum_size.y, 16.0)
	assert_eq(title.settings_button.get_index(), title.new_game_button.get_index() + 1, "and \"Ajustes\" right after it")


func test_the_menu_is_words_without_boxes() -> void:
	var title := _title(TitleScreen.Mode.CONTINUE, "Zhao Mei")
	for button: Button in [title.continue_button, title.new_game_button, title.settings_button]:
		assert_true(button.get_theme_stylebox("normal") is StyleBoxEmpty, button.text)
		assert_eq(button.get_theme_font("font"), Style.display(), button.text)


func test_a_blocked_game_explains_and_still_offers_a_new_game() -> void:
	var title := _title(TitleScreen.Mode.BLOCKED)
	assert_null(title.continue_button)
	assert_not_null(title.notice_label)
	assert_string_contains(title.notice_label.text, "versión más nueva")
	assert_eq(title.main_button, title.new_game_button)
	assert_not_null(title.settings_button)


func test_each_word_says_what_was_chosen() -> void:
	var title := _title(TitleScreen.Mode.CONTINUE, "Zhao Mei")
	title.continue_pressed.connect(func() -> void: pressed.append("continue"))
	title.new_game_pressed.connect(func() -> void: pressed.append("new"))
	title.settings_pressed.connect(func() -> void: pressed.append("settings"))
	title.continue_button.pressed.emit()
	title.new_game_button.pressed.emit()
	title.settings_button.pressed.emit()
	assert_eq(pressed, ["continue", "new", "settings"] as Array[String])


func test_the_name_burns_in_the_letters_of_the_title() -> void:
	var title := _title(TitleScreen.Mode.NEW)
	assert_eq(title.name_label.text, "Linaje Inmortal")
	assert_eq(title.name_label.get_theme_font("font"), Style.display())
	assert_true(title.name_label.material is ShaderMaterial)


func test_the_letters_of_the_name_light_one_by_one_and_then_stay_lit() -> void:
	var title := _title(TitleScreen.Mode.NEW)
	assert_eq(title.reveal, 0.0, "dark at first")
	await wait_seconds(TitleScreen.REVEAL_DELAY + TitleScreen.REVEAL_SECONDS * 0.5)
	assert_between(title.reveal, 0.1, 0.9, "lighting")
	await wait_seconds(TitleScreen.REVEAL_SECONDS * 0.5 + 0.3)
	assert_eq(title.reveal, 1.0, "all lit")
	assert_eq((title.name_label.material as ShaderMaterial).get_shader_parameter("reveal"), 1.0)


func test_the_menu_can_be_touched_while_it_fades_in() -> void:
	var title := _title(TitleScreen.Mode.CONTINUE, "Zhao Mei")
	title.continue_pressed.connect(func() -> void: pressed.append("continue"))
	assert_lt(title.continue_button.get_parent().modulate.a, 1.0, "still fading in")
	title.continue_button.pressed.emit()
	assert_eq(pressed, ["continue"] as Array[String])


func test_the_picture_is_behind_the_words() -> void:
	var title := _title(TitleScreen.Mode.NEW)
	assert_not_null(title.scenery)
	assert_eq(title.scenery.get_index(), 0)
	assert_eq(title.scenery.mouse_filter, Control.MOUSE_FILTER_IGNORE, "it never takes a touch meant for the menu")


func test_the_picture_moves_with_time() -> void:
	var title := _title(TitleScreen.Mode.NEW)
	var before := title.scenery.seconds
	await wait_frames(5)
	assert_gt(title.scenery.seconds, before)


func test_the_motto_reads_over_the_sky() -> void:
	var title := _title(TitleScreen.Mode.NEW)
	assert_eq(title.motto_label.text, "El talento se agota; la llama no.")
	assert_eq(title.motto_label.get_theme_color("font_color"), Style.OLD_FLAME, "a light warm colour")
	assert_gte(title.motto_label.get_theme_constant("outline_size"), 6, "with a dark edge")
	assert_eq(title.motto_label.get_theme_color("font_outline_color").v, Style.NIGHT.v)


func test_at_first_the_name_lights_and_the_menu_is_on_its_way() -> void:
	var title := _title(TitleScreen.Mode.CONTINUE, "Zhao Mei")
	assert_true(title.is_introducing())
	assert_lt(title.reveal, 1.0)
	assert_lt(title.motto_label.modulate.a, 1.0)


func test_a_touch_anywhere_during_the_intro_shows_everything_at_once() -> void:
	var title := _title(TitleScreen.Mode.CONTINUE, "Zhao Mei")
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	title._input(touch)
	assert_false(title.is_introducing())
	assert_eq(title.reveal, 1.0, "every letter lit")
	assert_eq(title.motto_label.modulate.a, 1.0)
	assert_eq(title.continue_button.get_parent().modulate.a, 1.0, "the menu is there")


func test_a_click_also_skips_the_intro_and_a_release_does_not() -> void:
	var title := _title(TitleScreen.Mode.NEW)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	title._input(release)
	assert_true(title.is_introducing(), "letting go is not a touch")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	title._input(click)
	assert_false(title.is_introducing())
	assert_eq(title.reveal, 1.0)


func test_skipping_stays_skipped_and_a_later_touch_changes_nothing() -> void:
	var title := _title(TitleScreen.Mode.NEW)
	title.skip_intro()
	await wait_seconds(0.2)
	assert_eq(title.reveal, 1.0, "the name is not lit again from the start")
	assert_eq(title.motto_label.modulate.a, 1.0)
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	title._input(touch)
	assert_eq(title.reveal, 1.0)


func test_without_a_touch_the_intro_ends_on_its_own() -> void:
	var title := _title(TitleScreen.Mode.NEW)
	await wait_seconds(TitleScreen.REVEAL_DELAY + TitleScreen.REVEAL_SECONDS + 0.9)
	assert_false(title.is_introducing())
	assert_almost_eq(title.reveal, 1.0, 0.001)
	assert_almost_eq(title.main_button.get_parent().modulate.a, 1.0, 0.001)


func test_the_menu_words_are_listed_top_to_bottom() -> void:
	var title := _title(TitleScreen.Mode.CONTINUE, "Zhao Mei")
	assert_eq(title.menu_buttons(), [title.continue_button, title.new_game_button, title.settings_button] as Array[Button])
	var fresh := _title(TitleScreen.Mode.NEW)
	assert_eq(fresh.menu_buttons(), [fresh.new_game_button, fresh.settings_button] as Array[Button])


func test_a_word_grows_and_lights_under_the_pointer_and_settles_when_it_leaves() -> void:
	var title := _title(TitleScreen.Mode.CONTINUE, "Zhao Mei")
	await wait_frames(2)
	var word := title.continue_button
	assert_almost_eq(word.pivot_offset, word.size / 2.0, Vector2.ONE * 0.01, "it grows from its centre")
	word.mouse_entered.emit()
	await wait_seconds(TitleScreen.ANSWER_SECONDS + 0.1)
	assert_almost_eq(word.scale, Vector2.ONE * TitleScreen.HOVER_SCALE, Vector2.ONE * 0.01)
	assert_gt(word.self_modulate.r, 1.0, "brighter")
	word.mouse_exited.emit()
	await wait_seconds(TitleScreen.ANSWER_SECONDS + 0.1)
	assert_almost_eq(word.scale, Vector2.ONE, Vector2.ONE * 0.01)
	assert_eq(word.self_modulate, Color.WHITE)


func test_a_word_sinks_and_flashes_while_pressed_on_every_word() -> void:
	var title := _title(TitleScreen.Mode.CONTINUE, "Zhao Mei")
	for word in title.menu_buttons():
		word.button_down.emit()
		await wait_seconds(TitleScreen.ANSWER_SECONDS + 0.1)
		assert_almost_eq(word.scale, Vector2.ONE * TitleScreen.PRESS_SCALE, Vector2.ONE * 0.01, word.text)
		assert_gt(word.self_modulate.r, TitleScreen.HOVER_LIGHT.r - 0.01, "a flash: " + word.text)
		word.button_up.emit()
		await wait_seconds(TitleScreen.ANSWER_SECONDS + 0.1)
		assert_lte(word.scale.x, TitleScreen.HOVER_SCALE + 0.01, "it comes back up: " + word.text)
		assert_gte(word.scale.x, 1.0 - 0.01)


func test_choosing_a_word_with_the_keys_answers_like_the_pointer() -> void:
	var title := _title(TitleScreen.Mode.NEW)
	var word := title.settings_button
	word.focus_entered.emit()
	await wait_seconds(TitleScreen.ANSWER_SECONDS + 0.1)
	assert_almost_eq(word.scale, Vector2.ONE * TitleScreen.HOVER_SCALE, Vector2.ONE * 0.01)
	word.focus_exited.emit()
	await wait_seconds(TitleScreen.ANSWER_SECONDS + 0.1)
	assert_almost_eq(word.scale, Vector2.ONE, Vector2.ONE * 0.01)


func test_pressing_a_word_still_does_its_job_at_once() -> void:
	var title := _title(TitleScreen.Mode.CONTINUE, "Zhao Mei")
	title.settings_pressed.connect(func() -> void: pressed.append("settings"))
	title.settings_button.button_down.emit()
	title.settings_button.pressed.emit()
	assert_eq(pressed, ["settings"] as Array[String], "the answer is only a look, never a wait")


func _title(mode: TitleScreen.Mode, summary: String = "") -> TitleScreen:
	var title := TitleScreen.new()
	title.mode = mode
	title.summary = summary
	add_child_autofree(title)
	return title
