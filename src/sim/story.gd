class_name Story
extends RefCounted
## The written story, read from data/story.json.
## Loading never crashes: problems go to [member errors].

## Pages shown once, when a new game begins.
var opening: Array[StoryPage] = []
var errors: PackedStringArray = []


static func load_from_file(path: String) -> Story:
	var story := Story.new()
	var json := JSON.new()
	if not FileAccess.file_exists(path):
		story.errors.append("file not found: %s" % path)
		return story
	if json.parse(FileAccess.get_file_as_string(path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		story.errors.append("%s must hold an object" % path)
		return story
	return from_dict(json.data)


static func from_dict(data: Dictionary) -> Story:
	var story := Story.new()
	var raw: Variant = data.get("opening")
	if typeof(raw) != TYPE_ARRAY or (raw as Array).is_empty():
		story.errors.append("story: 'opening' must be a non-empty list")
		return story
	for index in range((raw as Array).size()):
		story._read_page(raw[index], "story.opening[%d]" % index)
	return story


func _read_page(raw: Variant, where: String) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("%s: must be an object" % where)
		return
	var page := StoryPage.new()
	var text: Variant = raw.get("text")
	if typeof(text) != TYPE_STRING or (text as String).strip_edges().is_empty():
		errors.append("%s: 'text' must be a non-empty text" % where)
	else:
		page.text = text
	var lamp := StoryPage.LAMP_KEYS.find(str(raw.get("lamp")))
	if lamp == -1:
		errors.append("%s: 'lamp' must be one of %s" % [where, ", ".join(StoryPage.LAMP_KEYS)])
	else:
		page.lamp = lamp as StoryPage.Lamp
	var old_lamp := StoryPage.OLD_LAMP_KEYS.find(str(raw.get("old_lamp")))
	if old_lamp == -1:
		errors.append("%s: 'old_lamp' must be one of %s" % [where, ", ".join(StoryPage.OLD_LAMP_KEYS)])
	else:
		page.old_lamp = old_lamp as StoryPage.OldLamp
	opening.append(page)
