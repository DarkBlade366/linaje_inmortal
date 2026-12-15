class_name SoundSettings
extends RefCounted
## How loud the player wants the game. It belongs to the device, not to the
## game being played: starting over does not touch it.

const FILE_NAME := "settings.json"
const DEFAULT_MUSIC := 0.43
const DEFAULT_EFFECTS := 0.8
const DEFAULT_GENERAL := 1.0

## From 0 (silent) to 1. What is heard is the general volume times that of
## the music or of the effects.
var general: float = DEFAULT_GENERAL
var music: float = DEFAULT_MUSIC
var effects: float = DEFAULT_EFFECTS
## Silence for everything (the general row), and for each row on its own.
## Silencing keeps the volume, so it comes back where it was.
var muted: bool = false
var music_muted: bool = false
var effects_muted: bool = false
## Whether the guide spark explains what is new (Menú). Off, it only speaks
## of what asks for a decision.
var guide: bool = true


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
	settings.general = _volume((sound as Dictionary).get("general"), DEFAULT_GENERAL)
	settings.music = _volume((sound as Dictionary).get("music"), DEFAULT_MUSIC)
	settings.effects = _volume((sound as Dictionary).get("effects"), DEFAULT_EFFECTS)
	# Settings written before the rows had their own silence only have
	# "muted", which was silence for everything: it still is.
	settings.muted = _flag((sound as Dictionary).get("muted"))
	settings.music_muted = _flag((sound as Dictionary).get("music_muted"))
	settings.effects_muted = _flag((sound as Dictionary).get("effects_muted"))
	var guide: Variant = parsed.get("guide")
	if typeof(guide) == TYPE_DICTIONARY and typeof((guide as Dictionary).get("on")) == TYPE_BOOL:
		settings.guide = (guide as Dictionary)["on"]
	return settings


## Writes the settings. Returns false when the file could not be written.
func save_to(folder: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		return false
	var file := FileAccess.open(_path(folder), FileAccess.WRITE)
	if file == null:
		return false
	var data := {"sound": {
		"general": clampf(general, 0.0, 1.0),
		"music": clampf(music, 0.0, 1.0),
		"effects": clampf(effects, 0.0, 1.0),
		"muted": muted,
		"music_muted": music_muted,
		"effects_muted": effects_muted,
	}, "guide": {"on": guide}}
	return file.store_string(JSON.stringify(data, "\t"))


## The loudness a bus gets, in decibels, and whether it is silent.
func music_db() -> float:
	return linear_to_db(maxf(_heard(music), 0.0001))


func effects_db() -> float:
	return linear_to_db(maxf(_heard(effects), 0.0001))


func music_is_silent() -> bool:
	return muted or music_muted or _heard(music) <= 0.0


func effects_are_silent() -> bool:
	return muted or effects_muted or _heard(effects) <= 0.0


func _heard(volume: float) -> float:
	return clampf(general, 0.0, 1.0) * clampf(volume, 0.0, 1.0)


static func _path(folder: String) -> String:
	return (folder if folder.ends_with("/") else folder + "/") + FILE_NAME


static func _flag(value: Variant) -> bool:
	return value if typeof(value) == TYPE_BOOL else false


static func _volume(value: Variant, usual: float) -> float:
	if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
		return usual
	return clampf(float(value), 0.0, 1.0)
