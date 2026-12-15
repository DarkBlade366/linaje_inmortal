class_name TestTables
extends RefCounted
## Tables for tests that the real data no longer gives.


## The real plane with its second realm still unwritten: the stages taken
## out, its names kept. Every realm of data/mortal_plane.json has content
## now, but the game still has to behave in a realm that has none.
static func with_empty_second_realm() -> RealmTable:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/mortal_plane.json"))
	var second: Dictionary = raw.realms[1]
	var names: Array = []
	for stage: Dictionary in second.stages:
		names.append(stage.name)
	second.stages = []
	second.stage_names = names
	raw.realms.resize(2)
	return RealmTable.from_dict(raw)
