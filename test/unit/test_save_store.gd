extends GutTest
## Step 5: the save files on disk.

const FOLDER := "user://test_saves/"

var store: SaveStore


func before_each() -> void:
	_clear_folder()
	store = SaveStore.new(FOLDER)


func after_all() -> void:
	_clear_folder()
	DirAccess.remove_absolute(FOLDER)


# --- normal use -------------------------------------------------------------

func test_with_no_files_there_is_nothing_to_load() -> void:
	var result := store.load()
	assert_eq(result.status, LoadResult.Status.NOT_FOUND)
	assert_false(result.has_state())
	assert_eq(result.problems.size(), 0)


func test_a_saved_game_loads_back() -> void:
	assert_true(store.save(_state(4, 120.5)))
	var result := store.load()
	assert_eq(result.status, LoadResult.Status.OK)
	assert_eq(result.state.character.stage, 4)
	assert_eq(result.state.character.qi, 120.5)
	assert_eq(result.state.character.name, "Li Wei")


func test_saving_creates_the_folder_if_needed() -> void:
	var nested := SaveStore.new(FOLDER + "deep/er")
	assert_true(nested.save(_state(2, 0.0)))
	assert_eq(nested.load().status, LoadResult.Status.OK)


func test_the_first_save_has_no_backup() -> void:
	store.save(_state(1, 10.0))
	assert_true(FileAccess.file_exists(store.save_path()))
	assert_false(FileAccess.file_exists(store.backup_path()))


func test_the_previous_save_is_kept_as_backup() -> void:
	store.save(_state(1, 10.0))
	store.save(_state(2, 20.0))
	store.save(_state(3, 30.0))
	assert_eq(store.load().state.character.stage, 3)
	DirAccess.remove_absolute(store.save_path())
	var from_backup := store.load()
	assert_eq(from_backup.state.character.stage, 2, "the backup is the save before the last one")


func test_the_temporary_file_does_not_stay_behind() -> void:
	store.save(_state(1, 10.0))
	store.save(_state(2, 20.0))
	assert_false(FileAccess.file_exists(store.temp_path()))


func test_a_leftover_temporary_file_is_ignored_and_replaced() -> void:
	store.save(_state(1, 10.0))
	_write(store.temp_path(), "half written rubb")
	assert_eq(store.load().state.character.stage, 1)
	assert_true(store.save(_state(2, 20.0)))
	assert_eq(store.load().state.character.stage, 2)
	assert_false(FileAccess.file_exists(store.temp_path()))


func test_erasing_removes_save_backup_and_leftovers_but_keeps_damaged_files() -> void:
	_write(store.save_path(), "broken")
	var set_aside := store.load().set_aside[0]
	store.save(_state(1, 10.0))
	store.save(_state(2, 20.0))
	_write(store.temp_path(), "leftover")
	store.erase()
	assert_eq(store.load().status, LoadResult.Status.NOT_FOUND)
	assert_false(FileAccess.file_exists(store.temp_path()))
	assert_true(FileAccess.file_exists(set_aside))


func test_erasing_with_nothing_to_erase_is_harmless() -> void:
	store.erase()
	assert_eq(store.load().status, LoadResult.Status.NOT_FOUND)


# --- damaged save -----------------------------------------------------------

func test_a_damaged_save_falls_back_to_the_backup() -> void:
	store.save(_state(1, 10.0))
	store.save(_state(2, 20.0))
	_write(store.save_path(), "{ not json at all")
	var result := store.load()
	assert_eq(result.status, LoadResult.Status.RECOVERED_FROM_BACKUP)
	assert_eq(result.state.character.stage, 1)
	assert_eq(result.problems.size(), 1)
	assert_string_contains(result.problems[0], "save.json: is not valid JSON")


func test_the_damaged_save_is_set_aside_not_deleted() -> void:
	store.save(_state(1, 10.0))
	store.save(_state(2, 20.0))
	_write(store.save_path(), "{ not json at all")
	var result := store.load()
	assert_eq(result.set_aside.size(), 1)
	assert_false(FileAccess.file_exists(store.save_path()))
	assert_eq(FileAccess.get_file_as_string(result.set_aside[0]), "{ not json at all")


func test_after_recovering_the_next_save_does_not_lose_the_good_backup() -> void:
	store.save(_state(1, 10.0))
	store.save(_state(2, 20.0))
	_write(store.save_path(), "garbage")
	store.load()
	store.save(_state(5, 50.0))
	assert_eq(store.load().state.character.stage, 5)
	DirAccess.remove_absolute(store.save_path())
	assert_eq(store.load().state.character.stage, 1, "the backup is still the last good save")


func test_a_missing_save_with_a_backup_recovers() -> void:
	store.save(_state(1, 10.0))
	store.save(_state(2, 20.0))
	DirAccess.remove_absolute(store.save_path())
	var result := store.load()
	assert_eq(result.status, LoadResult.Status.RECOVERED_FROM_BACKUP)
	assert_eq(result.state.character.stage, 1)
	assert_eq(result.set_aside.size(), 0)


func test_a_save_with_impossible_values_counts_as_damaged() -> void:
	store.save(_state(1, 10.0))
	store.save(_state(2, 20.0))
	var text := FileAccess.get_file_as_string(store.save_path()).replace('"stage": 2', '"stage": 99')
	assert_string_contains(text, '"stage": 99')
	_write(store.save_path(), text)
	var result := store.load()
	assert_eq(result.status, LoadResult.Status.RECOVERED_FROM_BACKUP)
	assert_eq(result.state.character.stage, 1)
	assert_string_contains(result.problems[0], "'stage'")


func test_a_file_that_is_json_but_not_a_save_counts_as_damaged() -> void:
	store.save(_state(1, 10.0))
	_write(store.save_path(), "[1, 2, 3]")
	var result := store.load()
	assert_eq(result.status, LoadResult.Status.CORRUPT)
	assert_string_contains(result.problems[0], "does not hold a save")


func test_an_empty_file_counts_as_damaged() -> void:
	store.save(_state(1, 10.0))
	store.save(_state(2, 20.0))
	_write(store.save_path(), "")
	assert_eq(store.load().status, LoadResult.Status.RECOVERED_FROM_BACKUP)


# --- both damaged -----------------------------------------------------------

func test_when_both_are_damaged_nothing_loads_and_both_are_set_aside() -> void:
	store.save(_state(1, 10.0))
	store.save(_state(2, 20.0))
	_write(store.save_path(), "broken save")
	_write(store.backup_path(), "broken backup")
	var result := store.load()
	assert_eq(result.status, LoadResult.Status.CORRUPT)
	assert_false(result.has_state())
	assert_eq(result.problems.size(), 2)
	assert_eq(result.set_aside.size(), 2)
	assert_eq(FileAccess.get_file_as_string(result.set_aside[0]), "broken save")
	assert_eq(FileAccess.get_file_as_string(result.set_aside[1]), "broken backup")


func test_after_setting_both_aside_a_new_game_can_start_clean() -> void:
	store.save(_state(1, 10.0))
	_write(store.save_path(), "broken save")
	store.load()
	assert_eq(store.load().status, LoadResult.Status.NOT_FOUND)
	assert_true(store.save(_state(1, 0.0)))
	assert_eq(store.load().status, LoadResult.Status.OK)


func test_files_set_aside_in_the_same_second_do_not_overwrite_each_other() -> void:
	for round_number in range(3):
		_write(store.save_path(), "broken %d" % round_number)
		store.load()
	var kept := 0
	for file_name in DirAccess.get_files_at(FOLDER):
		if file_name.contains(SaveStore.CORRUPT_MARK):
			kept += 1
	assert_eq(kept, 3)


# --- save from a newer game -------------------------------------------------

func test_a_save_from_a_newer_version_is_left_untouched() -> void:
	store.save(_state(1, 10.0))
	store.save(_state(2, 20.0))
	var text := FileAccess.get_file_as_string(store.save_path()).replace('"version": %d' % SaveCodec.VERSION, '"version": %d' % (SaveCodec.VERSION + 1))
	assert_string_contains(text, '"version": %d' % (SaveCodec.VERSION + 1))
	_write(store.save_path(), text)
	var result := store.load()
	assert_eq(result.status, LoadResult.Status.NEWER_VERSION)
	assert_false(result.has_state(), "the older backup must not be loaded in its place")
	assert_eq(result.set_aside.size(), 0)
	assert_eq(FileAccess.get_file_as_string(store.save_path()), text)
	assert_true(FileAccess.file_exists(store.backup_path()))


# --- reading without changing anything --------------------------------------

func test_peek_with_no_files_finds_nothing() -> void:
	var result := store.peek()
	assert_eq(result.status, LoadResult.Status.NOT_FOUND)
	assert_false(result.has_state())


func test_peek_reads_the_save() -> void:
	store.save(_state(3, 1.0))
	var result := store.peek()
	assert_eq(result.status, LoadResult.Status.OK)
	assert_eq(result.state.character.stage, 3)


func test_peek_falls_back_to_the_backup_without_setting_the_save_aside() -> void:
	store.save(_state(2, 1.0))
	store.save(_state(5, 1.0))
	_write(store.save_path(), "{ broken")
	var result := store.peek()
	assert_eq(result.status, LoadResult.Status.RECOVERED_FROM_BACKUP)
	assert_eq(result.state.character.stage, 2)
	assert_eq(result.set_aside.size(), 0)
	assert_eq(FileAccess.get_file_as_string(store.save_path()), "{ broken", "the damaged save stays where it was")


func test_peek_with_everything_damaged_moves_nothing() -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	_write(store.save_path(), "{ broken")
	_write(store.backup_path(), "[]")
	var result := store.peek()
	assert_eq(result.status, LoadResult.Status.CORRUPT)
	assert_false(result.has_state())
	assert_eq(result.problems.size(), 2)
	assert_true(FileAccess.file_exists(store.save_path()))
	assert_true(FileAccess.file_exists(store.backup_path()))


func test_peek_only_a_damaged_save_and_no_backup_is_damaged() -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	_write(store.save_path(), "")
	assert_eq(store.peek().status, LoadResult.Status.CORRUPT)


func test_peek_sees_a_save_from_a_newer_version() -> void:
	store.save(_state(1, 1.0))
	var text := FileAccess.get_file_as_string(store.save_path()).replace('"version": %d' % SaveCodec.VERSION, '"version": %d' % (SaveCodec.VERSION + 1))
	_write(store.save_path(), text)
	assert_eq(store.peek().status, LoadResult.Status.NEWER_VERSION)


func test_peek_then_load_gives_the_same_answer() -> void:
	store.save(_state(2, 1.0))
	store.save(_state(6, 1.0))
	_write(store.save_path(), "{ broken")
	var peeked := store.peek()
	var loaded := store.load()
	assert_eq(peeked.status, loaded.status)
	assert_eq(peeked.state.character.stage, loaded.state.character.stage)


# --- helpers ----------------------------------------------------------------

func _state(stage: int, qi: float) -> GameState:
	var state := GameState.new()
	state.saved_at = 1796515200.0
	state.character.name = "Li Wei"
	state.character.stage = stage
	state.character.qi = qi
	return state


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _clear_folder() -> void:
	_remove_inside(FOLDER)


func _remove_inside(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for file_name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder + file_name)
	for dir_name in DirAccess.get_directories_at(folder):
		_remove_inside(folder + dir_name + "/")
		DirAccess.remove_absolute(folder + dir_name)
