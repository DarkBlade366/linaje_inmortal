extends GutTest
## The panel over the whole screen: messages, questions and menus.

var panel: ModalPanel
var chosen: Array[String] = []


func before_each() -> void:
	panel = ModalPanel.new()
	add_child_autofree(panel)
	chosen.clear()


func test_a_menu_shows_its_choices_in_order() -> void:
	panel.choose("Menú", "", _choices(["Ajustes", "Volver", "Seguir"]))
	assert_true(panel.is_open())
	assert_eq(panel.title_text(), "Menú")
	assert_eq(panel.button_texts(), PackedStringArray(["Ajustes", "Volver", "Seguir"]))


func test_choosing_runs_its_action_and_closes_the_menu() -> void:
	panel.choose("Menú", "", _choices(["Ajustes", "Volver"]))
	assert_true(panel.press_text("Volver"))
	assert_eq(chosen, ["Volver"] as Array[String])
	assert_false(panel.is_open())


func test_a_choice_without_an_action_only_closes() -> void:
	panel.choose("Menú", "", [{"text": "Seguir"}] as Array[Dictionary])
	assert_true(panel.press_text("Seguir"))
	assert_false(panel.is_open())


func test_pressing_a_text_that_is_not_there_does_nothing() -> void:
	panel.choose("Menú", "", _choices(["Ajustes"]))
	assert_false(panel.press_text("Salir"))
	assert_true(panel.is_open())
	assert_eq(chosen.size(), 0)


func test_pressing_with_no_panel_open_does_nothing() -> void:
	assert_false(panel.press_text("Ajustes"))


func test_a_menu_with_no_choice_is_not_shown() -> void:
	panel.choose("Menú", "", [] as Array[Dictionary])
	assert_false(panel.is_open())


func test_a_menu_asked_while_a_message_is_open_waits_its_turn() -> void:
	panel.notice("Etapa 2", "Hueso")
	panel.choose("Menú", "", _choices(["Ajustes"]))
	assert_eq(panel.title_text(), "Etapa 2")
	panel.press()
	assert_eq(panel.title_text(), "Menú")
	assert_eq(panel.button_texts(), PackedStringArray(["Ajustes"]))


func test_a_message_after_a_menu_has_its_own_buttons_only() -> void:
	panel.choose("Menú", "", _choices(["Ajustes", "Volver"]))
	panel.ask("Empezar de nuevo", "¿Seguro?", "Borrar", Callable(), "Conservar")
	panel.press_text("Ajustes")
	assert_eq(panel.title_text(), "Empezar de nuevo")
	assert_eq(panel.button_texts(), PackedStringArray(["Conservar", "Borrar"]))


func test_a_choice_can_open_another_panel_which_shows_next() -> void:
	panel.choose("Menú", "", [{"text": "Volver", "action": func() -> void: panel.notice("Guardado", "Listo")}] as Array[Dictionary])
	panel.press_text("Volver")
	assert_true(panel.is_open())
	assert_eq(panel.title_text(), "Guardado")


func test_an_empty_body_is_hidden_and_a_later_one_shown() -> void:
	panel.choose("Menú", "", _choices(["Seguir"]))
	assert_false(panel._body.visible)
	panel.press_text("Seguir")
	panel.notice("Aviso", "Texto")
	assert_true(panel._body.visible)


func _choices(texts: Array) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for text: String in texts:
		list.append({"text": text, "action": func() -> void: chosen.append(text)})
	return list


# --- the card's picture and voice ------------------------------------------------

func test_a_notice_can_carry_a_painted_picture_on_top() -> void:
	panel.notice("El arroyo vuelve", "El agua llega.", "Continuar", "stream")
	assert_eq(panel.picture_shown(), "stream")
	assert_false(panel.is_speech())


func test_without_a_picture_or_with_an_unknown_one_none_is_shown() -> void:
	panel.notice("Aviso", "Algo")
	assert_null(panel.picture_shown())
	panel.press()
	panel.notice("Aviso", "Algo", "Continuar", "not_an_icon")
	assert_null(panel.picture_shown())


func test_what_someone_says_comes_in_their_voice_with_their_face() -> void:
	var face := ImageTexture.create_from_image(Image.create(8, 8, false, Image.FORMAT_RGBA8))
	panel.say("Zhao Jinhai", "«No lo haces del todo mal.»", face)
	assert_eq(panel.title_text(), "Zhao Jinhai")
	assert_eq(panel.picture_shown(), face)
	assert_true(panel.is_speech())
	assert_eq(panel.button_texts(), PackedStringArray(["Cerrar"]))
	panel.notice("Aviso", "Algo")
	panel.press()
	assert_false(panel.is_speech(), "the next card is plain words again")
	assert_null(panel.picture_shown())


func test_the_buttons_are_of_wood() -> void:
	panel.ask("¿Seguro?", "Algo", "Sí", func() -> void: pass, "No")
	for button: Button in panel.find_children("*", "Button", true, false):
		if button.visible and button.text in ["Sí", "No"]:
			assert_eq((button.get_theme_stylebox("normal") as StyleBoxFlat).bg_color, Style.WOOD)


func test_a_power_in_the_words_is_drawn_with_the_fist() -> void:
	var panel := ModalPanel.new()
	add_child_autofree(panel)
	panel.notice("Retar", "Tu poder: %s [contra] %s" % [Words.marks(42), Words.marks(60)])
	assert_true(panel.draws_fist())
	assert_eq(panel.body_text(), "Tu poder: 42 ✊ [contra] 60 ✊", "the words, as written")
	var rich := panel.find_child("RichBody", true, false) as RichTextLabel
	assert_false(rich.get_parsed_text().contains("✊"), "the mark gives way to the painted fist")
	assert_string_contains(rich.get_parsed_text(), "[contra]", "brackets in the words stay words")
	assert_false((panel.find_child("Body", true, false) as Label).visible)
	panel.press(true)
	panel.notice("Aviso", "Sin poder aquí.")
	assert_false(panel.draws_fist(), "plain words stay plain")
	assert_true((panel.find_child("Body", true, false) as Label).visible)
