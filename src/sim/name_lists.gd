class_name NameLists
extends RefCounted
## Surnames and given names to suggest, read from data/names.json.
## Loading never crashes: problems go to [member errors].

var family: PackedStringArray = []
var given_female: PackedStringArray = []
var given_male: PackedStringArray = []
## Every given name, the ones for women first. Used to suggest the player's.
var given: PackedStringArray = []
var errors: PackedStringArray = []


static func load_from_file(path: String) -> NameLists:
	var lists := NameLists.new()
	var json := JSON.new()
	if not FileAccess.file_exists(path):
		lists.errors.append("file not found: %s" % path)
		return lists
	if json.parse(FileAccess.get_file_as_string(path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		lists.errors.append("%s must hold an object with 'family', 'given_female' and 'given_male'" % path)
		return lists
	return from_dict(json.data)


static func from_dict(data: Dictionary) -> NameLists:
	var lists := NameLists.new()
	lists.family = lists._read(data, "family")
	lists.given_female = lists._read(data, "given_female")
	lists.given_male = lists._read(data, "given_male")
	lists.given = lists.given_female + lists.given_male
	return lists


## A name from each list. The same dice give the same names.
func suggest(dice: Dice) -> PackedStringArray:
	return [_pick(given, dice), _pick(family, dice)]


func _pick(names: PackedStringArray, dice: Dice) -> String:
	if names.is_empty():
		return ""
	return names[mini(int(dice.roll() * names.size()), names.size() - 1)]


func _read(data: Dictionary, key: String) -> PackedStringArray:
	var names: PackedStringArray = []
	var raw: Variant = data.get(key)
	if typeof(raw) != TYPE_ARRAY or (raw as Array).is_empty():
		errors.append("names: '%s' must be a non-empty list" % key)
		return names
	for entry: Variant in raw:
		if typeof(entry) != TYPE_STRING or GameState.clean_name(entry) != entry:
			errors.append("names: '%s' has a name that cannot be used: %s" % [key, str(entry)])
		else:
			names.append(entry)
	return names
