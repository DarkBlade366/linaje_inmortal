class_name GuideBook
extends RefCounted
## Which lessons of the guide spark wait and which were already heard, kept
## in the game's state so a lesson never comes twice and none is lost when the
## game closes. It decides what comes next; the screen decides when (it waits
## for panels to close and leaves room between lessons).
##
## A lesson heard or skipped is never told again on its own. Lessons waiting
## come out by urgency (GuideLessons priority), the oldest first among equals;
## a lesson's "then" comes right after it.

var lessons: GuideLessons
var state: GameState


func _init(guide: GuideLessons, game_state: GameState) -> void:
	lessons = guide
	state = game_state


## Something happened ([param when], as in data/guide.json): the lessons that
## come with it wait their turn, unless heard or waiting already. Returns the
## ones that were added.
func happen(when: String) -> Array[String]:
	var added: Array[String] = []
	for id in lessons.coming_with(when):
		if _wait(id):
			added.append(id)
	return added


## Catches up with the player's progress: every part of the game opened since
## the guide last looked brings its lesson ("open:<key>"), offline too.
func catch_up(rules: GameRules, peak: int) -> Array[String]:
	var added: Array[String] = []
	if peak <= state.guide_peak:
		return added
	for feature: int in Unlocks.Feature.values():
		var opens_at: int = rules.unlock_progress[feature]
		if opens_at > state.guide_peak and opens_at <= peak:
			added.append_array(happen("open:" + Unlocks.KEYS[feature]))
	state.guide_peak = peak
	return added


## Whether any lesson waits; with [param urgent_only], only those that ask
## for a decision or come first (priority 2 or less).
func has_waiting(urgent_only: bool = false, fits: Callable = Callable()) -> bool:
	return not _first(urgent_only, fits).is_empty()


## The lessons waiting, in the order they would come out.
func waiting() -> Array[String]:
	var sorted := state.lessons_waiting.duplicate()
	sorted.sort_custom(_sooner)
	return sorted


## Takes the next lesson to tell out of the queue, or "" when none waits.
## With [param urgent_only] (the guide switched off), only the urgent ones;
## [param fits], if given, says whether a lesson can be told now (a first
## visit only where the player is): those that cannot keep waiting.
func take(urgent_only: bool = false, fits: Callable = Callable()) -> String:
	var id := _first(urgent_only, fits)
	if not id.is_empty():
		state.lessons_waiting.erase(id)
	return id


## The lesson was told (or skipped): it is never told again on its own, and
## the one that follows it, if any, comes next; one of the chain already
## heard is passed over for the next not heard.
func done(id: String) -> void:
	state.lessons_waiting.erase(id)
	if not state.lessons_seen.has(id):
		state.lessons_seen.append(id)
	var told := lessons.lesson(id)
	var next := told.then if told != null else ""
	var passed: Array[String] = [id]
	while not next.is_empty() and was_heard(next) and lessons.lesson(next) != null and not passed.has(next):
		passed.append(next)
		next = lessons.lesson(next).then
	if not next.is_empty() and lessons.lesson(next) != null and not was_heard(next):
		state.lessons_waiting.erase(next)
		state.lessons_waiting.push_front(next)


## The player already did what the lessons of [param when] would explain:
## they are taken as heard.
func used(when: String) -> void:
	for id in lessons.coming_with(when):
		state.lessons_waiting.erase(id)
		if not state.lessons_seen.has(id):
			state.lessons_seen.append(id)


func was_heard(id: String) -> bool:
	return state.lessons_seen.has(id)


## The lessons already heard, in the order of the file: those that can be
## heard again from the menu.
func heard() -> Array[String]:
	var list: Array[String] = []
	for id in lessons.order:
		if was_heard(id):
			list.append(id)
	return list


## A game kept before the spark spoke: what it already knows is taken as
## heard (the start, the places, what is open) so no flood of lessons comes;
## only what opens from now on and what asks for a decision is still told,
## after a single greeting.
func begin_old_game(rules: GameRules, peak: int) -> void:
	if state.guide_begun:
		return
	state.guide_begun = true
	state.guide_peak = peak
	for id in lessons.order:
		var told := lessons.lesson(id)
		# A lesson of a stage's tour waits with the stage that opens it.
		var opens := lessons.lesson(lessons.head_of(id)).when
		if opens.begins_with("open:"):
			var feature := Unlocks.KEYS.find(opens.trim_prefix("open:"))
			if feature >= 0 and rules.unlock_progress[feature] > peak:
				continue
		elif told.priority == 2 or told.when == "old_game" or told.when == "realm":
			continue
		if not state.lessons_seen.has(id):
			state.lessons_seen.append(id)
	happen("old_game")


func _wait(id: String) -> bool:
	if was_heard(id) or state.lessons_waiting.has(id) or lessons.lesson(id) == null:
		return false
	state.lessons_waiting.append(id)
	return true


func _first(urgent_only: bool, fits: Callable = Callable()) -> String:
	var best := ""
	for id in state.lessons_waiting:
		var told := lessons.lesson(id)
		if told == null or was_heard(id):
			continue
		if urgent_only and told.priority > 2:
			continue
		if fits.is_valid() and not bool(fits.call(id)):
			continue
		if best.is_empty() or (_chained(id) and not _chained(best)) \
				or (not _chained(best) and told.priority < lessons.lesson(best).priority):
			best = id
	return best


# A chain's lesson, or one that comes right after a lesson heard ("then"):
# it goes before the rest.
func _chained(id: String) -> bool:
	if lessons.lesson(id).when == "chain":
		return true
	for other in lessons.order:
		if lessons.lesson(other).then == id and was_heard(other):
			return true
	return false


func _sooner(a: String, b: String) -> bool:
	var first := lessons.lesson(a)
	var second := lessons.lesson(b)
	if first == null or second == null:
		return second == null and first != null
	var a_chain := _chained(a)
	var b_chain := _chained(b)
	if a_chain != b_chain:
		return a_chain
	if first.priority != second.priority:
		return first.priority < second.priority
	return state.lessons_waiting.find(a) < state.lessons_waiting.find(b)
