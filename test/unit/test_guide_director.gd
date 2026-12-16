extends GutTest
## The guide spark on screen: it tells what waits one lesson at a time, line
## by line with a touch, rings what each line is about, never over a panel,
## leaves room between lessons, lets a line wait for the player's own touch,
## and a skipped lesson is heard.

var guide: GuideLessons
var state: GameState
var book: GuideBook
var director: GuideDirector
var speak := true
var boxes := {}


func before_each() -> void:
	guide = GuideLessons.load_from_file("res://data/guide.json")
	state = GameState.new()
	book = GuideBook.new(guide, state)
	director = GuideDirector.new()
	director.size = Vector2(720, 1280)
	director.book = book
	director.values = func() -> Dictionary: return {"forzado": 2, "parientes": 11}
	speak = true
	boxes = {"bar:stones": Rect2(20, 14, 80, 40)}
	director.finder = func(target: String) -> Rect2: return boxes.get(target, Rect2())
	director.may_speak = func() -> bool: return speak
	add_child_autofree(director)


func _wait(seconds: float) -> void:
	director._process(seconds)


func _lift() -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = false
	director._gui_input(click)


func test_it_waits_a_moment_then_tells_what_waits() -> void:
	book.happen("start")
	_wait(0.1)
	assert_eq(director.telling(), "", "the place settles first")
	_wait(GuideDirector.FIRST_WAIT)
	assert_eq(director.telling(), "inicio.valle")
	assert_eq(director.line_index(), 0)
	assert_eq(director.line_text(), guide.lesson("inicio.valle").lines[0])
	assert_true(director.spark.visible)


func test_a_touch_moves_on_line_by_line_and_the_last_ends_the_lesson() -> void:
	director.tell("inicio.valle")
	assert_eq(director.mouse_filter, Control.MOUSE_FILTER_STOP, "the touch that moves on does not press the game")
	_lift()
	assert_eq(director.line_index(), 1)
	_lift()
	assert_eq(director.line_index(), 1, "the second asks to move the valley: a touch does not move it on")
	director.done("map:move")
	_lift()
	assert_eq(director.telling(), "", "three lines: two touches and the valley moved")
	assert_true(book.was_heard("inicio.valle"))
	assert_eq(director.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the game is the player's again")
	assert_false(director.spark.visible)


func test_a_line_stays_until_touched() -> void:
	director.tell("inicio.valle")
	director.spark._process(120.0)
	assert_eq(director.line_index(), 0)
	assert_true(director.spark.speaking)


func test_its_chain_follows_right_away_and_the_numbers_are_filled() -> void:
	book.happen("start")
	_wait(GuideDirector.FIRST_WAIT + 0.1)
	_lift()
	director.done("map:move")
	_lift()
	_wait(0.01)
	assert_eq(director.telling(), "inicio.arriba", "no gap inside a chain")
	assert_eq(director.marked_rect(), Rect2(20, 14, 80, 40), "the stones' chip is ringed")
	for line in 3:
		_lift()
	assert_string_contains(director.line_text(), "2 la fuerzan", "{forzado} read from the game")


func test_with_nothing_to_point_at_it_floats_and_rings_nothing() -> void:
	director.tell("inicio.valle")
	assert_eq(director.marked_rect(), Rect2())


# A book of two lessons of its own, out of the opening: one, and its chain.
func _own_book(kind := "explain") -> void:
	guide = GuideLessons.from_dict({"lessons": {
		"uno": {"title": "Uno", "kind": kind, "when": "enter:hall", "priority": 4, "then": "dos",
			"lines": [{"say": "Una frase.", "at": ""}]},
		"dos": {"title": "Dos", "kind": "explain", "when": "chain", "priority": 4,
			"lines": [{"say": "Otra frase.", "at": ""}]}}})
	book = GuideBook.new(guide, state)
	director.book = book


func test_a_skipped_lesson_is_heard_and_its_chain_still_comes() -> void:
	_own_book()
	director.tell("uno")
	director.skip_button.pressed.emit()
	assert_eq(director.telling(), "")
	assert_true(book.was_heard("uno"))
	_wait(0.01)
	assert_eq(director.telling(), "dos")


func test_it_leaves_room_between_lessons() -> void:
	book.happen("hall_repaired")
	book.happen("story_moment")
	director.tell(book.take())
	director.skip()
	_wait(GuideDirector.GAP_SECONDS - 1.0)
	assert_eq(director.telling(), "")
	_wait(1.1)
	assert_eq(director.telling(), "historia.primera")


func test_it_never_speaks_over_a_panel() -> void:
	book.happen("start")
	speak = false
	_wait(60.0)
	assert_eq(director.telling(), "")
	speak = true
	_wait(0.1)
	assert_eq(director.telling(), "inicio.valle")


func test_a_line_that_asks_waits_for_the_players_own_touch() -> void:
	# Heard before and told again (from the menu): it does not lead.
	book.done("cultivo.guiado")
	director.tell("cultivo.guiado")
	assert_eq(director.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the touch is for the body, not for the spark")
	_lift()
	assert_eq(director.line_index(), 0, "a touch elsewhere does not move it on")
	director.done("circuit:lap")
	assert_eq(director.line_index(), 0, "not what it asks")
	director.done("circuit:touch")
	assert_eq(director.line_index(), 1)
	_wait(GuideDirector.ACTION_WAIT + 0.1)
	assert_eq(director.line_index(), 2, "after a while it goes on alone")
	assert_eq(director.mouse_filter, Control.MOUSE_FILTER_STOP)


func test_a_whisper_goes_on_its_own_and_lets_the_game_be() -> void:
	_own_book("whisper")
	director.tell("uno")
	assert_eq(director.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_false(director.skip_button.visible)
	director.spark._process(GuideSpark.line_seconds(director.line_text()) + 0.1)
	assert_eq(director.telling(), "")
	assert_true(book.was_heard("uno"))


func test_switched_off_only_a_decision_is_told() -> void:
	director.enabled = false
	book.happen("enter:hall")
	_wait(GuideDirector.FIRST_WAIT + 0.1)
	assert_eq(director.telling(), "")
	book.happen("injury")
	_wait(0.1)
	assert_eq(director.telling(), "familia.curar")


func test_a_lesson_that_does_not_fit_now_keeps_waiting() -> void:
	director.fits = func(id: String) -> bool: return id != "salon.reparado"
	book.happen("hall_repaired")
	book.happen("story_moment")
	_wait(GuideDirector.FIRST_WAIT + 0.1)
	assert_eq(director.telling(), "historia.primera")
	assert_true(state.lessons_waiting.has("salon.reparado"))


func test_the_first_lesson_of_the_game_darkens_the_rest_and_the_others_do_not() -> void:
	director.tell("inicio.valle")
	assert_true(director.veiled())
	director.skip()
	director.tell("inicio.arriba")
	assert_false(director.veiled())


func test_the_ring_follows_what_moves() -> void:
	director.tell("inicio.arriba")
	boxes["bar:stones"] = Rect2(200, 300, 80, 40)
	_wait(0.016)
	assert_eq(director.marked_rect(), Rect2(200, 300, 80, 40))


func test_it_comes_without_a_sound() -> void:
	var board := SoundBoard.new()
	add_child_autofree(board)
	director.tell("inicio.valle")
	director.touch()
	director.touch()
	assert_true(board.heard.is_empty(), "the player found the chime annoying: the spark is silent")


# --- the opening leads ------------------------------------------------------------

func test_a_target_of_two_points_at_the_first_on_screen() -> void:
	boxes = {"nav:menu": Rect2(600, 1160, 100, 100)}
	director.tell("mapa.lugares")
	_lift()
	director.done("enter:map")
	assert_eq(director.marked_rect(), boxes["nav:menu"], "folded: the disc")
	boxes["nav:family"] = Rect2(560, 900, 140, 100)
	director._process(0.01)
	assert_eq(director.marked_rect(), boxes["nav:family"], "unfolded: Familia")


func test_the_opening_leads_and_lets_through_only_what_it_asks() -> void:
	boxes = {"map:meditation": Rect2(300, 600, 120, 80)}
	director.tell("inicio.camino")
	assert_true(director.leading())
	_lift()
	assert_eq(director.mouse_filter, Control.MOUSE_FILTER_STOP, "the rest of the game waits")
	assert_false(director._has_point(Vector2(360, 640)), "a touch on the building goes through")
	assert_true(director._has_point(Vector2(100, 1200)), "any other is caught")
	director._process(GuideDirector.ACTION_WAIT * 3.0)
	assert_eq(director.line_index(), 1, "it waits for the player as long as it takes")
	assert_eq(director.asked_site(), "meditation", "on the map only that building answers")
	director.done("card:building")
	assert_true(book.waiting().has("mapa.edificio"))
	director._process(0.01)
	assert_true(director.leading(), "still leading, into the card")


func test_a_lesson_out_of_the_opening_or_heard_again_does_not_lead() -> void:
	boxes = {"cultivation:circuit": Rect2(100, 400, 500, 500)}
	director.tell("salon.reparado")
	assert_false(director.leading())
	assert_eq(director.asked_site(), "", "the map is free")
	director.tell("cultivo.guiado")
	assert_true(director.leading())
	assert_false(director._has_point(Vector2(300, 600)))
	director.skip()
	director.tell("inicio.valle")
	assert_false(director.leading(), "heard already: told again from the menu")


func test_skipping_the_opening_skips_all_of_it() -> void:
	var changes := []
	director.leading_changed.connect(func(on: bool) -> void: changes.append(on))
	director.tell("inicio.valle")
	director.skip()
	assert_false(director.leading())
	assert_eq(changes, [true, false])
	for id in guide.opening():
		assert_true(book.was_heard(id), id)
	assert_false(book.has_waiting())


func test_the_opening_stops_leading_at_its_end() -> void:
	director.tell("avisos.primera")
	assert_true(director.leading())
	assert_eq(director.asked_site(), "-", "reading: no building answers")
	director.done("notices:open")
	_lift()
	_lift()
	assert_eq(director.telling(), "")
	assert_false(director.leading())
	director._process(0.01)
	assert_false(director.leading(), "nothing of it waits")
	assert_eq(director.mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_between_two_lessons_of_the_opening_it_still_holds_the_game() -> void:
	book.happen("start")
	director._process(0.01)
	assert_true(director.leading(), "the opening waits: even before it speaks, the game waits")
	assert_eq(director.mouse_filter, Control.MOUSE_FILTER_STOP)
	speak = false
	director._process(0.01)
	assert_false(director.leading(), "under a panel it lets the panel be")


# --- the opening is tried, not only heard -----------------------------------------

func _press(at: Vector2) -> InputEventScreenTouch:
	var press := InputEventScreenTouch.new()
	press.pressed = true
	press.position = at
	return press


func test_to_move_the_valley_every_touch_is_caught_and_handed_to_the_map() -> void:
	var handed: Array[InputEvent] = []
	director.hand_on = func(event: InputEvent) -> void: handed.append(event)
	boxes = {"map": Rect2(Vector2.ZERO, director.size)}
	director.tell("inicio.valle")
	_lift()
	assert_true(director.leading())
	assert_eq(director.marked_rect(), Rect2(), "the whole valley is not ringed")
	assert_eq(director.mouse_filter, Control.MOUSE_FILTER_STOP)
	for point: Vector2 in [Vector2(360, 640), Vector2(40, 30), Vector2(680, 1240)]:
		assert_true(director._has_point(point), "caught everywhere, the bar and the disc too: %s" % point)
	var drag := InputEventScreenDrag.new()
	drag.position = Vector2(300, 600)
	drag.relative = Vector2(-80, 0)
	director._gui_input(_press(Vector2(380, 600)))
	director._gui_input(drag)
	_lift()
	assert_eq(handed.size(), 3, "the press, the drag and the lift go to the map")
	assert_eq(director.line_index(), 1, "a touch alone does not move it on")
	director._process(GuideDirector.ACTION_WAIT * 3.0)
	assert_eq(director.line_index(), 1, "it waits as long as it takes")
	director.done("map:move")
	assert_eq(director.line_index(), 2, "the valley moved: it goes on")
	_lift()
	assert_eq(handed.size(), 3, "a line read at ease keeps its touches")


func test_heard_again_moving_the_valley_leaves_the_map_to_the_player() -> void:
	var handed: Array[InputEvent] = []
	director.hand_on = func(event: InputEvent) -> void: handed.append(event)
	boxes = {"map": Rect2(Vector2.ZERO, director.size)}
	book.done("inicio.valle")
	director.tell("inicio.valle")
	_lift()
	assert_false(director.leading())
	assert_eq(director.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the map takes its own touches")
	director._gui_input(_press(Vector2(300, 600)))
	assert_eq(handed.size(), 0)
	director._process(GuideDirector.ACTION_WAIT + 0.1)
	assert_eq(director.line_index(), 2, "not leading, it goes on alone after a while")


func test_what_covers_the_screen_is_not_ringed_and_all_of_it_answers() -> void:
	boxes = {"bar:power": Rect2(500, 14, 120, 40), "path:sheet": Rect2(Vector2.ZERO, director.size)}
	director.tell("inicio.poder")
	assert_eq(director.marked_rect(), boxes["bar:power"])
	assert_false(director._has_point(Vector2(560, 34)), "the fist answers")
	assert_true(director._has_point(Vector2(360, 640)))
	director.done("path:open")
	assert_eq(director.line_index(), 1)
	assert_eq(director.marked_rect(), Rect2(), "the path opened is not ringed")
	for point: Vector2 in [Vector2(360, 640), Vector2(690, 110), Vector2(20, 1200)]:
		assert_false(director._has_point(point), "the whole path answers (to slide it and close it): %s" % point)
	director._process(GuideDirector.ACTION_WAIT * 3.0)
	assert_eq(director.line_index(), 1, "it waits until the path is closed")
	director.done("path:closed")
	assert_eq(director.telling(), "")
	assert_true(book.was_heard("inicio.poder"))


func test_a_line_that_asks_for_what_is_not_on_screen_does_not_hold_forever() -> void:
	boxes = {}
	director.tell("inicio.poder")
	assert_true(director.leading())
	assert_true(director._has_point(Vector2(560, 34)), "nothing to let through: every touch is caught")
	director._process(GuideDirector.ACTION_WAIT + 0.1)
	assert_eq(director.line_index(), 1, "with nothing on screen it goes on after a while")


func test_a_lesson_is_kept_waiting_until_heard_whole() -> void:
	book.happen("start")
	_wait(GuideDirector.FIRST_WAIT + 0.1)
	assert_eq(director.telling(), "inicio.valle")
	assert_true(state.lessons_waiting.has("inicio.valle"), "a game closed now tells it again")
	_lift()
	director.done("map:move")
	_lift()
	assert_false(state.lessons_waiting.has("inicio.valle"), "heard: no longer")
	assert_true(state.lessons_waiting.has("inicio.arriba"))
	# The game closes halfway through the next one, and opens again.
	_wait(0.01)
	assert_eq(director.telling(), "inicio.arriba")
	var reopened := GuideDirector.new()
	var kept := GameState.new()
	kept.lessons_seen = state.lessons_seen.duplicate()
	kept.lessons_waiting = state.lessons_waiting.duplicate()
	reopened.book = GuideBook.new(guide, kept)
	add_child_autofree(reopened)
	reopened._process(GuideDirector.FIRST_WAIT + 0.1)
	assert_eq(reopened.telling(), "inicio.arriba", "it starts again where it was left")
	assert_eq(reopened.line_index(), 0)
	assert_true(reopened.leading())


func test_heard_again_from_the_menu_it_is_not_put_back_to_wait() -> void:
	book.done("salon.primera")
	director.tell("salon.primera")
	assert_false(state.lessons_waiting.has("salon.primera"))


# --- the tour of what a stage opens ---------------------------------------------

func test_what_a_stage_opens_leads_like_the_opening_through_its_places() -> void:
	for id in guide.opening():
		book.done(id)
	assert_true(guide.leads("abre.salon"))
	assert_true(guide.leads("almacen.primera"), "the whole tour leads")
	assert_false(guide.leads("salon.reparado"), "a lesson on its own does not")
	assert_eq(guide.tour_of("valle.primera"), ["abre.salon", "salon.primera", "abre.valle", "valle.primera", "almacen.primera"] as Array[String])
	book.happen("open:hall")
	_wait(GuideDirector.FIRST_WAIT + 0.1)
	assert_eq(director.telling(), "abre.salon")
	assert_true(director.leading(), "nothing else can be touched")
	director.touch()
	assert_eq(director.line_index(), 1, "back to the valley")
	director.done("enter:map")
	assert_eq(director.asked_site(), "hall", "on the map only the Hall answers")


func test_a_line_asking_to_go_where_the_player_is_is_passed_over() -> void:
	director.is_at = func(place: String) -> bool: return place == "map"
	director.tell("abre.salon")
	director.touch()
	assert_eq(director.line_index(), 2, "already in the valley: straight to the Hall")


func test_skipping_a_tour_skips_the_rest_of_it_only() -> void:
	director.tell("abre.salon")
	director.skip()
	assert_false(director.leading())
	for id in guide.tour_of("abre.salon"):
		assert_true(book.was_heard(id), id)
	assert_false(book.was_heard("inicio.valle"), "the opening is another tour")


func test_with_the_guide_off_a_tour_does_not_hold_the_game() -> void:
	director.enabled = false
	book.happen("open:hall")
	_wait(GuideDirector.GAP_SECONDS * 2.0)
	assert_eq(director.telling(), "")
	assert_false(director.leading(), "nothing would be told, so nothing is held")
