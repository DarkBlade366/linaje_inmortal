extends GutTest
## The three save slots, and moving a save from before slots into slot 1.

const ROOT := "user://test_slots/"

var slots: SaveSlots


func before_each() -> void:
	TestFolders.clear(ROOT)
	slots = SaveSlots.new(ROOT)


func after_all() -> void:
	TestFolders.clear(ROOT)
	DirAccess.remove_absolute(ROOT)


# --- which slots exist -------------------------------------------------------

func test_there_are_three_slots() -> void:
	assert_eq(SaveSlots.COUNT, 3)
	for slot in [1, 2, 3]:
		assert_true(slots.is_slot(slot))
	for slot in [0, 4, -1]:
		assert_false(slots.is_slot(slot))


func test_each_slot_has_its_own_folder() -> void:
	assert_eq(slots.folder(1), ROOT + "slots/1/")
	assert_eq(slots.folder(3), ROOT + "slots/3/")
	assert_eq(slots.store(2).save_path(), ROOT + "slots/2/save.json")


func test_a_slot_that_does_not_exist_has_no_folder_and_no_store() -> void:
	assert_eq(slots.folder(0), "")
	assert_eq(slots.folder(4), "")
	assert_null(slots.store(4))


func test_saving_in_one_slot_leaves_the_others_empty() -> void:
	slots.store(2).save(_state("Mei", 4))
	assert_eq(slots.summary(1).status, SlotSummary.Status.EMPTY)
	assert_eq(slots.summary(2).status, SlotSummary.Status.READY)
	assert_eq(slots.summary(3).status, SlotSummary.Status.EMPTY)


# --- what a slot holds --------------------------------------------------------

func test_with_nothing_saved_every_slot_is_empty() -> void:
	var all := slots.summaries()
	assert_eq(all.size(), 3)
	for index in all.size():
		assert_eq(all[index].slot, index + 1)
		assert_eq(all[index].status, SlotSummary.Status.EMPTY)
		assert_false(all[index].is_playable())
		assert_eq(all[index].player_name, "")


func test_a_saved_game_says_who_and_where() -> void:
	var state := _state("Mei", 6)
	state.character.realm_order = 1
	state.saved_at = 1796515200.0
	slots.store(1).save(state)
	var summary := slots.summary(1)
	assert_eq(summary.status, SlotSummary.Status.READY)
	assert_true(summary.is_playable())
	assert_eq(summary.player_name, "Zhao Mei")
	assert_eq(summary.realm_order, 1)
	assert_eq(summary.stage, 6)
	assert_eq(summary.saved_at, 1796515200.0)


func test_a_game_whose_opening_was_never_finished_counts_as_empty() -> void:
	var state := _state("Mei", 1)
	state.begun = false
	slots.store(1).save(state)
	var summary := slots.summary(1)
	assert_eq(summary.status, SlotSummary.Status.EMPTY)
	assert_eq(summary.player_name, "", "nothing of an unfinished opening is shown")


func test_a_damaged_save_with_a_good_backup_is_recovered_and_still_playable() -> void:
	slots.store(1).save(_state("Mei", 2))
	slots.store(1).save(_state("Mei", 3))
	_write(slots.store(1).save_path(), "{ broken")
	var summary := slots.summary(1)
	assert_eq(summary.status, SlotSummary.Status.RECOVERED)
	assert_true(summary.is_playable())
	assert_eq(summary.stage, 2, "the backup is one save behind")


func test_reading_a_damaged_slot_does_not_set_its_files_aside() -> void:
	DirAccess.make_dir_recursive_absolute(slots.folder(2))
	_write(slots.store(2).save_path(), "{ broken")
	assert_eq(slots.summary(2).status, SlotSummary.Status.DAMAGED)
	assert_false(slots.summary(2).is_playable())
	assert_eq(DirAccess.get_files_at(slots.folder(2)).size(), 1, "only the game, when it opens the slot, sets damaged files aside")


func test_a_slot_from_a_newer_version_is_blocked_without_blocking_the_others() -> void:
	slots.store(1).save(_state("Mei", 2))
	slots.store(3).save(_state("Lan", 5))
	var path := slots.store(1).save_path()
	_write(path, FileAccess.get_file_as_string(path).replace('"version": %d' % SaveCodec.VERSION, '"version": %d' % (SaveCodec.VERSION + 1)))
	assert_eq(slots.summary(1).status, SlotSummary.Status.NEWER_VERSION)
	assert_false(slots.summary(1).is_playable())
	assert_eq(slots.summary(1).player_name, "")
	assert_eq(slots.summary(3).status, SlotSummary.Status.READY)


func test_a_slot_that_does_not_exist_reads_as_empty() -> void:
	var summary := slots.summary(7)
	assert_eq(summary.slot, 7)
	assert_eq(summary.status, SlotSummary.Status.EMPTY)


# --- the slot played last ----------------------------------------------------

func test_at_first_no_slot_is_remembered() -> void:
	assert_eq(slots.last_slot(), 0)


func test_the_slot_played_last_is_remembered() -> void:
	assert_true(slots.remember(2))
	assert_eq(slots.last_slot(), 2)
	assert_eq(SaveSlots.new(ROOT).last_slot(), 2, "it survives closing the game")
	assert_true(slots.remember(3))
	assert_eq(slots.last_slot(), 3)


func test_a_slot_that_does_not_exist_is_not_remembered() -> void:
	slots.remember(1)
	assert_false(slots.remember(0))
	assert_false(slots.remember(4))
	assert_eq(slots.last_slot(), 1, "the one remembered before stays")


func test_a_damaged_or_strange_index_remembers_nothing() -> void:
	DirAccess.make_dir_recursive_absolute(ROOT)
	for text: String in ["{ broken", "[]", '{"last": "two"}', '{"last": 9}', '{"last": 1.5}', '{"last": null}', "{}", ""]:
		_write(ROOT + SaveSlots.INDEX_NAME, text)
		assert_eq(slots.last_slot(), 0, "index: %s" % text)


# --- the place each slot was left in ---------------------------------------

func test_with_nothing_remembered_no_place_is_known() -> void:
	for slot in [1, 2, 3]:
		assert_eq(slots.place(slot), "")


func test_each_slot_remembers_its_own_place() -> void:
	assert_true(slots.remember_place(1, "valley"))
	assert_true(slots.remember_place(2, "family"))
	assert_eq(slots.place(1), "valley")
	assert_eq(slots.place(2), "family")
	assert_eq(slots.place(3), "")
	assert_eq(SaveSlots.new(ROOT).place(1), "valley", "it survives closing the game")
	assert_true(slots.remember_place(1, "hall"))
	assert_eq(slots.place(1), "hall")


func test_remembering_a_place_keeps_the_slot_played_last_and_back() -> void:
	slots.remember(2)
	slots.remember_place(1, "valley")
	assert_eq(slots.last_slot(), 2)
	slots.remember(3)
	assert_eq(slots.place(1), "valley")


func test_a_slot_that_does_not_exist_has_no_place() -> void:
	assert_false(slots.remember_place(0, "valley"))
	assert_false(slots.remember_place(4, "valley"))
	assert_eq(slots.place(0), "")
	assert_eq(slots.place(4), "")


func test_erasing_a_slot_forgets_its_place_and_keeps_the_others() -> void:
	slots.remember_place(1, "valley")
	slots.remember_place(2, "family")
	slots.remember(2)
	slots.erase(1)
	assert_eq(slots.place(1), "")
	assert_eq(slots.place(2), "family")
	assert_eq(slots.last_slot(), 2)
	slots.erase(2)
	assert_eq(slots.place(2), "")
	assert_eq(slots.last_slot(), 0)


func test_an_index_from_before_places_reads_and_keeps_its_slot() -> void:
	DirAccess.make_dir_recursive_absolute(ROOT)
	_write(ROOT + SaveSlots.INDEX_NAME, '{"last": 2}')
	assert_eq(slots.place(2), "")
	assert_true(slots.remember_place(2, "valley"))
	assert_eq(slots.last_slot(), 2)
	assert_eq(slots.place(2), "valley")


func test_strange_places_in_the_index_are_ignored() -> void:
	DirAccess.make_dir_recursive_absolute(ROOT)
	for text: String in ["{ broken", '{"last": 1, "places": []}', '{"last": 1, "places": {"1": 7}}', '{"last": 1, "places": {"1": null}}']:
		_write(ROOT + SaveSlots.INDEX_NAME, text)
		assert_eq(slots.place(1), "", "index: %s" % text)
	_write(ROOT + SaveSlots.INDEX_NAME, '{"last": 1, "places": {"1": 7, "9": "hall", "x": "hall", "1.0": "hall", "2": "family"}}')
	assert_true(slots.remember_place(3, "valley"))
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROOT + SaveSlots.INDEX_NAME))
	assert_eq(index["places"], {"2": "family", "3": "valley"}, "only what makes sense is written back")
	assert_eq(slots.last_slot(), 1)


# --- which slot opens ---------------------------------------------------------

func test_with_nothing_at_all_slot_1_opens() -> void:
	assert_eq(slots.slot_to_open(), 1)


func test_the_slot_played_last_opens_even_if_another_has_a_game() -> void:
	slots.store(1).save(_state("Mei", 2))
	slots.remember(3)
	assert_eq(slots.slot_to_open(), 3)


func test_with_none_remembered_the_first_game_that_can_be_played_opens() -> void:
	DirAccess.make_dir_recursive_absolute(slots.folder(1))
	_write(slots.store(1).save_path(), "{ broken")
	slots.store(2).save(_state("Mei", 2))
	slots.store(3).save(_state("Lan", 4))
	assert_eq(slots.slot_to_open(), 2, "a damaged slot is passed over")


func test_after_erasing_the_slot_played_last_another_game_opens() -> void:
	slots.store(1).save(_state("Mei", 2))
	slots.store(2).save(_state("Lan", 4))
	slots.remember(1)
	slots.erase(1)
	assert_eq(slots.slot_to_open(), 2)


func test_all_empty_only_when_nothing_is_in_any_slot() -> void:
	assert_true(slots.all_empty())
	var unfinished := _state("Mei", 1)
	unfinished.begun = false
	slots.store(2).save(unfinished)
	assert_true(slots.all_empty(), "an opening never finished counts as empty")
	DirAccess.make_dir_recursive_absolute(slots.folder(3))
	_write(slots.store(3).save_path(), "{ broken")
	assert_false(slots.all_empty(), "a damaged slot is not empty")


# --- erasing -----------------------------------------------------------------

func test_erasing_a_slot_leaves_it_empty_and_the_others_alone() -> void:
	slots.store(1).save(_state("Mei", 2))
	slots.store(2).save(_state("Lan", 3))
	assert_true(slots.erase(1))
	assert_eq(slots.summary(1).status, SlotSummary.Status.EMPTY)
	assert_eq(slots.summary(2).status, SlotSummary.Status.READY)


func test_erasing_the_slot_played_last_forgets_it() -> void:
	slots.store(2).save(_state("Mei", 2))
	slots.remember(2)
	slots.erase(2)
	assert_eq(slots.last_slot(), 0)


func test_erasing_another_slot_keeps_the_one_played_last() -> void:
	slots.store(1).save(_state("Mei", 2))
	slots.store(2).save(_state("Lan", 3))
	slots.remember(2)
	slots.erase(1)
	assert_eq(slots.last_slot(), 2)


func test_erasing_an_empty_slot_is_harmless_and_one_that_does_not_exist_fails() -> void:
	assert_true(slots.erase(3))
	assert_false(slots.erase(4))
	assert_eq(slots.summary(3).status, SlotSummary.Status.EMPTY)


# --- moving the save from before slots ---------------------------------------

func test_the_old_save_and_its_backup_move_into_slot_1() -> void:
	var old := SaveStore.new(ROOT)
	old.save(_state("Mei", 2))
	old.save(_state("Mei", 4))
	assert_true(slots.move_old_save())
	assert_false(FileAccess.file_exists(ROOT + "save.json"))
	assert_false(FileAccess.file_exists(ROOT + "save.backup.json"))
	var moved := slots.store(1).load()
	assert_eq(moved.status, LoadResult.Status.OK)
	assert_eq(moved.state.character.stage, 4)
	assert_eq(moved.state.player_full_name(), "Zhao Mei")
	assert_true(FileAccess.file_exists(slots.store(1).backup_path()))
	assert_eq(slots.last_slot(), 1, "the moved game is the one to continue")


func test_moving_twice_does_nothing_the_second_time() -> void:
	SaveStore.new(ROOT).save(_state("Mei", 3))
	assert_true(slots.move_old_save())
	assert_false(slots.move_old_save())
	assert_eq(slots.store(1).load().state.character.stage, 3)


func test_with_no_old_save_nothing_moves_and_nothing_is_remembered() -> void:
	assert_false(slots.move_old_save())
	assert_eq(slots.last_slot(), 0)
	assert_false(DirAccess.dir_exists_absolute(slots.folder(1)))


func test_a_move_cut_halfway_finishes_the_next_time() -> void:
	var old := SaveStore.new(ROOT)
	old.save(_state("Mei", 2))
	old.save(_state("Mei", 5))
	# As if the game closed after moving the save but before the backup.
	DirAccess.make_dir_recursive_absolute(slots.folder(1))
	DirAccess.rename_absolute(ROOT + "save.json", slots.folder(1) + "save.json")
	assert_true(slots.move_old_save())
	assert_false(FileAccess.file_exists(ROOT + "save.backup.json"))
	assert_true(FileAccess.file_exists(slots.store(1).backup_path()))
	assert_eq(slots.store(1).load().state.character.stage, 5)


func test_an_old_file_never_overwrites_one_already_in_slot_1() -> void:
	slots.store(1).save(_state("Lan", 7))
	SaveStore.new(ROOT).save(_state("Mei", 2))
	assert_false(slots.move_old_save())
	assert_eq(slots.store(1).load().state.character.stage, 7)
	assert_true(FileAccess.file_exists(ROOT + "save.json"), "the old one is left where it was, not lost")


func test_moving_keeps_the_slot_remembered_before() -> void:
	slots.remember(3)
	SaveStore.new(ROOT).save(_state("Mei", 2))
	assert_true(slots.move_old_save())
	assert_eq(slots.last_slot(), 3)


func test_an_old_save_from_a_newer_version_moves_and_stays_blocked() -> void:
	SaveStore.new(ROOT).save(_state("Mei", 2))
	_write(ROOT + "save.json", FileAccess.get_file_as_string(ROOT + "save.json").replace('"version": %d' % SaveCodec.VERSION, '"version": %d' % (SaveCodec.VERSION + 1)))
	assert_true(slots.move_old_save())
	assert_eq(slots.summary(1).status, SlotSummary.Status.NEWER_VERSION)


func test_the_settings_file_is_not_moved() -> void:
	DirAccess.make_dir_recursive_absolute(ROOT)
	_write(ROOT + "settings.json", "{}")
	SaveStore.new(ROOT).save(_state("Mei", 2))
	slots.move_old_save()
	assert_true(FileAccess.file_exists(ROOT + "settings.json"))


# --- helpers ----------------------------------------------------------------

func _state(given_name: String, stage: int) -> GameState:
	var state := GameState.new()
	state.saved_at = 1796515200.0
	state.family_name = "Zhao"
	state.character.name = given_name
	state.character.stage = stage
	return state


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
