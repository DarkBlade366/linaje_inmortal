extends GutTest
## Realms 2 to 5 of the Mortal plane: their table, cultivating and breaking
## through in them, the end of the table and the power of every stage.

const HOUR := 3600.0
const FOLDER := "user://prueba_later_realms/"
const SUCCESS := 0.0
const FAILURE := 0.99
const REALM_NAMES: Array[String] = ["Temple del Cuerpo", "Condensación de Qi", "Establecimiento de Fundación", "Núcleo Dorado", "Alma Naciente"]

var table: RealmTable
var rules: GameRules
var cultivation: Cultivation
var power: PowerRules
var raw: Dictionary


func before_each() -> void:
	# Every game starts new: none may load what an earlier test saved.
	if DirAccess.dir_exists_absolute(FOLDER):
		TestFolders.clear(FOLDER)
	table = RealmTable.load_from_file("res://data/mortal_plane.json")
	rules = GameRules.load_from_file("res://data/rules.json")
	cultivation = Cultivation.new(table, rules)
	power = PowerRules.load_from_file("res://data/power.json")
	raw = JSON.parse_string(FileAccess.get_file_as_string("res://data/mortal_plane.json"))


func after_all() -> void:
	if DirAccess.dir_exists_absolute(FOLDER):
		TestFolders.clear(FOLDER)
		DirAccess.remove_absolute(FOLDER)


# A character standing at that stage of that realm with that much qi.
func _at(realm: int, stage: int, qi: float = 0.0) -> Character:
	var character := Character.new()
	character.realm_order = realm
	character.stage = stage
	character.qi = qi
	return character


func _cost(realm: int, stage: int) -> int:
	return table.realm(realm).stage(stage).qi_cost


func _game(seed_number: int = 1, dice: Dice = null) -> Game:
	return Game.new(table, rules, FamilyRules.load_from_file("res://data/family.json"),
		NameLists.load_from_file("res://data/names.json"), TaskRules.load_from_file("res://data/tasks.json"),
		BuildingRules.load_from_file("res://data/buildings.json"), FlameRules.load_from_file("res://data/flame.json"),
		power, AuthorityRules.load_from_file("res://data/authority.json"),
		EventRules.load_from_file("res://data/events.json"), ChapterRules.load_from_file("res://data/chapter.json"),
		SaveStore.new(FOLDER), FixedClock.new(), dice if dice != null else FixedDice.new(), SeededDice.new(seed_number))


# --- the table ------------------------------------------------------------------

func test_the_plane_has_its_five_realms_all_with_content() -> void:
	assert_true(table.is_valid(), "errors: %s" % ", ".join(table.errors))
	assert_eq(table.realms.size(), 5)
	for order in range(1, 6):
		var realm := table.realm(order)
		assert_eq(realm.name, REALM_NAMES[order - 1])
		assert_true(realm.has_content(), "%s has its nine stages" % realm.name)
		assert_eq(realm.stages.size(), RealmDef.STAGES_PER_REALM)
		assert_false(realm.meaning.is_empty())
	assert_null(table.realm(6), "nothing above the fifth realm in this plane")


func test_the_stages_carry_the_names_of_the_design_documents() -> void:
	var expected := {
		2: ["Primer hilo", "Corriente", "Remanso", "Afinidad", "Circulación menor", "Qi exterior", "Circulación mayor", "Mar de qi", "Qi líquido"],
		3: ["Asentamiento", "Cimiento", "Vuelo", "Sentido espiritual", "Pilares", "Resonancia", "Presión", "Sello", "Fundación completa"],
		4: ["Semilla", "Núcleo opaco", "Núcleo claro", "Fuego del núcleo", "Núcleo templado", "Vetas", "Núcleo radiante", "Núcleo dorado", "Núcleo perfecto"],
		5: ["Embrión", "Alma infante", "Alma despierta", "Alma errante", "Alma firme", "Alma en vela", "Alma radiante", "Alma completa", "Umbral"],
	}
	for order: int in expected:
		var names: Array[String] = []
		for stage_def in table.realm(order).stages:
			names.append(stage_def.name)
			assert_false(stage_def.tempers.is_empty(), "%s: what it means" % stage_def.name)
			assert_false(stage_def.unlocks.is_empty(), "%s: what it opens" % stage_def.name)
		assert_eq(names, expected[order] as Array[String], "realm %d" % order)
	assert_eq(table.realm(2).stage(9).unlocks, "Ruptura hacia Establecimiento de Fundación.")
	assert_eq(table.realm(4).stage(9).unlocks, "Tribulación hacia Alma Naciente.")
	assert_eq(table.realm(5).stage(9).unlocks, "La Puerta: ascensión al Plano Espiritual.")


func test_every_cost_follows_the_formula_of_its_realm() -> void:
	for realm_data: Dictionary in raw.realms:
		var realm := table.realm(int(realm_data.order))
		for number in range(1, 10):
			var expected := ClosedNumbers.round_closed(float(realm_data.base_qi_cost) * pow(float(realm_data.qi_cost_growth), number - 1))
			assert_eq(realm.stage(number).qi_cost, expected, "%s, stage %d" % [realm.name, number])
			assert_true(ClosedNumbers.is_closed(realm.stage(number).qi_cost), "a closed number")


func test_qi_condensation_costs_the_numbers_of_the_tuning_document() -> void:
	var costs: Array[int] = []
	for stage_def in table.realm(2).stages:
		costs.append(stage_def.qi_cost)
	assert_eq(costs, [1400, 1700, 2000, 2400, 2900, 3500, 4200, 5000, 6000] as Array[int], "005-Ajuste/002")
	assert_eq(table.realm(2).total_qi_cost(), 29100)


func test_costs_grow_stage_after_stage_and_realm_after_realm() -> void:
	var previous_total := 0
	var previous_first := 0
	for realm in table.realms:
		for number in range(2, 10):
			assert_gt(realm.stage(number).qi_cost, realm.stage(number - 1).qi_cost, "%s, stage %d" % [realm.name, number])
		assert_gt(realm.total_qi_cost(), previous_total, "%s asks for more qi than the realm below" % realm.name)
		assert_gt(realm.stage(1).qi_cost, previous_first, "%s starts above the first stage of the realm below" % realm.name)
		previous_total = realm.total_qi_cost()
		previous_first = realm.stage(1).qi_cost


func test_each_breakthrough_asks_for_more_than_the_one_before() -> void:
	for order in range(2, 5):
		var realm := table.realm(order)
		var below := table.realm(order - 1)
		assert_gt(realm.breakthrough_stones, below.breakthrough_stones, "stones out of %s" % realm.name)
		assert_gt(realm.breakthrough_roots, below.breakthrough_roots, "roots out of %s" % realm.name)
		assert_gte(realm.roots_lost_on_failure, below.roots_lost_on_failure)
		assert_lte(realm.roots_lost_on_failure, realm.breakthrough_roots)
		assert_gt(realm.roots_lost_on_failure, 0, "a failure always costs something")


func test_the_last_realm_has_no_breakthrough_of_its_own() -> void:
	var last := table.realm(5)
	assert_eq(last.breakthrough_stones, 0.0, "the Gate to the Spiritual plane is not a breakthrough of this table")
	assert_eq(last.breakthrough_roots, 0)


func test_only_the_realms_still_to_build_say_their_openings_are_planned() -> void:
	assert_false(table.realm(1).unlocks_planned, "the first realm is in the game")
	for order in range(2, 6):
		assert_true(table.realm(order).unlocks_planned, "realm %d" % order)


func test_a_wrong_planned_flag_is_reported() -> void:
	raw.realms[1].unlocks_planned = "yes"
	var bad := RealmTable.from_dict(raw)
	assert_false(bad.is_valid())
	assert_string_contains(" ".join(bad.errors), "'unlocks_planned'")


func test_the_words_of_a_stage_say_whether_it_opens_or_will_open() -> void:
	assert_eq(Words.stage_unlocks(table.realm(1).stage(4), table.realm(1)), "Se abre: Construir y mejorar edificios.")
	assert_eq(Words.stage_unlocks(table.realm(3).stage(3), table.realm(3)), "Más adelante abrirá: Viaje rápido por toda la provincia. Todavía no está en el juego.")
	assert_eq(Words.stage_unlocks(table.realm(1).stage(1), null), "Se abre: Cultivar, el cultivo guiado y ver a la familia.")


# --- cultivating in the higher realms --------------------------------------------

func test_someone_in_qi_condensation_gathers_qi_and_rises() -> void:
	var character := _at(2, 2)
	assert_eq(cultivation.stage_cost(character), _cost(2, 2))
	var hours := float(_cost(2, 2)) / rules.base_qi_per_hour
	var result := cultivation.advance(character, (hours + 1.0) * HOUR)
	assert_eq(character.stage, 3)
	assert_eq(result.stages_gained, 1)
	assert_almost_eq(character.qi, rules.base_qi_per_hour, 0.001, "the hour beyond carries into stage 3")
	assert_almost_eq(character.realm_qi_total, result.qi_gained, 0.001)


func test_a_long_absence_climbs_several_stages_of_a_higher_realm_and_stops_at_its_peak() -> void:
	var character := _at(4, 1)
	cultivation.advance(character, 100000.0 * HOUR)
	assert_eq(character.realm_order, 4, "never past a realm on its own")
	assert_eq(character.stage, 9)
	assert_eq(character.qi, float(_cost(4, 9)))
	assert_true(cultivation.is_at_realm_peak(character))
	assert_eq(cultivation.seconds_to_finish_stage(character), INF)


func test_the_great_uncle_of_a_new_family_now_advances() -> void:
	var game := _game(7)
	game.start()
	var great: FamilyMember = null
	for member in game.state.family:
		if member.role == FamilyMember.Role.GREAT_UNCLE:
			great = member
	assert_not_null(great)
	assert_eq(great.character.realm_order, 2)
	var cost := cultivation.stage_cost(great.character)
	assert_eq(cost, _cost(2, 2), "his stage has a cost: the sheet shows x / y de qi")
	assert_lt(great.character.qi, float(cost))
	assert_gt(great.character.realm_qi_total, float(_cost(2, 1)), "the qi of his first stage counts for his foundation")
	var qi_before := great.character.qi
	var stage_before := great.character.stage
	game.tick(HOUR)
	assert_true(great.character.qi > qi_before or great.character.stage > stage_before, "an hour moves him forward")


func test_a_relative_in_qi_condensation_climbs_with_time() -> void:
	var family_rules := FamilyRules.load_from_file("res://data/family.json")
	var rolls: Array[float] = []
	for _i in range(40):
		rolls.append(0.5)
	var family := FamilyCultivation.new(cultivation, family_rules, TaskRules.load_from_file("res://data/tasks.json"), Injuries.new(table, rules), FixedDice.new(rolls))
	var member := FamilyMember.new()
	member.id = 1
	member.character = _at(2, 2)
	var result := family.advance(member, 200.0 * HOUR)
	assert_gt(result.qi_gained, 0.0)
	assert_gt(member.character.stage, 2)
	assert_eq(member.character.realm_order, 2)


# --- breakthroughs ----------------------------------------------------------------

func test_a_breakthrough_from_the_first_realm_enters_qi_condensation_with_content() -> void:
	var character := _at(1, 9, _cost(1, 9))
	var result := Breakthrough.new(table, rules, FixedDice.new([SUCCESS])).attempt(character)
	assert_true(result.success)
	assert_eq(character.realm_order, 2)
	assert_eq(character.stage, 1)
	assert_eq(character.qi, 0.0)
	assert_eq(cultivation.stage_cost(character), _cost(2, 1), "the new realm can be cultivated at once")
	cultivation.advance(character, HOUR)
	assert_gt(character.qi, 0.0)


func test_a_breakthrough_from_the_golden_core_enters_the_nascent_soul() -> void:
	var character := _at(4, 9, _cost(4, 9))
	character.realm_qi_total = 1000.0
	character.realm_qi_solid = 500.0
	character.injury_streak = 2
	var result := Breakthrough.new(table, rules, FixedDice.new([SUCCESS])).attempt(character)
	assert_true(result.success)
	assert_eq(character.realm_order, 5)
	assert_eq(character.stage, 1)
	assert_eq(character.realm_qi_total, 0.0, "each realm has its own foundation")
	assert_eq(character.injury_streak, 0)
	assert_eq(table.realm(5).stage(1).name, "Embrión")


func test_a_failed_breakthrough_in_a_higher_realm_injures_and_keeps_the_qi() -> void:
	var character := _at(3, 9, _cost(3, 9))
	var result := Breakthrough.new(table, rules, FixedDice.new([FAILURE, 0.5, 0.5])).attempt(character)
	assert_true(result.was_attempted())
	assert_false(result.success)
	assert_eq(character.realm_order, 3)
	assert_eq(character.qi, float(_cost(3, 9)))
	assert_true(character.is_injured())


func test_the_game_charges_what_the_realm_being_left_asks() -> void:
	var game := _game()
	game.start()
	for order in range(1, 5):
		game.state.character.realm_order = order
		assert_eq(game.breakthrough_cost_stones(), table.realm(order).breakthrough_stones, "realm %d" % order)
		assert_eq(game.breakthrough_cost_roots(), table.realm(order).breakthrough_roots)
		assert_eq(game.breakthrough_roots_lost(), table.realm(order).roots_lost_on_failure)
		assert_true(game.has_next_realm())


func test_the_player_pays_the_second_realm_price_for_the_second_breakthrough() -> void:
	# A success; the next rolls only matter if the root may be forged.
	var game := _game(1, FixedDice.new([SUCCESS, FAILURE, FAILURE, FAILURE]))
	game.start()
	var character := game.state.character
	character.realm_order = 2
	character.stage = 9
	character.qi = _cost(2, 9)
	game.state.stones = 1000.0
	game.state.roots = 20
	var stones := game.state.stones
	var roots := game.state.roots
	var result := game.attempt_breakthrough(0)
	assert_true(result.was_attempted())
	assert_eq(result.stones_spent, table.realm(2).breakthrough_stones)
	assert_eq(game.state.stones, stones - table.realm(2).breakthrough_stones)
	assert_true(result.success)
	assert_eq(game.state.roots, roots - table.realm(2).breakthrough_roots)
	assert_eq(game.state.character.realm_order, 3)
	assert_eq(game.stage_cost(), table.realm(3).stage(1).qi_cost)


# --- the end of the table ---------------------------------------------------------

func test_the_last_stage_of_the_plane_stops_at_its_cost() -> void:
	var character := _at(5, 9, _cost(5, 9) - 10.0)
	var result := cultivation.advance(character, 10.0 * HOUR)
	assert_eq(character.stage, 9)
	assert_eq(character.realm_order, 5)
	assert_eq(character.qi, float(_cost(5, 9)), "qi never piles up past the last stage")
	assert_almost_eq(result.qi_gained, 10.0, 0.001)
	assert_true(cultivation.is_at_realm_peak(character))
	assert_false(cultivation.has_next_realm(character))
	var again := cultivation.advance(character, 10.0 * HOUR)
	assert_eq(again.qi_gained, 0.0)


func test_at_the_end_of_the_plane_there_is_no_breakthrough() -> void:
	var character := _at(5, 9, _cost(5, 9))
	var result := Breakthrough.new(table, rules, FixedDice.new()).attempt(character)
	assert_eq(result.refusal, BreakthroughResult.Refusal.NO_NEXT_REALM)
	assert_false(result.was_attempted())
	assert_eq(character.realm_order, 5)
	assert_eq(character.qi, float(_cost(5, 9)))


func test_a_relative_at_the_end_of_the_plane_asks_for_nothing_and_does_not_wait() -> void:
	var game := _game()
	game.start()
	var member: FamilyMember = null
	for one in game.state.family:
		if one.cultivates and one.role == FamilyMember.Role.ADULT:
			member = one
			break
	member.character.realm_order = 5
	member.character.stage = 9
	member.character.qi = _cost(5, 9)
	member.task = FamilyMember.Task.CULTIVATE
	var flame := member.character.flame
	assert_false(game.asks_breakthrough(member))
	assert_false(game.breakthrough_requests().has(member))
	game.tick(3.0 * 24.0 * HOUR)
	assert_eq(member.waiting_days, 0, "no materials to wait for")
	assert_eq(member.character.flame, flame, "the flame does not weaken waiting for nothing")
	assert_eq(member.character.qi, float(_cost(5, 9)))


func test_a_relative_at_the_peak_of_a_middle_realm_still_asks() -> void:
	var game := _game()
	game.start()
	var member: FamilyMember = null
	for one in game.state.family:
		if one.cultivates and one.role == FamilyMember.Role.ADULT:
			member = one
			break
	member.character.realm_order = 4
	member.character.stage = 9
	member.character.qi = _cost(4, 9)
	assert_true(game.asks_breakthrough(member))
	assert_eq(game.breakthrough_cost_stones(member.id), table.realm(4).breakthrough_stones)


func test_the_player_at_the_end_of_the_plane() -> void:
	var game := _game()
	game.start()
	var character := game.state.character
	character.realm_order = 5
	character.stage = 9
	character.qi = _cost(5, 9)
	assert_true(game.is_at_realm_peak())
	assert_false(game.has_next_realm())
	assert_false(game.is_content_finished(), "the last realm has content: the game is not past it")
	assert_eq(game.breakthrough_refusal(), BreakthroughResult.Refusal.NO_NEXT_REALM)
	assert_false(game.attempt_breakthrough(0).was_attempted())
	assert_eq(Unlocks.progress_of(character), 45)


# --- power ------------------------------------------------------------------------

func test_the_power_of_every_realm_is_the_one_of_the_power_document() -> void:
	# 003-Mecanicas/012, table 4.2.
	var marks := {
		1: [10, 13, 16, 20, 24, 31, 38, 48, 60],
		2: [100, 130, 160, 200, 240, 310, 380, 480, 600],
		3: [1300, 1600, 2000, 2400, 3100, 3800, 4800, 6000, 7500],
		4: [16000, 20000, 24000, 31000, 38000, 48000, 60000, 75000, 93000],
		5: [200000, 240000, 310000, 380000, 480000, 600000, 750000, 930000, 1200000],
	}
	for realm: int in marks:
		for stage in range(1, 10):
			assert_eq(power.base_power(realm, stage), marks[realm][stage - 1], "realm %d, stage %d" % [realm, stage])


func test_power_never_falls_along_the_forty_five_stages() -> void:
	var previous := 0
	for realm in range(1, 6):
		for stage in range(1, 10):
			var marks := power.base_power(realm, stage)
			assert_gt(marks, previous, "realm %d, stage %d" % [realm, stage])
			previous = marks


func test_a_realm_jump_weighs_more_than_a_stage() -> void:
	for realm in range(2, 6):
		var jump := float(power.base_power(realm, 1)) / power.base_power(realm - 1, 9)
		var step := float(power.base_power(realm - 1, 9)) / power.base_power(realm - 1, 8)
		assert_gt(jump, step, "into realm %d" % realm)


func test_someone_in_a_higher_realm_has_power_and_loses_it_injured() -> void:
	var character := _at(3, 2)
	assert_eq(power.power_of(character), 1600)
	character.injury_seconds_left = HOUR
	assert_eq(power.power_of(character), 1120)


func test_a_single_realm_growth_still_works_for_every_jump() -> void:
	var single := PowerRules.from_dict(_power_data({"realm_growth": 10}))
	assert_true(single.is_valid(), "errors: %s" % ", ".join(single.errors))
	assert_eq(single.base_power(2, 1), 100)
	assert_eq(single.base_power(3, 1), 1000)
	assert_eq(single.growth_into(5), 10.0)


func test_realms_beyond_the_list_grow_like_the_last_one() -> void:
	var short := PowerRules.from_dict(_power_data({"realm_growth": [10, 20]}))
	assert_true(short.is_valid())
	assert_eq(short.growth_into(2), 10.0)
	assert_eq(short.growth_into(3), 20.0)
	assert_eq(short.growth_into(4), 20.0)
	assert_eq(short.base_power(4, 1), 40000)
	assert_eq(short.growth_into(1), 1.0, "the first realm grows from nothing")


func test_a_broken_list_of_realm_growths_is_reported() -> void:
	for wrong: Variant in [[], [10, 0], [10, "x"], [-1], [10, null]]:
		var rules_read := PowerRules.from_dict({"first_stage_marks": 10, "stage_growth": 1.25, "realm_growth": wrong, "injured_multiplier": 0.7})
		assert_false(rules_read.is_valid(), "%s" % [wrong])
		assert_string_contains(rules_read.errors[0], "'realm_growth'")


# --- words ------------------------------------------------------------------------

func test_the_stage_line_names_a_higher_realm_and_its_stage() -> void:
	var member := FamilyMember.new()
	member.character = _at(3, 3)
	assert_eq(Words.stage_line(member, table), "Establecimiento de Fundación · Etapa 3: Vuelo")
	member.character = _at(5, 9)
	assert_eq(Words.stage_line(member, table), "Alma Naciente · Etapa 9: Umbral")


func test_the_path_knows_every_realm_up_to_the_highest_of_the_force() -> void:
	var game := _game()
	game.start()
	game.state.family[0].character.realm_order = 4
	game.state.family[0].cultivates = true
	var known := CultivationPath.known_realms(game, table)
	assert_eq(known.size(), 4)
	assert_eq(known[3].name, "Núcleo Dorado")
	assert_false(known.has(table.realm(5)), "the Nascent Soul stays hidden until someone gets there")


# The numbers of data/power.json with some of them changed.
func _power_data(changed: Dictionary) -> Dictionary:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/power.json"))
	data.merge(changed, true)
	return data
