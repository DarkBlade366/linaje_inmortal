extends GutTest
## The guide spark: where it floats, how it speaks and flies, and that it never
## takes a touch.

const ROOM := Vector2(720, 1280)

var spark: GuideSpark


func before_each() -> void:
	var holder := Control.new()
	holder.size = ROOM
	add_child_autofree(holder)
	spark = GuideSpark.new()
	holder.add_child(spark)
	spark.size = ROOM
	await get_tree().process_frame


func test_it_never_takes_a_touch() -> void:
	assert_eq(spark.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(spark.get_node("Stage").mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(spark.line_box.mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_it_floats_where_it_is_put() -> void:
	spark.place_at(Vector2(200, 900))
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(spark.point, Vector2(200, 900))
	assert_lt(spark.drawn_point().distance_to(Vector2(200, 900)), GuideSpark.BOB * 1.5 + 1.0,
			"drawn where it was put, give or take its bob")


func test_it_is_drawn_as_light_over_what_lies_under() -> void:
	var stage := spark.get_node("Stage") as SubViewportContainer
	assert_true(spark.stage.transparent_bg)
	assert_eq((stage.material as CanvasItemMaterial).blend_mode,
			CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA)


func test_saying_shows_the_line_in_italics_beside_it() -> void:
	spark.place_at(Vector2(150, 400))
	spark.say("No temas.")
	await get_tree().process_frame
	assert_true(spark.speaking)
	assert_true(spark.line_box.visible)
	assert_eq(spark.line_label.text, "No temas.")
	assert_eq(spark.line_label.get_theme_font("font"), Style.italic())


func test_it_burns_brighter_while_it_speaks() -> void:
	spark.place_at(Vector2(360, 640))
	for i in 5:
		await get_tree().process_frame
	var resting := spark.brightness
	spark.say("Escucha.", 5.0)
	for i in 30:
		await get_tree().process_frame
	assert_gt(spark.brightness, resting + 0.2)


func test_hushing_hides_the_line_and_tells() -> void:
	spark.say("Escucha.")
	watch_signals(spark)
	spark.hush()
	assert_false(spark.speaking)
	assert_false(spark.line_box.visible)
	assert_signal_emitted(spark, "hushed")


func test_hushing_when_silent_tells_nothing() -> void:
	watch_signals(spark)
	spark.hush()
	assert_signal_not_emitted(spark, "hushed")


func test_a_line_ends_by_itself() -> void:
	watch_signals(spark)
	spark.say("Ya.", 0.05)
	await wait_for_signal(spark.hushed, 1.0)
	assert_signal_emitted(spark, "hushed")
	assert_false(spark.line_box.visible)


func test_a_longer_line_stays_longer() -> void:
	assert_gt(GuideSpark.line_seconds("Llevo mucho tiempo esperando una llama como la tuya."),
			GuideSpark.line_seconds("Ahí."))
	assert_gt(GuideSpark.line_seconds(""), 1.0, "even a short line is there to be read")


func test_a_long_line_wraps_at_the_box_width() -> void:
	spark.say("Llevo mucho tiempo esperando una llama como la tuya, en este salón frío y viejo.")
	await get_tree().process_frame
	assert_lte(spark.line_label.custom_minimum_size.x, GuideSpark.LINE_WIDTH)
	spark.say("Ahí.")
	await get_tree().process_frame
	assert_lt(spark.line_label.custom_minimum_size.x, 100.0, "a short line keeps to its width")


func test_it_flies_to_a_point_in_an_arc_and_tells_when_there() -> void:
	spark.place_at(Vector2(100, 1000))
	watch_signals(spark)
	spark.fly_to(Vector2(600, 1000), 0.4)
	var highest := 1000.0
	while spark.flying:
		await get_tree().process_frame
		highest = minf(highest, spark.point.y)
	assert_signal_emitted(spark, "arrived")
	assert_eq(spark.point, Vector2(600, 1000))
	assert_lt(highest, 990.0, "it rises on the way, not a straight slide")


func test_placing_it_stops_a_flight() -> void:
	spark.place_at(Vector2(100, 100))
	spark.fly_to(Vector2(600, 900), 5.0)
	spark.place_at(Vector2(300, 300))
	assert_false(spark.flying)
	assert_eq(spark.point, Vector2(300, 300))


# --- where the line goes -------------------------------------------------------

func _covers(at: Vector2, place: Vector2, box: Vector2) -> bool:
	return Rect2(place, box).has_point(at)


func _inside(place: Vector2, box: Vector2) -> bool:
	return place.x >= GuideSpark.EDGE - 0.01 and place.y >= GuideSpark.EDGE - 0.01 \
			and place.x + box.x <= ROOM.x - GuideSpark.EDGE + 0.01 \
			and place.y + box.y <= ROOM.y - GuideSpark.EDGE + 0.01


func test_the_line_goes_under_the_spark_centred() -> void:
	var box := Vector2(300, 60)
	var place := GuideSpark.line_place(Vector2(360, 500), box, ROOM)
	assert_gt(place.y, 500.0)
	assert_almost_eq(place.x + box.x * 0.5, 360.0, 0.01)
	assert_true(_inside(place, box))


func test_the_line_goes_above_a_spark_at_the_bottom() -> void:
	var box := Vector2(450, 110)
	var place := GuideSpark.line_place(Vector2(360, 1230), box, ROOM)
	assert_lt(place.y + box.y, 1230.0)
	assert_false(_covers(Vector2(360, 1230), place, box))
	assert_true(_inside(place, box))


func test_the_line_is_never_beside_the_spark_and_never_covers_it() -> void:
	var box := Vector2(420, 110)
	for x in [20.0, 200.0, 360.0, 520.0, 700.0]:
		for y in [20.0, 300.0, 640.0, 1000.0, 1260.0]:
			var place := GuideSpark.line_place(Vector2(x, y), box, ROOM)
			assert_false(_covers(Vector2(x, y), place, box), "spark at %s, %s" % [x, y])
			assert_true(_inside(place, box), "inside for a spark at %s, %s" % [x, y])
			assert_true(place.x <= x and x <= place.x + box.x, "over or under it at %s, %s" % [x, y])


func test_the_line_waits_for_the_spark_to_land() -> void:
	spark.place_at(Vector2(100, 300))
	spark.fly_to(Vector2(500, 900), 0.5)
	spark.say("Una frase.", INF)
	await get_tree().process_frame
	spark._process(0.2)
	assert_eq(spark.line_box.modulate.a, 0.0, "not while it flies")
	spark._process(0.4)
	await get_tree().process_frame
	spark._process(0.3)
	assert_false(spark.flying)
	assert_gt(spark.line_box.modulate.a, 0.0, "once it landed")
	assert_gt(spark.line_box.position.y, 900.0, "under it, where it landed")


func test_the_line_keeps_its_side_while_the_spark_moves() -> void:
	spark.keep_clear = Rect2(300, 1000, 120, 80)
	spark.place_at(Vector2(360, 900))
	spark.say("Una frase algo más larga que la anterior.", INF)
	await get_tree().process_frame
	spark._process(0.1)
	assert_lt(spark.line_box.position.y, 900.0, "above: under it lies what it speaks of")
	spark.keep_clear = Rect2()
	spark.place_at(Vector2(360, 700))
	spark._process(0.1)
	assert_lt(spark.line_box.position.y, 700.0, "it stays above, it does not jump under")


func test_the_line_keeps_off_what_the_spark_speaks_of() -> void:
	var room := Vector2(720, 1600)
	var box := Vector2(456, 130)
	var target := Rect2(300, 480, 120, 100)
	var at := Vector2(360, 370)
	var placed := Rect2(GuideSpark.line_place_clear(at, box, room, target), box)
	assert_false(placed.intersects(target), "not over the button it speaks of")
	assert_true(Rect2(Vector2.ZERO, room).encloses(placed))
	assert_eq(GuideSpark.line_place_clear(at, box, room, Rect2()), GuideSpark.line_place(at, box, room), "with nothing to keep clear, as before")
