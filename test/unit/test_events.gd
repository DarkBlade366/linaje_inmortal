extends GutTest
## Phase 8: the events of the valley, the merchant, the pills and the baths.

const HOUR := 3600.0
const FOLDER := "user://test_events/"
const Trait := FamilyMember.Trait
const Task := FamilyMember.Task
const Role := FamilyMember.Role

var table: RealmTable
var rules: GameRules
var event_rules: EventRules
var clock: FixedClock
var store: SaveStore
var game: Game
var dice: FixedDice
var state: GameState


func before_each() -> void:
	_clear()
	table = RealmTable.load_from_file("res://data/mortal_plane.json")
	rules = GameRules.load_from_file("res://data/rules.json")
	event_rules = EventRules.load_from_file("res://data/events.json")
	clock = FixedClock.new()
	store = SaveStore.new(FOLDER)
	game = _game(3)
	game.start()
	dice = FixedDice.new()
	game.event_dice = dice
	state = game.state
	for member in state.family:
		member.traits = [Trait.PATIENT, Trait.GENEROUS]
		member.loyalty = 50.0
		member.character.flame = 1.0


func after_all() -> void:
	_clear()
	DirAccess.remove_absolute(FOLDER)


func _clear() -> void:
	if not DirAccess.dir_exists_absolute(FOLDER):
		return
	TestFolders.clear(FOLDER)


func _game(seed_number: int) -> Game:
	return Game.new(table, rules, FamilyRules.load_from_file("res://data/family.json"), NameLists.load_from_file("res://data/names.json"), TaskRules.load_from_file("res://data/tasks.json"), BuildingRules.load_from_file("res://data/buildings.json"), FlameRules.load_from_file("res://data/flame.json"), PowerRules.load_from_file("res://data/power.json"), AuthorityRules.load_from_file("res://data/authority.json"), event_rules, ChapterRules.load_from_file("res://data/chapter.json"), store, clock, FixedDice.new(), SeededDice.new(seed_number))


func _of(role: FamilyMember.Role) -> Array[FamilyMember]:
	var list: Array[FamilyMember] = []
	for member in state.family:
		if member.role == role:
			list.append(member)
	return list


# Makes that event appear with those rolls for choosing who it is about.
func _force(kind: String, rolls: Array[float] = []) -> PendingEvent:
	dice.rolls = rolls
	dice.rolls_made = 0
	assert_true(game.force_event(kind), "the event can appear")
	return state.events[-1]


# Answers the latest event with the option of that key (and that relative).
func _answer(key: String, rolls: Array[float] = [], member_id: int = 0) -> String:
	dice.rolls = rolls
	dice.rolls_made = 0
	var index := state.events.size() - 1
	var options := game.event_options(index)
	for place in range(options.size()):
		if options[place].key == key and options[place].member_id == member_id:
			return game.choose_event(index, place)
	fail_test("no option '%s'" % key)
	return ""


# One short frame of play, with dice enough for whatever it rolls.
func _tick() -> void:
	dice.rolls = []
	for _i in range(20):
		dice.rolls.append(0.99)
	dice.rolls_made = 0
	game.tick(0.01)


# Answers the event at that place of the queue with the option of that key.
func _answer_at(index: int, key: String) -> String:
	var options := game.event_options(index)
	for place in range(options.size()):
		if options[place].key == key:
			return game.choose_event(index, place)
	fail_test("no option '%s'" % key)
	return ""


func _option(key: String) -> EventOption:
	for option in game.event_options(state.events.size() - 1):
		if option.key == key:
			return option
	return null


# --- the table ------------------------------------------------------------------

func test_the_table_has_every_event_without_errors() -> void:
	assert_eq(event_rules.errors, PackedStringArray())
	assert_eq(EventRules.KINDS.size(), 17, "twelve of every day and five rare finds")
	for kind in EventRules.KINDS:
		assert_false(event_rules.title(kind).is_empty(), kind)
		assert_gt(event_rules.option_keys(kind).size(), 1, kind)


func test_what_is_at_stake_takes_its_amounts_from_the_events_numbers() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/events.json"))
	var events: Dictionary = raw.get("events", raw)
	var digit := RegEx.create_from_string("[0-9]")
	for kind in EventRules.KINDS:
		for key: String in event_rules.option_keys(kind):
			var written: String = events[kind]["options"][key]["stake"]
			# Only "1 piedra por cada…" is a unit, not an amount of the game.
			assert_null(digit.search(written.replace("1 piedra por", "")), "%s.%s writes an amount by hand: %s" % [kind, key, written])
			var filled := event_rules.stake(kind, key)
			assert_false(filled.contains("{") and not filled.contains("{a}") and not filled.contains("{b}"), "%s.%s: %s" % [kind, key, filled])
	assert_eq(event_rules.stake("merchant", "buy"), "%d piedras. Solo tiene una." % roundi(event_rules.number("merchant", "pill_cost")))
	assert_eq(event_rules.stake("master", "player"), "15 piedras. Tu llama crece 0,05.", "decimals with a comma")


func test_a_broken_table_is_reported() -> void:
	assert_string_contains(EventRules.load_from_file("res://data/nothing.json").errors[0], "file not found")
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/events.json"))
	for wrong: Variant in [[10, 6], [6], "x", [0, 5]]:
		var data := good.duplicate(true)
		data["hours_between"] = wrong
		assert_string_contains(EventRules.from_dict(data).errors[0], "'hours_between'")
	var missing := good.duplicate(true)
	missing["events"].erase("beast")
	assert_string_contains(EventRules.from_dict(missing).errors[0], "events.beast must be an object")
	var no_text := good.duplicate(true)
	no_text["events"]["beast"]["text"] = ""
	assert_string_contains(EventRules.from_dict(no_text).errors[0], "'text'")
	var bad_number := good.duplicate(true)
	bad_number["events"]["beast"]["numbers"]["herbs_gift"] = -1
	assert_string_contains(EventRules.from_dict(bad_number).errors[0], "'herbs_gift'")
	var bad_option := good.duplicate(true)
	bad_option["events"]["beast"]["options"]["refuse"].erase("results")
	assert_string_contains(EventRules.from_dict(bad_option).errors[0], "events.beast.options.refuse")


# --- when they appear --------------------------------------------------------------

func test_no_event_before_the_second_stage() -> void:
	state.family.clear()
	game.tick(0.5 * HOUR)
	assert_eq(state.character.stage, 1)
	assert_eq(state.events.size(), 0)
	assert_eq(state.event_seconds_left, -1.0, "the wait is not even decided")
	var events := ValleyEvents.new(event_rules, Flames.new(FlameRules.load_from_file("res://data/flame.json")), Injuries.new(table, rules), PowerRules.load_from_file("res://data/power.json"), dice)
	assert_eq(events.advance(state, 50.0 * HOUR, false), 0)
	assert_eq(state.events.size(), 0)


func test_the_first_event_comes_after_six_to_ten_hours() -> void:
	# Relatives in a realm without content are subjects of no event: the
	# rolls below count on that.
	table = TestTables.with_empty_second_realm()
	_clear()
	game = _game(3)
	game.start()
	game.event_dice = dice
	state = game.state
	state.character.stage = 2
	state.character.qi = 0.0
	state.event_seconds_left = 7.0 * HOUR
	for member in state.family:
		member.character.realm_order = 2
	game.tick(7.0 * HOUR - 1.0)
	assert_eq(state.events.size(), 0)
	# One roll picks the event among those that can appear, and the rolls of
	# its subjects (at stage 2 the cave can come too: one roll for who found
	# it and one for whether a rare find comes); the last decides the next wait.
	dice.rolls = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.5]
	game.tick(1.0)
	assert_eq(state.events.size(), 1)
	assert_between(state.event_seconds_left, 6.0 * HOUR, 10.0 * HOUR)


func test_the_wait_is_rolled_between_six_and_ten_hours() -> void:
	state.character.stage = 2
	dice.rolls = [0.0]
	game.tick(0.001)
	assert_almost_eq(state.event_seconds_left, 6.0 * HOUR, 1.0)
	state.event_seconds_left = -1.0
	dice.rolls = [0.999999]
	dice.rolls_made = 0
	game.tick(0.001)
	assert_almost_eq(state.event_seconds_left, 10.0 * HOUR, 1.0)


func test_at_most_two_wait_and_the_third_comes_at_its_usual_pace() -> void:
	state.character.stage = 2
	var events := ValleyEvents.new(event_rules, Flames.new(FlameRules.load_from_file("res://data/flame.json")), Injuries.new(table, rules), PowerRules.load_from_file("res://data/power.json"), SeededDice.new(5))
	for _hour in range(100):
		events.advance(state, HOUR, true)
	assert_eq(state.events.size(), 2)
	assert_between(state.event_seconds_left, 0.0, 10.0 * HOUR, "with the queue full the wait starts again")
	assert_ne(state.events[0].kind, state.events[1].kind)
	state.events.remove_at(0)
	var wait := state.event_seconds_left
	events.advance(state, 1.0, true)
	assert_eq(state.events.size(), 1, "answering one does not make another jump in")
	events.advance(state, wait, true)
	assert_eq(state.events.size(), 2, "it comes when its wait is over")


func test_a_full_queue_over_a_long_absence_ends_with_a_fresh_wait() -> void:
	state.character.stage = 2
	var events := ValleyEvents.new(event_rules, Flames.new(FlameRules.load_from_file("res://data/flame.json")), Injuries.new(table, rules), PowerRules.load_from_file("res://data/power.json"), SeededDice.new(9))
	assert_eq(events.advance(state, 100.0 * HOUR, true), 2)
	assert_between(state.event_seconds_left, 0.0, 10.0 * HOUR)


func test_none_of_the_latest_two_comes_again() -> void:
	state.character.stage = 2
	state.recent_events = ["herb_dispute", "beast"]
	var events := ValleyEvents.new(event_rules, Flames.new(FlameRules.load_from_file("res://data/flame.json")), Injuries.new(table, rules), PowerRules.load_from_file("res://data/power.json"), SeededDice.new(5))
	var seen: Dictionary[String, bool] = {}
	for _round in range(60):
		state.events.clear()
		state.event_seconds_left = 0.0
		events.advance(state, 1.0, true)
		seen[state.events[0].kind] = true
	assert_false(seen.has("herb_dispute"))
	assert_false(seen.has("beast"))
	assert_gt(seen.size(), 1, "the others do come: %s" % ", ".join(seen.keys()))


func test_answering_remembers_the_latest_two() -> void:
	for kind: String in ["overtraining", "beast", "herb_dispute"]:
		_force(kind, [0.0, 0.0, 0.0])
		_answer("rest" if kind == "overtraining" else ("refuse" if kind == "beast" else "right"))
	assert_eq(state.recent_events, ["beast", "herb_dispute"] as Array[String])
	assert_eq(state.events.size(), 0)


func test_events_appear_while_away_and_the_summary_says_so() -> void:
	state.character.stage = 2
	state.event_seconds_left = 2.0 * HOUR
	game.save_now()
	clock.pass_seconds(5.0 * HOUR)
	var later := _game(9)
	later.event_dice = SeededDice.new(4)
	var report := later.start()
	assert_eq(report.summary.events_appeared, 1)
	assert_eq(later.state.events.size(), 1)


func test_an_event_appearing_saves_at_once() -> void:
	state.character.stage = 2
	state.event_seconds_left = 10.0
	dice.rolls = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.5]
	assert_true(game.tick(11.0).saved)


# --- a youth trains too hard -----------------------------------------------------------

func test_letting_the_youth_go_on_feeds_the_flame_and_may_injure() -> void:
	var event := _force("overtraining", [0.0])
	var youth := state.member(event.subjects[0])
	assert_eq(youth.role, Role.YOUTH)
	assert_string_contains(game.event_text(0), youth.character.name)
	assert_string_contains(_answer("let", [0.49]), "se ha lesionado")
	assert_almost_eq(youth.character.flame, 1.03, 0.000001)
	assert_true(youth.character.is_injured())
	assert_eq(youth.history[-1].cause, Flames.Cause.EVENT_GOOD)
	_force("overtraining", [0.99])
	var other := state.member(state.events[0].subjects[0])
	_answer("let", [0.5])
	assert_false(other.character.is_injured(), "half of the times")


func test_sending_the_youth_to_rest_depends_on_character() -> void:
	var youths := _of(Role.YOUTH)
	youths[0].traits = [Trait.RECKLESS, Trait.LOYAL]
	youths[1].traits = [Trait.PRUDENT, Trait.LOYAL]
	var expected: Array[float] = [0.97, 1.0, 0.99]
	for place in range(3):
		state.events.clear()
		_force("overtraining", [place / 3.0 + 0.01])
		var youth := state.member(state.events[0].subjects[0])
		assert_eq(youth, youths[place])
		_answer("rest")
		assert_almost_eq(youth.character.flame, expected[place], 0.000001)
		assert_eq(youth.loyalty, 52.0)
		assert_false(youth.character.is_injured())


func test_no_youth_cultivating_no_such_event() -> void:
	for youth in _of(Role.YOUTH):
		youth.task = Task.FIELDS
	dice.rolls = []
	assert_false(game.force_event("overtraining"))
	assert_false(game.force_event("youth_duel"))


# --- two adults argue ---------------------------------------------------------------------

func test_siding_with_who_is_right_is_fair() -> void:
	var event := _force("herb_dispute", [0.0, 0.0, 0.9])
	var right := state.member(event.subjects[0])
	var wrong := state.member(event.subjects[1])
	assert_ne(right, wrong)
	assert_eq(_option("right").label, "Dar la razón a %s" % right.character.name)
	_answer("right")
	assert_eq(state.dealing, 1.0)
	assert_eq(state.good_events, 1)
	assert_eq(right.loyalty, 53.0)
	assert_almost_eq(right.character.flame, 1.02, 0.000001)
	assert_eq(wrong.loyalty, 48.0)
	assert_eq(wrong.character.flame, 1.0)


func test_siding_with_the_other_is_unfair_and_the_proud_take_it_worse() -> void:
	state.dealing = 5.0
	var event := _force("herb_dispute", [0.0, 0.0, 0.9])
	var right := state.member(event.subjects[0])
	_answer("wrong")
	assert_eq(state.dealing, 3.0)
	assert_eq(right.loyalty, 45.0)
	assert_almost_eq(right.character.flame, 0.97, 0.000001)
	assert_eq(right.history[-1].cause, Flames.Cause.EVENT_BAD)
	assert_eq(state.good_events, 0)
	state.events.clear()
	event = _force("herb_dispute", [0.5, 0.0, 0.9])
	var proud := state.member(event.subjects[0])
	proud.traits = [Trait.PROUD, Trait.LOYAL]
	clock.date = "2026-12-09"
	_answer("wrong")
	assert_almost_eq(proud.character.flame, 0.95, 0.000001, "0.06, cut by the cap of the day")
	assert_eq(state.dealing, 1.0)


func test_dealing_never_goes_below_zero() -> void:
	_force("herb_dispute", [0.0, 0.0, 0.9])
	_answer("wrong")
	assert_eq(state.dealing, 0.0)


func test_the_serene_feel_events_by_half() -> void:
	var event := _force("herb_dispute", [0.0, 0.0, 0.9])
	var right := state.member(event.subjects[0])
	right.traits = [Trait.SERENE, Trait.LOYAL]
	_answer("right")
	assert_almost_eq(right.character.flame, 1.01, 0.000001)


func test_splitting_costs_herbs_and_needs_them() -> void:
	_force("herb_dispute", [0.0, 0.0, 0.9])
	assert_false(_option("split").enabled)
	state.herbs = 5.0
	assert_true(_option("split").enabled)
	_answer("split")
	assert_eq(state.herbs, 0.0)
	assert_eq(state.dealing, 0.0)


func test_who_is_right_is_not_always_the_first_option() -> void:
	_force("herb_dispute", [0.0, 0.0, 0.9])
	assert_eq(game.event_options(0)[0].key, "right")
	state.events.clear()
	_force("herb_dispute", [0.0, 0.0, 0.1])
	assert_eq(game.event_options(0)[0].key, "wrong")
	assert_eq(game.event_options(0)[1].key, "right")


# --- the beast --------------------------------------------------------------------------------

func test_the_strong_have_better_odds_against_the_beast_and_guards_help() -> void:
	_force("beast")
	var youth := _of(Role.YOUTH)[0]
	var uncle := _of(Role.UNCLE)[0]
	var chances: Dictionary[int, float] = {}
	for option in game.event_options(0):
		chances[option.member_id] = option.chance
	assert_almost_eq(chances[youth.id], 0.6, 0.000001, "below 20 marks")
	assert_almost_eq(chances[uncle.id], 0.9, 0.000001)
	assert_false(chances.has(Game.PLAYER) and chances[Game.PLAYER] >= 0.0, "refusing has no chance")
	state.member(4).task = Task.GUARD
	for option in game.event_options(0):
		if option.member_id == youth.id:
			assert_almost_eq(option.chance, 0.8, 0.000001)
		if option.member_id == uncle.id:
			assert_almost_eq(option.chance, 0.95, 0.000001, "never above 95 %")


func test_the_injured_and_the_child_are_not_sent() -> void:
	var uncle := _of(Role.UNCLE)[0]
	uncle.character.injury_seconds_left = HOUR
	_force("beast")
	for option in game.event_options(0):
		assert_ne(option.member_id, uncle.id)
		assert_ne(option.member_id, _of(Role.CHILD)[0].id)


func test_the_beast_well_done_brings_herbs_and_an_achievement() -> void:
	var uncle := _of(Role.UNCLE)[0]
	_force("beast")
	assert_string_contains(_answer("send", [0.89], uncle.id), uncle.character.name)
	assert_eq(state.herbs, 5.0)
	assert_eq(state.good_events, 1)
	assert_false(uncle.character.is_injured())
	assert_eq(game.authority().achievements, 1.0)


func test_the_beast_gone_wrong_injures_who_went() -> void:
	var uncle := _of(Role.UNCLE)[0]
	_force("beast")
	_answer("send", [0.9], uncle.id)
	assert_true(uncle.character.is_injured())
	assert_eq(state.herbs, 0.0)
	assert_eq(state.good_events, 0)


func test_refusing_the_beast_changes_nothing() -> void:
	_force("beast")
	_answer("refuse")
	assert_eq(state.herbs, 0.0)
	assert_eq(state.events.size(), 0)


func test_well_resolved_events_count_up_to_four() -> void:
	state.good_events = 9
	assert_eq(game.authority().achievements, 4.0)


# --- the merchant ---------------------------------------------------------------------------------

func test_the_merchant_buys_herbs_four_for_a_stone_up_to_forty() -> void:
	state.herbs = 47.0
	state.stones = 0.0
	_force("merchant")
	_answer("sell")
	assert_eq(state.stones, 10.0)
	assert_eq(state.herbs, 7.0)
	assert_eq(state.events.size(), 1, "he stays")
	assert_false(_option("sell").enabled, "once a visit")


func test_the_merchant_only_buys_whole_lots_of_four() -> void:
	state.herbs = 10.5
	state.stones = 0.0
	_force("merchant")
	_answer("sell")
	assert_eq(state.stones, 2.0)
	assert_eq(state.herbs, 2.5)


func test_the_merchant_sells_his_only_pill() -> void:
	state.stones = 29.0
	_force("merchant")
	assert_false(_option("buy").enabled)
	state.stones = 30.0
	_answer("buy")
	assert_eq(state.support_pills, 1)
	assert_eq(state.stones, 0.0)
	state.stones = 60.0
	assert_false(_option("buy").enabled, "he had only one")
	assert_eq(game.choose_event(0, 1), "", "a switched-off option does nothing")
	assert_eq(state.support_pills, 1)


func test_selling_and_buying_in_the_same_visit_and_then_he_leaves() -> void:
	state.herbs = 40.0
	state.stones = 20.0
	_force("merchant")
	_answer("sell")
	_answer("buy")
	assert_eq(state.support_pills, 1)
	assert_eq(state.stones, 0.0)
	_answer("leave")
	assert_eq(state.events.size(), 0)
	assert_eq(state.recent_events, ["merchant"] as Array[String])


# --- the child and the Shen --------------------------------------------------------------------------

func test_the_childs_birthday_waits_for_the_fourth_stage() -> void:
	state.character.stage = 3
	assert_false(game.force_event("child_seven"))
	state.character.stage = 4
	assert_true(game.force_event("child_seven"))


func test_taking_the_child_to_the_stele_makes_a_youth_of_them() -> void:
	state.character.stage = 4
	var child := _of(Role.CHILD)[0]
	_force("child_seven")
	assert_string_contains(game.event_title(0), child.character.name)
	_answer("measure")
	assert_eq(child.role, Role.YOUTH)
	assert_true(child.cultivates)
	assert_true(child.talent_known)
	assert_eq(child.character.stage, 1)
	assert_eq(state.measured_child, child.id)
	assert_false(game.force_event("child_seven"), "it happens once")
	state.event_seconds_left = 1000.0 * HOUR
	game.tick(HOUR)
	assert_gt(child.character.qi, 0.0, "and starts cultivating")


func test_hiding_the_child_brings_the_birthday_back_after_twenty_hours() -> void:
	state.character.stage = 4
	var child := _of(Role.CHILD)[0]
	_force("child_seven")
	_answer("hide")
	assert_false(child.cultivates)
	assert_false(game.force_event("child_seven"))
	state.event_seconds_left = 1000.0 * HOUR
	state.family = [child] as Array[FamilyMember]
	game.tick(20.0 * HOUR - 1.0)
	assert_false(game.force_event("child_seven"))
	game.tick(1.0)
	assert_true(game.force_event("child_seven"))


func test_the_shen_only_make_their_offer_once_the_child_is_known() -> void:
	state.character.stage = 4
	assert_false(game.force_event("shen_offer"))
	_force("child_seven")
	_answer("measure")
	assert_true(game.force_event("shen_offer"))
	state.events.clear()
	state.debt = 0.0
	assert_false(game.force_event("shen_offer"), "nothing to forgive")


func test_accepting_the_offer_cuts_the_debt_and_costs_the_child() -> void:
	state.character.stage = 4
	state.dealing = 5.0
	var child := _of(Role.CHILD)[0]
	child.character.talent = Character.Talent.CLEAR
	var size := state.family.size()
	_force("child_seven")
	_answer("measure")
	clock.date = "2026-12-20"
	_force("shen_offer")
	_answer("accept")
	assert_eq(state.debt, 30.0)
	assert_eq(state.family.size(), size - 1)
	assert_null(state.member(child.id))
	assert_eq(state.dealing, 3.0)
	for member in state.family:
		assert_eq(member.loyalty, 40.0)
		assert_almost_eq(member.character.flame, 0.98, 0.000001)
	assert_false(game.force_event("shen_offer"))


func test_a_pure_root_is_worth_more_to_the_shen() -> void:
	state.character.stage = 4
	_of(Role.CHILD)[0].character.talent = Character.Talent.PURE
	_force("child_seven")
	_answer("measure")
	_force("shen_offer")
	_answer("accept")
	assert_eq(state.debt, 20.0)


func test_rejecting_the_offer_is_fair_and_binds_the_family() -> void:
	state.character.stage = 4
	_force("child_seven")
	_answer("measure")
	_force("shen_offer")
	_answer("reject")
	assert_eq(state.debt, 60.0)
	assert_eq(state.dealing, 1.0)
	assert_eq(state.good_events, 1)
	for member in state.family:
		assert_eq(member.loyalty, 53.0)
	assert_false(game.force_event("shen_offer"), "it happens once")


# --- the six new ones -------------------------------------------------------------------------------------

func test_the_crack_in_the_vein() -> void:
	state.character.stage = 2
	assert_false(game.force_event("vein_crack"), "from the third stage")
	state.character.stage = 3
	state.stones = 7.0
	_force("vein_crack")
	assert_false(_option("repair").enabled)
	state.stones = 20.0
	_answer("repair")
	assert_eq(state.stones, 12.0)
	_force("vein_crack")
	assert_string_contains(_answer("leave", [0.5]), "se cierra sola")
	assert_eq(state.stones, 12.0)
	_force("vein_crack")
	_answer("leave", [0.49])
	assert_eq(state.stones, 0.0, "15 lost, never below zero")


func test_the_thief() -> void:
	assert_false(game.force_event("herb_thief"), "nothing to steal")
	state.herbs = 10.0
	state.dealing = 3.0
	_force("herb_thief")
	_answer("forgive")
	assert_eq(state.herbs, 4.0)
	assert_eq(state.dealing, 4.0)
	state.herbs = 10.0
	_force("herb_thief")
	_answer("punish")
	assert_eq(state.herbs, 10.0)
	assert_eq(state.dealing, 2.0)


# Power decides with some luck (012-sistema-de-poder-completo, 4.3): stage 1
# (10 marks) against stage 2 (13) wins 0.5 + 1.25 points for each 1 % of
# power ahead, about 21 % of the time.
func test_the_duel_of_the_youths_mostly_goes_to_the_stronger() -> void:
	var youths := _of(Role.YOUTH)
	youths[0].character.stage = 1
	youths[1].character.stage = 2
	youths[2].task = Task.FIELDS
	_force("youth_duel", [0.0, 0.0])
	var result := _answer("allow", [0.22, 0.29])
	assert_string_contains(result, "Gana %s" % youths[1].character.name)
	assert_almost_eq(youths[1].character.flame, 1.02, 0.000001)
	assert_almost_eq(youths[0].character.flame, 0.99, 0.000001)
	assert_true(youths[0].character.is_injured())
	assert_false(youths[1].character.is_injured())


func test_the_weaker_youth_sometimes_wins() -> void:
	var youths := _of(Role.YOUTH)
	youths[0].character.stage = 1
	youths[1].character.stage = 2
	youths[2].task = Task.FIELDS
	_force("youth_duel", [0.0, 0.0])
	var result := _answer("allow", [0.2, 0.99])
	assert_string_contains(result, "Gana %s" % youths[0].character.name)
	assert_almost_eq(youths[0].character.flame, 1.02, 0.000001)
	assert_false(youths[0].character.is_injured())
	assert_false(youths[1].character.is_injured())


func test_an_even_duel_is_decided_by_chance_and_may_end_without_injury() -> void:
	var youths := _of(Role.YOUTH)
	youths[0].character.stage = 2
	youths[1].character.stage = 2
	youths[2].task = Task.FIELDS
	_force("youth_duel", [0.0, 0.0])
	_answer("allow", [0.49, 0.3])
	assert_almost_eq(youths[0].character.flame, 1.02, 0.000001)
	assert_false(youths[1].character.is_injured())


func test_forbidding_the_duel_displeases_both() -> void:
	var event := _force("youth_duel", [0.0, 0.0])
	_answer("forbid")
	for id in event.subjects:
		assert_eq(state.member(id).loyalty, 48.0)
		assert_eq(state.member(id).character.flame, 1.0)


func test_the_blight() -> void:
	state.herbs = 7.0
	assert_false(game.force_event("blight"))
	state.herbs = 30.0
	_force("blight")
	_answer("burn")
	assert_eq(state.herbs, 22.0)
	_force("blight")
	_answer("save", [0.5])
	assert_eq(state.herbs, 22.0)
	_force("blight")
	_answer("save", [0.0])
	assert_eq(state.herbs, 2.0)


func test_the_wanderer() -> void:
	state.herbs = 5.0
	assert_false(game.force_event("wanderer"))
	state.herbs = 12.0
	var event := _force("wanderer", [0.0])
	var youth := state.member(event.subjects[0])
	_answer("host", [0.59])
	assert_eq(state.herbs, 6.0)
	assert_almost_eq(youth.character.flame, 1.03, 0.000001)
	event = _force("wanderer", [0.0])
	_answer("host", [0.6])
	assert_eq(state.herbs, 0.0)
	assert_almost_eq(youth.character.flame, 1.03, 0.000001, "this time he taught nothing")


func test_the_sick_child() -> void:
	state.herbs = 15.0
	state.stones = 0.0
	state.dealing = 3.0
	_force("sick_child")
	_answer("give")
	assert_eq(state.herbs, 10.0)
	assert_eq(state.dealing, 4.0)
	assert_eq(state.family[0].loyalty, 51.0)
	_force("sick_child")
	_answer("sell")
	assert_eq(state.herbs, 5.0)
	assert_eq(state.stones, 2.0)
	assert_eq(state.dealing, 2.0)
	_force("sick_child")
	_answer("refuse")
	assert_eq(state.herbs, 5.0)
	_force("sick_child")
	state.herbs = 4.0
	assert_false(_option("give").enabled)
	assert_false(_option("sell").enabled)
	assert_true(_option("refuse").enabled)


# --- answering in general ------------------------------------------------------------------------------------

func test_every_option_left_to_chance_says_how_likely_it_turns_out_well() -> void:
	state.character.stage = 4
	state.herbs = 50.0
	state.stones = 50.0
	var expected := {
		"overtraining": {"let": 0.5, "rest": -1.0},
		"vein_crack": {"repair": -1.0, "leave": 0.5},
		"youth_duel": {"allow": 0.7, "forbid": -1.0},
		"blight": {"burn": -1.0, "save": 0.5},
		"wanderer": {"host": 0.6, "refuse": -1.0},
	}
	for kind: String in expected:
		state.events.clear()
		_force(kind, [0.0, 0.0, 0.0])
		for option in game.event_options(0):
			assert_almost_eq(option.chance, float(expected[kind][option.key]), 0.000001, "%s %s" % [kind, option.key])


func test_an_answer_that_does_not_exist_does_nothing() -> void:
	_force("beast")
	assert_eq(game.choose_event(5, 0), "")
	assert_eq(game.choose_event(0, 99), "")
	assert_eq(game.choose_event(-1, 0), "")
	assert_eq(state.events.size(), 1)


func test_an_event_about_someone_who_left_is_taken_away() -> void:
	var event := _force("overtraining", [0.0])
	state.family.erase(state.member(event.subjects[0]))
	assert_eq(game.choose_event(0, 0), "", "it cannot be answered")
	_tick()
	assert_eq(state.events.size(), 0, "and it leaves the queue")
	assert_eq(state.recent_events.size(), 0, "it does not count as answered")


func test_an_event_whose_relative_only_stopped_cultivating_still_resolves() -> void:
	var event := _force("overtraining", [0.0])
	state.member(event.subjects[0]).cultivates = false
	assert_ne(_answer("rest"), "")
	assert_eq(state.events.size(), 0)


func test_an_unfair_choice_does_not_take_the_loyal_below_forty() -> void:
	state.character.stage = 4
	var child := _of(Role.CHILD)[0]
	child.character.talent = Character.Talent.CLEAR
	var loyal := _of(Role.ADULT)[0]
	loyal.traits = [Trait.LOYAL]
	loyal.loyalty = 45.0
	_force("child_seven")
	_answer("measure")
	_force("shen_offer")
	_answer("accept")
	assert_eq(loyal.loyalty, 40.0, "the others fall 10, to 40 from 50; this one stops at 40 from 45")
	assert_eq(_of(Role.ADULT)[1].loyalty, 40.0)


func test_the_shen_offer_goes_away_once_the_debt_is_paid() -> void:
	state.character.stage = 4
	_force("child_seven")
	_answer("measure")
	_force("shen_offer")
	var size := state.family.size()
	var dealing := state.dealing
	state.debt = 0.0
	assert_eq(game.choose_event(state.events.size() - 1, 0), "", "accepting is no longer possible")
	assert_eq(state.family.size(), size, "the child stays")
	assert_eq(state.dealing, dealing)
	_tick()
	assert_false(state.events.any(func(e: PendingEvent) -> bool: return e.kind == "shen_offer"))


func test_accepting_the_offer_takes_away_other_events_about_the_child() -> void:
	state.character.stage = 4
	_force("child_seven")
	_answer("measure")
	var child_id := state.measured_child
	_force("shen_offer")
	var about_child := PendingEvent.new()
	about_child.kind = "overtraining"
	about_child.subjects = [child_id]
	state.events.append(about_child)
	_answer_at(0, "accept")
	assert_null(state.member(child_id))
	_tick()
	assert_eq(state.events.size(), 0)


func test_an_answer_is_saved_at_once() -> void:
	state.herbs = 10.0
	_force("herb_thief")
	_answer("forgive")
	var later := _game(9)
	later.start()
	assert_eq(later.state.herbs, 4.0)
	assert_eq(later.state.dealing, 1.0)
	assert_eq(later.state.recent_events, ["herb_thief"] as Array[String])


# --- baths -------------------------------------------------------------------------------------------------------

func test_baths_open_at_the_sixth_stage_and_cost_ten_herbs() -> void:
	state.character.stage = 5
	state.herbs = 30.0
	assert_eq(game.take_bath(), TaskRules.Refusal.CLOSED)
	state.character.stage = 6
	state.herbs = 9.0
	assert_eq(game.take_bath(), TaskRules.Refusal.NOT_ENOUGH_HERBS)
	state.herbs = 30.0
	assert_eq(game.take_bath(), TaskRules.Refusal.NONE)
	assert_eq(state.herbs, 20.0)
	assert_eq(state.bath_seconds_left, 2.0 * HOUR)
	assert_eq(game.take_bath(), TaskRules.Refusal.BATH_ACTIVE)
	assert_eq(state.herbs, 20.0)
	assert_eq(game.bath_cost(), 10.0)


func test_a_bath_speeds_up_the_player_for_two_hours_and_no_longer() -> void:
	state.character.stage = 9
	state.character.qi = 0.0
	state.herbs = 10.0
	state.family.clear()
	state.event_seconds_left = 1000.0 * HOUR
	var plain := game.session.qi_per_hour()
	game.take_bath()
	assert_almost_eq(game.session.qi_per_hour(), plain * 1.5, 0.0001)
	var gained := game.tick(3.0 * HOUR).advance.qi_gained
	assert_almost_eq(gained, plain * 1.5 * 2.0 + plain, 0.001)
	assert_eq(state.bath_seconds_left, 0.0)
	assert_almost_eq(game.session.qi_per_hour(), plain, 0.0001)
	assert_eq(game.bath_refusal(), TaskRules.Refusal.NOT_ENOUGH_HERBS, "another can be taken")


func test_one_long_step_and_many_short_ones_bathe_the_same() -> void:
	var totals: Array[float] = []
	for steps: int in [1, 180]:
		_clear()
		var one := _game(3)
		one.start()
		one.state.character.stage = 9
		one.state.character.qi = 0.0
		one.state.herbs = 10.0
		one.state.family.clear()
		one.state.event_seconds_left = 1000.0 * HOUR
		one.take_bath()
		for _step in range(steps):
			one.tick(3.0 * HOUR / steps)
		totals.append(one.state.character.qi)
	assert_almost_eq(totals[0], totals[1], 0.001)


func test_a_bath_taken_before_leaving_keeps_counting() -> void:
	state.character.stage = 9
	state.character.qi = 0.0
	state.herbs = 10.0
	state.family.clear()
	state.event_seconds_left = 1000.0 * HOUR
	var plain := game.session.qi_per_hour()
	game.take_bath()
	clock.pass_seconds(3.0 * HOUR)
	var later := _game(9)
	var report := later.start()
	assert_almost_eq(report.summary.qi_gained, plain * 1.5 * 2.0 + plain, 0.001)
	assert_eq(later.state.bath_seconds_left, 0.0)


func test_a_bath_runs_out_also_during_the_hours_that_do_not_count() -> void:
	state.character.stage = 6
	state.herbs = 10.0
	game.take_bath()
	state.bath_seconds_left = 20.0 * HOUR
	game.save_now()
	clock.pass_seconds(12.0 * HOUR)
	var later := _game(9)
	later.start()
	assert_almost_eq(later.state.bath_seconds_left, 8.0 * HOUR, 0.001)


# --- the save -------------------------------------------------------------------------------------------------------

func test_everything_about_events_survives_the_save() -> void:
	state.herbs = 40.0
	state.stones = 40.0
	_force("merchant")
	_answer("buy")
	_force("herb_dispute", [0.0, 0.0, 0.1])
	state.recent_events = ["beast"]
	state.done_events = ["child_seven"]
	state.child_wait_seconds = 123.0
	state.measured_child = 11
	state.good_events = 2
	state.debt = 30.0
	state.event_seconds_left = 4567.0
	game.save_now()
	var later := _game(9)
	later.start()
	var again := later.state
	assert_eq(again.events.size(), 2)
	assert_eq(again.events[0].kind, "merchant")
	assert_eq(again.events[0].marks, ["buy"] as Array[String])
	assert_eq(again.events[1].subjects, state.events[1].subjects)
	assert_eq(again.events[1].marks, ["swap"] as Array[String])
	assert_eq(again.recent_events, ["beast"] as Array[String])
	assert_eq(again.done_events, ["child_seven"] as Array[String])
	assert_eq(again.child_wait_seconds, 123.0)
	assert_eq(again.measured_child, 11)
	assert_eq(again.good_events, 2)
	assert_eq(again.debt, 30.0)
	assert_eq(again.support_pills, 1)
	assert_eq(again.event_seconds_left, 4567.0)


func test_a_new_game_owes_sixty_stones() -> void:
	assert_eq(state.debt, 60.0)


func test_a_version_9_save_owes_the_debt_and_has_no_events() -> void:
	var codec := SaveCodec.new()
	var old: Dictionary = JSON.parse_string(JSON.stringify(codec.encode(state)))
	old["version"] = 9
	for key: String in ["debt", "support_pills", "bath_seconds_left", "bath_bonus", "events", "event_seconds_left", "recent_events", "done_events", "child_wait_seconds", "measured_child", "good_events"]:
		old.erase(key)
	var decoded := codec.decode(old)
	assert_eq(decoded.errors, PackedStringArray())
	assert_eq(decoded.state.debt, 60.0)
	assert_eq(decoded.state.events.size(), 0)
	assert_eq(decoded.state.event_seconds_left, -1.0)
	assert_eq(decoded.state.support_pills, 0)


func test_broken_event_values_are_rejected() -> void:
	var codec := SaveCodec.new()
	var good: Dictionary = JSON.parse_string(JSON.stringify(codec.encode(state)))
	var broken: Dictionary[String, Variant] = {
		"debt": -1, "support_pills": 1.5, "bath_seconds_left": -1, "bath_bonus": "x",
		"event_seconds_left": -2, "child_wait_seconds": -1, "measured_child": -1, "good_events": -1,
		"recent_events": ["dragon"], "done_events": "none", "events": "none",
	}
	for key: String in broken:
		var data := good.duplicate(true)
		data[key] = broken[key]
		var decoded := codec.decode(data)
		assert_false(decoded.is_ok(), key)
		assert_string_contains(decoded.errors[0], "'%s'" % key)
	for entry: Variant in [5, {"kind": "dragon", "subjects": [], "marks": []}, {"kind": "beast", "subjects": [0], "marks": []}, {"kind": "beast", "subjects": [], "marks": [3]}, {"kind": "beast"}]:
		var data := good.duplicate(true)
		data["events"] = [entry]
		assert_string_contains(codec.decode(data).errors[0], "'events'")



# --- development: the testing buttons --------------------------------------------

func test_bringing_an_event_needs_the_valley_open_and_stops_at_two_waiting() -> void:
	game.event_dice = SeededDice.new(5)
	state.character.stage = 1
	state.progress_peak = 1
	assert_false(game.dev_bring_event(), "Sucesos is not open yet")
	assert_eq(state.events.size(), 0)
	state.character.stage = 2
	state.progress_peak = 2
	assert_true(game.dev_bring_event())
	assert_eq(state.events.size(), 1)
	assert_true(game.dev_bring_event())
	assert_eq(state.events.size(), 2)
	assert_false(game.dev_bring_event(), "two already wait: none more, as in the game")
	assert_eq(state.events.size(), 2)
	assert_ne(state.events[0].kind, state.events[1].kind, "two different ones")


func test_giving_adds_enough_to_try_what_costs() -> void:
	var before_stones := state.stones
	game.dev_give()
	assert_eq(state.stones, before_stones + 100.0)
	assert_eq(state.roots, 5)
	assert_eq(state.support_pills, 2)
