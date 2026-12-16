extends GutTest
## Phase 9: what a breakthrough costs and how it is prepared, the relatives
## who ask for theirs, the wait, and the progress report.

const HOUR := 3600.0
const DAY := 86400.0
const FOLDER := "user://test_requests/"
const Trait := FamilyMember.Trait
const Task := FamilyMember.Task
const Role := FamilyMember.Role
const Elder := FamilyMember.Elder
const Cause := Flames.Cause
const Refusal := BreakthroughResult.Refusal
const Verdict := FamilyRules.Verdict
const Standing := Elders.Standing
# A pace so slow that nobody completes a stage within a test.
const STILL := 0.000000001

var table: RealmTable
var rules: GameRules
var family_rules: FamilyRules
var flame_rules: FlameRules
var authority_rules: AuthorityRules
var cultivation: Cultivation
var clock: FixedClock
var store: SaveStore
var player_dice: FixedDice
var kin_dice: FixedDice
var game: Game
var adult: FamilyMember
var other: FamilyMember
var youth: FamilyMember
var child: FamilyMember
var lower: FamilyMember
var higher: FamilyMember
var great: FamilyMember


func before_each() -> void:
	_clear()
	table = RealmTable.load_from_file("res://data/mortal_plane.json")
	rules = GameRules.load_from_file("res://data/rules.json")
	family_rules = FamilyRules.load_from_file("res://data/family.json")
	# These tests are about how the rules work: the relatives go at the plain
	# pace here, whatever the tuning of data/family.json says.
	family_rules.kin_speed = 1.0
	flame_rules = FlameRules.load_from_file("res://data/flame.json")
	authority_rules = AuthorityRules.load_from_file("res://data/authority.json")
	cultivation = Cultivation.new(table, rules)
	clock = FixedClock.new()
	store = SaveStore.new(FOLDER)
	player_dice = FixedDice.new()
	kin_dice = FixedDice.new()
	game = _game(3)
	game.start()
	game.kin_dice = kin_dice
	adult = null
	other = null
	for member in game.state.family:
		# Plain, still relatives with an even flame: each test moves the one
		# it is about.
		member.traits = [Trait.SERENE, Trait.GENEROUS]
		member.character.flame = 1.0
		member.character.pace = STILL
		# The slowest root: a whole day of cultivating gives 1,920 qi, which
		# never completes the ninth stage (2,600) within a day.
		member.character.talent = Character.Talent.TURBID
		member.task = Task.CULTIVATE
		match member.role:
			Role.ADULT:
				if adult == null:
					adult = member
				elif other == null:
					other = member
			Role.YOUTH:
				youth = member
			Role.CHILD:
				child = member
		match member.elder:
			Elder.LOWER_UNCLE:
				lower = member
			Elder.HIGHER_UNCLE:
				higher = member
			Elder.GREAT_UNCLE:
				great = member


func after_all() -> void:
	_clear()
	DirAccess.remove_absolute(FOLDER)


func _clear() -> void:
	if not DirAccess.dir_exists_absolute(FOLDER):
		return
	TestFolders.clear(FOLDER)


func _game(seed_number: int) -> Game:
	return Game.new(table, rules, family_rules, NameLists.load_from_file("res://data/names.json"), TaskRules.load_from_file("res://data/tasks.json"), BuildingRules.load_from_file("res://data/buildings.json"), flame_rules, PowerRules.load_from_file("res://data/power.json"), authority_rules, EventRules.load_from_file("res://data/events.json"), ChapterRules.load_from_file("res://data/chapter.json"), store, clock, player_dice, SeededDice.new(seed_number))


func _peak(character: Character) -> void:
	character.realm_order = 1
	character.stage = 9
	character.qi = 2600.0
	character.injury_seconds_left = 0.0


func _stock(stones: float, roots: int) -> void:
	game.state.stones = stones
	game.state.roots = roots


# A save only takes paces a game can roll: the still ones are put back.
func _savable() -> void:
	for member in game.state.family:
		member.character.pace = 1.0


func _causes(member: FamilyMember) -> Array[int]:
	var causes: Array[int] = []
	for note in member.history:
		causes.append(note.cause)
	return causes


# --- the numbers ----------------------------------------------------------------

func test_the_numbers_are_the_ones_of_the_design() -> void:
	assert_eq(rules.errors, PackedStringArray())
	assert_eq(table.errors, PackedStringArray())
	assert_eq(table.realm(1).breakthrough_stones, 20.0)
	assert_eq(table.realm(1).breakthrough_roots, 3)
	assert_eq(table.realm(1).roots_lost_on_failure, 1)
	assert_eq(flame_rules.errors, PackedStringArray())
	assert_eq(flame_rules.waiting, 0.01)
	assert_eq(flame_rules.breakthrough_failed, 0.02)
	assert_eq(authority_rules.errors, PackedStringArray())
	assert_eq(authority_rules.per_kin_breakthrough, 3.0)
	assert_eq(authority_rules.wait_per_day, 2.0)
	assert_eq(authority_rules.wait_max, 6.0)
	assert_eq(authority_rules.surpassed, 10.0)
	assert_eq(family_rules.errors, PackedStringArray())
	assert_eq(family_rules.report_much_more, 1.2)
	assert_eq(family_rules.report_more, 1.05)
	assert_eq(family_rules.report_less, 0.95)
	assert_eq(family_rules.report_much_less, 0.8)
	assert_eq(game.breakthrough_cost_stones(), 20.0)
	assert_eq(game.breakthrough_cost_roots(), 3)


func test_broken_costs_are_reported() -> void:
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/mortal_plane.json"))
	for key: String in ["stones", "roots", "roots_lost_on_failure"]:
		for wrong: Variant in [0, -1, 2.5, "x", null]:
			var data := good.duplicate(true)
			data["realms"][0]["breakthrough"][key] = wrong
			var broken := RealmTable.from_dict(data)
			assert_false(broken.errors.is_empty(), "%s = %s" % [key, str(wrong)])
			assert_string_contains(broken.errors[0], "realm 1, breakthrough: '%s'" % key)
	var too_many := good.duplicate(true)
	too_many["realms"][0]["breakthrough"]["roots_lost_on_failure"] = 4
	assert_string_contains(RealmTable.from_dict(too_many).errors[0], "'roots_lost_on_failure' cannot be above 'roots'")
	var not_an_object := good.duplicate(true)
	not_an_object["realms"][0]["breakthrough"] = 20
	assert_string_contains(RealmTable.from_dict(not_an_object).errors[0], "'breakthrough' must be an object")


func test_each_realm_sets_its_own_cost() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/mortal_plane.json"))
	data["realms"][0]["breakthrough"] = {"stones": 50, "roots": 6, "roots_lost_on_failure": 2}
	table = RealmTable.from_dict(data)
	assert_eq(table.errors, PackedStringArray())
	game = _game(5)
	game.start()
	game.kin_dice = kin_dice
	adult = game.state.family[4]
	_peak(game.state.character)
	_peak(adult.character)
	assert_eq(game.breakthrough_cost_stones(), 50.0)
	assert_eq(game.breakthrough_cost_roots(adult.id), 6)
	assert_eq(game.breakthrough_roots_lost(), 2)
	_stock(49.0, 6)
	assert_eq(game.breakthrough_refusal(), Refusal.NOT_ENOUGH_STONES)
	_stock(120.0, 8)
	player_dice.rolls = [0.99]
	var failed := game.attempt_breakthrough()
	assert_eq(failed.stones_spent, 50.0)
	assert_eq(failed.roots_spent, 2)
	kin_dice.rolls = [0.0]
	var won := game.grant_breakthrough(adult.id)
	assert_true(won.success)
	assert_eq(won.stones_spent, 50.0)
	assert_eq(won.roots_spent, 6, "what the realm they left asks, not the one they entered")
	assert_eq(game.state.stones, 20.0)
	assert_eq(game.state.roots, 0)


func test_a_realm_that_says_nothing_asks_for_nothing() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/mortal_plane.json"))
	data["realms"][0].erase("breakthrough")
	table = RealmTable.from_dict(data)
	assert_eq(table.errors, PackedStringArray())
	game = _game(5)
	game.start()
	_peak(game.state.character)
	_stock(0.0, 0)
	assert_eq(game.breakthrough_refusal(), Refusal.NONE)
	assert_eq(game.breakthrough_cost_stones(), 0.0)
	assert_eq(game.breakthrough_cost_stones(999), 0.0, "nobody pays nothing")


func test_broken_numbers_of_the_wait_and_the_report_are_reported() -> void:
	var flame: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/flame.json"))
	for key: String in ["waiting", "breakthrough_failed", "rise_after_failure"]:
		var data := flame.duplicate(true)
		data.erase(key)
		assert_string_contains(FlameRules.from_dict(data).errors[0], key)
	var authority: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/authority.json"))
	for path: Array in [["achievements", "per_kin_breakthrough"], ["ways", "wait_per_day"], ["ways", "wait_max"], ["ways", "surpassed"]]:
		var data := authority.duplicate(true)
		data[path[0]][path[1]] = 0
		assert_string_contains(AuthorityRules.from_dict(data).errors[0], path[1])
	var family: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/family.json"))
	var no_report := family.duplicate(true)
	no_report.erase("report")
	assert_string_contains(FamilyRules.from_dict(no_report).errors[0], "report")
	var out_of_order := family.duplicate(true)
	out_of_order["report"]["less"] = 1.1
	assert_string_contains(FamilyRules.from_dict(out_of_order).errors[0], "must go up")


# --- what the player's breakthrough costs -----------------------------------------

func test_without_the_stones_or_the_roots_nothing_is_attempted() -> void:
	_peak(game.state.character)
	_stock(19.99, 3)
	assert_eq(game.breakthrough_refusal(), Refusal.NOT_ENOUGH_STONES)
	var result := game.attempt_breakthrough()
	assert_false(result.was_attempted())
	assert_eq(result.refusal, Refusal.NOT_ENOUGH_STONES)
	_stock(500.0, 2)
	assert_eq(game.breakthrough_refusal(), Refusal.NOT_ENOUGH_ROOTS)
	assert_false(game.attempt_breakthrough().was_attempted())
	assert_eq(game.state.stones, 500.0)
	assert_eq(game.state.roots, 2)
	assert_eq(game.state.character.realm_order, 1)
	assert_eq(player_dice.rolls_made, 0)


func test_what_is_wrong_with_the_cultivator_is_told_before_what_is_missing() -> void:
	_stock(0.0, 0)
	assert_eq(game.breakthrough_refusal(), Refusal.NOT_AT_REALM_PEAK)
	_peak(game.state.character)
	game.state.character.injury_seconds_left = HOUR
	assert_eq(game.breakthrough_refusal(), Refusal.INJURED)
	game.state.character.injury_seconds_left = 0.0
	assert_eq(game.breakthrough_refusal(), Refusal.NOT_ENOUGH_STONES)


func test_the_exact_materials_are_enough_and_a_success_spends_them_all() -> void:
	_peak(game.state.character)
	_stock(20.0, 3)
	assert_eq(game.breakthrough_refusal(), Refusal.NONE)
	player_dice.rolls = [0.0]
	var result := game.attempt_breakthrough()
	assert_true(result.success)
	assert_eq(result.stones_spent, 20.0)
	assert_eq(result.roots_spent, 3)
	assert_eq(game.state.stones, 0.0)
	assert_eq(game.state.roots, 0)
	assert_eq(game.state.character.realm_order, 2)


func test_a_failure_spends_the_stones_and_one_root_and_keeps_the_qi() -> void:
	_peak(game.state.character)
	_stock(50.0, 5)
	player_dice.rolls = [0.99]
	var result := game.attempt_breakthrough()
	assert_true(result.was_attempted())
	assert_false(result.success)
	assert_eq(result.stones_spent, 20.0)
	assert_eq(result.roots_spent, 1)
	assert_eq(game.state.stones, 30.0)
	assert_eq(game.state.roots, 4)
	assert_eq(game.state.character.qi, 2600.0)
	assert_true(game.state.character.is_injured())


func test_three_roots_do_not_pay_for_two_failures_and_a_third_try() -> void:
	_peak(game.state.character)
	_stock(100.0, 3)
	player_dice.rolls = [0.99]
	game.attempt_breakthrough()
	game.state.character.injury_seconds_left = 0.0
	assert_eq(game.state.roots, 2)
	assert_eq(game.breakthrough_refusal(), Refusal.NOT_ENOUGH_ROOTS, "an attempt always needs the three")


func test_what_was_spent_is_saved_in_the_same_instant() -> void:
	_peak(game.state.character)
	_stock(50.0, 5)
	game.state.support_pills = 2
	_savable()
	player_dice.rolls = [0.99]
	game.attempt_breakthrough(1)
	var later := _game(9)
	later.start()
	assert_eq(later.state.stones, 30.0)
	assert_eq(later.state.roots, 4)
	assert_eq(later.state.support_pills, 1)
	assert_true(later.state.character.is_injured())


func test_a_game_that_cannot_be_played_attempts_nothing() -> void:
	game.save_now()
	var newer_text := FileAccess.get_file_as_string(store.save_path()).replace('"version": %d' % SaveCodec.VERSION, '"version": %d' % (SaveCodec.VERSION + 1))
	var file := FileAccess.open(store.save_path(), FileAccess.WRITE)
	file.store_string(newer_text)
	file.close()
	var blocked := _game(9)
	blocked.start()
	assert_true(blocked.is_blocked())
	assert_eq(blocked.breakthrough_refusal(), Refusal.CLOSED)
	assert_false(blocked.attempt_breakthrough().was_attempted())
	assert_false(blocked.grant_breakthrough(1).was_attempted())


# --- preparing it --------------------------------------------------------------------

func test_each_pill_adds_ten_points_and_is_spent_whatever_happens() -> void:
	_peak(game.state.character)
	_stock(100.0, 9)
	game.state.support_pills = 3
	var plain := game.breakthrough_chance().total
	assert_almost_eq(game.breakthrough_chance(1).total, plain + 0.1, 0.000001)
	assert_almost_eq(game.breakthrough_chance(1).preparation_bonus, 0.1, 0.000001)
	player_dice.rolls = [0.99]
	var failed := game.attempt_breakthrough(1)
	assert_false(failed.success)
	assert_eq(failed.pills_spent, 1)
	assert_almost_eq(failed.chance.total, plain + 0.1, 0.000001, "the chance shown is the chance rolled")
	assert_eq(game.state.support_pills, 2)
	game.state.character.injury_seconds_left = 0.0
	player_dice.rolls = [0.99, 0.0]
	assert_true(game.attempt_breakthrough(1).success)
	assert_eq(game.state.support_pills, 1)


func test_pills_that_are_not_there_cannot_be_used() -> void:
	_peak(game.state.character)
	_stock(100.0, 9)
	game.state.support_pills = 1
	assert_almost_eq(game.breakthrough_chance(5).preparation_bonus, 0.1, 0.000001)
	assert_eq(game.breakthrough_chance(-2).preparation_bonus, 0.0)
	player_dice.rolls = [0.99]
	var result := game.attempt_breakthrough(5)
	assert_eq(result.pills_spent, 1)
	assert_false(result.forced, "one pill is not a forced breakthrough")
	assert_eq(game.state.support_pills, 0)


func test_no_pills_are_spent_unless_chosen() -> void:
	_peak(game.state.character)
	_stock(100.0, 9)
	game.state.support_pills = 2
	player_dice.rolls = [0.99]
	var result := game.attempt_breakthrough()
	assert_eq(result.pills_spent, 0)
	assert_eq(game.state.support_pills, 2)
	assert_eq(result.chance.preparation_bonus, 0.0)


func test_a_bath_still_running_adds_five_points() -> void:
	_peak(game.state.character)
	_stock(100.0, 9)
	var plain := game.breakthrough_chance().total
	game.state.support_pills = 1
	game.state.bath_seconds_left = 60.0
	game.state.bath_bonus = 0.5
	assert_almost_eq(game.breakthrough_chance().total, plain + 0.05, 0.000001)
	assert_almost_eq(game.breakthrough_chance(1).total, plain + 0.15, 0.000001)
	game.state.bath_seconds_left = 0.0
	assert_almost_eq(game.breakthrough_chance().total, plain, 0.000001, "a bath that ended prepares nothing")


func test_two_pills_force_the_breakthrough_and_leave_a_weak_foundation() -> void:
	var player := game.state.character
	_peak(player)
	_stock(100.0, 9)
	game.state.support_pills = 2
	player.flame = 1.5
	player.realm_qi_total = 100.0
	player.realm_qi_solid = 100.0
	player_dice.rolls = [0.0]
	var result := game.attempt_breakthrough(2)
	assert_true(result.success)
	assert_true(result.forced)
	assert_false(result.root_forged, "and no dice were rolled for it")
	assert_eq(player_dice.rolls_made, 1)
	assert_true(player.weak_foundation)
	assert_eq(game.state.support_pills, 0)


func test_a_clean_breakthrough_leaves_no_weak_foundation() -> void:
	_peak(game.state.character)
	_stock(100.0, 9)
	game.state.support_pills = 1
	player_dice.rolls = [0.0]
	assert_true(game.attempt_breakthrough(1).success)
	assert_false(game.state.character.weak_foundation)


func test_a_forced_attempt_that_fails_weakens_nothing() -> void:
	_peak(game.state.character)
	_stock(100.0, 9)
	game.state.support_pills = 2
	player_dice.rolls = [0.99]
	var result := game.attempt_breakthrough(2)
	assert_true(result.forced)
	assert_false(result.success)
	assert_false(game.state.character.weak_foundation)


# --- a relative asks -------------------------------------------------------------------

func test_a_relative_asks_only_at_the_peak_and_healthy() -> void:
	assert_eq(game.breakthrough_requests().size(), 0)
	assert_false(game.asks_breakthrough(adult))
	_peak(adult.character)
	assert_true(game.asks_breakthrough(adult))
	assert_eq(game.breakthrough_requests(), [adult] as Array[FamilyMember])
	adult.character.injury_seconds_left = HOUR
	assert_false(game.asks_breakthrough(adult), "has to heal first")
	adult.character.injury_seconds_left = 0.0
	adult.character.qi = 2599.0
	assert_false(game.asks_breakthrough(adult))
	assert_false(game.asks_breakthrough(null))


func test_the_child_and_the_great_uncle_never_ask() -> void:
	_peak(child.character)
	assert_false(game.asks_breakthrough(child), "not on the path yet")
	assert_eq(great.character.realm_order, 2)
	game.tick(30.0 * DAY)
	assert_false(game.asks_breakthrough(great))
	assert_eq(great.waiting_days, 0)


func test_materials_cannot_be_given_to_nobody_nor_to_who_does_not_ask() -> void:
	_stock(100.0, 9)
	assert_eq(game.grant_breakthrough(999).refusal, Refusal.NOBODY)
	assert_eq(game.grant_breakthrough(Game.PLAYER).refusal, Refusal.NOBODY, "the player does not grant themselves")
	assert_eq(game.grant_breakthrough(adult.id).refusal, Refusal.NOT_AT_REALM_PEAK)
	_peak(adult.character)
	adult.character.injury_seconds_left = HOUR
	assert_eq(game.grant_breakthrough(adult.id).refusal, Refusal.INJURED)
	adult.character.injury_seconds_left = 0.0
	_stock(10.0, 9)
	assert_eq(game.grant_breakthrough(adult.id).refusal, Refusal.NOT_ENOUGH_STONES)
	_stock(100.0, 1)
	assert_eq(game.grant_breakthrough(adult.id).refusal, Refusal.NOT_ENOUGH_ROOTS)
	assert_eq(game.breakthrough_refusal(adult.id), Refusal.NOT_ENOUGH_ROOTS)
	assert_eq(game.state.stones, 100.0)
	assert_eq(game.state.roots, 1)
	assert_eq(kin_dice.rolls_made, 0)
	assert_eq(adult.character.realm_order, 1)


func test_a_relative_who_succeeds_enters_the_next_realm_and_everyone_else_sees_it() -> void:
	_peak(adult.character)
	_stock(25.0, 4)
	var power_before := game.family_power()
	var achievements := game.authority().achievements
	kin_dice.rolls = [0.0]
	var result := game.grant_breakthrough(adult.id)
	assert_true(result.success)
	assert_eq(adult.character.realm_order, 2)
	assert_eq(adult.character.stage, 1)
	assert_eq(game.power_of(adult.id), 100)
	assert_eq(game.family_power(), power_before - 60 + 100)
	assert_eq(game.state.stones, 5.0)
	assert_eq(game.state.roots, 1)
	assert_eq(game.state.kin_breakthroughs, 1)
	assert_almost_eq(game.authority().achievements, achievements + 3.0, 0.000001)
	assert_eq(adult.character.flame, 1.0, "their own flame is not what rises")
	assert_eq(_causes(adult), [] as Array[int])
	for member in game.state.family:
		if member != adult:
			assert_almost_eq(member.character.flame, 1.03, 0.000001)
			assert_eq(member.history[-1].cause, Cause.BREAKTHROUGH_SEEN)
	assert_false(game.asks_breakthrough(adult))
	assert_eq(player_dice.rolls_made, 0, "the player's dice are not theirs")


func test_a_relative_in_the_next_realm_cultivates_it_and_asks_no_more() -> void:
	_peak(adult.character)
	_stock(25.0, 4)
	kin_dice.rolls = [0.0]
	game.grant_breakthrough(adult.id)
	adult.character.pace = 1.0
	# Qi Condensation has its stages now: they gather its qi from stage 1.
	game.tick(HOUR)
	assert_eq(adult.character.realm_order, 2)
	assert_eq(adult.character.stage, 1)
	assert_gt(adult.character.qi, 0.0)
	assert_lt(adult.character.qi, float(table.realm(2).stage(1).qi_cost))
	assert_false(game.asks_breakthrough(adult))
	assert_eq(adult.waiting_days, 0)
	assert_eq(game.grant_breakthrough(adult.id).refusal, Refusal.NOT_AT_REALM_PEAK)


func test_a_relative_who_fails_is_injured_loses_flame_and_asks_again_once_healed() -> void:
	_peak(adult.character)
	_stock(50.0, 5)
	kin_dice.rolls = [0.99]
	var result := game.grant_breakthrough(adult.id)
	assert_true(result.was_attempted())
	assert_false(result.success)
	assert_eq(game.state.stones, 30.0)
	assert_eq(game.state.roots, 4)
	assert_true(adult.character.is_injured())
	assert_eq(adult.character.qi, 2600.0)
	assert_almost_eq(adult.character.flame, 0.98, 0.000001)
	assert_eq(_causes(adult), [Cause.BREAKTHROUGH_FAILED] as Array[int])
	assert_eq(game.state.kin_breakthroughs, 0)
	for member in game.state.family:
		if member != adult:
			assert_eq(member.character.flame, 1.0, "a failure lifts nobody")
	assert_false(game.asks_breakthrough(adult))
	game.tick(6.0 * HOUR)
	assert_true(game.asks_breakthrough(adult))


func test_the_patient_take_a_failure_in_stride() -> void:
	adult.traits = [Trait.PATIENT, Trait.GENEROUS]
	_peak(adult.character)
	_stock(50.0, 5)
	kin_dice.rolls = [0.99]
	game.grant_breakthrough(adult.id)
	assert_eq(adult.character.flame, 1.0)
	assert_eq(_causes(adult), [] as Array[int])


func test_getting_up_after_a_failure_feeds_the_flame() -> void:
	_peak(adult.character)
	_stock(100.0, 9)
	kin_dice.rolls = [0.99, 0.0]
	game.grant_breakthrough(adult.id)
	assert_eq(adult.failed_breakthroughs, 1)
	adult.character.injury_seconds_left = 0.0
	clock.date = "2026-12-20"
	assert_true(game.grant_breakthrough(adult.id).success)
	assert_eq(_causes(adult)[-1], Cause.RISE_AFTER_FAILURE)
	assert_almost_eq(adult.character.flame, 0.98 + 0.05, 0.000001)


func test_a_first_try_success_is_not_getting_up() -> void:
	_peak(adult.character)
	_stock(50.0, 5)
	kin_dice.rolls = [0.0]
	game.grant_breakthrough(adult.id)
	assert_false(_causes(adult).has(Cause.RISE_AFTER_FAILURE))
	assert_eq(adult.character.flame, 1.0)


func test_the_patient_count_their_failures_too() -> void:
	adult.traits = [Trait.PATIENT, Trait.GENEROUS]
	_peak(adult.character)
	_stock(100.0, 9)
	kin_dice.rolls = [0.99, 0.0]
	game.grant_breakthrough(adult.id)
	adult.character.injury_seconds_left = 0.0
	game.grant_breakthrough(adult.id)
	assert_eq(_causes(adult), [Cause.RISE_AFTER_FAILURE] as Array[int])


func test_a_version_12_save_gets_no_failures_and_no_baths() -> void:
	_savable()
	adult.failed_breakthroughs = 2
	adult.bath_seconds_left = HOUR
	var codec := SaveCodec.new()
	var old: Dictionary = JSON.parse_string(JSON.stringify(codec.encode(game.state)))
	old["version"] = 12
	for member: Dictionary in old["family"]:
		member.erase("failed_breakthroughs")
		member.erase("bath_seconds_left")
	var decoded := codec.decode(old)
	assert_eq(decoded.errors, PackedStringArray())
	assert_eq(decoded.state.member(adult.id).failed_breakthroughs, 0)
	assert_eq(decoded.state.member(adult.id).bath_seconds_left, 0.0)


func test_failures_and_baths_survive_the_save_and_broken_ones_are_rejected() -> void:
	_savable()
	adult.failed_breakthroughs = 2
	adult.bath_seconds_left = HOUR
	var codec := SaveCodec.new()
	var data: Dictionary = JSON.parse_string(JSON.stringify(codec.encode(game.state)))
	var decoded := codec.decode(data)
	assert_eq(decoded.state.member(adult.id).failed_breakthroughs, 2)
	assert_eq(decoded.state.member(adult.id).bath_seconds_left, HOUR)
	for broken: Array in [["failed_breakthroughs", -1], ["failed_breakthroughs", 1.5], ["bath_seconds_left", -5.0], ["bath_seconds_left", "long"]]:
		var bad: Dictionary = JSON.parse_string(JSON.stringify(data))
		bad["family"][0][broken[0]] = broken[1]
		assert_false(codec.decode(bad).is_ok(), "%s = %s" % broken)


func test_the_third_failure_in_a_row_drops_a_relative_to_the_eighth_stage() -> void:
	_peak(adult.character)
	_stock(100.0, 9)
	kin_dice.rolls = [0.99, 0.99, 0.99]
	for attempt in range(3):
		var result := game.grant_breakthrough(adult.id)
		assert_false(result.success)
		assert_eq(result.injury.dropped_stage, attempt == 2)
		adult.character.injury_seconds_left = 0.0
	assert_eq(adult.character.stage, 8)
	assert_false(game.asks_breakthrough(adult))
	assert_eq(game.state.stones, 40.0)
	assert_eq(game.state.roots, 6)


func test_relatives_use_neither_pills_nor_baths() -> void:
	_peak(adult.character)
	_stock(50.0, 5)
	game.state.support_pills = 3
	game.state.bath_seconds_left = HOUR
	kin_dice.rolls = [0.99]
	var result := game.grant_breakthrough(adult.id)
	assert_eq(result.chance.preparation_bonus, 0.0)
	assert_eq(result.pills_spent, 0)
	assert_false(result.forced)
	assert_eq(game.state.support_pills, 3)


func test_a_relative_follows_the_same_formula_as_the_player() -> void:
	_peak(adult.character)
	_stock(50.0, 5)
	adult.character.flame = 1.2
	adult.character.talent = Character.Talent.CLEAR
	adult.character.realm_qi_total = 100.0
	adult.character.realm_qi_solid = 50.0
	# 50 base + 10 flame + 5 foundation + 2.5 talent.
	kin_dice.rolls = [0.6749]
	var result := game.grant_breakthrough(adult.id)
	assert_almost_eq(result.chance.total, 0.675, 0.000001)
	assert_true(result.success, "a roll just under the chance")


func test_a_relative_can_forge_their_root() -> void:
	_peak(adult.character)
	_stock(50.0, 5)
	adult.character.flame = 1.3
	adult.character.talent = Character.Talent.COMMON
	adult.character.realm_qi_total = 100.0
	adult.character.realm_qi_solid = 60.0
	kin_dice.rolls = [0.0, 0.05]
	var result := game.grant_breakthrough(adult.id)
	assert_true(result.root_forged)
	assert_eq(adult.character.talent, Character.Talent.CLEAR)


func test_the_player_and_a_relative_compete_for_the_same_materials() -> void:
	_peak(game.state.character)
	_peak(adult.character)
	_stock(25.0, 4)
	kin_dice.rolls = [0.0]
	assert_true(game.grant_breakthrough(adult.id).success)
	assert_eq(game.breakthrough_refusal(), Refusal.NOT_ENOUGH_STONES)
	assert_false(game.attempt_breakthrough().was_attempted())


func test_a_granted_breakthrough_is_saved_in_the_same_instant() -> void:
	_peak(adult.character)
	_stock(25.0, 4)
	_savable()
	kin_dice.rolls = [0.0]
	game.grant_breakthrough(adult.id)
	var later := _game(9)
	later.start()
	assert_eq(later.state.member(adult.id).character.realm_order, 2)
	assert_eq(later.state.stones, 5.0)
	assert_eq(later.state.roots, 1)
	assert_eq(later.state.kin_breakthroughs, 1)


func test_the_achievements_of_the_family_have_a_ceiling() -> void:
	game.state.kin_breakthroughs = 20
	assert_eq(game.authority().achievements, authority_rules.achievements_max)


# --- the elders ---------------------------------------------------------------------------

func test_giving_an_elder_the_materials_is_a_favor() -> void:
	_peak(higher.character)
	_stock(50.0, 5)
	assert_false(higher.favor_owed)
	var favors := game.authority().favors
	kin_dice.rolls = [0.99]
	game.grant_breakthrough(higher.id)
	assert_true(higher.favor_owed, "also when it fails")
	assert_almost_eq(game.authority().favors, favors + 5.0, 0.000001)
	_peak(adult.character)
	kin_dice.rolls = [0.99, 0.99]
	game.grant_breakthrough(adult.id)
	assert_false(adult.favor_owed, "only the elders keep count of favors")


func test_an_elder_who_did_not_obey_demands_ten_more_after_breaking_through() -> void:
	_peak(higher.character)
	_stock(50.0, 5)
	assert_ne(game.elder_standing(higher.id), Standing.OBEYS)
	var demand := game.elder_demand(higher.id)
	kin_dice.rolls = [0.0]
	assert_true(game.grant_breakthrough(higher.id).success)
	assert_true(higher.surpassed)
	assert_almost_eq(game.elder_demand(higher.id), demand + 10.0, 0.000001)


func test_an_elder_who_obeyed_demands_nothing_more() -> void:
	_peak(lower.character)
	_stock(50.0, 5)
	lower.talks = 9
	lower.demonstrated = true
	game.state.dealing = 15.0
	assert_eq(game.elder_standing(lower.id), Standing.OBEYS)
	var demand := game.elder_demand(lower.id)
	kin_dice.rolls = [0.0]
	assert_true(game.grant_breakthrough(lower.id).success)
	assert_false(lower.surpassed)
	assert_almost_eq(game.elder_demand(lower.id), demand, 0.000001)


func test_an_elder_who_fails_is_not_above_anybody() -> void:
	_peak(higher.character)
	_stock(50.0, 5)
	var demand := game.elder_demand(higher.id)
	kin_dice.rolls = [0.99]
	game.grant_breakthrough(higher.id)
	assert_false(higher.surpassed)
	assert_almost_eq(game.elder_demand(higher.id), demand, 0.000001)


# --- the wait ------------------------------------------------------------------------------

func test_each_whole_day_of_waiting_weighs_on_the_flame() -> void:
	_peak(adult.character)
	game.tick(DAY - 1.0)
	assert_eq(adult.character.flame, 1.0)
	assert_eq(adult.waiting_days, 0)
	game.tick(1.0)
	assert_almost_eq(adult.character.flame, 0.99, 0.000001)
	assert_eq(adult.waiting_days, 1)
	assert_eq(_causes(adult), [Cause.WAITING] as Array[int])
	game.tick(2.0 * DAY)
	assert_almost_eq(adult.character.flame, 0.97, 0.000001)
	assert_eq(adult.waiting_days, 3)


func test_off_the_peak_the_wait_is_over_and_a_later_one_starts_anew() -> void:
	_peak(adult.character)
	game.tick(2.0 * DAY)
	assert_eq(adult.waiting_days, 2)
	adult.wait_demand = 4.0
	adult.character.stage = 8
	adult.character.qi = 0.0
	game.tick(1.0)
	assert_eq(adult.waiting_days, 0)
	assert_eq(adult.waiting_seconds, 0.0)
	assert_eq(adult.wait_demand, 0.0)


func test_an_injury_at_the_peak_pauses_the_wait_without_ending_it() -> void:
	_peak(adult.character)
	game.tick(DAY)
	assert_eq(adult.waiting_days, 1)
	adult.character.injury_seconds_left = 2.0 * DAY
	game.tick(DAY)
	assert_eq(adult.waiting_days, 1, "an injury does not reset it")


func test_at_the_peak_there_is_no_constancy_and_no_abandonment() -> void:
	_peak(adult.character)
	_peak(other.character)
	other.task = Task.FIELDS
	game.tick(6.0 * DAY)
	for member: FamilyMember in [adult, other]:
		for cause in _causes(member):
			assert_eq(cause, Cause.WAITING)
		assert_eq(member.waiting_days, 6)
		assert_eq(member.working_days, 0)
		assert_almost_eq(member.character.flame, 0.95, 0.000001, "six days, capped at 0.05 in one day")


func test_the_days_of_waiting_follow_the_day_they_happen() -> void:
	_peak(adult.character)
	for day in range(6):
		clock.date = "2026-12-%02d" % (10 + day)
		game.tick(DAY)
	assert_almost_eq(adult.character.flame, 0.94, 0.000001)


func test_an_injured_relative_at_the_peak_does_not_count_the_wait() -> void:
	_peak(adult.character)
	adult.character.injury_seconds_left = 6.0 * HOUR
	game.tick(6.0 * HOUR)
	assert_eq(adult.waiting_seconds, 0.0)
	game.tick(DAY - 1.0)
	assert_eq(adult.waiting_days, 0)
	game.tick(1.0)
	assert_eq(adult.waiting_days, 1)


func test_who_is_not_at_the_peak_waits_for_nothing() -> void:
	adult.character.stage = 9
	adult.character.qi = 100.0
	game.tick(3.0 * DAY)
	assert_eq(adult.waiting_days, 0)
	assert_eq(adult.waiting_seconds, 0.0)
	assert_false(_causes(adult).has(Cause.WAITING))


func test_an_elder_who_does_not_obey_demands_more_for_each_day_up_to_six() -> void:
	_peak(higher.character)
	assert_ne(game.elder_standing(higher.id), Standing.OBEYS)
	var demand := game.elder_demand(higher.id)
	game.tick(DAY)
	assert_almost_eq(game.elder_demand(higher.id), demand + 2.0, 0.000001)
	game.tick(5.0 * DAY)
	assert_eq(higher.waiting_days, 6)
	assert_eq(higher.wait_demand, 6.0)
	# The player kept cultivating meanwhile, which changes the demand in
	# other ways: what the wait adds is seen by taking it away.
	var with_the_wait := game.elder_demand(higher.id)
	higher.wait_demand = 0.0
	assert_almost_eq(with_the_wait - game.elder_demand(higher.id), 6.0, 0.000001)


func test_an_elder_who_obeys_and_a_plain_relative_demand_nothing_for_waiting() -> void:
	_peak(lower.character)
	_peak(adult.character)
	lower.talks = 9
	lower.demonstrated = true
	game.state.dealing = 15.0
	assert_eq(game.elder_standing(lower.id), Standing.OBEYS)
	game.tick(3.0 * DAY)
	assert_eq(lower.waiting_days, 3)
	assert_eq(lower.wait_demand, 0.0)
	assert_eq(adult.wait_demand, 0.0)
	assert_eq(game.elder_demand(adult.id), 0.0)


func test_being_given_the_materials_ends_the_wait() -> void:
	_peak(higher.character)
	_stock(50.0, 5)
	game.tick(2.5 * DAY)
	assert_eq(higher.waiting_days, 2)
	assert_eq(higher.wait_demand, 4.0)
	kin_dice.rolls = [0.99]
	game.grant_breakthrough(higher.id)
	assert_eq(higher.waiting_days, 0)
	assert_eq(higher.waiting_seconds, 0.0)
	assert_eq(higher.wait_demand, 0.0)


func test_one_long_step_and_many_short_ones_count_the_same_wait() -> void:
	var flames: Array[float] = []
	for steps: int in [1, 7, 500]:
		before_each()
		_peak(adult.character)
		_peak(higher.character)
		adult.character.injury_seconds_left = 3.0 * HOUR
		for step in range(steps):
			game.tick(4.0 * DAY / steps)
		assert_eq(adult.waiting_days, 3, "%d steps" % steps)
		assert_eq(higher.waiting_days, 4, "%d steps" % steps)
		assert_almost_eq(adult.waiting_seconds, 21.0 * HOUR, 0.01)
		assert_eq(higher.wait_demand, 6.0)
		flames.append(adult.character.flame * 1000.0 + higher.character.flame)
	assert_almost_eq(flames[0], flames[1], 0.000001)
	assert_almost_eq(flames[0], flames[2], 0.000001)


func test_the_wait_goes_on_while_the_game_is_closed() -> void:
	_peak(adult.character)
	adult.waiting_seconds = DAY - HOUR
	_savable()
	game.save_now()
	clock.pass_seconds(2.0 * HOUR)
	var later := _game(9)
	later.start()
	var again := later.state.member(adult.id)
	assert_eq(again.waiting_days, 1)
	assert_almost_eq(again.waiting_seconds, HOUR, 0.01)
	assert_almost_eq(again.character.flame, 0.99, 0.000001)


# --- the progress report ----------------------------------------------------------------------

func _report_day(member: FamilyMember, flame: float, pace: float = 1.0) -> void:
	game.state.character.stage = 7
	member.character.stage = 9
	member.character.qi = 0.0
	member.character.flame = flame
	member.character.pace = pace
	# The lazy gain nothing from constancy: the flame stays where the test put it.
	member.traits = [Trait.LAZY, Trait.SERENE]
	game.tick(DAY)


func test_the_verdict_changes_at_the_shares_of_the_design() -> void:
	var expected: Dictionary[float, int] = {
		-1.0: Verdict.UNKNOWN,
		0.0: Verdict.MUCH_LESS, 0.8: Verdict.MUCH_LESS,
		0.81: Verdict.LESS, 0.94: Verdict.LESS,
		0.95: Verdict.EXPECTED, 1.0: Verdict.EXPECTED, 1.05: Verdict.EXPECTED,
		1.06: Verdict.MORE, 1.19: Verdict.MORE,
		1.2: Verdict.MUCH_MORE, 2.0: Verdict.MUCH_MORE,
	}
	for share: float in expected:
		assert_eq(family_rules.verdict_of(share), expected[share], "share %s" % str(share))


func test_before_a_whole_day_there_is_nothing_to_say() -> void:
	game.state.character.stage = 7
	adult.character.pace = 1.0
	adult.character.stage = 9
	adult.character.qi = 0.0
	game.tick(DAY - 1.0)
	assert_eq(game.progress_verdict(adult.id), Verdict.UNKNOWN)
	assert_eq(adult.report_share, -1.0)
	game.tick(1.0)
	assert_eq(game.progress_verdict(adult.id), Verdict.EXPECTED)


func test_an_even_flame_and_an_even_pace_advance_what_is_expected() -> void:
	_report_day(adult, 1.0)
	assert_almost_eq(adult.report_share, 1.0, 0.000001)
	assert_eq(game.progress_verdict(adult.id), Verdict.EXPECTED)
	assert_almost_eq(adult.character.qi, 1920.0, 0.001, "a turbid root: 80 qi an hour")


func test_the_report_follows_the_flame() -> void:
	var cases: Dictionary[float, int] = {
		0.7: Verdict.MUCH_LESS, 0.85: Verdict.LESS, 1.03: Verdict.EXPECTED,
		1.06: Verdict.MORE, 1.08: Verdict.MORE,
	}
	for flame: float in cases:
		before_each()
		_report_day(adult, flame)
		assert_almost_eq(adult.report_share, flame, 0.000001)
		assert_eq(game.progress_verdict(adult.id), cases[flame], "flame %s" % str(flame))


func test_the_pace_of_the_stage_blurs_the_report() -> void:
	_report_day(adult, 1.0, 0.85)
	assert_almost_eq(adult.report_share, 0.85, 0.000001)
	assert_eq(game.progress_verdict(adult.id), Verdict.LESS, "a bottleneck reads like a weak flame")


func test_the_situation_is_taken_out_of_the_comparison() -> void:
	game.state.meditation_level = 2
	adult.task = Task.FIELDS
	adult.character.injury_seconds_left = 10.0 * DAY
	_report_day(adult, 1.0)
	assert_almost_eq(adult.report_share, 1.0, 0.000001)
	assert_eq(game.progress_verdict(adult.id), Verdict.EXPECTED)
	assert_lt(adult.character.qi, 1000.0, "working and injured, far less qi than a whole day gives")


func test_a_flame_below_the_floor_counts_as_the_floor() -> void:
	_report_day(adult, 0.5)
	assert_almost_eq(adult.report_share, 0.5, 0.000001)


func test_each_day_replaces_the_one_before() -> void:
	_report_day(adult, 1.25)
	assert_eq(game.progress_verdict(adult.id), Verdict.MUCH_MORE)
	adult.character.qi = 0.0
	adult.character.flame = 0.7
	game.tick(DAY - 1.0)
	assert_eq(game.progress_verdict(adult.id), Verdict.MUCH_MORE, "the day in progress says nothing yet")
	game.tick(1.0)
	assert_eq(game.progress_verdict(adult.id), Verdict.MUCH_LESS)


func test_the_report_is_closed_before_the_seventh_stage() -> void:
	_report_day(adult, 1.25)
	game.state.character.stage = 6
	game.state.progress_peak = 6
	assert_eq(game.progress_verdict(adult.id), Verdict.UNKNOWN)
	assert_almost_eq(adult.report_share, 1.25, 0.000001, "but the day was counted all the same")


func test_nobody_and_the_child_have_no_report() -> void:
	game.state.character.stage = 7
	game.tick(DAY)
	assert_eq(game.progress_verdict(999), Verdict.UNKNOWN)
	assert_eq(game.progress_verdict(child.id), Verdict.UNKNOWN)
	assert_eq(child.report_seconds, 0.0)


func test_time_at_the_peak_is_not_part_of_the_day_of_the_report() -> void:
	game.state.character.stage = 7
	adult.character.pace = 1.0
	adult.character.stage = 9
	adult.character.qi = 2520.0
	game.tick(DAY)
	assert_almost_eq(adult.report_seconds, HOUR, 0.01, "one hour to the peak, and then the wait")
	assert_almost_eq(adult.waiting_seconds, DAY - HOUR, 0.01)
	assert_eq(adult.report_share, -1.0)


func test_one_long_step_and_many_short_ones_give_the_same_report() -> void:
	var shares: Array[float] = []
	for steps: int in [1, 7, 500]:
		before_each()
		game.state.character.stage = 7
		adult.traits = [Trait.LAZY, Trait.SERENE]
		adult.character.stage = 9
		adult.character.qi = 0.0
		adult.character.flame = 0.9
		adult.character.pace = 0.9
		adult.character.injury_seconds_left = 5.0 * HOUR
		for step in range(steps):
			game.tick(1.25 * DAY / steps)
		shares.append(adult.report_share)
		assert_almost_eq(adult.report_share, 0.81, 0.000001, "%d steps" % steps)
		assert_almost_eq(adult.report_seconds, 0.25 * DAY, 0.01, "%d steps" % steps)
	assert_almost_eq(shares[0], shares[1], 0.000000001)
	assert_almost_eq(shares[0], shares[2], 0.000000001)


func test_the_report_counts_while_the_game_is_closed() -> void:
	game.state.character.stage = 7
	adult.traits = [Trait.LAZY, Trait.SERENE]
	adult.character.stage = 9
	adult.character.qi = 0.0
	adult.character.pace = 1.0
	adult.character.flame = 1.25
	adult.report_seconds = DAY - HOUR
	adult.report_qi = 100.0 * 23.0
	adult.report_expected = 80.0 * 23.0
	_savable()
	adult.character.pace = 1.0
	game.save_now()
	clock.pass_seconds(2.0 * HOUR)
	var later := _game(9)
	later.start()
	var again := later.state.member(adult.id)
	assert_almost_eq(again.report_share, 1.25, 0.000001)
	assert_almost_eq(again.report_seconds, HOUR, 0.01)


# --- the save ------------------------------------------------------------------------------------

func test_everything_new_survives_the_save() -> void:
	adult.waiting_seconds = 1234.5
	adult.waiting_days = 2
	higher.wait_demand = 4.0
	higher.surpassed = true
	adult.report_seconds = 600.0
	adult.report_qi = 20.0
	adult.report_expected = 16.0
	adult.report_share = 1.25
	game.state.kin_breakthroughs = 2
	game.state.character.weak_foundation = true
	_savable()
	game.save_now()
	var later := _game(9)
	later.start()
	var again := later.state.member(adult.id)
	assert_eq(again.waiting_seconds, 1234.5)
	assert_eq(again.waiting_days, 2)
	assert_eq(again.report_seconds, 600.0)
	assert_eq(again.report_qi, 20.0)
	assert_eq(again.report_expected, 16.0)
	assert_eq(again.report_share, 1.25)
	assert_eq(later.state.member(higher.id).wait_demand, 4.0)
	assert_true(later.state.member(higher.id).surpassed)
	assert_eq(later.state.kin_breakthroughs, 2)
	assert_true(later.state.character.weak_foundation)
	assert_false(again.character.weak_foundation)


func test_a_version_10_save_has_nobody_waiting_and_no_report() -> void:
	_savable()
	var codec := SaveCodec.new()
	var old: Dictionary = JSON.parse_string(JSON.stringify(codec.encode(game.state)))
	old["version"] = 10
	old.erase("kin_breakthroughs")
	old["character"].erase("weak_foundation")
	for member: Dictionary in old["family"]:
		for key: String in ["waiting_seconds", "waiting_days", "wait_demand", "surpassed", "report_seconds", "report_qi", "report_expected", "report_share"]:
			member.erase(key)
		member["character"].erase("weak_foundation")
	var decoded := codec.decode(old)
	assert_eq(decoded.errors, PackedStringArray())
	assert_eq(decoded.state.kin_breakthroughs, 0)
	assert_false(decoded.state.character.weak_foundation)
	assert_eq(decoded.state.family.size(), game.state.family.size())
	for member in decoded.state.family:
		assert_eq(member.waiting_days, 0)
		assert_eq(member.wait_demand, 0.0)
		assert_false(member.surpassed)
		assert_eq(member.report_share, -1.0)
		assert_false(member.character.weak_foundation)


func test_broken_values_are_rejected() -> void:
	_savable()
	var codec := SaveCodec.new()
	var good: Dictionary = JSON.parse_string(JSON.stringify(codec.encode(game.state)))
	var broken: Dictionary[String, Variant] = {
		"waiting_seconds": DAY + 1.0, "waiting_days": -1, "wait_demand": -2, "surpassed": "yes",
		"report_seconds": -1, "report_qi": "x", "report_expected": -5, "report_share": -3,
	}
	for key: String in broken:
		var data := good.duplicate(true)
		data["family"][0][key] = broken[key]
		var decoded := codec.decode(data)
		assert_false(decoded.is_ok(), key)
		assert_string_contains(decoded.errors[0], key)
	var no_count := good.duplicate(true)
	no_count["kin_breakthroughs"] = 1.5
	assert_string_contains(codec.decode(no_count).errors[0], "'kin_breakthroughs'")
	var no_flag := good.duplicate(true)
	no_flag["character"]["weak_foundation"] = 1
	assert_string_contains(codec.decode(no_flag).errors[0], "'weak_foundation'")
