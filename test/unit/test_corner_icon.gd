extends GutTest
## The drawn icon of the corner: the gear of the settings, the bars of the menu.

var icon: CornerIcon


func before_each() -> void:
	icon = CornerIcon.new()
	add_child_autofree(icon)


func test_it_has_no_words_only_its_name_as_tooltip() -> void:
	assert_eq(icon.text, "")
	assert_eq(icon.kind, CornerIcon.Kind.GEAR)
	assert_eq(icon.tooltip_text, "Ajustes")
	icon.kind = CornerIcon.Kind.MENU
	assert_eq(icon.tooltip_text, "Menú")


func test_it_answers_touches_like_the_words() -> void:
	assert_true(icon.has_meta("answers"))


func test_it_is_as_big_as_the_cross_of_the_windows() -> void:
	assert_eq(icon.custom_minimum_size, Vector2(WindowFrame.CROSS_SIZE, WindowFrame.CROSS_SIZE))


func test_it_has_no_box_in_any_state() -> void:
	for state: String in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		assert_true(icon.get_theme_stylebox(state) is StyleBoxEmpty, state)


func test_the_gear_has_its_teeth_inside_the_ring() -> void:
	var centre := Vector2(28, 28)
	var outline := CornerIcon.gear_outline(centre, CornerIcon.RADIUS)
	assert_eq(outline.size(), CornerIcon.TEETH * 5)
	var nearest := INF
	var furthest := 0.0
	for point in outline:
		var away := point.distance_to(centre)
		nearest = minf(nearest, away)
		furthest = maxf(furthest, away)
	assert_almost_eq(nearest, CornerIcon.RADIUS * CornerIcon.GEAR_INNER, 0.01)
	assert_almost_eq(furthest, CornerIcon.RADIUS * CornerIcon.GEAR_OUTER, 0.01)
	assert_lt(furthest, CornerIcon.RADIUS - 2.0, "inside the gold ring")
	assert_gt(nearest, CornerIcon.RADIUS * CornerIcon.GEAR_HOLE, "the hole does not cut the body")


func test_the_gear_is_round_its_teeth_evenly_spaced() -> void:
	var centre := Vector2.ZERO
	var outline := CornerIcon.gear_outline(centre, 20.0)
	var first_tips: Array[float] = []
	for i in CornerIcon.TEETH:
		first_tips.append(outline[i * 5 + 2].angle())
	for i in range(1, CornerIcon.TEETH):
		var gap := wrapf(first_tips[i] - first_tips[i - 1], 0.0, TAU)
		assert_almost_eq(gap, TAU / CornerIcon.TEETH, 0.001)


func test_the_menu_is_three_even_bars_inside_the_ring() -> void:
	var centre := Vector2(28, 28)
	var bars := CornerIcon.menu_bars(centre, CornerIcon.RADIUS)
	assert_eq(bars.size(), 3)
	var gaps: Array[float] = []
	for i in bars.size():
		var bar: Array = bars[i]
		var from: Vector2 = bar[0]
		var to: Vector2 = bar[1]
		assert_almost_eq(from.y, to.y, 0.001, "level")
		assert_almost_eq((from.x + to.x) / 2.0, centre.x, 0.001, "centred")
		assert_lt(from.distance_to(centre), CornerIcon.RADIUS - 2.0, "inside the ring")
		assert_lt(to.distance_to(centre), CornerIcon.RADIUS - 2.0)
		if i > 0:
			gaps.append(from.y - (bars[i - 1][0] as Vector2).y)
	assert_almost_eq(gaps[0], gaps[1], 0.001, "evenly spaced")
	assert_almost_eq((bars[1][0] as Vector2).y, centre.y, 0.001, "the middle bar in the middle")


func test_changing_kind_redraws() -> void:
	await wait_process_frames(1)
	icon.kind = CornerIcon.Kind.MENU
	assert_eq(icon.kind, CornerIcon.Kind.MENU)
