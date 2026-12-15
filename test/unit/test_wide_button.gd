extends GutTest
## The wide wooden button: icon, title and the line under it.


func test_it_shows_its_title_line_and_picture() -> void:
	var button := WideButton.new("pay", "Abonar", "10 piedras")
	add_child_autofree(button)
	assert_eq(button.text, "", "the words are its own labels")
	assert_eq((button.find_child("Title", true, false) as Label).text, "Abonar")
	var says := button.find_child("Says", true, false) as Label
	assert_eq(says.text, "10 piedras")
	assert_true(says.visible)
	assert_eq((button.find_child("Picture", true, false) as TextureRect).texture, GameIcons.texture("pay"))
	assert_eq(button.words(), "Abonar · 10 piedras")
	assert_eq(button.tooltip_text, "Abonar")


func test_without_a_line_or_picture_they_are_hidden() -> void:
	var button := WideButton.new("", "Negarse")
	add_child_autofree(button)
	assert_false((button.find_child("Says", true, false) as Label).visible)
	assert_false((button.find_child("Picture", true, false) as TextureRect).visible)
	assert_eq(button.words(), "Negarse")


func test_changing_its_words_shows_them() -> void:
	var button := WideButton.new("pay")
	add_child_autofree(button)
	button.title = "Saldar la deuda"
	button.says = "Las 8 piedras que faltan"
	assert_eq((button.find_child("Title", true, false) as Label).text, "Saldar la deuda")
	assert_true((button.find_child("Says", true, false) as Label).visible)
	button.says = ""
	assert_false((button.find_child("Says", true, false) as Label).visible)
	button.picture = "not_an_icon"
	assert_false((button.find_child("Picture", true, false) as TextureRect).visible, "an unknown picture shows nothing")


func test_a_dimmed_one_is_drawn_faded() -> void:
	var button := WideButton.new("pay", "Abonar")
	add_child_autofree(button)
	button.disabled = true
	assert_almost_eq((button.get_theme_stylebox("disabled") as StyleBoxFlat).bg_color.a, 0.3, 0.001)
	assert_almost_eq((button.get_theme_stylebox("normal") as StyleBoxFlat).bg_color.a, 0.9, 0.001)


func test_a_face_takes_the_place_of_the_picture() -> void:
	var button := WideButton.new("duel", "Enviar a Lin")
	add_child_autofree(button)
	assert_eq(button.shown_picture(), GameIcons.texture("duel"))
	var photo := ImageTexture.create_from_image(Image.create(8, 8, false, Image.FORMAT_RGBA8))
	button.face = photo
	assert_eq(button.shown_picture(), photo)
	button.face = null
	assert_eq(button.shown_picture(), GameIcons.texture("duel"), "without the face, the picture again")
	button.picture = ""
	assert_null(button.shown_picture(), "nothing at all: nothing shows")
