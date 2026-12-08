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


func test_the_picture_moves_with_time_and_the_islands_float_a_little() -> void:
	var title := _title(TitleScreen.Mode.NEW)
	var before := title.scenery.seconds
	await wait_frames(5)
	assert_gt(title.scenery.seconds, before)
	for seconds: float in [0.0, 3.0, 17.5, 600.0]:
		title.scenery.seconds = seconds
		for island in TitleScenery.ISLANDS.size():
			assert_between(title.scenery.bob(island), -6.0, 6.0)


func _title(mode: TitleScreen.Mode, summary: String = "") -> TitleScreen:
	var title := TitleScreen.new()
	title.mode = mode
	title.summary = summary
	add_child_autofree(title)
	return title
