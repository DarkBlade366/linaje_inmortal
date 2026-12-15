extends GutTest
## The path of cultivation on screen: the realms the force knows with their
## stages, who stands in each, and the rankings of power.

const FOLDER := "user://test_path_sheet/"

var table: RealmTable
var game: Game
var sheet: PathSheet


func before_each() -> void:
	for f in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER + f)
	table = RealmTable.load_from_file("res://data/mortal_plane.json")
	game = Game.new(table, GameRules.load_from_file("res://data/rules.json"), FamilyRules.load_from_file("res://data/family.json"),
		NameLists.load_from_file("res://data/names.json"), TaskRules.load_from_file("res://data/tasks.json"),
		BuildingRules.load_from_file("res://data/buildings.json"), FlameRules.load_from_file("res://data/flame.json"),
		PowerRules.load_from_file("res://data/power.json"), AuthorityRules.load_from_file("res://data/authority.json"),
		EventRules.load_from_file("res://data/events.json"), ChapterRules.load_from_file("res://data/chapter.json"),
		SaveStore.new(FOLDER), FixedClock.new(), FixedDice.new(), SeededDice.new(1))
	game.start()
	sheet = PathSheet.new(game, table)
	sheet.size = Vector2(720, 1280)
	add_child_autofree(sheet)


func after_all() -> void:
	for f in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER + f)
	DirAccess.remove_absolute(FOLDER)


func test_closed_until_asked() -> void:
	assert_false(sheet.visible)
	sheet.refresh()
	assert_true(sheet.stage_rows().is_empty(), "nothing is filled while closed")


func test_the_realms_known_each_with_nine_stages() -> void:
	sheet.open()
	var text := "\n".join(sheet.rows_text())
	assert_string_contains(text, "Reino 1\nTemple del Cuerpo")
	assert_string_contains(text, "Reino 2\nCondensación de Qi")
	assert_false(text.contains("Establecimiento"), "a realm nobody has reached stays hidden")
	assert_eq(sheet.stage_rows().size(), 9, "only the player's realm opens unfolded")
	sheet.toggle_realm(2)
	assert_eq(sheet.stage_rows().size(), 18)
	text = "\n".join(sheet.rows_text())
	assert_string_contains(text, "1 · Primer hilo")
	assert_string_contains(text, "9 · Cuerpo completo")


func test_each_stage_tells_its_power_and_how_many_stand_there() -> void:
	sheet.open()
	sheet.toggle_realm(2)
	var powers: Array[String] = []
	for row in sheet.stage_rows():
		var tags := row.find_children("*", "PowerTag", true, false)
		assert_eq(tags.size(), 1, "every stage shows its power once")
		var tag := tags[0] as PowerTag
		assert_eq(tag.picture.texture, GameIcons.texture("power"), "with the fist, not the word")
		powers.append(tag.text)
	assert_eq(powers[0], "10", "the first stage of Body Tempering")
	assert_eq(powers[8], "60")
	assert_eq(powers[9], "100", "the first stage of Qi Condensation")
	assert_false("\n".join(sheet.rows_text()).contains("marcas"))
	var counted := 0
	for row in sheet.stage_rows():
		var labels := row.find_children("*", "Label", true, false)
		counted += int((labels[labels.size() - 1] as Label).text)
	assert_eq(counted, CultivationPath.walkers(game).size(), "everyone on the path is counted once")


func test_the_players_stage_is_framed_and_says_no_you() -> void:
	game.state.character.stage = 4
	sheet.open()
	var mine := sheet.stage_rows().filter(func(b: Button) -> bool: return b.get_meta("stage") == [1, 4]).front() as Button
	var lit := mine.get_theme_stylebox("normal") as StyleBoxFlat
	assert_not_null(lit)
	assert_eq(lit.bg_color, PathSheet.HERE_FILL)
	var other := sheet.stage_rows().filter(func(b: Button) -> bool: return b.get_meta("stage") == [1, 3]).front() as Button
	var plain := other.get_theme_stylebox("normal") as StyleBoxFlat
	assert_true(plain == null or plain.bg_color != PathSheet.HERE_FILL, "only the player's stage is framed")
	assert_false("\n".join(sheet.rows_text()).to_lower().contains("tú"))


func _mine_frames() -> Array:
	return sheet.find_children("*", "PanelContainer", true, false).filter(
		func(p: Node) -> bool: return p.is_visible_in_tree() and p.has_meta("mine") and p.get_meta("mine"))


func test_a_realm_folds_away_and_back() -> void:
	sheet.open()
	assert_eq(sheet.realm_heads().size(), 2)
	assert_true(sheet.folded.has(2))
	assert_string_contains(sheet.head_arrow(sheet.realm_heads()[1]), "▸")
	sheet.realm_heads()[0].pressed.emit()
	assert_true(sheet.folded.has(1))
	assert_eq(sheet.stage_rows().size(), 0, "both folded")
	sheet.toggle_realm(1)
	assert_eq(sheet.stage_rows().size(), 9)
	assert_string_contains(sheet.head_arrow(sheet.realm_heads()[0]), "▾")


func test_folding_is_forgotten_on_closing() -> void:
	sheet.open()
	sheet.toggle_realm(2)
	sheet.close()
	sheet.open()
	assert_true(sheet.folded.has(2))


func test_touching_a_stage_shows_who_stands_there_and_again_hides_them() -> void:
	sheet.open()
	sheet.toggle_stage(1, game.state.character.stage)
	assert_eq(sheet.opened, [1, game.state.character.stage])
	assert_string_contains("\n".join(sheet.rows_text()), game.state.player_full_name())
	assert_eq(_mine_frames().size(), 1, "the player's line framed in white")
	sheet.toggle_stage(1, game.state.character.stage)
	assert_eq(sheet.opened, [])
	assert_eq(_mine_frames().size(), 0)


func test_an_empty_stage_says_so() -> void:
	sheet.open()
	sheet.toggle_realm(2)
	sheet.toggle_stage(2, 9)
	assert_string_contains("\n".join(sheet.rows_text()), "Nadie de tu familia está en esta etapa.")


func test_touching_a_row_opens_it() -> void:
	sheet.open()
	sheet.stage_rows()[0].pressed.emit()
	assert_eq(sheet.opened, [1, 1])


func test_the_ranking_of_the_whole_force_the_strongest_first() -> void:
	sheet.open(PathSheet.Tab.RANKING)
	var rows := sheet.rows_text()
	var walkers := CultivationPath.walkers(game)
	assert_eq(rows[0], "1")
	assert_string_contains("\n".join(rows), walkers[0].name)
	assert_eq(sheet.ranking_box.get_child_count(), walkers.size())
	assert_eq(sheet.ranking_choices(), [["0", "Toda la familia"], ["1", "Temple del Cuerpo"], ["2", "Condensación de Qi"]],
		"the whole force and each known realm")
	assert_eq(sheet.realm_pick.text, "Toda la familia · %d  ▾" % walkers.size(), "the picker says what it shows")
	assert_eq(_mine_frames().size(), 1)
	var text := "\n".join(rows)
	assert_string_contains(text, "Temple del Cuerpo")
	assert_string_contains(text, "Etapa ")
	for w in walkers:
		assert_true(w.name.begins_with(game.state.family_name + " "), "everyone with name and family name")


func test_each_ranked_power_comes_with_the_fist() -> void:
	sheet.open(PathSheet.Tab.RANKING)
	var walkers := CultivationPath.walkers(game)
	var frames := sheet.ranking_box.get_children()
	for i in frames.size():
		var tags := frames[i].find_children("*", "PowerTag", true, false)
		assert_eq(tags.size(), 1)
		var tag := tags[0] as PowerTag
		assert_eq(tag.text, Format.whole(walkers[i].power))
		assert_eq(tag.picture.texture, GameIcons.texture("power"))
	assert_false("\n".join(sheet.rows_text()).contains("marcas"))


func test_the_columns_line_up_from_row_to_row() -> void:
	sheet.open(PathSheet.Tab.RANKING)
	var lefts := {}
	for frame in sheet.ranking_box.get_children():
		var cells := (frame.get_child(0) as HBoxContainer).get_children()
		for i in 4:
			assert_eq((cells[i] as Label).custom_minimum_size.x, float(PathSheet.COLUMNS[i]))


func test_the_ranking_of_one_realm() -> void:
	sheet.open(PathSheet.Tab.RANKING)
	sheet.realm_pick.open()
	sheet.realm_pick.row("2").pressed.emit()
	assert_eq(sheet.ranked_realm, 2)
	assert_string_contains(sheet.realm_pick.text, "Condensación de Qi")
	assert_eq(sheet.ranking_box.get_child_count(), CultivationPath.in_realm(CultivationPath.walkers(game), 2).size())
	sheet.rank_realm(PathSheet.WHOLE_FORCE)
	assert_eq(sheet.ranking_box.get_child_count(), CultivationPath.walkers(game).size())


func test_opening_again_starts_clean() -> void:
	sheet.open(PathSheet.Tab.RANKING)
	sheet.rank_realm(2)
	sheet.close()
	sheet.open()
	assert_eq(sheet.tab, PathSheet.Tab.REALMS)
	assert_eq(sheet.ranked_realm, PathSheet.WHOLE_FORCE)
	assert_eq(sheet.opened, [])


func test_the_foot_tells_the_power_of_the_force() -> void:
	sheet.open()
	assert_eq(sheet.force_line.text, "Poder de la familia: %s" % Format.whole(game.family_power()))
	assert_eq(sheet.force_line.picture.texture, GameIcons.texture("power"))


func test_closing_tells_once() -> void:
	watch_signals(sheet)
	sheet.open()
	sheet.close()
	sheet.close()
	assert_signal_emit_count(sheet, "closed", 1)


func test_tabs_switch_the_view() -> void:
	sheet.open()
	(sheet.tabs.get_child(1) as Button).pressed.emit()
	assert_true(sheet.ranking_view.visible)
	assert_false(sheet.realms_view.visible)


# The shell refreshes the sheet every frame: rebuilding its buttons then would
# lose every touch, the press landing on one button and the release on another.
func test_refreshing_with_nothing_changed_keeps_the_same_buttons() -> void:
	sheet.open()
	var head: Button = sheet.realm_heads()[1]
	var row: Button = sheet.stage_rows()[0]
	sheet.refresh()
	sheet.refresh()
	assert_true(is_instance_valid(head) and head.is_inside_tree(), "the realm's head survives the frames")
	assert_true(is_instance_valid(row) and row.is_inside_tree(), "a stage's row survives the frames")
	head.pressed.emit()
	assert_eq(sheet.stage_rows().size(), 18, "the touch on the head unfolds its realm")


func test_refreshing_keeps_the_ranking_filters() -> void:
	sheet.open(PathSheet.Tab.RANKING)
	sheet.realm_pick.open()
	var realm_one: Button = sheet.realm_pick.row("1")
	sheet.refresh()
	assert_true(is_instance_valid(realm_one) and realm_one.is_inside_tree())
	assert_true(sheet.realm_pick.is_open(), "a frame does not fold the list away")
	realm_one.pressed.emit()
	assert_eq(sheet.ranked_realm, 1)


func test_a_change_in_the_force_still_shows_at_once() -> void:
	sheet.open()
	var before := "\n".join(sheet.rows_text())
	game.state.character.stage += 1
	sheet.refresh()
	assert_ne("\n".join(sheet.rows_text()), before, "someone moving on is shown on the next frame")


func test_each_realm_head_carries_its_emblem_and_how_many_stand_there() -> void:
	sheet.open()
	var heads := sheet.realm_heads()
	assert_eq(PathSheet.emblem(1), "realm_body")
	assert_eq(PathSheet.emblem(2), "realm_qi")
	assert_eq(PathSheet.emblem(3), "realm_unknown", "a realm not painted yet shows the closed gate")
	for head in heads:
		assert_not_null((head.get_node("Line/Emblem") as TextureRect).texture)
	var walkers := CultivationPath.walkers(game)
	assert_eq((heads[0].get_node("Line/Count") as Label).text, str(CultivationPath.in_realm(walkers, 1).size()))
	assert_eq((heads[1].get_node("Line/Count") as Label).text, str(CultivationPath.in_realm(walkers, 2).size()))
	assert_eq((heads[0].find_child("Name", true, false) as Label).text, "Temple del Cuerpo")


func test_the_ranking_picker_counts_each_realm() -> void:
	sheet.open(PathSheet.Tab.RANKING)
	var walkers := CultivationPath.walkers(game)
	assert_eq(sheet.realm_pick.row_words("1"), "Temple del Cuerpo %d" % CultivationPath.in_realm(walkers, 1).size())
