class_name SaveStore
extends RefCounted
## Reads and writes the save files.
##
## A save is written to a temporary file first and swapped in afterwards, so a
## crash halfway never leaves a broken save. The previous save is always kept
## as a backup.

const SAVE_NAME := "save.json"
const BACKUP_NAME := "save.backup.json"
const TEMP_NAME := "save.tmp.json"
const CORRUPT_MARK := ".corrupt-"

var _folder: String
var _codec: SaveCodec


func _init(folder: String = "user://", codec: SaveCodec = null) -> void:
	_folder = folder if folder.ends_with("/") else folder + "/"
	_codec = codec if codec != null else SaveCodec.new()


## What turns games into save data and back.
func codec() -> SaveCodec:
	return _codec


func save_path() -> String:
	return _folder + SAVE_NAME


func backup_path() -> String:
	return _folder + BACKUP_NAME


func temp_path() -> String:
	return _folder + TEMP_NAME


## Writes the game. Returns false, leaving the previous save intact, when the
## file could not be written.
func save(state: GameState) -> bool:
	if DirAccess.make_dir_recursive_absolute(_folder) != OK:
		return false
	var file := FileAccess.open(temp_path(), FileAccess.WRITE)
	if file == null:
		return false
	var stored := file.store_string(JSON.stringify(_codec.encode(state), "\t", false, true))
	file.close()
	if not stored:
		return false
	if FileAccess.file_exists(save_path()):
		if FileAccess.file_exists(backup_path()):
			DirAccess.remove_absolute(backup_path())
		if DirAccess.rename_absolute(save_path(), backup_path()) != OK:
			return false
	return DirAccess.rename_absolute(temp_path(), save_path()) == OK


## Deletes the save, its backup and any leftover temporary file. Files that
## were set aside as damaged are kept.
func erase() -> void:
	for path: String in [save_path(), backup_path(), temp_path()]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


## Reads the game: the save first, the backup if the save cannot be used.
func load() -> LoadResult:
	var result := LoadResult.new()
	var save_exists := FileAccess.file_exists(save_path())
	var backup_exists := FileAccess.file_exists(backup_path())
	if not save_exists and not backup_exists:
		return result

	var from_save: DecodeResult = _read(save_path(), result.problems) if save_exists else null
	if from_save != null and from_save.from_newer_version:
		result.status = LoadResult.Status.NEWER_VERSION
		return result
	if from_save != null and from_save.is_ok():
		result.status = LoadResult.Status.OK
		result.state = from_save.state
		return result

	var from_backup: DecodeResult = _read(backup_path(), result.problems) if backup_exists else null
	if from_backup != null and from_backup.from_newer_version:
		result.status = LoadResult.Status.NEWER_VERSION
		return result
	if save_exists:
		_set_aside(save_path(), result)
	if from_backup != null and from_backup.is_ok():
		result.status = LoadResult.Status.RECOVERED_FROM_BACKUP
		result.state = from_backup.state
		return result
	if backup_exists:
		_set_aside(backup_path(), result)
	result.status = LoadResult.Status.CORRUPT
	return result


## Reads the game the same way as [method load], but changes no file: a
## damaged save is not set aside. For showing what a save holds.
func peek() -> LoadResult:
	var result := LoadResult.new()
	for path: String in [save_path(), backup_path()]:
		if not FileAccess.file_exists(path):
			continue
		var decoded := _read(path, result.problems)
		if decoded.from_newer_version:
			result.status = LoadResult.Status.NEWER_VERSION
			return result
		if decoded.is_ok():
			result.status = LoadResult.Status.OK if path == save_path() else LoadResult.Status.RECOVERED_FROM_BACKUP
			result.state = decoded.state
			return result
		result.status = LoadResult.Status.CORRUPT
	return result


# Reads and decodes one file. Never returns null: an unreadable file gives a
# result without a state.
func _read(path: String, problems: PackedStringArray) -> DecodeResult:
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return _unusable(path, "is not valid JSON", problems)
	if typeof(json.data) != TYPE_DICTIONARY:
		return _unusable(path, "does not hold a save", problems)
	var decoded := _codec.decode(json.data)
	if not decoded.is_ok():
		problems.append("%s: %s" % [path.get_file(), "; ".join(decoded.errors)])
	return decoded


func _unusable(path: String, reason: String, problems: PackedStringArray) -> DecodeResult:
	problems.append("%s: %s" % [path.get_file(), reason])
	return DecodeResult.new()


# Renames a damaged file so it stops being used but is not lost.
func _set_aside(path: String, result: LoadResult) -> void:
	var stamp := int(Time.get_unix_time_from_system())
	var target := "%s%s%d" % [path, CORRUPT_MARK, stamp]
	var attempt := 1
	while FileAccess.file_exists(target):
		attempt += 1
		target = "%s%s%d-%d" % [path, CORRUPT_MARK, stamp, attempt]
	if DirAccess.rename_absolute(path, target) == OK:
		result.set_aside.append(target)
