class_name Story
extends RefCounted
## The written story, read from data/story.json.
## Loading never crashes: problems go to [member errors].

## Pages shown once, when a new game begins.
var opening: Array[StoryPage] = []
## The moments told while playing, by their id (see [ChapterRules]).
var moments: Dictionary[String, StoryMoment] = {}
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
	story._read_moments(data.get("moments"))
	return story


## The moment with that id, or null.
func moment(id: String) -> StoryMoment:
	return moments.get(id)


# Every moment the game can bring needs its title and its pages.
func _read_moments(raw: Variant) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("story: 'moments' must be an object")
		return
	for id in ChapterRules.MOMENTS:
		var where := "story.moments.%s" % id
		var entry: Variant = raw.get(id)
		if typeof(entry) != TYPE_DICTIONARY:
			errors.append("%s: must be an object" % where)
			continue
		var told := StoryMoment.new()
		told.id = id
		var title: Variant = entry.get("title")
		if typeof(title) != TYPE_STRING or (title as String).strip_edges().is_empty():
			errors.append("%s: 'title' must be a non-empty text" % where)
		else:
			told.title = title
		told.pages = _read_texts(entry.get("pages"), "%s: 'pages'" % where, true)
		if entry.has("pages_paid"):
			told.pages_paid = _read_texts(entry.get("pages_paid"), "%s: 'pages_paid'" % where, true)
		moments[id] = told


func _read_texts(raw: Variant, where: String, required: bool) -> Array[String]:
	var texts: Array[String] = []
	if typeof(raw) != TYPE_ARRAY or (required and (raw as Array).is_empty()):
		errors.append("%s must be a non-empty list of texts" % where)
		return texts
	for entry: Variant in raw:
		if typeof(entry) != TYPE_STRING or (entry as String).strip_edges().is_empty():
			errors.append("%s must be a non-empty list of texts" % where)
			return []
		texts.append(entry)
	return texts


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
	var picture := str(raw.get("picture"))
	if not picture in StoryPage.PICTURE_KEYS:
		errors.append("%s: 'picture' must be one of %s" % [where, ", ".join(StoryPage.PICTURE_KEYS)])
	else:
		page.picture = picture
	if raw.has("pan"):
		var pan: Variant = _read_pair(raw.get("pan"), 0.0, 1.0)
		if pan == null:
			errors.append("%s: 'pan' must be two numbers from 0 to 1" % where)
		else:
			page.pan = pan
	if raw.has("zoom"):
		var zoom: Variant = _read_pair(raw.get("zoom"), 1.0, StoryPage.ZOOM_MAX)
		if zoom == null:
			errors.append("%s: 'zoom' must be two numbers from 1 to %s" % [where, StoryPage.ZOOM_MAX])
		else:
			page.zoom = zoom
	if raw.has("spark"):
		page.spark = _read_texts(raw.get("spark"), where + ".spark", true)
	opening.append(page)


## Two numbers within [low, high], as a Vector2; null when they are not.
func _read_pair(raw: Variant, low: float, high: float) -> Variant:
	if typeof(raw) != TYPE_ARRAY or (raw as Array).size() != 2:
		return null
	for value: Variant in raw:
		if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
			return null
		if float(value) < low or float(value) > high:
			return null
	return Vector2(float(raw[0]), float(raw[1]))
