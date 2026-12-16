extends GutTest
## The lessons of the guide spark (data/guide.json) and the book that keeps
## which were heard and which wait: what comes next, never twice, kept in the
## save, and an older game greeted once without a flood.

const FOLDER := "user://test_guide_lessons/"

var guide: GuideLessons
var rules: GameRules
var state: GameState
var book: GuideBook


func before_each() -> void:
	guide = GuideLessons.load_from_file("res://data/guide.json")
	rules = GameRules.load_from_file("res://data/rules.json")
	state = GameState.new()
	book = GuideBook.new(guide, state)


func _game() -> Game:
	if DirAccess.dir_exists_absolute(FOLDER):
		TestFolders.clear(FOLDER)
	var game := Game.new(RealmTable.load_from_file("res://data/mortal_plane.json"), rules,
		FamilyRules.load_from_file("res://data/family.json"), NameLists.load_from_file("res://data/names.json"),
		TaskRules.load_from_file("res://data/tasks.json"), BuildingRules.load_from_file("res://data/buildings.json"),
		FlameRules.load_from_file("res://data/flame.json"), PowerRules.load_from_file("res://data/power.json"),
		AuthorityRules.load_from_file("res://data/authority.json"), EventRules.load_from_file("res://data/events.json"),
		ChapterRules.load_from_file("res://data/chapter.json"), SaveStore.new(FOLDER), FixedClock.new(), FixedDice.new(), SeededDice.new(1))
	game.start()
	return game


func after_all() -> void:
	if DirAccess.dir_exists_absolute(FOLDER):
		TestFolders.clear(FOLDER)
		DirAccess.remove_absolute(FOLDER)


# --- the file ---------------------------------------------------------------------

func test_the_file_reads_without_errors() -> void:
	assert_eq(guide.errors, PackedStringArray())
	assert_gt(guide.order.size(), 30)


func test_every_line_fits_once_its_numbers_are_filled() -> void:
	var values := _game().guide_values()
	for id in guide.order:
		for line in guide.lesson(id).lines:
			var filled := GuideLessons.fill(line, values)
			assert_false(filled.contains("{"), "%s: every number is filled: %s" % [id, filled])
			assert_lte(filled.length(), GuideLessons.MAX_LETTERS, "%s: %s" % [id, filled])


func test_the_numbers_come_from_the_rules() -> void:
	var game := _game()
	var values := game.guide_values()
	assert_eq(values["parientes"], game.state.family.size())
	assert_eq(values["curar"], 5, "tasks.json heal_cost_herbs")
	assert_eq(values["horas_fuera"], 8, "rules.json offline cap_hours")
	assert_eq(values["forzado"], 2)
	assert_eq(values["reino"], "Temple del Cuerpo")
	assert_string_contains(GuideLessons.fill(guide.lesson("familia.curar").lines[1], values), "Con 5 hierbas")


func test_every_part_that_opens_after_the_start_has_its_lesson() -> void:
	for feature: int in Unlocks.Feature.values():
		var key := Unlocks.KEYS[feature]
		if rules.unlock_progress[feature] <= 1:
			assert_eq(guide.coming_with("open:" + key).size(), 0, "%s is open from the start: the first launch tells it" % key)
		else:
			# Told by its own lesson, or by the tour of the stage it opens with.
			var told := guide.coming_with("open:" + key).size()
			for other: int in Unlocks.Feature.values():
				if other != feature and rules.unlock_progress[other] == rules.unlock_progress[feature]:
					told += guide.coming_with("open:" + Unlocks.KEYS[other]).size()
			assert_eq(told, 1, "%s opens later and is told then, once" % key)


func test_the_first_launch_is_one_chain() -> void:
	assert_eq(guide.coming_with("start"), ["inicio.valle"] as Array[String])
	assert_eq(guide.lesson("inicio.valle").then, "inicio.arriba")
	assert_eq(guide.lesson("inicio.arriba").then, "inicio.poder")
	assert_eq(guide.lesson("inicio.poder").then, "inicio.camino")
	for id in guide.order:
		if guide.lesson(id).when == "chain":
			var told_after := false
			for other in guide.order:
				told_after = told_after or guide.lesson(other).then == id
			assert_true(told_after, "%s only comes after another, so another must lead to it" % id)


func test_a_whisper_says_one_line_and_waits_for_nothing() -> void:
	for id in guide.order:
		var told := guide.lesson(id)
		if told.kind == GuideLessons.Kind.WHISPER:
			assert_eq(told.lines.size(), 1, id)
			assert_eq(told.actions[0], "", id)
		assert_lte(told.lines.size(), 5, "%s: never more than five lines" % id)


func test_the_cultivation_is_learned_with_the_finger() -> void:
	var told := guide.lesson("cultivo.guiado")
	assert_eq(told.actions[0], "circuit:touch")
	assert_eq(told.actions[1], "circuit:lap")


# Words that invite the player to do something on screen.
const INVITES: Array[String] = ["Toca", "Tócal", "Arrástralo", "Ciérr", "Pruébalo", "Abre", "Desliza"]


func test_in_the_opening_what_can_be_tried_waits_until_it_is_tried() -> void:
	for id in guide.opening():
		var told := guide.lesson(id)
		for index in told.lines.size():
			var line := told.lines[index]
			var invites := false
			for word in INVITES:
				invites = invites or line.contains(word)
			assert_eq(not told.actions[index].is_empty(), invites,
				"%s[%d]: a line that invites waits for it, and one that waits invites: %s" % [id, index, line])


func test_the_opening_is_tried_line_by_line() -> void:
	var asked := {}
	for id in guide.opening():
		var told := guide.lesson(id)
		for index in told.lines.size():
			if not told.actions[index].is_empty():
				asked["%s.%d" % [id, index]] = told.actions[index]
	assert_eq(asked, {
		"inicio.valle.1": "map:move",
		"inicio.poder.0": "path:open", "inicio.poder.1": "path:closed",
		"inicio.camino.1": "card:building",
		"mapa.edificio.2": "enter:cultivation",
		"cultivo.pantalla.2": "info:speed", "cultivo.pantalla.3": "info:closed",
		"cultivo.poder.0": "info:power", "cultivo.poder.1": "info:closed",
		"cultivo.guiado.0": "circuit:touch", "cultivo.guiado.1": "circuit:lap", "cultivo.guiado.4": "circuit:breathe",
		"cultivo.detalles.0": "info:details", "cultivo.detalles.3": "info:closed",
		"cultivo.camino.0": "path:open", "cultivo.camino.1": "path:closed",
		"mapa.lugares.1": "enter:map", "mapa.lugares.2": "enter:family",
		"familia.lista.1": "group", "familia.lista.2": "sheet",
		"familia.ficha.1": "medal", "familia.ficha.2": "tab:character", "familia.ficha.3": "tab:flame",
		"familia.reconocer.2": "recognize",
		"avisos.primera.0": "notices:open",
	})


func test_only_what_the_game_reports_can_be_asked() -> void:
	for action: String in GuideLessons.ACTIONS:
		assert_true(GuideLessons.is_known_action(action), action)
	for action: String in ["", "enter:map", "enter:family", "enter:notices"]:
		assert_true(GuideLessons.is_known_action(action), action)
	for action: String in ["fly", "enter:moon", "tab:", "map"]:
		assert_false(GuideLessons.is_known_action(action), action)
	var broken := GuideLessons.from_dict({"lessons": {
		"a": {"kind": "explain", "when": "start", "priority": 1, "lines": [{"say": "Vuela.", "do": "fly"}]},
		"b": {"kind": "explain", "when": "start", "priority": 1, "lines": [{"say": "Toca.", "do": "medal"}]},
	}})
	assert_eq(broken.errors.size(), 1, "\n".join(broken.errors))
	assert_string_contains(broken.errors[0], "fly")
	assert_eq(broken.order, ["b"] as Array[String])


func test_a_broken_file_says_what_is_wrong_and_does_not_crash() -> void:
	var broken := GuideLessons.from_dict({"lessons": {
		"a": {"kind": "shout", "when": "start", "priority": 1, "lines": [{"say": "Hola."}]},
		"b": {"kind": "explain", "when": "open:flying", "priority": 1, "lines": [{"say": "Hola."}]},
		"c": {"kind": "explain", "when": "start", "priority": 9, "lines": [{"say": "Hola."}]},
		"d": {"kind": "explain", "when": "start", "priority": 1, "lines": []},
		"e": {"kind": "whisper", "when": "insight", "priority": 5, "lines": [{"say": "Uno."}, {"say": "Dos."}]},
		"f": {"kind": "explain", "when": "start", "priority": 1, "then": "nobody", "lines": [{"say": "  "}]},
		"g": {"kind": "explain", "when": "enter:moon", "priority": 4, "lines": [{"say": "Hola."}]},
		"h": {"kind": "explain", "when": "start", "priority": 1, "then": "nobody", "lines": [{"say": "Hola."}]},
	}})
	assert_eq(broken.errors.size(), 8, "\n".join(broken.errors))
	assert_eq(broken.order, ["h"] as Array[String], "only the sound one is kept")
	assert_eq(GuideLessons.from_dict({}).errors.size(), 1)
	assert_eq(GuideLessons.load_from_file("res://nothing.json").errors.size(), 1)


func test_a_key_with_no_value_stays_to_be_found() -> void:
	assert_eq(GuideLessons.fill("Con {curar} y {nada}.", {"curar": 5}), "Con 5 y {nada}.")


# --- the book -----------------------------------------------------------------------

func test_a_new_game_starts_with_the_first_launch_and_its_chain() -> void:
	assert_eq(book.happen("start"), ["inicio.valle"] as Array[String])
	assert_eq(book.take(), "inicio.valle")
	assert_eq(book.take(), "", "nothing else waits")
	book.done("inicio.valle")
	assert_eq(book.take(), "inicio.arriba", "its chain comes right after")
	book.done("inicio.arriba")
	assert_eq(book.take(), "inicio.poder")
	book.done("inicio.poder")
	assert_eq(book.take(), "inicio.camino")
	book.done("inicio.camino")
	# The opening goes on through everything open at the start, one after
	# the other, and ends with the notices.
	for id: String in ["mapa.edificio", "cultivo.pantalla", "cultivo.poder", "cultivo.guiado", "cultivo.detalles",
			"cultivo.camino", "mapa.lugares", "familia.lista", "familia.ficha", "familia.reconocer", "avisos.primera"]:
		assert_eq(book.take(), id)
		book.done(id)
	assert_false(book.has_waiting())


func test_the_opening_is_the_start_and_what_follows_on() -> void:
	assert_eq(guide.opening(), ["inicio.valle", "inicio.arriba", "inicio.poder", "inicio.camino", "mapa.edificio",
			"cultivo.pantalla", "cultivo.poder", "cultivo.guiado", "cultivo.detalles", "cultivo.camino", "mapa.lugares",
			"familia.lista", "familia.ficha", "familia.reconocer", "avisos.primera"] as Array[String])


func test_after_the_opening_only_what_is_new_asks_or_tells_the_story_comes() -> void:
	# Nothing comes with a first visit to what the opening showed, nor in
	# passing (the tide, an insight, coming back, a dimmed button).
	for when: String in ["enter:cultivation", "again:cultivation", "enter:family", "card:building",
			"card:person", "places_menu", "enter:notices", "sheet", "stage_up", "insight",
			"bottleneck", "tide_good", "tide_bad", "return", "why_not", "merchant", "elder_refuses"]:
		assert_eq(guide.coming_with(when), [] as Array[String], when)
	for id in guide.order:
		var told := guide.lesson(id)
		if guide.opening().has(id) or told.when == "chain":
			continue
		var newly := told.when.begins_with("open:") or told.when in ["enter:hall", "enter:storage",
				"enter:valley", "hall_repaired", "task_grid", "tab:dealing", "pact_shown", "realm"]
		var asks := told.priority == 2
		assert_true(newly or asks or told.when in ["story_moment", "old_game"], id + " is new, asks or tells the story")


func test_what_follows_a_heard_lesson_comes_before_the_rest() -> void:
	book.happen("hall_repaired")  # priority 3, waiting first
	book.done("inicio.camino")
	assert_eq(book.take(), "mapa.edificio", "a lesson's 'then' goes first")
	assert_eq(book.take(), "salon.reparado")


func test_a_lesson_heard_or_waiting_does_not_come_again() -> void:
	book.happen("hall_repaired")
	assert_eq(book.happen("hall_repaired"), [] as Array[String], "already waiting")
	book.done(book.take())
	assert_eq(book.happen("hall_repaired"), [] as Array[String], "already heard")
	assert_true(book.was_heard("salon.reparado"))


func test_the_most_urgent_comes_first_and_equals_in_their_order() -> void:
	book.happen("hall_repaired")
	book.happen("injury")
	book.happen("open:tasks")
	assert_eq(book.waiting(), ["familia.curar", "salon.reparado", "abre.tareas"] as Array[String])
	assert_eq(book.take(), "familia.curar", "a decision before what opens")
	assert_eq(book.take(), "salon.reparado", "first come, first told")
	assert_eq(book.take(), "abre.tareas")


func test_a_chain_comes_before_anything_else_waiting() -> void:
	book.happen("injury")
	book.happen("enter:hall")
	assert_eq(book.take(), "familia.curar")
	book.happen("event")
	book.done("familia.ficha")
	assert_eq(book.take(), "familia.reconocer", "the chain before the new decision")
	assert_eq(book.take(), "suceso.primero")


func test_with_the_guide_off_only_what_asks_for_a_decision_comes() -> void:
	book.happen("hall_repaired")
	book.happen("open:tasks")
	assert_false(book.has_waiting(true))
	assert_eq(book.take(true), "")
	book.happen("kin_asks")
	assert_eq(book.take(true), "ruptura.pariente")
	assert_eq(book.waiting().size(), 2, "the rest still waits for when it is switched on")


func test_what_the_player_already_did_is_not_explained() -> void:
	book.happen("tab:dealing")
	book.used("tab:dealing")
	assert_false(book.has_waiting())
	assert_true(book.was_heard("trato.primera"))
	book.used("pact_shown")
	assert_eq(book.happen("pact_shown"), [] as Array[String])


func test_what_opens_is_told_once_even_when_several_open_at_once() -> void:
	assert_eq(book.catch_up(rules, 1), [] as Array[String], "nothing new at the start")
	var opened := book.catch_up(rules, 3)
	assert_eq(opened, ["abre.salon", "abre.tareas"] as Array[String], "stage 2 (its tour) and 3 at once, as when coming back")
	assert_eq(state.guide_peak, 3)
	assert_eq(book.catch_up(rules, 3), [] as Array[String])
	assert_eq(book.catch_up(rules, 2), [] as Array[String], "dropping a stage opens nothing")
	assert_eq(book.catch_up(rules, 9).size(), 6, "buildings to the breakthrough")


func test_heard_lists_them_in_the_order_of_the_file() -> void:
	book.happen("enter:hall")
	book.happen("start")
	book.done("salon.primera")
	book.done("inicio.valle")
	assert_eq(book.heard(), ["inicio.valle", "salon.primera"] as Array[String])


func test_an_older_game_is_greeted_once_without_a_flood() -> void:
	state.guide_begun = false
	book.begin_old_game(rules, 4)
	assert_true(state.guide_begun)
	assert_eq(book.waiting(), ["vuelta.antigua"] as Array[String], "a single greeting")
	assert_true(book.was_heard("inicio.valle"), "the start is known")
	assert_true(book.was_heard("salon.primera"), "the places are known")
	assert_true(book.was_heard("abre.edificios"), "what is open is known")
	assert_false(book.was_heard("abre.mayores"), "what opens later is still told")
	assert_false(book.was_heard("ruptura.pariente"), "a decision is still explained")
	assert_eq(book.catch_up(rules, 5), ["abre.mayores"] as Array[String])
	book.begin_old_game(rules, 9)
	assert_eq(book.waiting(), ["vuelta.antigua", "abre.mayores"] as Array[String], "greeted only once")


func test_the_book_is_kept_in_the_save() -> void:
	var game := _game()
	var kept := GuideBook.new(guide, game.state)
	kept.happen("start")
	kept.done(kept.take())
	kept.happen("enter:hall")
	kept.catch_up(rules, 3)
	var codec := SaveCodec.new()
	var read := codec.decode(JSON.parse_string(JSON.stringify(codec.encode(game.state))))
	assert_eq(read.errors, PackedStringArray())
	assert_eq(read.state.lessons_seen, ["inicio.valle"] as Array[String])
	assert_eq(read.state.lessons_waiting, game.state.lessons_waiting)
	assert_eq(read.state.guide_peak, 3)
	assert_true(read.state.guide_begun)


func test_a_save_from_before_the_spark_is_greeted() -> void:
	var game := _game()
	var codec := SaveCodec.new()
	var data: Dictionary = JSON.parse_string(JSON.stringify(codec.encode(game.state)))
	data["version"] = 17
	for key: String in ["lessons_seen", "lessons_waiting", "guide_peak", "guide_begun"]:
		data.erase(key)
	data["progress_peak"] = 6
	var read := codec.decode(data)
	assert_eq(read.errors, PackedStringArray())
	assert_false(read.state.guide_begun)
	assert_eq(read.state.guide_peak, 6, "what was open before is not told as new")
	assert_eq(read.state.lessons_seen, [] as Array[String])


func test_a_broken_list_of_lessons_is_reported() -> void:
	var game := _game()
	var codec := SaveCodec.new()
	var data: Dictionary = JSON.parse_string(JSON.stringify(codec.encode(game.state)))
	data["lessons_seen"] = ["a", "a"]
	data["lessons_waiting"] = "a"
	var read := codec.decode(data)
	assert_eq(read.errors.size(), 2, "\n".join(read.errors))


func test_every_lesson_has_its_title_for_the_menu() -> void:
	var titles: Array[String] = []
	for id in guide.order:
		var title := guide.lesson(id).title
		assert_ne(title, id, "%s has a title of its own" % id)
		assert_false(titles.has(title), "titles tell them apart: %s" % title)
		titles.append(title)
