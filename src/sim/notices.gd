class_name Notices
extends RefCounted
## Keeps the player's notices: notes what happened in a stretch of time,
## while playing or while away, gathers what repeats, keeps the last ones
## and lets go of what waited once it is done.
##
## The game takes a [method marks] before the time passes and another after
## it; [method note] compares them with what the time brought.

## How many notices are kept. Older ones that are read and wait for nothing
## go first.
const KEEP := 50


## What can change on its own and is worth telling: how far the player has
## come, the events waiting (by key) and the relatives asking to break
## through. [param asking] are their ids.
static func marks(state: GameState, asking: Array[int]) -> Dictionary:
	var waiting: Array[String] = []
	for event in state.events:
		waiting.append(event_key(event))
	return {"peak": Unlocks.peak_of(state), "events": waiting, "asking": asking.duplicate(), "story": state.story_unread.duplicate()}


## The key of a pending event: its kind and who it is about.
static func event_key(event: PendingEvent) -> String:
	var who: Array[String] = []
	for subject in event.subjects:
		who.append(str(subject))
	return "event:%s:%s" % [event.kind, ",".join(who)]


static func ask_key(member_id: int) -> String:
	return "asks:%d" % member_id


## The key of a moment of the story waiting to be read.
static func story_key(moment: String) -> String:
	return "story:%s" % moment


## The moment of the story a notice waits to be read, or "".
static func moment_of(notice: Notice) -> String:
	return notice.key.trim_prefix("story:") if notice.kind == Notice.STORY else ""


## Notes what the time between [param before] and [param after] brought.
## [param stages] the player rose, [param healed] whether the player's injury
## ended, [param family] what the relatives did, [param at] when, and
## [param rules] which parts of the game are open.
static func note(state: GameState, rules: GameRules, before: Dictionary, after: Dictionary, stages: int, healed: bool, family: FamilyAdvance, at: float) -> void:
	if stages > 0:
		_add(state, Notice.STAGE_UP, at, 0, stages, state.character.stage)
	if healed:
		_add(state, Notice.HEALED, at)
	for feature in Unlocks.Feature.values():
		var opens_at: int = rules.unlock_progress[feature]
		if opens_at > int(before.peak) and opens_at <= int(after.peak):
			_add(state, Notice.OPENED, at, 0, 1, feature)
	if family != null:
		_note_family(state, family, at)
	for key: String in after.events:
		if not before.events.has(key):
			_add(state, Notice.EVENT, at, 0, 1, 0, key)
	for member_id: int in after.asking:
		if not before.asking.has(member_id):
			_add(state, Notice.ASKS, at, member_id, 1, 0, ask_key(member_id))
	# every moment waiting to be read has its notice: those that came now, and
	# those of a game kept before the moments became notices
	for moment: String in after.get("story", []):
		if not _has_key(state, story_key(moment)):
			_add(state, Notice.STORY, at, 0, 1, 0, story_key(moment))
	settle(state, after)
	_trim(state)


## What waited and is done no longer waits: an event decided, a relative who
## no longer asks. It counts as read.
static func settle(state: GameState, now: Dictionary) -> void:
	for notice in state.notices:
		if not notice.pending:
			continue
		var still := false
		if notice.kind == Notice.EVENT:
			still = now.events.has(notice.key)
		elif notice.kind == Notice.ASKS:
			still = now.asking.has(notice.member)
		elif notice.kind == Notice.STORY:
			still = (now.get("story", []) as Array).has(moment_of(notice))
		if not still:
			notice.pending = false
			notice.read = true


## How many are unread, in that section or in all of them (-1).
static func unread(state: GameState, section: int = -1) -> int:
	var count := 0
	for notice in state.notices:
		if not notice.read and (section < 0 or notice.section() == section):
			count += 1
	return count


## The notices of a section: what waits first, then the unread, then the
## read; each part newest first.
static func of_section(state: GameState, section: Notice.Section) -> Array[Notice]:
	var found: Array[Notice] = []
	for notice in state.notices:
		if notice.section() == section:
			found.append(notice)
	found.sort_custom(func(a: Notice, b: Notice) -> bool:
		if a.pending != b.pending:
			return a.pending
		if a.read != b.read:
			return not a.read
		return a.id > b.id)
	return found


## The sections that have anything to show, in their order.
static func sections(state: GameState) -> Array[Notice.Section]:
	var shown: Array[Notice.Section] = []
	for section: Notice.Section in Notice.Section.values():
		for notice in state.notices:
			if notice.section() == section:
				shown.append(section)
				break
	return shown


## Marks one notice as read, once it was opened. What waits stays unread:
## it is done by doing what it asks.
static func mark_read(notice: Notice) -> void:
	if not notice.pending:
		notice.read = true


## Where the event a notice waits for stands among the pending events, or -1
## once it is decided.
static func event_index(state: GameState, notice: Notice) -> int:
	if notice.kind != Notice.EVENT:
		return -1
	for i in state.events.size():
		if event_key(state.events[i]) == notice.key:
			return i
	return -1


## Marks a section's notices as read. Those that wait stay unread: they are
## done by doing what they ask.
static func read_section(state: GameState, section: Notice.Section) -> void:
	for notice in state.notices:
		if notice.section() == section and not notice.pending:
			notice.read = true


## The notices that drop down on their own and have not yet, oldest first;
## from then on they count as dropped.
static func take_drops(state: GameState) -> Array[Notice]:
	var drops: Array[Notice] = []
	for notice in state.notices:
		if notice.pops() and not notice.popped:
			notice.popped = true
			drops.append(notice)
	drops.sort_custom(func(a: Notice, b: Notice) -> bool: return a.id < b.id)
	return drops


# The relatives: each rising or hurt alone is told by name; several at once
# in one notice.
static func _note_family(state: GameState, family: FamilyAdvance, at: float) -> void:
	var risen := family.stages_by_member.keys()
	if risen.size() == 1:
		var member_id: int = risen[0]
		var member := state.member(member_id)
		_add(state, Notice.MEMBER_ROSE, at, member_id, family.stages_by_member[member_id], member.character.stage if member != null else 0)
	elif risen.size() > 1:
		_add(state, Notice.MEMBER_ROSE, at, 0, risen.size())
	if family.injured.size() == 1:
		_add(state, Notice.MEMBER_INJURED, at, family.injured[0])
	elif family.injured.size() > 1:
		_add(state, Notice.MEMBER_INJURED, at, 0, family.injured.size())
	if family.injuries_ended > 0:
		_add(state, Notice.MEMBERS_HEALED, at, 0, family.injuries_ended)
	if family.flames_rose > 0:
		_add(state, Notice.FLAMES_ROSE, at, 0, family.flames_rose)
	if family.flames_fell > 0:
		_add(state, Notice.FLAMES_FELL, at, 0, family.flames_fell)


static func _has_key(state: GameState, key: String) -> bool:
	for notice in state.notices:
		if notice.key == key and notice.pending:
			return true
	return false


static func _add(state: GameState, kind: String, at: float, member_id: int = 0, count: int = 1, number: int = 0, key: String = "") -> void:
	var notice := Notice.new()
	notice.id = state.next_notice_id
	state.next_notice_id += 1
	notice.kind = kind
	notice.member = member_id
	notice.count = count
	notice.number = number
	notice.key = key
	notice.pending = not key.is_empty()
	notice.at = at
	state.notices.append(notice)


# Past KEEP, the oldest that are read and wait for nothing go first; then the
# oldest of the rest. What waits goes last of all.
static func _trim(state: GameState) -> void:
	while state.notices.size() > KEEP:
		var drop := -1
		for pass_index in 3:
			for i in state.notices.size():
				var notice := state.notices[i]
				var fits := (notice.read and not notice.pending) if pass_index == 0 else (not notice.pending if pass_index == 1 else true)
				if fits:
					drop = i
					break
			if drop >= 0:
				break
		state.notices.remove_at(drop)
