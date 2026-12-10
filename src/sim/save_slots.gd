class_name SaveSlots
extends RefCounted
## The three save slots: each one is a folder with its own save and backup.
## A small file next to them remembers which slot was played last, and the
## place of the game each slot was left in.
##
## Before slots existed the save lived straight in the root folder. That save
## is moved into slot 1 the first time; see [method move_old_save].

const COUNT := 3
const FOLDER_NAME := "slots"
const INDEX_NAME := "slots.json"

var _root: String
var _codec: SaveCodec


func _init(root: String = "user://", codec: SaveCodec = null) -> void:
	_root = root if root.ends_with("/") else root + "/"
	_codec = codec if codec != null else SaveCodec.new()


func is_slot(slot: int) -> bool:
	return slot >= 1 and slot <= COUNT


## The folder of a slot, or "" when there is no such slot.
func folder(slot: int) -> String:
	if not is_slot(slot):
		return ""
	return "%s%s/%d/" % [_root, FOLDER_NAME, slot]


## The store that reads and writes a slot, or null when there is no such slot.
func store(slot: int) -> SaveStore:
	if not is_slot(slot):
		return null
	return SaveStore.new(folder(slot), _codec)


## What a slot holds. Changes no file.
func summary(slot: int) -> SlotSummary:
	var result := SlotSummary.new()
	result.slot = slot
	if not is_slot(slot):
		return result
	var read := store(slot).peek()
	match read.status:
		LoadResult.Status.NEWER_VERSION:
			result.status = SlotSummary.Status.NEWER_VERSION
		LoadResult.Status.CORRUPT:
			result.status = SlotSummary.Status.DAMAGED
		LoadResult.Status.OK, LoadResult.Status.RECOVERED_FROM_BACKUP:
			if read.state.begun:
				result.status = SlotSummary.Status.READY if read.status == LoadResult.Status.OK else SlotSummary.Status.RECOVERED
				result.player_name = read.state.player_full_name()
				result.realm_order = read.state.character.realm_order
				result.stage = read.state.character.stage
				result.saved_at = read.state.saved_at
	return result


## The summaries of every slot, in order.
func summaries() -> Array[SlotSummary]:
	var all: Array[SlotSummary] = []
	for slot in range(1, COUNT + 1):
		all.append(summary(slot))
	return all


## The slot played last, or 0 when none is remembered.
func last_slot() -> int:
	var value: Variant = _index().get("last", 0)
	if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
		return 0
	var slot := int(value)
	return slot if is_slot(slot) and float(slot) == float(value) else 0


## The slot to open when the game starts: the one played last; if none is
## remembered, the first with a game that can be played; otherwise slot 1.
func slot_to_open() -> int:
	var last := last_slot()
	if last > 0:
		return last
	for summary in summaries():
		if summary.is_playable():
			return summary.slot
	return 1


## True when no slot holds anything: no game, nothing damaged, nothing from
## a newer version.
func all_empty() -> bool:
	for summary in summaries():
		if summary.status != SlotSummary.Status.EMPTY:
			return false
	return true


## The place of the game a slot was left in (its id on the bar), or "" when
## none is remembered.
func place(slot: int) -> String:
	if not is_slot(slot):
		return ""
	var places: Variant = _index().get("places", {})
	if typeof(places) != TYPE_DICTIONARY:
		return ""
	var value: Variant = places.get(str(slot), "")
	return value if typeof(value) == TYPE_STRING else ""


## Remembers the place of the game a slot was left in. False when there is no
## such slot or the file could not be written.
func remember_place(slot: int, place_id: String) -> bool:
	if not is_slot(slot):
		return false
	if place(slot) == place_id:
		return true
	var places := _places()
	places[str(slot)] = place_id
	return _write_index(last_slot(), places)


## Remembers the slot played last. False when there is no such slot or the
## file could not be written.
func remember(slot: int) -> bool:
	if not is_slot(slot):
		return false
	return _write_last(slot)


## Deletes the game in a slot (its damaged files set aside are kept). If it
## was the slot played last, no slot is remembered any more.
func erase(slot: int) -> bool:
	if not is_slot(slot):
		return false
	store(slot).erase()
	var places := _places()
	var had_place := places.erase(str(slot))
	if last_slot() == slot:
		_write_index(0, places)
	elif had_place:
		_write_index(last_slot(), places)
	return true


## Moves a save from before slots existed into slot 1. Each file moves only if
## slot 1 does not already have one of that name, so nothing is overwritten,
## and a move cut halfway finishes the next time. Remembers slot 1 if no slot
## was remembered. Returns true when something was moved.
func move_old_save() -> bool:
	var target := folder(1)
	var moved := false
	for file_name: String in [SaveStore.SAVE_NAME, SaveStore.BACKUP_NAME]:
		var old_path := _root + file_name
		if not FileAccess.file_exists(old_path) or FileAccess.file_exists(target + file_name):
			continue
		if DirAccess.make_dir_recursive_absolute(target) != OK:
			return moved
		if DirAccess.rename_absolute(old_path, target + file_name) == OK:
			moved = true
	if moved and last_slot() == 0:
		_write_last(1)
	return moved


# What the small file says, or nothing when it is missing or cannot be read.
func _index() -> Dictionary:
	var path := _root + INDEX_NAME
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return {}
	return json.data


# The places remembered, keeping only those that make sense.
func _places() -> Dictionary:
	var places: Variant = _index().get("places", {})
	var kept := {}
	if typeof(places) != TYPE_DICTIONARY:
		return kept
	for key: Variant in places:
		if typeof(key) == TYPE_STRING and is_slot(int(key)) and str(int(key)) == key and typeof(places[key]) == TYPE_STRING:
			kept[key] = places[key]
	return kept


func _write_last(slot: int) -> bool:
	return _write_index(slot, _places())


func _write_index(slot: int, places: Dictionary) -> bool:
	if DirAccess.make_dir_recursive_absolute(_root) != OK:
		return false
	var file := FileAccess.open(_root + INDEX_NAME, FileAccess.WRITE)
	if file == null:
		return false
	var content := {"last": slot}
	if not places.is_empty():
		content["places"] = places
	var stored := file.store_string(JSON.stringify(content))
	file.close()
	return stored
