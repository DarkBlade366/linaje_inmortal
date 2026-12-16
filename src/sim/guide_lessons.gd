class_name GuideLessons
extends RefCounted
## What the guide spark explains, read from data/guide.json: each lesson, when
## it comes, how urgent it is, what it says and what each line points at.
## Loading never crashes: problems go to [member errors].

enum Kind { EXPLAIN, WHISPER }

## A line once its numbers are filled must fit this many letters.
const MAX_LETTERS := 110
## Happenings that bring a lesson, besides "start", "chain", "open:<key>",
## "enter:<place>" and "again:<place>".
const HAPPENINGS: Array[String] = [
	"stage_up", "insight", "bottleneck", "tide_good", "tide_bad",
	"card:building", "card:person", "places_menu", "sheet", "injury",
	"hall_repaired", "event", "merchant", "story_moment", "return", "why_not",
	"task_grid", "elder_refuses", "tab:dealing", "pact_shown", "stream",
	"kin_asks", "duel", "breakthrough_lost", "breakthrough_won", "realm", "old_game",
]
## The places a lesson can wait for.
const PLACES: Array[String] = ["cultivation", "family", "hall", "storage", "valley", "notices"]
## What a line can ask the player to do before it goes on, besides
## "enter:<place>" (a place of PLACES, or "map" for the valley): what the
## game reports to GuideDirector.done.
const ACTIONS: Array[String] = [
	"map:move", "card:building", "path:open", "path:closed",
	"info:speed", "info:details", "info:power", "info:closed",
	"circuit:touch", "circuit:lap", "circuit:breathe",
	"group", "sheet", "medal", "tab:task", "tab:character", "tab:flame", "tab:dealing",
	"recognize", "notices:open", "valley:shen", "storage:tile",
]
## The urgency of a lesson: 1 first launch, 2 a decision, 3 something opens,
## 4 a first visit, 5 a whisper. Lower comes first.
const PRIORITY_LOWEST := 1
const PRIORITY_HIGHEST := 5

## One lesson.
class Lesson:
	var id: String = ""
	## How the menu names it ("Reconocer"); its id when the file gives none.
	var title: String = ""
	var kind: Kind = Kind.EXPLAIN
	var when: String = ""
	var priority: int = 4
	## The lesson told right after this one, or "".
	var then: String = ""
	## What each line says, with {keys} for numbers of the game.
	var lines: Array[String] = []
	## What each line points at ("" for nothing in particular).
	var targets: Array[String] = []
	## What the player must do before each line goes on ("" for a touch).
	var actions: Array[String] = []

var lessons: Dictionary[String, Lesson] = {}
## The ids in the order of the file.
var order: Array[String] = []
var errors: PackedStringArray = []
# Each lesson's head (head_of), found once.
var _heads: Dictionary[String, String] = {}


static func load_from_file(path: String) -> GuideLessons:
	var guide := GuideLessons.new()
	if not FileAccess.file_exists(path):
		guide.errors.append("file not found: %s" % path)
		return guide
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		guide.errors.append("%s must hold an object" % path)
		return guide
	return from_dict(json.data)


static func from_dict(data: Dictionary) -> GuideLessons:
	var guide := GuideLessons.new()
	var raw: Variant = data.get("lessons")
	if typeof(raw) != TYPE_DICTIONARY or (raw as Dictionary).is_empty():
		guide.errors.append("guide: 'lessons' must be a non-empty object")
		return guide
	for id: Variant in raw:
		guide._read(str(id), raw[id])
	for id in guide.order:
		var then := guide.lessons[id].then
		if not then.is_empty() and not guide.lessons.has(then):
			guide.errors.append("guide.%s: 'then' names no lesson: %s" % [id, then])
	return guide


## The lesson with that id, or null.
func lesson(id: String) -> Lesson:
	return lessons.get(id)


## The lessons that come with [param when], in the order of the file.
func coming_with(when: String) -> Array[String]:
	var found: Array[String] = []
	for id in order:
		if lessons[id].when == when:
			found.append(id)
	return found


## The opening: the lessons a new game starts with and those that follow on
## from them ("then"), in order. While one of them is told the spark leads:
## the player can only do what it asks, or skip the rest.
func opening() -> Array[String]:
	var found: Array[String] = []
	for id in coming_with("start"):
		var next := id
		while not next.is_empty() and lessons.has(next) and not found.has(next):
			found.append(next)
			next = lessons[next].then
	return found


## The lesson the chain holding [param id] starts from: following "then"
## back until no lesson leads to it. A lesson outside any chain is its own.
func head_of(id: String) -> String:
	if _heads.is_empty():
		for other in order:
			var at := other
			var walked: Array[String] = [at]
			while true:
				var before := _first_before(at)
				if before.is_empty() or walked.has(before):
					break
				walked.append(before)
				at = before
			_heads[other] = at
	return _heads.get(id, id)


## The chain [param id] belongs to, from its head, in order.
func tour_of(id: String) -> Array[String]:
	var found: Array[String] = []
	var next := head_of(id)
	while not next.is_empty() and lessons.has(next) and not found.has(next):
		found.append(next)
		next = lessons[next].then
	return found


## Whether telling [param id] leads the game: it belongs to the opening or to
## the tour of what a stage opens (a chain that starts when something opens).
## While it leads the player can only do what it asks, or skip the rest.
func leads(id: String) -> bool:
	var head := lesson(head_of(id))
	return head != null and (head.when == "start" or head.when.begins_with("open:"))


## [param text] with each {key} replaced by its value in [param values]; a
## key with no value stays as it is (and a test finds it).
static func fill(text: String, values: Dictionary) -> String:
	var filled := text
	for key: Variant in values:
		filled = filled.replace("{%s}" % key, str(values[key]))
	return filled


## Whether [param action] is something a line can wait for the player to do
## ("" asks nothing).
static func is_known_action(action: String) -> bool:
	if action.is_empty() or action in ACTIONS:
		return true
	return action.begins_with("enter:") and (action.trim_prefix("enter:") in PLACES or action == "enter:map")


## Whether [param when] is a moment a lesson can come with.
static func is_known_when(when: String) -> bool:
	if when in ["start", "chain"] or when in HAPPENINGS:
		return true
	if when.begins_with("open:"):
		return when.trim_prefix("open:") in Unlocks.KEYS
	for prefix: String in ["enter:", "again:"]:
		if when.begins_with(prefix):
			return when.trim_prefix(prefix) in PLACES
	return false


func _read(id: String, raw: Variant) -> void:
	var where := "guide.%s" % id
	if typeof(raw) != TYPE_DICTIONARY:
		errors.append("%s: must be an object" % where)
		return
	var entry := raw as Dictionary
	var read := Lesson.new()
	read.id = id
	read.title = str(entry.get("title", id))
	match entry.get("kind"):
		"explain":
			read.kind = Kind.EXPLAIN
		"whisper":
			read.kind = Kind.WHISPER
		_:
			errors.append("%s: 'kind' must be explain or whisper" % where)
			return
	var when: Variant = entry.get("when")
	if typeof(when) != TYPE_STRING or not is_known_when(when):
		errors.append("%s: 'when' is not a moment the game knows: %s" % [where, str(when)])
		return
	read.when = when
	var priority: Variant = entry.get("priority")
	if typeof(priority) not in [TYPE_INT, TYPE_FLOAT] or float(priority) != floorf(float(priority)) \
			or int(priority) < PRIORITY_LOWEST or int(priority) > PRIORITY_HIGHEST:
		errors.append("%s: 'priority' must be a whole number from %d to %d" % [where, PRIORITY_LOWEST, PRIORITY_HIGHEST])
		return
	read.priority = int(priority)
	var then: Variant = entry.get("then", "")
	if typeof(then) != TYPE_STRING:
		errors.append("%s: 'then' must be a text" % where)
		return
	read.then = then
	var lines: Variant = entry.get("lines")
	if typeof(lines) != TYPE_ARRAY or (lines as Array).is_empty():
		errors.append("%s: 'lines' must be a non-empty list" % where)
		return
	for index in range((lines as Array).size()):
		var line: Variant = lines[index]
		var say: Variant = line.get("say") if typeof(line) == TYPE_DICTIONARY else null
		if typeof(say) != TYPE_STRING or (say as String).strip_edges().is_empty():
			errors.append("%s.lines[%d]: 'say' must be a non-empty text" % [where, index])
			return
		var action := str(line.get("do", ""))
		if not is_known_action(action):
			errors.append("%s.lines[%d]: 'do' is not something the game reports: %s" % [where, index, action])
			return
		read.lines.append(say)
		read.targets.append(str(line.get("at", "")))
		read.actions.append(action)
	if read.kind == Kind.WHISPER and read.lines.size() != 1:
		errors.append("%s: a whisper says one line" % where)
		return
	lessons[id] = read
	order.append(id)


# The lesson whose "then" is [param id], or "".
func _first_before(id: String) -> String:
	for other in order:
		if lessons[other].then == id:
			return other
	return ""
