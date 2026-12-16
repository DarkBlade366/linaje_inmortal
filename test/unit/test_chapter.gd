extends GutTest
## Phase 10: the story of the first chapter as far as it changes the game:
## its moments, the stream, the debt, the duel and how the chapter closes.

const HOUR := 3600.0
const DAY := 86400.0
const FOLDER := "user://test_chapter/"
const Trait := FamilyMember.Trait
const Task := FamilyMember.Task
const Role := FamilyMember.Role
const Elder := FamilyMember.Elder
const Stream := ChapterRules.Stream
const Refusal := Chapter.Refusal
const Duel := Chapter.Duel
# A pace so slow that nobody completes a stage within a test.
const STILL := 0.000000001

var table: RealmTable
var rules: GameRules
var chapter_rules: ChapterRules
var authority_rules: AuthorityRules
var clock: FixedClock
var store: SaveStore
var player_dice: FixedDice
var game: Game
var state: GameState
var adult: FamilyMember
var other: FamilyMember
var child: FamilyMember
var lower: FamilyMember
var higher: FamilyMember


func before_each() -> void:
	_clear()
	table = RealmTable.load_from_file("res://data/mortal_plane.json")
	rules = GameRules.load_from_file("res://data/rules.json")
	chapter_rules = ChapterRules.load_from_file("res://data/chapter.json")
	authority_rules = AuthorityRules.load_from_file("res://data/authority.json")
	clock = FixedClock.new()
	store = SaveStore.new(FOLDER)
	player_dice = FixedDice.new()
	game = _game(3)
	game.start()
	state = game.state
	# No event of the valley is due in these tests.
	state.event_seconds_left = 100000.0 * HOUR
	adult = null
	other = null
	for member in state.family:
		member.traits = [Trait.SERENE, Trait.GENEROUS]
		member.character.flame = 1.0
		member.character.pace = STILL
		member.task = Task.CULTIVATE
		match member.role:
			Role.ADULT:
				if adult == null:
					adult = member
				elif other == null:
					other = member
			Role.CHILD:
				child = member
		match member.elder:
			Elder.LOWER_UNCLE:
				lower = member
			Elder.HIGHER_UNCLE:
				higher = member
	# Uncles hard to win over: by the ninth stage a plain one would obey on
	# his own, and the duel would never be seen without a second.
	for uncle: FamilyMember in [lower, higher]:
		uncle.traits = [Trait.PROUD, Trait.AMBITIOUS]


func after_all() -> void:
	_clear()
	DirAccess.remove_absolute(FOLDER)


func _clear() -> void:
	if not DirAccess.dir_exists_absolute(FOLDER):
		return
	TestFolders.clear(FOLDER)


func _game(seed_number: int) -> Game:
	return Game.new(table, rules, FamilyRules.load_from_file("res://data/family.json"), NameLists.load_from_file("res://data/names.json"), TaskRules.load_from_file("res://data/tasks.json"), BuildingRules.load_from_file("res://data/buildings.json"), FlameRules.load_from_file("res://data/flame.json"), PowerRules.load_from_file("res://data/power.json"), authority_rules, EventRules.load_from_file("res://data/events.json"), chapter_rules, store, clock, player_dice, SeededDice.new(seed_number))


# Puts the player at that stage, still, and lets the story catch up.
func _reach(stage: int) -> void:
	state.character.stage = stage
	state.character.qi = 0.0
	state.character.flame = 0.5
	state.character.pace = STILL
	game.tick(0.001)


# A save only takes paces a game can roll: the still ones are put back.
func _savable() -> void:
	state.character.pace = 1.0
	for member in state.family:
		member.character.pace = 1.0


func _obeying_uncle() -> void:
	lower.traits = [Trait.LOYAL, Trait.SERENE]
	lower.talks = 9
	lower.demonstrated = true
	state.dealing = 15.0
	assert_eq(game.elder_standing(lower.id), Elders.Standing.OBEYS)


# --- the numbers and the texts --------------------------------------------------

func test_the_numbers_are_the_ones_of_the_design() -> void:
	assert_eq(chapter_rules.errors, PackedStringArray())
	assert_eq(chapter_rules.moment_stages, {"uncles_challenge": 3, "stream": 5, "tale": 7, "shen_demand": 9} as Dictionary[String, int])
	assert_eq(chapter_rules.stream_pay_stones, 15.0)
	assert_eq(chapter_rules.stream_shen_marks, 24.0)
	assert_eq(chapter_rules.stream_guard_power, 0.1)
	assert_eq(chapter_rules.stream_dig_seconds, DAY)
	assert_eq(chapter_rules.stream_fields_share, 0.5)
	assert_eq(chapter_rules.stream_dealing_gain, 1.0)
	assert_eq(chapter_rules.debt_installment, 10.0)
	assert_eq(chapter_rules.heir_marks, 63.0)
	assert_eq(chapter_rules.chance_per_percent, 0.0125)
	assert_eq(chapter_rules.duel_bath_power, 0.1)
	assert_eq(chapter_rules.duel_sponsor_power, 0.1)
	assert_eq(chapter_rules.duel_loss_debt, 20.0)
	assert_eq(authority_rules.errors, PackedStringArray())
	assert_eq(authority_rules.stream_resolved, 3.0)
	assert_eq(authority_rules.shen_settled, 8.0)


# The heir carries a few bonuses (012-sistema-de-poder-completo, 4.9): the
# ninth stage and +5 %, so the player can still win.
func test_the_heir_is_worth_the_ninth_stage_and_a_little_more() -> void:
	var ninth := float(PowerRules.load_from_file("res://data/power.json").base_power(1, 9))
	assert_eq(chapter_rules.heir_marks, roundf(ninth * 1.05))


func test_broken_numbers_are_reported() -> void:
	assert_string_contains(ChapterRules.load_from_file("res://data/nothing.json").errors[0], "file not found")
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/chapter.json"))
	for section: String in ["moments", "stream", "debt", "duel"]:
		var data := good.duplicate(true)
		data.erase(section)
		var broken := ChapterRules.from_dict(data)
		assert_eq(broken.errors.size(), 1, section)
		assert_string_contains(broken.errors[0], "'%s' must be an object" % section)
	for section: String in ["moments", "stream", "debt", "duel"]:
		for key: String in good[section]:
			for wrong: Variant in [0, -1, "x", null]:
				var data := good.duplicate(true)
				data[section][key] = wrong
				var broken := ChapterRules.from_dict(data)
				assert_false(broken.errors.is_empty(), "%s.%s = %s" % [section, key, str(wrong)])
				assert_string_contains(broken.errors[0], "'%s'" % key)
	var out_of_order := good.duplicate(true)
	out_of_order["moments"]["tale"] = 4
	assert_string_contains(ChapterRules.from_dict(out_of_order).errors[0], "'tale' cannot come before")
	var too_much := good.duplicate(true)
	too_much["stream"]["fields_share"] = 1.5
	assert_string_contains(ChapterRules.from_dict(too_much).errors[0], "'fields_share'")


func test_the_chance_of_a_contest_follows_the_table_of_the_design() -> void:
	var cases: Dictionary[float, float] = {36.0: 0.0, 48.0: 0.25, 54.0: 0.375, 60.0: 0.5, 66.0: 0.625, 72.0: 0.75, 84.0: 1.0, 100.0: 1.0}
	for mine: float in cases:
		assert_almost_eq(chapter_rules.chance_against(mine, 60.0), cases[mine], 0.000001, "%s against 60" % str(mine))
	assert_eq(chapter_rules.chance_against(10.0, 0.0), 1.0)


func test_the_story_has_every_moment_written() -> void:
	var story := Story.load_from_file("res://data/story.json")
	assert_eq(story.errors, PackedStringArray())
	for id in ChapterRules.MOMENTS:
		var told := story.moment(id)
		assert_not_null(told, id)
		assert_false(told.title.is_empty(), id)
		assert_gt(told.pages.size(), 0, id)
	assert_gt(story.moment("shen_demand").pages_paid.size(), 0)
	assert_null(story.moment("nothing"))


func test_no_page_is_left_with_a_name_to_fill_in() -> void:
	var story := Story.load_from_file("res://data/story.json")
	var names: Dictionary[String, String] = {
		"nombre": "Mei", "apellido": "Zhao", "mayor_vena": "tu tía Ai", "mayor_otro": "tu tío Bo", "mayor_abuelo": "tu tía abuela Lan",
	}
	for id in ChapterRules.MOMENTS:
		for paid: bool in [false, true]:
			for page in story.moment(id).pages_for(names, paid):
				assert_false(page.contains("{"), "%s: %s" % [id, page])
				assert_false(page.contains("}"), "%s: %s" % [id, page])


func test_names_are_written_with_a_capital_where_the_page_asks() -> void:
	var told := StoryMoment.new()
	told.pages = ["{Mayor_otro} calla. Habla {mayor_otro}, y {nombre} escucha."]
	told.pages_paid = ["Pagado, {apellido}."]
	var names: Dictionary[String, String] = {"nombre": "Mei", "apellido": "Zhao", "mayor_otro": "tu tío Bo"}
	assert_eq(told.pages_for(names), ["Tu tío Bo calla. Habla tu tío Bo, y Mei escucha."] as Array[String])
	assert_eq(told.pages_for(names, true), ["Pagado, Zhao."] as Array[String])
	told.pages_paid = []
	assert_eq(told.pages_for(names, true), told.pages_for(names), "without other pages, the usual ones")


func test_broken_moments_are_reported() -> void:
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/story.json"))
	var none := good.duplicate(true)
	none.erase("moments")
	assert_string_contains(Story.from_dict(none).errors[0], "'moments' must be an object")
	var missing := good.duplicate(true)
	missing["moments"].erase("tale")
	assert_string_contains(Story.from_dict(missing).errors[0], "story.moments.tale: must be an object")
	var untitled := good.duplicate(true)
	untitled["moments"]["tale"]["title"] = " "
	assert_string_contains(Story.from_dict(untitled).errors[0], "story.moments.tale: 'title'")
	for wrong: Variant in [[], "x", ["ok", ""], [3]]:
		var data := good.duplicate(true)
		data["moments"]["stream"]["pages"] = wrong
		assert_string_contains(Story.from_dict(data).errors[0], "story.moments.stream: 'pages'")
	var paid := good.duplicate(true)
	paid["moments"]["shen_demand"]["pages_paid"] = []
	assert_string_contains(Story.from_dict(paid).errors[0], "story.moments.shen_demand: 'pages_paid'")


# --- the moments ----------------------------------------------------------------------

func test_nothing_comes_before_the_third_stage() -> void:
	game.tick(1.0)
	assert_eq(game.unread_moments(), [] as Array[String])
	_reach(2)
	assert_eq(game.unread_moments(), [] as Array[String])
	assert_eq(game.stream(), Stream.NONE)


func test_each_moment_comes_once_at_its_stage() -> void:
	_reach(3)
	assert_eq(game.unread_moments(), ["uncles_challenge"] as Array[String])
	game.tick(HOUR)
	assert_eq(game.unread_moments(), ["uncles_challenge"] as Array[String], "not twice")
	game.moment_read("uncles_challenge")
	assert_eq(game.unread_moments(), [] as Array[String])
	_reach(4)
	assert_eq(game.unread_moments(), [] as Array[String])
	_reach(5)
	assert_eq(game.unread_moments(), ["stream"] as Array[String])
	_reach(7)
	assert_eq(game.unread_moments(), ["stream", "tale"] as Array[String])
	_reach(9)
	assert_eq(game.unread_moments(), ["stream", "tale", "shen_demand"] as Array[String])
	assert_eq(state.story_seen, ["uncles_challenge", "stream", "tale", "shen_demand"] as Array[String])


func test_stages_climbed_at_once_bring_their_moments_in_order() -> void:
	_reach(9)
	assert_eq(game.unread_moments(), ["uncles_challenge", "stream", "tale", "shen_demand"] as Array[String])


func test_dropping_a_stage_brings_nothing_back() -> void:
	_reach(5)
	game.moment_read("uncles_challenge")
	game.moment_read("stream")
	game.save_now()
	_reach(4)
	_reach(5)
	assert_eq(game.unread_moments(), [] as Array[String])


func test_a_moment_coming_saves_and_reading_it_saves() -> void:
	_savable()
	state.character.stage = 3
	assert_true(game.tick(0.001).saved)
	var later := _game(9)
	later.start()
	assert_eq(later.unread_moments(), ["uncles_challenge"] as Array[String])
	later.moment_read("uncles_challenge")
	var last := _game(9)
	last.start()
	assert_eq(last.unread_moments(), [] as Array[String])
	assert_eq(last.state.story_seen, ["uncles_challenge"] as Array[String])


func test_reading_what_did_not_come_does_nothing() -> void:
	game.moment_read("tale")
	game.moment_read("nothing")
	assert_eq(state.story_seen, [] as Array[String])
	assert_eq(game.unread_moments(), [] as Array[String])


func test_moments_come_for_the_stages_climbed_while_away() -> void:
	_savable()
	state.character.stage = 2
	state.character.qi = 149.0
	game.save_now()
	clock.pass_seconds(HOUR)
	var later := _game(9)
	later.start()
	assert_eq(later.state.character.stage, 3)
	assert_eq(later.unread_moments(), ["uncles_challenge"] as Array[String])


# --- the stream -------------------------------------------------------------------------

func test_at_the_fifth_stage_the_shen_divert_the_stream_and_the_fields_give_half() -> void:
	adult.task = Task.FIELDS
	_reach(4)
	assert_eq(game.fields_share(), 1.0)
	state.herbs = 0.0
	game.tick(HOUR)
	assert_almost_eq(state.herbs, 2.0, 0.0001)
	_reach(5)
	assert_eq(game.stream(), Stream.DIVERTED)
	assert_eq(game.fields_share(), 0.5)
	state.herbs = 0.0
	game.tick(HOUR)
	assert_almost_eq(state.herbs, 1.0, 0.0001)


func test_only_the_fields_suffer_for_the_stream() -> void:
	adult.task = Task.VEIN
	other.task = Task.MOUNTAINS
	_reach(5)
	state.stones = 0.0
	state.herbs = 0.0
	game.tick(HOUR)
	assert_almost_eq(state.stones, 2.0, 0.0001)
	assert_almost_eq(state.herbs, 1.0, 0.0001, "the mountains give their one herb an hour")


func test_nothing_can_be_done_about_a_stream_that_runs() -> void:
	state.stones = 100.0
	assert_eq(game.stream_refusal(), Refusal.NOT_NOW)
	assert_eq(game.pay_stream(), Refusal.NOT_NOW)
	assert_eq(game.dig_stream(), Refusal.NOT_NOW)
	assert_false(game.face_shen().was_fought())
	assert_eq(state.stones, 100.0)
	assert_eq(game.stream(), Stream.NONE)
	assert_eq(player_dice.rolls_made, 0)


func test_paying_the_shen_brings_the_water_back_at_once() -> void:
	adult.task = Task.FIELDS
	_reach(5)
	state.stones = 14.0
	assert_eq(game.pay_stream(), Refusal.NOT_ENOUGH_STONES)
	assert_eq(game.stream(), Stream.DIVERTED)
	state.stones = 15.0
	var achievements := game.authority().achievements
	assert_eq(game.pay_stream(), Refusal.NONE)
	assert_eq(state.stones, 0.0)
	assert_eq(game.stream(), Stream.RESOLVED)
	assert_eq(game.fields_share(), 1.0)
	assert_almost_eq(game.authority().achievements, achievements + 3.0, 0.000001)
	state.herbs = 0.0
	game.tick(HOUR)
	assert_almost_eq(state.herbs, 2.0, 0.0001)
	assert_eq(game.pay_stream(), Refusal.NOT_NOW, "it is settled for good")
	assert_eq(game.dig_stream(), Refusal.NOT_NOW)


func test_digging_another_channel_takes_a_day_of_counted_time() -> void:
	adult.task = Task.FIELDS
	_reach(5)
	var achievements := game.authority().achievements
	assert_eq(game.dig_stream(), Refusal.NONE)
	assert_eq(game.stream(), Stream.DIGGING)
	assert_eq(state.stream_seconds_left, DAY)
	assert_eq(game.pay_stream(), Refusal.NOT_NOW, "the family is already digging")
	assert_almost_eq(game.authority().achievements, achievements, 0.000001, "nothing is achieved yet")
	state.herbs = 0.0
	game.tick(DAY - 1.0)
	assert_eq(game.stream(), Stream.DIGGING)
	assert_almost_eq(state.stream_seconds_left, 1.0, 0.001)
	game.tick(1.0)
	assert_eq(game.stream(), Stream.RESOLVED)
	assert_eq(state.stream_seconds_left, 0.0)
	assert_almost_eq(state.herbs, 24.0, 0.001, "half of the 48 a day gives")
	assert_almost_eq(game.authority().achievements, achievements + 3.0, 0.000001)
	state.herbs = 0.0
	game.tick(HOUR)
	assert_almost_eq(state.herbs, 2.0, 0.0001)


func test_one_long_step_and_many_short_ones_dig_the_same() -> void:
	for steps: int in [1, 7, 500]:
		before_each()
		adult.task = Task.FIELDS
		_reach(5)
		game.dig_stream()
		state.herbs = 0.0
		for step in range(steps):
			game.tick(30.0 * HOUR / steps)
		assert_eq(game.stream(), Stream.RESOLVED, "%d steps" % steps)
		assert_almost_eq(state.herbs, 24.0 + 12.0, 0.01, "%d steps: a day at half and six hours whole" % steps)


func test_the_channel_is_dug_only_in_the_hours_that_count_while_away() -> void:
	adult.task = Task.FIELDS
	_reach(5)
	game.dig_stream()
	_savable()
	adult.character.pace = 1.0
	state.herbs = 0.0
	game.save_now()
	clock.pass_seconds(20.0 * HOUR)
	var later := _game(9)
	later.start()
	assert_eq(later.stream(), Stream.DIGGING)
	assert_almost_eq(later.state.stream_seconds_left, 16.0 * HOUR, 0.01, "eight hours count")
	assert_almost_eq(later.state.herbs, 8.0, 0.01)
	clock.pass_seconds(20.0 * HOUR)
	later.resume()
	clock.pass_seconds(20.0 * HOUR)
	later.resume()
	assert_eq(later.stream(), Stream.RESOLVED)


func test_standing_before_the_dam_is_a_coin_toss_that_guards_tilt() -> void:
	_reach(5)
	state.character.flame = 1.0
	var alone := game.stream_chance()
	assert_eq(alone.own_power, 24.0)
	assert_eq(alone.rival_power, 24.0)
	assert_eq(alone.guards, 0)
	assert_almost_eq(alone.total, 0.5, 0.000001)
	adult.task = Task.GUARD
	var with_one := game.stream_chance()
	assert_eq(with_one.guards, 1)
	assert_almost_eq(with_one.guards_bonus, 0.1, 0.000001)
	assert_almost_eq(with_one.power, 26.4, 0.000001)
	assert_almost_eq(with_one.total, 0.625, 0.000001)
	other.task = Task.GUARD
	assert_almost_eq(game.stream_chance().total, 0.75, 0.000001, "two guards: three in four, never a sure thing")
	state.character.injury_seconds_left = HOUR
	var hurt := game.stream_chance()
	assert_true(hurt.injured)
	assert_eq(hurt.own_power, 17.0, "an injury takes thirty percent")
	assert_almost_eq(hurt.power, 20.4, 0.000001)
	assert_almost_eq(hurt.total, 0.3125, 0.000001, "fifteen percent short of the 24 of the Shen")
	adult.task = Task.CULTIVATE
	other.task = Task.CULTIVATE
	assert_almost_eq(game.stream_chance().total, 0.5 - 0.0125 * (24.0 - 17.0) / 24.0 * 100.0, 0.000001, "alone and injured")


func test_a_stronger_player_needs_nobody_at_the_dam() -> void:
	_reach(7)
	assert_almost_eq(game.stream_chance().total, 1.0, 0.000001, "38 marks against 24")


func test_winning_at_the_dam_brings_the_water_and_the_family_remembers() -> void:
	_reach(5)
	var dealing := state.dealing
	player_dice.rolls = [0.49]
	var result := game.face_shen()
	assert_true(result.was_fought())
	assert_true(result.won)
	assert_almost_eq(result.chance.total, 0.5, 0.000001)
	assert_eq(game.stream(), Stream.RESOLVED)
	assert_eq(state.dealing, dealing + 1.0)
	assert_false(state.character.is_injured())
	assert_eq(state.stones, 5.0, "nothing was paid")


func test_losing_at_the_dam_injures_and_can_be_tried_again() -> void:
	_reach(5)
	var dealing := state.dealing
	player_dice.rolls = [0.5]
	var result := game.face_shen()
	assert_false(result.won, "a roll equal to the chance fails")
	assert_true(state.character.is_injured())
	assert_eq(result.injury.streak, 1)
	assert_eq(game.stream(), Stream.DIVERTED)
	assert_eq(state.dealing, dealing)
	state.character.injury_seconds_left = 0.0
	player_dice.rolls = [0.5, 0.0]
	assert_true(game.face_shen().won)
	assert_eq(game.stream(), Stream.RESOLVED)


func test_what_happens_at_the_dam_is_saved_in_the_same_instant() -> void:
	_reach(5)
	_savable()
	player_dice.rolls = [0.99]
	game.face_shen()
	var later := _game(9)
	later.start()
	assert_true(later.state.character.is_injured())
	assert_eq(later.stream(), Stream.DIVERTED)


# --- the debt -------------------------------------------------------------------------------

func test_the_debt_is_paid_in_parts_or_all_at_once() -> void:
	state.stones = 100.0
	assert_eq(game.debt_installment(), 10.0)
	assert_eq(game.pay_debt(10.0), Refusal.NONE)
	assert_eq(state.debt, 50.0)
	assert_eq(state.debt_paid, 10.0)
	assert_eq(state.stones, 90.0)
	assert_false(state.shen_settled)
	assert_eq(game.pay_debt(), Refusal.NONE)
	assert_eq(state.debt, 0.0)
	assert_eq(state.debt_paid, 60.0)
	assert_eq(state.stones, 40.0)
	assert_true(state.shen_settled)
	assert_eq(game.pay_debt(), Refusal.NOTHING_OWED)
	assert_eq(game.debt_refusal(10.0), Refusal.NOTHING_OWED)
	assert_eq(state.stones, 40.0)


func test_nobody_pays_more_than_is_owed_nor_what_they_do_not_have() -> void:
	state.stones = 9.0
	assert_eq(game.pay_debt(10.0), Refusal.NOT_ENOUGH_STONES)
	assert_eq(game.pay_debt(), Refusal.NOT_ENOUGH_STONES)
	assert_eq(state.debt, 60.0)
	assert_eq(state.stones, 9.0)
	state.stones = 500.0
	state.debt = 7.0
	assert_eq(game.pay_debt(10.0), Refusal.NONE)
	assert_eq(state.stones, 493.0, "only the seven that were owed")
	assert_eq(state.debt_paid, 7.0)
	assert_true(state.shen_settled)


func test_paying_the_debt_is_an_achievement_and_is_saved_at_once() -> void:
	_savable()
	state.stones = 60.0
	var achievements := game.authority().achievements
	game.pay_debt()
	assert_almost_eq(game.authority().achievements, achievements + 8.0, 0.000001)
	var later := _game(9)
	later.start()
	assert_eq(later.state.debt, 0.0)
	assert_eq(later.state.debt_paid, 60.0)
	assert_true(later.state.shen_settled)
	assert_eq(later.state.stones, 0.0)


func test_a_debt_cleared_by_giving_the_child_away_is_settled_too() -> void:
	_reach(4)
	state.debt = 30.0
	state.measured_child = child.id
	assert_true(game.force_event("shen_offer"))
	var accept := -1
	var options := game.event_options(0)
	for index in range(options.size()):
		if options[index].label.to_lower().contains("acept"):
			accept = index
	assert_ne(accept, -1, "the offer can be accepted")
	assert_ne(game.choose_event(0, accept), "")
	assert_eq(state.debt, 0.0)
	assert_true(state.shen_settled)
	assert_eq(state.debt_paid, 0.0, "no stone was paid")


# --- the duel ---------------------------------------------------------------------------------

func test_there_is_no_duel_before_the_heir_comes() -> void:
	_reach(8)
	assert_eq(game.duel_kind(), Duel.NONE)
	var result := game.duel()
	assert_false(result.was_fought())
	assert_eq(result.refusal, Refusal.CLOSED)
	assert_eq(player_dice.rolls_made, 0)


func test_at_the_ninth_stage_the_heir_can_be_fought_for_the_debt() -> void:
	_reach(9)
	assert_eq(game.duel_kind(), Duel.FOR_THE_DEBT)
	var chance := game.duel_chance()
	assert_eq(chance.own_power, 60.0)
	assert_eq(chance.rival_power, 63.0)
	assert_almost_eq(chance.total, 0.5 + 0.0125 * (60.0 - 63.0) / 63.0 * 100.0, 0.000001, "a little under even without preparation: 44 %")


func test_a_bath_and_an_uncle_who_obeys_tilt_the_duel() -> void:
	_reach(9)
	state.bath_seconds_left = HOUR
	var bathed := game.duel_chance()
	assert_almost_eq(bathed.bath_bonus, 0.1, 0.000001)
	assert_almost_eq(bathed.total, 0.5 + 0.0125 * (66.0 - 63.0) / 63.0 * 100.0, 0.000001, "56 %")
	state.bath_seconds_left = 0.0
	_obeying_uncle()
	var seconded := game.duel_chance()
	assert_almost_eq(seconded.sponsor_bonus, 0.1, 0.000001)
	assert_almost_eq(seconded.total, 0.5 + 0.0125 * (66.0 - 63.0) / 63.0 * 100.0, 0.000001)
	state.bath_seconds_left = HOUR
	assert_almost_eq(game.duel_chance().power, 72.0, 0.000001)
	assert_almost_eq(game.duel_chance().total, 0.5 + 0.0125 * (72.0 - 63.0) / 63.0 * 100.0, 0.000001, "with both, 68 %: never a sure thing")


func test_an_adult_who_obeys_is_not_a_second() -> void:
	_reach(9)
	assert_eq(game.elder_standing(adult.id), Elders.Standing.OBEYS)
	assert_eq(game.duel_chance().sponsor_bonus, 0.0)


func test_past_the_realm_of_the_heir_there_is_no_duel_only_paying() -> void:
	_reach(9)
	assert_eq(game.duel_kind(), Duel.FOR_THE_DEBT)
	state.character.realm_order = 2
	state.character.stage = 1
	assert_true(game.outgrew_heir())
	assert_eq(game.duel_kind(), Duel.NONE, "the lock would make it a sure thing")
	var rolled := player_dice.rolls_made
	assert_eq(game.duel().refusal, Refusal.NOT_NOW)
	assert_eq(player_dice.rolls_made, rolled, "nothing is rolled")
	state.stones = 100.0
	assert_eq(game.pay_debt(), Refusal.NONE, "the debt can still be paid")
	assert_true(state.shen_settled)
	assert_eq(game.duel_kind(), Duel.NONE, "and no revenge for free from above")


func test_the_rule_of_the_duel_is_the_same_in_both_files() -> void:
	assert_eq(chapter_rules.chance_per_percent, PowerRules.load_from_file("res://data/power.json").chance_per_percent,
		"chapter.json and power.json must say the same; change both")


func test_going_injured_to_the_duel_nearly_loses_it() -> void:
	_reach(9)
	state.character.injury_seconds_left = HOUR
	var chance := game.duel_chance()
	assert_true(chance.injured)
	assert_eq(chance.own_power, 42.0)
	assert_almost_eq(chance.total, 0.5 + 0.0125 * (42.0 - 63.0) / 63.0 * 100.0, 0.000001, "8 %")


func test_winning_the_duel_clears_the_debt_whatever_was_left() -> void:
	_reach(9)
	state.stones = 30.0
	game.pay_debt(10.0)
	var achievements := game.authority().achievements
	player_dice.rolls = [0.43]
	var result := game.duel()
	assert_true(result.was_fought())
	assert_eq(result.kind, Duel.FOR_THE_DEBT)
	assert_true(result.won)
	assert_eq(state.debt, 0.0)
	assert_true(state.shen_settled)
	assert_true(state.duel_won)
	assert_eq(state.stones, 20.0, "what was paid before stays paid")
	assert_almost_eq(game.authority().achievements, achievements + 8.0, 0.000001)
	assert_eq(game.duel_kind(), Duel.NONE, "there is nothing left to fight for")
	assert_eq(game.duel().refusal, Refusal.NOT_NOW)


func test_losing_the_duel_injures_and_makes_the_debt_grow() -> void:
	_reach(9)
	player_dice.rolls = [0.5]
	var result := game.duel()
	assert_false(result.won)
	assert_eq(result.debt_added, 20.0)
	assert_eq(state.debt, 80.0)
	assert_true(state.character.is_injured())
	assert_false(state.shen_settled)
	assert_eq(game.duel_kind(), Duel.FOR_THE_DEBT, "the heir can be challenged again")
	state.character.injury_seconds_left = 0.0
	player_dice.rolls = [0.5, 0.0]
	assert_true(game.duel().won)
	assert_eq(state.debt, 0.0)


func test_the_third_duel_lost_in_a_row_drops_a_stage() -> void:
	_reach(9)
	state.character.qi = 2600.0
	player_dice.rolls = [0.99, 0.99, 0.99]
	for attempt in range(3):
		var result := game.duel()
		assert_eq(result.injury.dropped_stage, attempt == 2)
		state.character.injury_seconds_left = 0.0
	assert_eq(state.character.stage, 8)
	assert_eq(state.debt, 120.0)
	assert_eq(game.duel_kind(), Duel.FOR_THE_DEBT, "the heir already came: the duel stays open")
	assert_eq(game.duel_chance().own_power, 48.0)


func test_who_paid_can_fight_to_take_it_back() -> void:
	state.stones = 100.0
	game.pay_debt()
	assert_eq(game.duel_kind(), Duel.NONE, "not before the heir comes")
	_reach(9)
	assert_eq(game.duel_kind(), Duel.REVENGE)
	player_dice.rolls = [0.99]
	var lost := game.duel()
	assert_eq(lost.kind, Duel.REVENGE)
	assert_false(lost.won)
	assert_eq(lost.debt_added, 0.0)
	assert_eq(state.debt, 0.0, "losing costs an injury and nothing else")
	assert_true(state.shen_settled)
	assert_eq(state.stones, 40.0)
	state.character.injury_seconds_left = 0.0
	player_dice.rolls = [0.99, 0.0]
	var won := game.duel()
	assert_true(won.won)
	assert_eq(won.stones_back, 60.0)
	assert_eq(state.stones, 100.0)
	assert_true(state.revenge_won)
	assert_eq(game.duel_kind(), Duel.NONE, "only once")
	assert_eq(game.duel().refusal, Refusal.NOT_NOW)
	assert_eq(state.stones, 100.0)


func test_paying_after_the_heir_came_also_leaves_the_revenge_open() -> void:
	_reach(9)
	state.stones = 60.0
	game.pay_debt()
	assert_eq(game.duel_kind(), Duel.REVENGE)


func test_who_paid_no_stone_has_nothing_to_take_back() -> void:
	_reach(9)
	state.debt = 0.0
	state.shen_settled = true
	assert_eq(game.duel_kind(), Duel.NONE)
	assert_eq(game.duel().refusal, Refusal.NOTHING_TO_RECOVER)
	assert_eq(player_dice.rolls_made, 0)


func test_a_duel_is_saved_in_the_same_instant() -> void:
	_reach(9)
	_savable()
	player_dice.rolls = [0.99]
	game.duel()
	var later := _game(9)
	later.start()
	assert_eq(later.state.debt, 80.0)
	assert_true(later.state.character.is_injured())


# --- the end of the chapter --------------------------------------------------------------------

func test_the_chapter_closes_with_the_shen_settled_and_the_breakthrough_done() -> void:
	_reach(9)
	state.character.qi = 2600.0
	state.stones = 100.0
	state.roots = 3
	assert_false(game.is_chapter_closed())
	game.pay_debt()
	assert_false(game.is_chapter_closed(), "the breakthrough is missing")
	assert_false(state.story_seen.has("chapter_end"))
	player_dice.rolls = [0.0]
	assert_true(game.attempt_breakthrough().success)
	assert_true(game.is_chapter_closed())
	assert_eq(game.unread_moments()[-1], "chapter_end")
	game.tick(HOUR)
	assert_eq(state.story_seen.count("chapter_end"), 1, "once")


func test_breaking_through_first_leaves_the_chapter_open_until_the_shen_are_settled() -> void:
	_reach(9)
	state.character.qi = 2600.0
	state.stones = 20.0
	state.roots = 3
	player_dice.rolls = [0.0]
	assert_true(game.attempt_breakthrough().success)
	assert_false(game.is_chapter_closed())
	assert_false(state.story_seen.has("chapter_end"))
	assert_eq(game.duel_kind(), Duel.NONE, "a realm above the heir: he no longer fights")
	state.stones = 100.0
	assert_eq(game.pay_debt(), Refusal.NONE)
	assert_true(game.is_chapter_closed())
	assert_true(state.story_seen.has("chapter_end"))


# --- the save ------------------------------------------------------------------------------------

func test_everything_of_the_chapter_survives_the_save() -> void:
	_reach(5)
	game.dig_stream()
	game.tick(HOUR)
	game.moment_read("uncles_challenge")
	state.stones = 25.0
	game.pay_debt(10.0)
	state.duel_won = true
	state.revenge_won = true
	_savable()
	game.save_now()
	var later := _game(9)
	later.start()
	assert_eq(later.state.story_seen, ["uncles_challenge", "stream"] as Array[String])
	assert_eq(later.unread_moments(), ["stream"] as Array[String])
	assert_eq(later.stream(), Stream.DIGGING)
	assert_almost_eq(later.state.stream_seconds_left, 23.0 * HOUR, 0.01)
	assert_eq(later.state.debt, 50.0)
	assert_eq(later.state.debt_paid, 10.0)
	assert_false(later.state.shen_settled)
	assert_true(later.state.duel_won)
	assert_true(later.state.revenge_won)


func test_a_version_11_save_catches_up_with_the_story_when_opened() -> void:
	_savable()
	state.character.stage = 6
	state.progress_peak = 6
	game.save_now()
	var codec := SaveCodec.new()
	var old: Dictionary = JSON.parse_string(JSON.stringify(codec.encode(state)))
	old["version"] = 11
	for key: String in ["story_seen", "story_unread", "stream", "stream_seconds_left", "shen_settled", "debt_paid", "duel_won", "revenge_won"]:
		old.erase(key)
	var decoded := codec.decode(old)
	assert_eq(decoded.errors, PackedStringArray())
	assert_eq(decoded.state.story_seen, [] as Array[String])
	assert_eq(decoded.state.stream, Stream.NONE)
	assert_false(decoded.state.shen_settled)
	assert_eq(decoded.state.debt_paid, 0.0)
	var file := FileAccess.open(store.save_path(), FileAccess.WRITE)
	file.store_string(JSON.stringify(old))
	file.close()
	var later := _game(9)
	later.start()
	assert_eq(later.unread_moments(), ["uncles_challenge", "stream"] as Array[String])
	assert_eq(later.stream(), Stream.DIVERTED)


func test_broken_values_are_rejected() -> void:
	_savable()
	var codec := SaveCodec.new()
	var good: Dictionary = JSON.parse_string(JSON.stringify(codec.encode(state)))
	var broken: Dictionary[String, Variant] = {
		"story_seen": ["nothing"], "story_unread": "tale", "stream": "frozen", "stream_seconds_left": -1,
		"shen_settled": 1, "debt_paid": -5, "duel_won": "yes", "revenge_won": null,
	}
	for key: String in broken:
		var data := good.duplicate(true)
		data[key] = broken[key]
		var decoded := codec.decode(data)
		assert_false(decoded.is_ok(), key)
		assert_string_contains(decoded.errors[0], key)
	var twice := good.duplicate(true)
	twice["story_seen"] = ["tale", "tale"]
	assert_string_contains(codec.decode(twice).errors[0], "'story_seen'")
	var unseen := good.duplicate(true)
	unseen["story_unread"] = ["tale"]
	assert_string_contains(codec.decode(unseen).errors[0], "'story_unread' cannot hold a moment that 'story_seen' does not")


func test_a_game_that_cannot_be_played_does_nothing_of_this() -> void:
	_savable()
	game.save_now()
	var newer_text := FileAccess.get_file_as_string(store.save_path()).replace('"version": %d' % SaveCodec.VERSION, '"version": %d' % (SaveCodec.VERSION + 1))
	var file := FileAccess.open(store.save_path(), FileAccess.WRITE)
	file.store_string(newer_text)
	file.close()
	var blocked := _game(9)
	blocked.start()
	assert_true(blocked.is_blocked())
	assert_eq(blocked.pay_stream(), Refusal.CLOSED)
	assert_eq(blocked.dig_stream(), Refusal.CLOSED)
	assert_eq(blocked.face_shen().refusal, Refusal.CLOSED)
	assert_eq(blocked.pay_debt(), Refusal.CLOSED)
	assert_eq(blocked.debt_refusal(), Refusal.CLOSED)
	assert_eq(blocked.duel_kind(), Duel.NONE)
	assert_eq(blocked.duel().refusal, Refusal.CLOSED)
	assert_eq(player_dice.rolls_made, 0)
