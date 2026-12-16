extends GutTest
## Variety: the tide of qi in the valley, rolled every day, speeds up or slows
## down everyone's cultivation, and grows stronger as the player advances.

const HOUR := 3600.0
const FOLDER := "user://test_tide/"

var rules: GameRules
var family_rules: FamilyRules
var clock: FixedClock
var store: SaveStore
var game: Game


func before_each() -> void:
	_clear()
	rules = GameRules.load_from_file("res://data/rules.json")
	family_rules = FamilyRules.load_from_file("res://data/family.json")
	clock = FixedClock.new()
	store = SaveStore.new(FOLDER)
	game = _game()


func after_all() -> void:
	_clear()
	DirAccess.remove_absolute(FOLDER)


# --- the rules -------------------------------------------------------------------

func test_the_numbers_are_the_ones_of_the_design() -> void:
	var tide := rules.tide
	assert_eq(rules.errors, PackedStringArray())
	assert_eq(tide.favorable_chance, 0.2)
	assert_eq(tide.adverse_chance, 0.15)
	assert_eq(tide.favorable_first_stage, 0.1)
	assert_eq(tide.favorable_last_stage, 0.3)
	assert_eq(tide.adverse_first_stage, 0.05)
	assert_eq(tide.adverse_last_stage, 0.2)


func test_a_low_roll_is_favorable_a_middle_one_adverse_the_rest_calm() -> void:
	var tide := rules.tide
	assert_almost_eq(tide.roll(FixedDice.new([0.0]), 1), 1.1, 0.000001)
	assert_almost_eq(tide.roll(FixedDice.new([0.19]), 1), 1.1, 0.000001)
	assert_almost_eq(tide.roll(FixedDice.new([0.2]), 1), 0.95, 0.000001)
	assert_almost_eq(tide.roll(FixedDice.new([0.34]), 1), 0.95, 0.000001)
	assert_eq(tide.roll(FixedDice.new([0.35]), 1), 1.0)
	assert_eq(tide.roll(FixedDice.new([0.99]), 1), 1.0)


func test_the_tide_grows_stronger_with_the_stage() -> void:
	var tide := rules.tide
	assert_almost_eq(tide.roll(FixedDice.new([0.0]), 5), 1.2, 0.000001)
	assert_almost_eq(tide.roll(FixedDice.new([0.0]), 9), 1.3, 0.000001)
	assert_almost_eq(tide.roll(FixedDice.new([0.2]), 5), 0.875, 0.000001)
	assert_almost_eq(tide.roll(FixedDice.new([0.2]), 9), 0.8, 0.000001)
	assert_almost_eq(tide.roll(FixedDice.new([0.0]), 30), 1.3, 0.000001, "past the last stage, the strongest")


func test_the_kind_of_tide_is_read_from_its_multiplier() -> void:
	assert_eq(TideRules.kind_of(1.2), TideRules.Kind.FAVORABLE)
	assert_eq(TideRules.kind_of(0.9), TideRules.Kind.ADVERSE)
	assert_eq(TideRules.kind_of(1.0), TideRules.Kind.CALM)


func test_a_tide_the_save_could_not_hold_is_refused() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	data["tide"]["adverse_last_stage"] = 0.995
	assert_string_contains(", ".join(GameRules.from_dict(data).errors), "adverse_last_stage")
	data = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	data["tide"]["favorable_last_stage"] = 10
	assert_string_contains(", ".join(GameRules.from_dict(data).errors), "favorable_last_stage")


func test_broken_tide_numbers_are_reported() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	data["tide"]["adverse_chance"] = 0.9
	assert_string_contains(", ".join(GameRules.from_dict(data).errors), "tide")
	data = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	data["tide"]["adverse_last_stage"] = 1.0
	assert_string_contains(", ".join(GameRules.from_dict(data).errors), "adverse_last_stage")
	data = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	data["tide"].erase("favorable_chance")
	assert_string_contains(", ".join(GameRules.from_dict(data).errors), "favorable_chance")
	data = JSON.parse_string(FileAccess.get_file_as_string("res://data/rules.json"))
	data.erase("tide")
	assert_string_contains(", ".join(GameRules.from_dict(data).errors), "tide")


# --- the game ----------------------------------------------------------------------

func test_without_dice_for_it_the_valley_is_always_calm() -> void:
	game.start()
	game.tick(1.0)
	assert_eq(game.state.tide_multiplier, 1.0)
	assert_eq(game.state.tide_day, clock.date)


func test_the_tide_is_rolled_once_a_day() -> void:
	game.tide_dice = FixedDice.new([0.0, 0.99])
	game.start()
	game.tick(1.0)
	assert_almost_eq(game.state.tide_multiplier, 1.1, 0.000001)
	game.tick(1.0)
	game.tick(HOUR)
	assert_almost_eq(game.state.tide_multiplier, 1.1, 0.000001, "the same day keeps its tide")
	clock.date = "2026-12-06"
	game.tick(1.0)
	assert_eq(game.state.tide_multiplier, 1.0, "a new day, a new roll")
	assert_eq(game.state.tide_day, "2026-12-06")


func test_a_new_tide_is_saved_at_once() -> void:
	game.tide_dice = FixedDice.new([0.99, 0.2])
	game.start()
	game.tick(0.001)
	game.tick(1.0)
	clock.date = "2026-12-06"
	assert_true(game.tick(0.001).saved, "closing the game now must not give a new roll")
	assert_almost_eq(store.load().state.tide_multiplier, 0.95, 0.000001)


func test_the_tide_speeds_up_the_player() -> void:
	game.tide_dice = FixedDice.new([0.0])
	game.start()
	game.tick(0.001)
	assert_almost_eq(game.session.qi_per_hour(), 110.0, 0.0001)
	var before := game.state.character.qi
	game.tick(HOUR / 4.0)
	assert_almost_eq(game.state.character.qi - before, 27.5, 0.001)


func test_the_tide_slows_down_the_relatives_too() -> void:
	game.tide_dice = FixedDice.new([0.2])
	game.start()
	game.tick(0.001)
	var member := _cultivating_relative()
	var with_tide := game.cultivation_multiplier(member)
	game.state.tide_multiplier = 1.0
	assert_almost_eq(with_tide, game.cultivation_multiplier(member) * 0.95, 0.000001)


func test_time_away_counts_at_the_tide_that_was_in_force_and_then_a_new_one_rolls() -> void:
	game.tide_dice = FixedDice.new([0.0])
	game.start()
	game.tick(0.001)
	var qi := game.state.character.qi
	game.save_now()
	clock.pass_seconds(HOUR / 2.0)
	clock.date = "2026-12-06"
	var later := _game()
	later.tide_dice = FixedDice.new([0.2])
	var report := later.start()
	assert_almost_eq(report.summary.qi_gained, 55.0, 0.01, "half an hour at the favorable tide of the day before")
	assert_almost_eq(later.state.character.qi, qi + 55.0, 0.01)
	assert_almost_eq(later.state.tide_multiplier, 0.95, 0.000001, "then the new day rolled its own")


func test_coming_back_from_the_background_also_turns_the_tide() -> void:
	game.tide_dice = FixedDice.new([0.99, 0.0])
	game.start()
	game.tick(0.001)
	assert_eq(game.state.tide_multiplier, 1.0)
	clock.pass_seconds(HOUR)
	clock.date = "2026-12-06"
	var summary := game.resume()
	assert_almost_eq(summary.qi_gained, 100.0, 0.01, "the calm tide of the day before")
	# Rolled at the stage the player stands in once back.
	var along := float(game.state.character.stage - 1) / float(RealmDef.STAGES_PER_REALM - 1)
	assert_gt(game.state.character.stage, 1, "the hour away raised a stage")
	assert_almost_eq(game.state.tide_multiplier, 1.0 + lerpf(rules.tide.favorable_first_stage, rules.tide.favorable_last_stage, along), 0.000001)


func test_the_strength_follows_how_far_the_player_has_come() -> void:
	game.tide_dice = FixedDice.new([0.0])
	game.start()
	game.state.character.stage = 9
	game.state.progress_peak = 9
	game.tick(0.001)
	assert_almost_eq(game.state.tide_multiplier, 1.3, 0.000001)


func test_in_a_new_realm_the_tide_starts_gentle_again() -> void:
	game.tide_dice = FixedDice.new([0.0])
	game.start()
	game.state.character.realm_order = 2
	game.state.character.stage = 1
	game.state.progress_peak = 10
	game.tick(0.001)
	assert_almost_eq(game.state.tide_multiplier, 1.0 + rules.tide.favorable_first_stage, 0.000001)


# --- the save ----------------------------------------------------------------------

func test_the_tide_is_saved() -> void:
	game.tide_dice = FixedDice.new([0.0])
	game.start()
	game.tick(0.001)
	game.save_now()
	var loaded := store.load().state
	assert_almost_eq(loaded.tide_multiplier, 1.1, 0.000001)
	assert_eq(loaded.tide_day, clock.date)


func test_a_version_13_save_starts_with_a_calm_valley() -> void:
	game.start()
	var codec := SaveCodec.new()
	var old: Dictionary = JSON.parse_string(JSON.stringify(codec.encode(game.state)))
	old["version"] = 13
	old.erase("tide_multiplier")
	old.erase("tide_day")
	var decoded := codec.decode(old)
	assert_eq(decoded.errors, PackedStringArray())
	assert_eq(decoded.state.tide_multiplier, 1.0)
	assert_eq(decoded.state.tide_day, "")


func test_a_broken_tide_in_the_save_is_rejected() -> void:
	game.start()
	var codec := SaveCodec.new()
	var data: Dictionary = JSON.parse_string(JSON.stringify(codec.encode(game.state)))
	data["tide_multiplier"] = 0.0
	data["tide_day"] = 5
	var errors := ", ".join(codec.decode(data).errors)
	assert_string_contains(errors, "tide_multiplier")
	assert_string_contains(errors, "tide_day")


# --- helpers -------------------------------------------------------------------------

func _game() -> Game:
	return Game.new(RealmTable.load_from_file("res://data/mortal_plane.json"), rules, family_rules, NameLists.load_from_file("res://data/names.json"), TaskRules.load_from_file("res://data/tasks.json"), BuildingRules.load_from_file("res://data/buildings.json"), FlameRules.load_from_file("res://data/flame.json"), PowerRules.load_from_file("res://data/power.json"), AuthorityRules.load_from_file("res://data/authority.json"), EventRules.load_from_file("res://data/events.json"), ChapterRules.load_from_file("res://data/chapter.json"), store, clock, FixedDice.new(), SeededDice.new(1))


func _cultivating_relative() -> FamilyMember:
	for member in game.state.family:
		if member.cultivates and member.character.realm_order == 1:
			return member
	return null


func _clear() -> void:
	var folder := DirAccess.open(FOLDER)
	if folder == null:
		return
	for file in folder.get_files():
		folder.remove(file)
