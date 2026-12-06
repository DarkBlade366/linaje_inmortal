class_name SoundSettings
extends RefCounted
## How loud the player wants the game. It belongs to the device, not to the
## game being played: starting over does not touch it.

const FILE_NAME := "settings.json"
const DEFAULT_MUSIC := 0.6
const DEFAULT_EFFECTS := 0.8

## From 0 (silent) to 1.
var music: float = DEFAULT_MUSIC
var effects: float = DEFAULT_EFFECTS
var muted: bool = false


## Reads the settings of that folder. Anything missing or broken keeps its
## usual value: a damaged file never stops the game.
static func load_from(folder: String) -> SoundSettings:
	var settings := SoundSettings.new()
	var path := _path(folder)
	if not FileAccess.file_exists(path):
		return settings
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return settings
	var parsed: Dictionary = json.data
	var sound: Variant = parsed.get("sound")
	if typeof(sound) != TYPE_DICTIONARY:
		return settings
	settings.music = _volume((sound as Dictionary).get("music"), DEFAULT_MUSIC)
	settings.effects = _volume((sound as Dictionary).get("effects"), DEFAULT_EFFECTS)
	var is_muted: Variant = (sound as Dictionary).get("muted")
	settings.muted = is_muted if typeof(is_muted) == TYPE_BOOL else false
	return settings


## Writes the settings. Returns false when the file could not be written.
func save_to(folder: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		return false
	var file := FileAccess.open(_path(folder), FileAccess.WRITE)
	if file == null:
		return false
	var data := {"sound": {"music": clampf(music, 0.0, 1.0), "effects": clampf(effects, 0.0, 1.0), "muted": muted}}
	return file.store_string(JSON.stringify(data, "\t"))


## The loudness a bus gets, in decibels, and whether it is silent.
func music_db() -> float:
	return linear_to_db(maxf(clampf(music, 0.0, 1.0), 0.0001))


func effects_db() -> float:
	return linear_to_db(maxf(clampf(effects, 0.0, 1.0), 0.0001))


func music_is_silent() -> bool:
	return muted or music <= 0.0


func effects_are_silent() -> bool:
	return muted or effects <= 0.0


static func _path(folder: String) -> String:
	return (folder if folder.ends_with("/") else folder + "/") + FILE_NAME


static func _volume(value: Variant, usual: float) -> float:
	if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
		return usual
	return clampf(float(value), 0.0, 1.0)
