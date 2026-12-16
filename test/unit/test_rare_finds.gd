extends GutTest
## Variety: rare finds of the valley. Each can happen once a game, they turn
## the game around, and they come more often the further the player is.

const HOUR := 3600.0
const FOLDER := "user://test_rare_finds/"
const Trait := FamilyMember.Trait
const Task := FamilyMember.Task
const Role := FamilyMember.Role
const Talent := Character.Talent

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
	state.progress_peak = 9
	for member in state.family:
		member.traits = [Trait.PATIENT, Trait.GENEROUS]
		member.loyalty = 50.0
		member.character.flame = 1.0


func after_all() -> void:
	_clear()
	DirAccess.remove_absolute(FOLDER)


# --- the rules -----------------------------------------------------------------------

func test_the_rare_finds_are_in_the_file() -> void:
	assert_eq(event_rules.errors, PackedStringArray())
	assert_eq(EventRules.RARE_KINDS, ["hidden_cave", "old_herb", "awakening", "master", "collapse"] as Array[String])
	for kind in EventRules.RARE_KINDS:
		assert_true(EventRules.KINDS.has(kind), kind)
		assert_gt(event_rules.number(kind, "from_stage"), 1.0, "%s waits for the game to get going" % kind)
	assert_eq(event_rules.rare_chance_first_stage, 0.05)
	assert_eq(event_rules.rare_chance_last_stage, 0.3)


func test_the_chance_of_a_rare_find_grows_with_the_stage() -> void:
	var events := ValleyEvents.new(event_rules, null, null, null, dice)
	state.character.stage = 1
	assert_almost_eq(events.rare_chance(state), 0.05, 0.000001)
	state.character.stage = 5
	assert_almost_eq(events.rare_chance(state), 0.175, 0.000001)
	state.character.stage = 9
	assert_almost_eq(events.rare_chance(state), 0.3, 0.000001)
	# Each realm starts over: the stage within it counts, not the whole path.
	state.character.realm_order = 2
	state.character.stage = 1
	state.progress_peak = 10
	assert_almost_eq(events.rare_chance(state), 0.05, 0.000001)


func test_broken_rare_numbers_are_reported() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/events.json"))
	data["rare_chance"] = [0.5, 0.2]
	assert_string_contains(", ".join(EventRules.from_dict(data).errors), "rare_chance")
	data["rare_chance"] = [0.1, 1.5]
	assert_string_contains(", ".join(EventRules.from_dict(data).errors), "rare_chance")
	data.erase("rare_chance")
	assert_string_contains(", ".join(EventRules.from_dict(data).errors), "rare_chance")


# --- how often they come ---------------------------------------------------------------

func test_rare_finds_come_as_often_as_their_chance_says() -> void:
	var events := ValleyEvents.new(event_rules, Flames.new(FlameRules.load_from_file("res://data/flame.json")), Injuries.new(table, rules), PowerRules.load_from_file("res://data/power.json"), SeededDice.new(11))
	events.cultivation = Cultivation.new(table, rules)
	_send_someone_to_the_vein()
	state.herbs = 100.0
	state.stones = 100.0
	var shares := {}
	for peak in [2, 9]:
		state.progress_peak = peak
		state.character.stage = peak
		var rare := 0
		var total := 3000
		for _i in range(total):
			state.events.clear()
			state.recent_events.clear()
			state.done_events.clear()
			state.event_seconds_left = 1.0
			events.advance(state, 2.0, true)
			if EventRules.RARE_KINDS.has(state.events[0].kind):
				rare += 1
		shares[peak] = float(rare) / total
	assert_almost_eq(shares[9], 0.3, 0.03, "at the peak of the realm")
	assert_almost_eq(shares[2], 0.08125, 0.02, "at the second stage only the cave is ready, at the chance of stage 2")


func test_a_rare_find_keeps_to_its_chance_even_with_nothing_else_ready() -> void:
	var events := ValleyEvents.new(event_rules, null, null, null, dice)
	events.cultivation = Cultivation.new(table, rules)
	events.rules.no_repeat_last = 99
	for kind in EventRules.KINDS:
		if not EventRules.RARE_KINDS.has(kind):
			state.recent_events.append(kind)
	state.progress_peak = 2
	state.event_seconds_left = 1.0
	# The cave picks who found it, then the chance (8 % at stage 2) says no.
	dice.rolls = [0.0, 0.5, 0.5]
	dice.rolls_made = 0
	assert_eq(events.advance(state, 2.0, true), 0)
	state.event_seconds_left = 1.0
	dice.rolls = [0.0, 0.0, 0.0, 0.5]
	dice.rolls_made = 0
	assert_eq(events.advance(state, 2.0, true), 1)
	assert_eq(state.events[-1].kind, "hidden_cave")
	event_rules.no_repeat_last = 2


func test_a_rare_find_happens_once_a_game() -> void:
	_force("master")
	_answer("refuse")
	assert_true(state.done_events.has("master"))
	assert_false(game.force_event("master"))


func test_a_rare_find_waits_for_its_stage() -> void:
	state.progress_peak = 1
	assert_false(game.force_event("hidden_cave"))
	state.progress_peak = int(event_rules.number("hidden_cave", "from_stage"))
	_force("hidden_cave", [0.0])


# --- the cave --------------------------------------------------------------------------

func test_entering_the_cave_yourself_completes_your_stage() -> void:
	state.character.stage = 3
	state.character.qi = 10.0
	_force("hidden_cave", [0.0])
	var cost := game.stage_cost()
	_answer("go")
	assert_eq(state.character.qi, float(cost))
	assert_almost_eq(state.character.realm_qi_total, float(cost) - 10.0, 0.0001)
	_tick()
	assert_eq(state.character.stage, 4)


func test_the_cave_never_rounds_a_whole_foundation_above_its_realm() -> void:
	# solid == total (someone who only cultivated): the gift's share must
	# not leave the solid part a hair above, or the save would be refused.
	# These numbers round so (found by trying: 2975.51 and a gift of 188.24).
	state.character.stage = 3
	state.character.qi = game._events.cultivation.stage_cost(state.character) - 188.24
	state.character.realm_qi_total = 2975.51
	state.character.realm_qi_solid = 2975.51
	game._events._complete_stage(state.character)
	assert_gt(state.character.realm_qi_total, 2975.51, "the stage was filled")
	assert_true(state.character.realm_qi_solid <= state.character.realm_qi_total,
			"%.17f over %.17f" % [state.character.realm_qi_solid, state.character.realm_qi_total])


func test_the_cave_does_not_change_your_foundation() -> void:
	state.character.stage = 3
	state.character.qi = 10.0
	state.character.realm_qi_total = 300.0
	state.character.realm_qi_solid = 6.0
	var before := state.character.foundation()
	_force("hidden_cave", [0.0])
	_answer("go")
	assert_almost_eq(state.character.foundation(), before, 0.000001)


func test_the_cave_cannot_take_you_further_at_the_peak_of_the_realm() -> void:
	state.character.stage = 9
	state.character.qi = float(game.stage_cost())
	_force("hidden_cave", [0.0])
	var options := game.event_options(state.events.size() - 1)
	assert_false(options[0].enabled)
	assert_true(options[1].enabled)


func test_sending_a_relative_into_the_cave_completes_their_stage() -> void:
	var event := _force("hidden_cave", [0.0])
	var relative := state.member(event.subjects[0])
	assert_true(relative.cultivates)
	var stage := relative.character.stage
	_answer("send")
	_tick()
	assert_eq(relative.character.stage, stage + 1)


func test_a_cave_nobody_can_use_any_more_is_withdrawn() -> void:
	var event := _force("hidden_cave", [0.0])
	var relative := state.member(event.subjects[0])
	state.character.stage = 9
	state.character.qi = float(game.stage_cost())
	relative.character.stage = 9
	relative.character.qi = float(Cultivation.new(table, rules).stage_cost(relative.character))
	_tick()
	assert_false(state.events.has(event), "with both at the peak of the realm, nothing could be chosen")
	assert_false(state.done_events.has("hidden_cave"), "nobody used it: it may still come back")


func test_a_cave_stays_while_someone_can_use_it() -> void:
	var event := _force("hidden_cave", [0.0])
	state.character.stage = 9
	state.character.qi = float(game.stage_cost())
	_tick()
	assert_true(state.events.has(event), "the relative can still go in")


# --- the old herb ------------------------------------------------------------------------

func test_the_old_herb_feeds_your_flame_or_a_relatives_or_is_sold() -> void:
	var event := _force("old_herb", [0.0])
	_answer("eat")
	assert_almost_eq(state.character.flame, 1.05, 0.000001)
	state.done_events.erase("old_herb")
	event = _force("old_herb", [0.0])
	var relative := state.member(event.subjects[0])
	_answer("give")
	assert_almost_eq(relative.character.flame, 1.05, 0.000001, "as much as a relative can grow in a day")
	state.done_events.erase("old_herb")
	_force("old_herb", [0.0])
	var stones := state.stones
	_answer("sell")
	assert_eq(state.stones, stones + 25.0)


# --- the awakening --------------------------------------------------------------------------

func test_an_awakening_tended_with_herbs_raises_the_talent() -> void:
	var event := _awakening()
	var relative := state.member(event.subjects[0])
	var talent := relative.character.talent
	state.herbs = 20.0
	_answer("nurture")
	assert_eq(relative.character.talent, talent + 1)
	assert_eq(state.herbs, 5.0)


func test_an_awakening_left_alone_sometimes_takes_by_itself() -> void:
	var event := _awakening()
	var relative := state.member(event.subjects[0])
	var talent := relative.character.talent
	var options := game.event_options(state.events.size() - 1)
	assert_almost_eq(options[1].chance, 0.3, 0.000001)
	_answer("leave", [0.29])
	assert_eq(relative.character.talent, talent + 1)
	relative.character.talent = talent
	state.done_events.erase("awakening")
	_awakening()
	_answer("leave", [0.3])
	assert_eq(relative.character.talent, talent)


func test_tending_an_awakening_needs_the_herbs() -> void:
	_awakening()
	state.herbs = 14.0
	assert_false(game.event_options(state.events.size() - 1)[0].enabled)


func test_only_a_turbid_or_common_relative_can_awaken() -> void:
	for member in state.family:
		member.character.talent = Talent.CLEAR
	assert_false(game.force_event("awakening"))


# --- the master --------------------------------------------------------------------------

func test_the_master_teaches_the_family_or_you_for_stones() -> void:
	state.stones = 40.0
	_force("master")
	_answer("family")
	assert_eq(state.stones, 25.0)
	for member in state.family:
		if member.cultivates:
			assert_almost_eq(member.character.flame, 1.02, 0.000001, member.character.name)
	state.done_events.erase("master")
	_force("master")
	_answer("player")
	assert_eq(state.stones, 10.0)
	assert_almost_eq(state.character.flame, 1.05, 0.000001)
	state.done_events.erase("master")
	_force("master")
	var options := game.event_options(state.events.size() - 1)
	assert_false(options[0].enabled)
	assert_false(options[1].enabled)
	assert_true(options[2].enabled)


# --- the collapse -------------------------------------------------------------------------

func test_a_collapse_needs_someone_at_the_vein() -> void:
	for member in state.family:
		member.task = Task.CULTIVATE
	assert_false(game.force_event("collapse"))


func test_paying_for_help_after_a_collapse_saves_the_trapped() -> void:
	var worker := _send_someone_to_the_vein()
	state.stones = 30.0
	_force("collapse", [0.0])
	assert_eq(state.events[-1].subjects, [worker.id] as Array[int])
	_answer("pay")
	assert_eq(state.stones, 10.0)
	assert_false(worker.character.is_injured())


func test_digging_after_a_collapse_can_go_wrong() -> void:
	var worker := _send_someone_to_the_vein()
	state.stones = 0.0
	_force("collapse", [0.0])
	var options := game.event_options(state.events.size() - 1)
	assert_false(options[0].enabled, "no stones to pay")
	assert_almost_eq(options[1].chance, 0.6, 0.000001)
	_answer("dig", [0.59])
	assert_false(worker.character.is_injured())
	state.done_events.erase("collapse")
	_force("collapse", [0.0])
	_answer("dig", [0.6])
	assert_true(worker.character.is_injured())


# --- helpers ---------------------------------------------------------------------------------

func _game(seed_number: int) -> Game:
	return Game.new(table, rules, FamilyRules.load_from_file("res://data/family.json"), NameLists.load_from_file("res://data/names.json"), TaskRules.load_from_file("res://data/tasks.json"), BuildingRules.load_from_file("res://data/buildings.json"), FlameRules.load_from_file("res://data/flame.json"), PowerRules.load_from_file("res://data/power.json"), AuthorityRules.load_from_file("res://data/authority.json"), event_rules, ChapterRules.load_from_file("res://data/chapter.json"), store, clock, FixedDice.new(), SeededDice.new(seed_number))


# Lets a moment pass, with rolls enough for whatever the valley rolls.
func _tick() -> void:
	dice.rolls = []
	for _i in range(20):
		dice.rolls.append(0.99)
	dice.rolls_made = 0
	game.tick(0.001)


func _awakening() -> PendingEvent:
	for member in state.family:
		if member.cultivates:
			member.character.talent = Talent.COMMON
	return _force("awakening", [0.0])


func _send_someone_to_the_vein() -> FamilyMember:
	for member in state.family:
		if member.cultivates and member.role == Role.ADULT:
			member.task = Task.VEIN
			return member
	return null


func _force(kind: String, rolls: Array[float] = []) -> PendingEvent:
	dice.rolls = rolls
	dice.rolls_made = 0
	assert_true(game.force_event(kind), "%s can appear" % kind)
	return state.events[-1]


func _answer(key: String, rolls: Array[float] = []) -> String:
	dice.rolls = rolls
	dice.rolls_made = 0
	var index := state.events.size() - 1
	var options := game.event_options(index)
	for place in range(options.size()):
		if options[place].key == key:
			var outcome := game.choose_event(index, place)
			assert_ne(outcome, "", "%s answered" % key)
			return outcome
	fail_test("no option '%s'" % key)
	return ""


func _clear() -> void:
	if not DirAccess.dir_exists_absolute(FOLDER):
		return
	TestFolders.clear(FOLDER)
