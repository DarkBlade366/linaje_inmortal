class_name SoundBoard
extends Node
## Every sound of the game goes through here: a cue is asked for by name and
## this decides what is heard and how loud.
##
## A cue plays the file of its name in res://assets/sounds/ (.ogg or .wav)
## when there is one. Until then it plays a few notes made by [ToneMaker].

const SOUNDS_FOLDER := "res://assets/sounds/"
const MUSIC_FOLDER := "res://assets/music/"
const EXTENSIONS: Array[String] = ["ogg", "wav", "mp3"]
const BUS_MUSIC := "Music"
const BUS_EFFECTS := "Effects"
const VOICES := 6
## The music is a bed under everything: this far below the effects even with
## its row at full, so it is always soft.
const MUSIC_BED_DB := -14.0
const REMEMBERED := 32

## The cues and the notes that stand in for them: [hertz, seconds, loudness].
const CUES: Dictionary[String, Array] = {
	"button": [[660.0, 0.05, 0.25]],
	"panel": [[392.0, 0.12, 0.3], [523.25, 0.16, 0.3]],
	"touch_perfect": [[1046.5, 0.16, 0.55]],
	"touch_good": [[784.0, 0.14, 0.45]],
	"touch_miss": [[196.0, 0.12, 0.35]],
	"lap_good": [[784.0, 0.1, 0.45], [1046.5, 0.1, 0.45], [1318.5, 0.28, 0.5]],
	"stage_up": [[523.25, 0.14, 0.55], [659.25, 0.14, 0.55], [784.0, 0.14, 0.55], [1046.5, 0.5, 0.6]],
	"breakthrough_won": [[392.0, 0.18, 0.6], [523.25, 0.18, 0.6], [659.25, 0.18, 0.6], [784.0, 0.18, 0.6], [1046.5, 0.9, 0.7]],
	"breakthrough_lost": [[392.0, 0.25, 0.5], [311.13, 0.25, 0.5], [233.08, 0.7, 0.5]],
	"coins": [[1318.5, 0.06, 0.4], [1568.0, 0.06, 0.4], [1318.5, 0.12, 0.35]],
	"event": [[587.33, 0.16, 0.45], [0.0, 0.05, 0.0], [587.33, 0.3, 0.45]],
	"moment": [[293.66, 0.5, 0.5], [440.0, 0.9, 0.45]],
	"duel_won": [[523.25, 0.12, 0.6], [783.99, 0.12, 0.6], [1046.5, 0.6, 0.65]],
	"duel_lost": [[220.0, 0.2, 0.55], [164.81, 0.6, 0.55]],
	"heal": [[659.25, 0.2, 0.4], [880.0, 0.4, 0.4]],
	"recognize": [[880.0, 0.12, 0.45], [1174.66, 0.4, 0.45]],
	"title_bell": [[130.81, 1.6, 0.5]],
	"lamp_light": [[349.23, 0.3, 0.4]],
	"lamp_crackle": [[311.13, 0.08, 0.3], [0.0, 0.06, 0.0], [349.23, 0.1, 0.3]],
	"spark_chime": [[1567.98, 0.5, 0.35], [2349.32, 0.7, 0.25]],
}

## The board in use, if any: screens ask for cues through [method cue] and
## need not know whether there is one.
static var current: SoundBoard

var settings := SoundSettings.new()
## The cues asked for lately, oldest first. For tests and for looking into
## what was heard.
var heard: Array[String] = []
## The music playing now: the name of its file without extension, or "".
var music_track: String = ""

var _streams: Dictionary[String, AudioStream] = {}
var _voices: Array[AudioStreamPlayer] = []
var _next_voice: int = 0
var _music: AudioStreamPlayer
## The sound under a scene (the rain of the story): its file in
## res://assets/sounds/ without extension, or "", and how strong, 0 to 1.
var ambience_track: String = ""
var ambience_level: float = 0.0
var _ambience: AudioStreamPlayer


## Asks the board in use for a cue. Does nothing when there is none.
static func cue(cue_name: String) -> void:
	if current != null and is_instance_valid(current):
		current.play(cue_name)


func _ready() -> void:
	_ensure_bus(BUS_MUSIC)
	_ensure_bus(BUS_EFFECTS)
	for _voice in range(VOICES):
		var player := AudioStreamPlayer.new()
		player.bus = BUS_EFFECTS
		add_child(player)
		_voices.append(player)
	_music = AudioStreamPlayer.new()
	_music.bus = BUS_MUSIC
	_music.volume_db = MUSIC_BED_DB
	_music.finished.connect(_loop_music)
	add_child(_music)
	_ambience = AudioStreamPlayer.new()
	_ambience.bus = BUS_EFFECTS
	_ambience.finished.connect(func() -> void:
		if ambience_track != "":
			_ambience.play())
	add_child(_ambience)
	apply(settings)
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


## Plays a cue. Returns false, playing nothing, for a cue that does not exist.
func play(cue_name: String) -> bool:
	if not CUES.has(cue_name):
		return false
	heard.append(cue_name)
	while heard.size() > REMEMBERED:
		heard.pop_front()
	if settings.effects_are_silent() or _voices.is_empty():
		return true
	var player := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	player.stream = stream_of(cue_name)
	player.play()
	return true


## The sound of a cue: its file when there is one, its notes otherwise.
func stream_of(cue_name: String) -> AudioStream:
	if _streams.has(cue_name):
		return _streams[cue_name]
	var stream: AudioStream = _from_file(SOUNDS_FOLDER, cue_name)
	if stream == null:
		stream = ToneMaker.make(CUES[cue_name])
	_streams[cue_name] = stream
	return stream


## True when that cue has a real file and no longer plays stand-in notes.
func has_file(cue_name: String) -> bool:
	return _file_of(SOUNDS_FOLDER, cue_name) != ""


## Plays that track of res://assets/music/ over and over. Returns false,
## leaving silence, when there is no such file. "" stops the music.
func play_music(track: String) -> bool:
	if track == music_track and (track == "" or _music.playing):
		return track != ""
	_music.stop()
	music_track = ""
	if track == "":
		return false
	var stream := _from_file(MUSIC_FOLDER, track)
	if stream == null:
		return false
	_music.stream = stream
	_music.play()
	music_track = track
	return true


## Asks the board in use for a sound under the scene. Does nothing when there
## is none.
static func ambient(track: String, strength: float) -> void:
	if current != null and is_instance_valid(current):
		current.play_ambience(track, strength)


## Plays [param track] of res://assets/sounds/ over and over under the scene,
## as strong as [param strength] (0 to 1); "" or 0 stops it. Returns false,
## leaving silence, when there is no such file.
func play_ambience(track: String, strength: float) -> bool:
	strength = clampf(strength, 0.0, 1.0)
	if track == "" or strength <= 0.0:
		if ambience_track != "":
			_ambience.stop()
		ambience_track = ""
		ambience_level = 0.0
		return false
	if track != ambience_track:
		var stream := _from_file(SOUNDS_FOLDER, track)
		if stream == null:
			return false
		_ambience.stream = stream
		ambience_track = track
		_ambience.play()
	ambience_level = strength
	_ambience.volume_db = linear_to_db(strength)
	return true


## Takes those settings as the ones in use.
func apply(wanted: SoundSettings) -> void:
	settings = wanted
	_set_bus(BUS_MUSIC, settings.music_db(), settings.music_is_silent())
	_set_bus(BUS_EFFECTS, settings.effects_db(), settings.effects_are_silent())


# A track that ended starts again.
func _loop_music() -> void:
	if music_track != "":
		_music.play()


func _set_bus(bus_name: String, decibels: float, silent: bool) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index < 0:
		return
	AudioServer.set_bus_volume_db(index, decibels)
	AudioServer.set_bus_mute(index, silent)


func _ensure_bus(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) >= 0:
		return
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, bus_name)
	AudioServer.set_bus_send(index, "Master")


func _from_file(folder: String, file_name: String) -> AudioStream:
	var path := _file_of(folder, file_name)
	return load(path) as AudioStream if path != "" else null


func _file_of(folder: String, file_name: String) -> String:
	for extension in EXTENSIONS:
		var path := "%s%s.%s" % [folder, file_name, extension]
		if ResourceLoader.exists(path):
			return path
	return ""
