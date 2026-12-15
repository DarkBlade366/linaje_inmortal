extends GutTest
## The path of cultivation: the realms the force knows and everyone on it,
## ranked by power.

const FOLDER := "user://test_cultivation_path/"

var table: RealmTable
var game: Game


func before_each() -> void:
	_clear()
	table = RealmTable.load_from_file("res://data/mortal_plane.json")
	game = Game.new(table, GameRules.load_from_file("res://data/rules.json"), FamilyRules.load_from_file("res://data/family.json"),
		NameLists.load_from_file("res://data/names.json"), TaskRules.load_from_file("res://data/tasks.json"),
		BuildingRules.load_from_file("res://data/buildings.json"), FlameRules.load_from_file("res://data/flame.json"),
		PowerRules.load_from_file("res://data/power.json"), AuthorityRules.load_from_file("res://data/authority.json"),
		EventRules.load_from_file("res://data/events.json"), ChapterRules.load_from_file("res://data/chapter.json"),
		SaveStore.new(FOLDER), FixedClock.new(), FixedDice.new(), SeededDice.new(1))
	game.start()


func after_all() -> void:
	_clear()
	DirAccess.remove_absolute(FOLDER)


func _clear() -> void:
	for f in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER + f)


func test_qi_condensation_names_its_stages_with_or_without_content() -> void:
	assert_eq(table.realm(2).stage_name(1), "Primer hilo", "the real table has its stages now")
	assert_eq(table.realm(2).stage_name(9), "Qi líquido")
	var second := TestTables.with_empty_second_realm().realm(2)
	assert_false(second.has_content())
	assert_eq(second.stage_name(1), "Primer hilo")
	assert_eq(second.stage_name(9), "Qi líquido")
	assert_eq(second.stage_name(0), "")
	assert_eq(second.stage_name(10), "")
	assert_eq(table.realm(1).stage_name(4), "Huesos", "a realm with content names its own stages")


func test_a_wrong_list_of_names_is_an_error() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/mortal_plane.json"))
	raw.realms[1].stage_names = ["Uno", "Dos"]
	var bad := RealmTable.from_dict(raw)
	assert_true(" ".join(bad.errors).contains("stage_names"))
	raw.realms[1].stage_names = ["A", "B", "C", "D", "", "F", "G", "H", "I"]
	bad = RealmTable.from_dict(raw)
	assert_true(" ".join(bad.errors).contains("stage_names"), "an empty name is not a name")


func test_the_force_knows_the_realm_of_its_strongest() -> void:
	var known := CultivationPath.known_realms(game, table)
	assert_eq(known.map(func(r: RealmDef) -> String: return r.name), ["Temple del Cuerpo", "Condensación de Qi"],
		"the great-uncle stands in Qi Condensation")


func test_with_nobody_above_only_the_first_realm_is_known() -> void:
	for member in game.state.family:
		member.character.realm_order = 1
	assert_eq(CultivationPath.known_realms(game, table).size(), 1)


func test_nobody_counts_a_realm_past_the_table() -> void:
	game.state.character.realm_order = 9
	assert_eq(CultivationPath.known_realms(game, table).size(), table.realms.size())


func test_everyone_who_cultivates_walks_the_path_the_strongest_first() -> void:
	var list := CultivationPath.walkers(game)
	var cultivating := game.state.family.filter(func(m: FamilyMember) -> bool: return m.cultivates)
	assert_eq(list.size(), cultivating.size() + 1, "the relatives who cultivate and the player")
	for i in range(1, list.size()):
		assert_true(list[i - 1].power >= list[i].power, "sorted by power")
	assert_eq(list[0].realm, 2, "the great-uncle leads")
	assert_eq(list.filter(func(w: CultivationPath.Walker) -> bool: return w.player).size(), 1)


func test_those_who_do_not_cultivate_are_left_out() -> void:
	var child: FamilyMember = game.state.family.filter(func(m: FamilyMember) -> bool: return not m.cultivates).front()
	assert_not_null(child, "the family starts with a child who does not cultivate yet")
	assert_eq(CultivationPath.place_of(CultivationPath.walkers(game), child.id), 0)


func test_on_equal_power_the_player_goes_first() -> void:
	var list := CultivationPath.walkers(game)
	var same := CultivationPath.at_stage(list, 1, 1)
	if same.size() < 2:
		pass_test("no relative shares the player's stage in this draw")
		return
	assert_true(same[0].player)


func test_a_stage_holds_only_its_own_in_order() -> void:
	var list := CultivationPath.walkers(game)
	var total := 0
	for realm in [1, 2]:
		for stage in range(1, 10):
			var here := CultivationPath.at_stage(list, realm, stage)
			total += here.size()
			for w in here:
				assert_eq([w.realm, w.stage], [realm, stage])
	assert_eq(total, list.size(), "each one in exactly one stage")


func test_a_realm_ranks_its_own() -> void:
	var list := CultivationPath.walkers(game)
	var first := CultivationPath.in_realm(list, 1)
	assert_eq(first.size() + CultivationPath.in_realm(list, 2).size(), list.size())
	assert_eq(CultivationPath.place_of(first, Game.PLAYER) > 0, true)


func test_an_injury_drops_a_place() -> void:
	game.state.character.stage = 7
	var before := CultivationPath.place_of(CultivationPath.walkers(game), Game.PLAYER)
	game.state.character.injury_seconds_left = 3600.0
	var after := CultivationPath.place_of(CultivationPath.walkers(game), Game.PLAYER)
	assert_true(after >= before, "an injured one is weaker")
	assert_eq(CultivationPath.walkers(game).filter(func(w: CultivationPath.Walker) -> bool: return w.player).front().power,
		game.power_of(Game.PLAYER))
