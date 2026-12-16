extends GutTest
## The power of the first realm beyond the bare stage (docs 003-Mecanicas,
## 012-sistema-de-poder-completo): the tempered body and the lores, their
## caps, the ceiling of the realm, the half worth of the realm before, the
## injury, who someone is worth, the lock between realms, and how the game
## feeds them (baths, hours of work, the report).

const HOUR := 3600.0
const DAY := 86400.0
const FOLDER := "user://test_power_bonuses/"
const Task := FamilyMember.Task
const Role := FamilyMember.Role
const STILL := 0.000000001

var power: PowerRules


func before_each() -> void:
	power = PowerRules.load_from_file("res://data/power.json")


func after_all() -> void:
	if DirAccess.dir_exists_absolute(FOLDER):
		TestFolders.clear(FOLDER)
		DirAccess.remove_absolute(FOLDER)


func _someone(realm: int, stage: int) -> Character:
	var who := Character.new()
	who.realm_order = realm
	who.stage = stage
	return who


# --- the numbers of the design --------------------------------------------------

func test_the_numbers_are_the_ones_of_the_design() -> void:
	assert_eq(power.errors, PackedStringArray())
	assert_eq(power.bonus_ceiling, [0.2, 0.5] as Array[float])
	assert_eq(power.realm_lock, [0.15, 0.05, 0.0] as Array[float])
	assert_eq(power.earlier_realm_worth, 0.5)
	assert_eq(power.body_grades, [7, 4] as Array[int])
	assert_eq(power.body_share_per_grade, 0.02)
	assert_eq(power.lore_hours, [8.0, 16.0, 32.0, 64.0, 128.0] as Array[float])
	assert_eq(power.lore_cap, 0.06)
	assert_eq(power.lores_of("mountains"), ["herbs", "beasts"] as Array[String])
	assert_eq(power.lores_of("vein"), ["veins"] as Array[String])
	assert_eq(power.lores_of("teach"), [] as Array[String], "teaching teaches no lore")


func test_with_no_bonus_the_power_is_the_one_of_before() -> void:
	for stage in range(1, 10):
		assert_eq(power.power_of(_someone(1, stage)), power.base_power(1, stage))
	assert_eq(power.power_of(_someone(2, 2)), 130, "the great-uncle is still worth 130")


func test_broken_numbers_are_reported() -> void:
	var bad := PowerRules.from_dict({
		"first_stage_marks": 10, "stage_growth": 1.25, "realm_growth": 10, "injured_multiplier": 0.7,
		"bonus_ceiling": [], "earlier_realm_worth": 2, "realm_lock": [0.05, 0.15], "chance_per_percent": 0.0125,
		"body": {"share_per_grade": 0.02, "grades": [9], "points": [1, 2], "points_growth": 2, "bath_points": 1, "mountain_hours_per_point": 6},
		"lore": {"kinds": {"herbs": ["fishing"]}, "hours": [8, 4], "levels_per_share": 2, "share": 0.01, "cap": 0.06},
	})
	var all := "\n".join(bad.errors)
	assert_string_contains(all, "'bonus_ceiling'")
	assert_string_contains(all, "'earlier_realm_worth'")
	assert_string_contains(all, "'realm_lock'")
	assert_string_contains(all, "'points' must list as many grades")
	assert_string_contains(all, "'herbs' must list tasks the game knows")
	assert_string_contains(all, "power.lore: 'hours'")
	assert_false(PowerRules.from_dict({}).is_valid())


# --- the body -------------------------------------------------------------------

func test_the_grades_of_the_body_ask_their_points() -> void:
	assert_eq(power.body_grade_of(0.0, 1), 0)
	assert_eq(power.body_grade_of(0.99, 1), 0)
	assert_eq(power.body_grade_of(1.0, 1), 1)
	assert_eq(power.body_grade_of(5.9, 1), 2)
	assert_eq(power.body_grade_of(28.0, 1), 7)
	assert_eq(power.body_grade_of(1000.0, 1), 7, "the first realm has seven grades, Cuero I to VII")
	assert_eq(power.body_grade_of(1.0, 2), 0, "the second realm asks twice as much")
	assert_eq(power.body_grade_of(2.0, 2), 1)
	assert_eq(power.body_grade_of(1000.0, 2), 4, "and has four grades")


func test_each_grade_adds_two_percent_up_to_fourteen() -> void:
	var who := _someone(1, 4)
	power.add_temper(who, 10.0)
	var report := power.report(who)
	assert_eq(report.body_grade, 4)
	assert_almost_eq(report.body_share, 0.08, 0.000001)
	assert_almost_eq(report.body_next_points, 15.0, 0.000001)
	assert_eq(report.power, roundi(20 * 1.08))
	power.add_temper(who, 100.0)
	assert_almost_eq(power.report(who).body_share, 0.14, 0.000001)
	assert_eq(power.report(who).body_next_points, 0.0, "nothing more to temper in this realm")


func test_in_the_next_realm_the_old_body_counts_for_half() -> void:
	var who := _someone(1, 9)
	power.add_temper(who, 28.0)
	who.realm_order = 2
	who.stage = 1
	var faded := power.report(who)
	assert_true(faded.body_faded)
	assert_eq(faded.body_realm, 1)
	assert_almost_eq(faded.body_share, 0.07, 0.000001, "Cuero VII is worth 7 % in the second realm")
	power.add_temper(who, 2.0)
	assert_almost_eq(power.report(who).body_share, 0.07, 0.000001, "Hierro I (2 %) is still worth less")
	power.add_temper(who, 18.0)
	var new_body := power.report(who)
	assert_false(new_body.body_faded)
	assert_eq(new_body.body_grade, 4)
	assert_almost_eq(new_body.body_share, 0.08, 0.000001)
	who.realm_order = 3
	assert_almost_eq(power.report(who).body_share, 0.04, 0.000001, "two realms back, Cuero is worth nothing")


# --- the lores ------------------------------------------------------------------

func test_the_levels_of_a_lore_ask_their_hours_one_after_another() -> void:
	assert_eq(power.lore_level_of(0.0), 0)
	assert_eq(power.lore_level_of(7.9), 0)
	assert_eq(power.lore_level_of(8.0), 1)
	assert_eq(power.lore_level_of(24.0), 2)
	assert_eq(power.lore_level_of(247.0), 4)
	assert_eq(power.lore_level_of(248.0), 5)
	assert_eq(power.lore_level_of(10000.0), 5)
	assert_eq(power.lore_hours_for(3), 56.0)


func test_every_two_levels_add_one_percent_up_to_six() -> void:
	var who := _someone(1, 3)
	power.add_lore(who, "fields", 24.0)
	assert_eq(power.report(who).lore_total, 2)
	assert_almost_eq(power.report(who).lore_share, 0.01, 0.000001)
	power.add_lore(who, "mountains", 8.0)
	var report := power.report(who)
	assert_eq(report.lore_levels["herbs"], 2, "32 hours: still level 2")
	assert_eq(report.lore_levels["beasts"], 1)
	assert_almost_eq(report.lore_share, 0.01, 0.000001, "three levels make one share")
	for task in ["fields", "guard", "vein"]:
		power.add_lore(who, task, 1000.0)
	assert_eq(power.report(who).lore_total, 15)
	assert_almost_eq(power.report(who).lore_share, 0.06, 0.000001)


# --- the whole ------------------------------------------------------------------

# The example of the design (4.5 and 7.2): stage 4 at the most is 24 marks,
# worth a bare stage 5.
func test_at_the_most_a_fourth_stage_is_worth_a_bare_fifth() -> void:
	var who := _someone(1, 4)
	power.add_temper(who, 28.0)
	power.add_lore(who, "fields", 56.0)
	power.add_lore(who, "guard", 56.0)
	power.add_lore(who, "vein", 56.0)
	power.add_lore(who, "mountains", 1000.0)
	var report := power.report(who)
	assert_almost_eq(report.bonus_before_ceiling, 0.20, 0.000001)
	assert_true(report.at_ceiling)
	assert_eq(report.power, 24)
	assert_eq(report.worth_progress, 5)


func test_the_ceiling_of_the_realm_holds_the_sum() -> void:
	var tweaked := PowerRules.load_from_file("res://data/power.json")
	tweaked.bonus_ceiling = [0.1] as Array[float]
	var who := _someone(1, 4)
	tweaked.add_temper(who, 28.0)
	var report := tweaked.report(who)
	assert_almost_eq(report.bonus_before_ceiling, 0.14, 0.000001)
	assert_almost_eq(report.bonus, 0.10, 0.000001)
	assert_true(report.at_ceiling)
	assert_eq(report.power, 22)


func test_an_injury_lowers_the_whole_after_the_bonuses() -> void:
	var who := _someone(1, 4)
	power.add_temper(who, 28.0)
	who.injury_seconds_left = HOUR
	var report := power.report(who)
	assert_true(report.injured)
	assert_eq(report.power, roundi(20 * 1.14 * 0.7))
	assert_eq(report.worth_progress, 3, "16 marks: worth a bare third stage")


func test_worth_looks_down_and_up_the_path() -> void:
	assert_eq(power.worth_of(10, 1), 1)
	assert_eq(power.worth_of(9, 1), 1, "never below the first point")
	assert_eq(power.worth_of(60, 1), 9)
	assert_eq(power.worth_of(100, 9), 10, "the first stage of the second realm")
	assert_eq(power.worth_of(15, 9), 2)


# --- the contest and the lock of the realm --------------------------------------

func test_within_a_realm_power_and_luck_decide() -> void:
	var prepared := _someone(1, 4)
	power.add_temper(prepared, 28.0)
	for task in ["fields", "guard", "vein", "mountains"]:
		power.add_lore(prepared, task, 1000.0)
	assert_almost_eq(power.contest_chance(prepared, _someone(1, 5)), 0.5, 0.000001, "even with a bare fifth stage")
	assert_almost_eq(power.contest_chance(prepared, _someone(1, 6)), 0.5 + 0.0125 * (24.0 - 31.0) / 31.0 * 100.0, 0.000001, "22 % against a bare sixth")
	assert_eq(power.contest_chance(prepared, _someone(1, 8)), 0.0, "never against the eighth")


func test_the_lock_holds_between_realms_whatever_the_bonuses() -> void:
	var ninth := _someone(1, 9)
	power.add_temper(ninth, 28.0)
	for task in ["fields", "guard", "vein", "mountains"]:
		power.add_lore(ninth, task, 1000.0)
	var first_of_next := _someone(2, 1)
	first_of_next.injury_seconds_left = HOUR
	assert_eq(power.power_of(ninth), 72)
	assert_eq(power.power_of(first_of_next), 70, "injured, the second realm is worth less than the prepared ninth")
	assert_almost_eq(power.contest_chance(ninth, first_of_next), 0.15, 0.000001, "one stage apart: at most 15 %")
	assert_almost_eq(power.contest_chance(first_of_next, ninth), 0.85, 0.000001, "and the one above at least 85 %")
	var second_of_next := _someone(2, 2)
	second_of_next.injury_seconds_left = HOUR
	assert_true(power.contest_chance(ninth, second_of_next) <= 0.05, "two stages apart: at most 5 %")
	assert_eq(power.contest_chance(ninth, _someone(2, 3)), 0.0, "three apart: never")
	assert_eq(power.locked_chance(0.4, _someone(1, 2), _someone(1, 9)), 0.4, "within a realm the lock does nothing")


# --- what the game feeds --------------------------------------------------------

func _game() -> Game:
	if DirAccess.dir_exists_absolute(FOLDER):
		TestFolders.clear(FOLDER)
	var table := RealmTable.load_from_file("res://data/mortal_plane.json")
	var rules := GameRules.load_from_file("res://data/rules.json")
	var game := Game.new(table, rules, FamilyRules.load_from_file("res://data/family.json"), NameLists.load_from_file("res://data/names.json"), TaskRules.load_from_file("res://data/tasks.json"), BuildingRules.load_from_file("res://data/buildings.json"), FlameRules.load_from_file("res://data/flame.json"), power, AuthorityRules.load_from_file("res://data/authority.json"), EventRules.load_from_file("res://data/events.json"), ChapterRules.load_from_file("res://data/chapter.json"), SaveStore.new(FOLDER), FixedClock.new(), FixedDice.new(), SeededDice.new(4))
	game.start()
	game.state.event_seconds_left = 100000.0 * HOUR
	for member in game.state.family:
		member.character.pace = STILL
		member.character.flame = 1.0
		member.task = Task.CULTIVATE
	game.state.character.pace = STILL
	return game


func _reach(game: Game, stage: int) -> void:
	game.state.character.stage = stage
	game.state.character.qi = 0.0
	game.tick(0.001)


# A save only takes paces a game can roll: the still ones are put back.
func _savable(game: Game) -> void:
	game.state.character.pace = 1.0
	for member in game.state.family:
		member.character.pace = 1.0


func _worker(game: Game) -> FamilyMember:
	for member in game.state.family:
		if member.role == Role.ADULT and member.cultivates:
			return member
	return null


func test_an_hour_of_work_teaches_the_lores_of_the_task() -> void:
	var game := _game()
	_reach(game, 3)
	var worker := _worker(game)
	assert_eq(game.assign_task(worker.id, Task.MOUNTAINS), TaskRules.Refusal.NONE)
	game.tick(HOUR + 1.0)
	assert_almost_eq(worker.character.lore_hours.get("herbs", 0.0), 1.0, 0.000001)
	assert_almost_eq(worker.character.lore_hours.get("beasts", 0.0), 1.0, 0.000001)
	assert_false(worker.character.temper.has("1"), "before the baths the mountains temper nothing")


func test_once_the_baths_open_the_mountains_temper_the_body() -> void:
	var game := _game()
	_reach(game, 6)
	var worker := _worker(game)
	assert_eq(game.assign_task(worker.id, Task.MOUNTAINS), TaskRules.Refusal.NONE)
	game.tick(6.0 * HOUR + 1.0)
	assert_almost_eq(worker.character.temper.get("1", 0.0), 1.0, 0.000001, "six hours, one point")
	assert_eq(game.power_report(worker.id).body_grade, 1)


func test_a_bath_tempers_whoever_takes_it() -> void:
	var game := _game()
	_reach(game, 6)
	game.state.herbs = 100.0
	assert_eq(game.take_bath(), TaskRules.Refusal.NONE)
	assert_almost_eq(game.state.character.temper["1"], 1.0, 0.000001)
	assert_eq(game.power_report(Game.PLAYER).body_grade, 1)
	assert_eq(game.power_of(Game.PLAYER), roundi(31 * 1.02))
	var worker := _worker(game)
	assert_eq(game.bathe(worker.id), TaskRules.Refusal.NONE)
	assert_almost_eq(worker.character.temper["1"], 1.0, 0.000001)
	game.state.bath_seconds_left = 0.0
	assert_eq(game.take_bath(), TaskRules.Refusal.NONE)
	assert_almost_eq(game.state.character.temper["1"], 2.0, 0.000001)


func test_a_refused_bath_tempers_nobody() -> void:
	var game := _game()
	_reach(game, 6)
	game.state.herbs = 0.0
	assert_ne(game.take_bath(), TaskRules.Refusal.NONE)
	assert_false(game.state.character.temper.has("1"))


func test_the_report_says_how_much_the_power_rose_and_why() -> void:
	var game := _game()
	_reach(game, 7)
	var worker := _worker(game)
	game.tick(DAY + 1.0)
	assert_eq(game.power_change(worker.id), {}, "one day closed: nothing to compare yet")
	assert_false(worker.report_mark.is_empty())
	var day_before := int(worker.report_mark["power"])
	power.add_temper(worker.character, 1.0)
	worker.character.stage += 1
	game.tick(DAY + 1.0)
	var change := game.power_change(worker.id)
	assert_eq(int(change["from"]), day_before)
	assert_eq(int(change["to"]), game.power_of(worker.id))
	assert_true(int(change["to"]) > int(change["from"]))
	assert_eq(change["why"], ["stage", "body"])


func test_the_report_keeps_quiet_before_its_stage() -> void:
	var game := _game()
	_reach(game, 6)
	var worker := _worker(game)
	worker.report_change = {"from": 1, "to": 2, "why": []}
	assert_eq(game.power_change(worker.id), {})


func test_the_body_and_the_lores_are_saved() -> void:
	var game := _game()
	_reach(game, 6)
	var worker := _worker(game)
	power.add_temper(worker.character, 3.5)
	power.add_lore(worker.character, "vein", 9.0)
	power.add_temper(game.state.character, 2.0)
	worker.report_mark = {"power": 31, "progress": 6, "body": 2, "lore": 1, "injured": false}
	worker.report_change = {"from": 24, "to": 31, "why": ["stage"]}
	_savable(game)
	var codec := SaveCodec.new()
	var decoded := codec.decode(JSON.parse_string(JSON.stringify(codec.encode(game.state))))
	assert_eq(decoded.errors, PackedStringArray())
	var again := decoded.state.member(worker.id)
	assert_almost_eq(again.character.temper["1"], 3.5, 0.000001)
	assert_almost_eq(again.character.lore_hours["veins"], 9.0, 0.000001)
	assert_almost_eq(decoded.state.character.temper["1"], 2.0, 0.000001)
	assert_eq(int(again.report_change["to"]), 31)
	assert_eq(power.report(again.character).body_grade, power.report(worker.character).body_grade)


func test_a_broken_body_in_a_save_is_reported() -> void:
	var game := _game()
	var codec := SaveCodec.new()
	var data := JSON.parse_string(JSON.stringify(codec.encode(game.state))) as Dictionary
	data["character"]["temper"] = {"zero": 1.0}
	data["character"]["lore_hours"] = {"herbs": -1.0}
	var all := "\n".join(codec.decode(data).errors)
	assert_string_contains(all, "'zero' is not a realm")
	assert_string_contains(all, "lore_hours.herbs")


func test_an_older_save_gets_an_untempered_body() -> void:
	var game := _game()
	_savable(game)
	var codec := SaveCodec.new()
	var data := JSON.parse_string(JSON.stringify(codec.encode(game.state))) as Dictionary
	data["version"] = 18
	data["character"].erase("temper")
	data["character"].erase("lore_hours")
	for member: Dictionary in data["family"]:
		member.erase("report_mark")
		member.erase("report_change")
		member["character"].erase("temper")
		member["character"].erase("lore_hours")
	var decoded := codec.decode(data)
	assert_eq(decoded.errors, PackedStringArray())
	assert_eq(decoded.state.character.temper, {} as Dictionary[String, float])
	assert_eq(decoded.state.family[0].report_mark, {})


# --- the sheet of power ---------------------------------------------------------

func _names(rows: Array) -> String:
	var out := PackedStringArray()
	for row: Dictionary in rows:
		out.append(String(row["name"]))
	return " | ".join(out)


func test_the_sheet_shows_each_line_once_it_counts() -> void:
	var game := _game()
	var table := RealmTable.load_from_file("res://data/mortal_plane.json")
	var worker := _worker(game)
	var first := _names(PowerRows.rows(game, table, worker.id, game.power_report(worker.id)))
	assert_eq(first, "Base: Temple del Cuerpo, etapa %d" % worker.character.stage, "at the start, only the base")
	_reach(game, 3)
	var tasks := _names(PowerRows.rows(game, table, worker.id, game.power_report(worker.id)))
	assert_string_contains(tasks, "Saberes: 0 niveles")
	assert_string_contains(tasks, "Techo del reino")
	assert_false(tasks.contains("Cuerpo:"))
	_reach(game, 6)
	var player := _names(PowerRows.rows(game, table, Game.PLAYER, game.power_report(Game.PLAYER)))
	assert_string_contains(player, "Cuerpo: Sin templar")
	assert_false(player.contains("Saberes"), "the player does not work: no lores")
	assert_string_contains(player, "Equivale a")


func test_the_names_of_the_grades() -> void:
	assert_eq(PowerRows.body_name(0, 1), "Sin templar")
	assert_eq(PowerRows.body_name(7, 1), "Cuero VII")
	assert_eq(PowerRows.body_name(4, 2), "Hierro IV")
	assert_eq(PowerRows.lore_level_name(5), "Sabio")
	assert_eq(PowerRows.lore_level_name(9), "Sabio")
