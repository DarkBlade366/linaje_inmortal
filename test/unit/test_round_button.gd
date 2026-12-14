extends GutTest
## A small round button of the valley's wood: its icon on a disc, its words
## under it, dimmed when it cannot be pressed.


func _button(icon := "hall", words := "Entrar") -> RoundButton:
	var b := RoundButton.new(icon, words)
	add_child_autofree(b)
	return b


func test_it_shows_its_icon_and_its_words_under_the_disc() -> void:
	var b := _button()
	await wait_frames(2)
	assert_eq(b.text, "", "no words inside the button")
	assert_eq(b.caption, "Entrar")
	assert_eq(b.tooltip_text, "Entrar")
	var icon := b.find_children("*", "TextureRect", true, false)
	assert_eq(icon.size(), 1)
	assert_eq((icon[0] as TextureRect).texture, GameIcons.texture("hall"))
	var label := b.find_children("*", "Label", true, false)[0] as Label
	assert_eq(label.text, "Entrar")
	assert_gt(label.position.y, RoundButton.DISC, "under the disc")


func test_its_icon_and_words_can_change() -> void:
	var b := _button()
	b.picture = "family"
	b.caption = "Ver ficha"
	var icons := b.find_children("*", "TextureRect", true, false).filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())
	assert_eq(icons.size(), 1, "one icon, the old one let go")
	assert_eq((icons[0] as TextureRect).texture, GameIcons.texture("family"))
	assert_eq(b.tooltip_text, "Ver ficha")


func test_up_draws_an_arrow_and_needs_no_icon() -> void:
	var b := _button("up", "Mejorar")
	assert_eq(b.find_children("*", "TextureRect", true, false).size(), 0)
	assert_eq(b.picture, "up")


func test_dimmed_it_fades_and_cannot_be_pressed() -> void:
	var b := _button()
	var pressed := {"n": 0}
	b.pressed.connect(func() -> void: pressed.n += 1)
	b.disabled = true
	b.queue_redraw()
	await wait_frames(2)
	var label := b.find_children("*", "Label", true, false)[0] as Label
	assert_almost_eq(label.modulate.a, RoundButton.DIMMED, 0.001)
	b.disabled = false
	b.queue_redraw()
	await wait_frames(2)
	assert_almost_eq(label.modulate.a, 1.0, 0.001)
	assert_true(b.has_meta("answers"), "it answers a touch")


func test_it_is_small() -> void:
	var b := _button()
	assert_lt(b.custom_minimum_size.x, 130.0)
	assert_lt(b.custom_minimum_size.y, 110.0)
