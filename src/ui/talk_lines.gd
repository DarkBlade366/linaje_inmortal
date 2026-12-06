class_name TalkLines
extends RefCounted
## What each elder says in the conversations with the player, read from
## data/talks.json. Loading never crashes: problems go to [member errors].

const FILE := "res://data/talks.json"

var errors: PackedStringArray = []

var _lines: Dictionary = {}


static func load_from_file(path: String = FILE) -> TalkLines:
	var talks := TalkLines.new()
	if not FileAccess.file_exists(path):
		talks.errors.append("file not found: %s" % path)
		return talks
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		talks.errors.append("%s must hold an object" % path)
		return talks
	for kind in range(1, FamilyMember.ELDER_KEYS.size()):
		var key := FamilyMember.ELDER_KEYS[kind]
		var list: Variant = json.data.get(key)
		if typeof(list) != TYPE_ARRAY or (list as Array).is_empty():
			talks.errors.append("talks: '%s' must be a non-empty list of texts" % key)
			continue
		for line: Variant in list:
			if typeof(line) != TYPE_STRING or (line as String).is_empty():
				talks.errors.append("talks: '%s' must be a non-empty list of texts" % key)
				break
		talks._lines[kind] = list
	return talks


func is_valid() -> bool:
	return errors.is_empty()


func count(elder: FamilyMember.Elder) -> int:
	return (_lines.get(elder, []) as Array).size()


## What that elder says in their conversation number [param talk] (from 1).
## Past the last one they repeat it.
func line(elder: FamilyMember.Elder, talk: int) -> String:
	var list: Array = _lines.get(elder, [])
	if list.is_empty():
		return ""
	return list[clampi(talk, 1, list.size()) - 1]
