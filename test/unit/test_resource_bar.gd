extends GutTest
## The bar at the top: what the family has, in chips with painted icons.

var bar: ResourceBar
var state: GameState


func before_each() -> void:
	bar = ResourceBar.new()
	bar.size = Vector2(720, ResourceBar.HEIGHT)
	add_child_autofree(bar)
	state = GameState.new()


func test_it_shows_the_four_things_the_family_keeps() -> void:
	assert_eq(ResourceBar.KINDS, ["stones", "herbs", "roots", "pills"] as Array[String])
	for kind: String in ResourceBar.KINDS:
		assert_true(GameIcons.has(kind), kind)


func test_it_writes_whole_amounts_with_thousands() -> void:
	state.stones = 1234.9
	state.herbs = 7.2
	state.roots = 3
	state.support_pills = 1
	bar.show_state(state)
	assert_eq(bar.amount_text("stones"), "1.234")
	assert_eq(bar.amount_text("herbs"), "7")
	assert_eq(bar.amount_text("roots"), "3")
	assert_eq(bar.amount_text("pills"), "1")


func test_it_follows_the_game_when_amounts_change() -> void:
	bar.show_state(state)
	assert_eq(bar.amount_text("stones"), "0")
	state.stones = 60.0
	bar.show_state(state)
	assert_eq(bar.amount_text("stones"), "60")


func test_an_unknown_kind_has_no_amount() -> void:
	assert_eq(bar.amount_text("gold"), "")
	assert_eq(ResourceBar.amount(state, "gold"), "")


func test_it_leaves_the_corner_free_for_the_menu() -> void:
	state.stones = 999999.0
	state.herbs = 99999.0
	state.roots = 9999
	state.support_pills = 999
	bar.show_state(state)
	await wait_physics_frames(3)
	var right := 0.0
	for child: Node in bar.get_children():
		var row := child as Control
		right = maxf(right, row.position.x + row.get_combined_minimum_size().x)
	assert_lt(right, 720.0 - CornerIcon.SIZE - 12.0)


func test_it_does_not_catch_touches() -> void:
	for child: Node in bar.get_children():
		assert_eq((child as Control).mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_the_power_of_the_force_is_the_last_chip_and_answers_a_touch() -> void:
	var bar := ResourceBar.new()
	add_child_autofree(bar)
	bar.show_power(12345)
	assert_eq(bar.power_chip.text, "12.345", "the fist says what the number is")
	assert_eq(bar.power_chip.icon, GameIcons.texture("power"))
	assert_eq(bar.power_chip.get_index(), bar.power_chip.get_parent().get_child_count() - 1)
	watch_signals(bar)
	bar.power_chip.pressed.emit()
	assert_signal_emitted(bar, "power_pressed")
