extends GutTest
## The record of notices: what a stretch of time brought, gathered, kept and
## let go once done.

const AT := 1796515200.0

var rules: GameRules
var state: GameState


func before_each() -> void:
	rules = GameRules.load_from_file("res://data/rules.json")
	state = GameState.new()
	state.character.stage = 1
	# Everything is open already, unless a test is about what opens.
	state.progress_peak = 9


func _member(id: int, stage: int = 1) -> FamilyMember:
	var member := FamilyMember.new()
	member.id = id
	member.character.name = "Pariente %d" % id
	member.character.stage = stage
	state.family.append(member)
	return member


func _event(kind: String, subjects: Array[int]) -> PendingEvent:
	var event := PendingEvent.new()
	event.kind = kind
	event.subjects = subjects
	return event


# The time passes between two marks, with what it brought.
func _note(before: Dictionary, stages: int = 0, healed: bool = false, family: FamilyAdvance = null, asking: Array[int] = []) -> void:
	Notices.note(state, rules, before, Notices.marks(state, asking), stages, healed, family, AT)


func _kinds() -> Array[String]:
	var kinds: Array[String] = []
	for notice in state.notices:
		kinds.append(notice.kind)
	return kinds


# --- the player --------------------------------------------------------------

func test_rising_a_stage_is_told_with_the_stage_reached_and_drops_down() -> void:
	var before := Notices.marks(state, [])
	state.character.stage = 2
	_note(before, 1)
	assert_eq(_kinds(), [Notice.STAGE_UP] as Array[String])
	var notice := state.notices[0]
	assert_eq(notice.number, 2)
	assert_eq(notice.count, 1)
	assert_eq(notice.section(), Notice.Section.CULTIVATION)
	assert_true(notice.pops())
	assert_false(notice.read)
	assert_false(notice.pending, "it asks for nothing")
	assert_eq(notice.at, AT)


func test_several_stages_at_once_are_one_notice() -> void:
	var before := Notices.marks(state, [])
	state.character.stage = 4
	_note(before, 3)
	assert_eq(state.notices.size(), 1)
	assert_eq(state.notices[0].count, 3)
	assert_eq(state.notices[0].number, 4)


func test_nothing_happening_tells_nothing() -> void:
	var before := Notices.marks(state, [])
	_note(before, 0, false, FamilyAdvance.new())
	assert_eq(state.notices.size(), 0)


func test_the_players_injury_ending_is_told_without_dropping_down() -> void:
	var before := Notices.marks(state, [])
	_note(before, 0, true)
	assert_eq(_kinds(), [Notice.HEALED] as Array[String])
	assert_false(state.notices[0].pops())


# --- what opens --------------------------------------------------------------

func test_each_part_that_opens_is_told_once() -> void:
	state.progress_peak = 1
	var before := Notices.marks(state, [])
	state.character.stage = 4
	_note(before, 3)
	var opened: Array[int] = []
	for notice in state.notices:
		if notice.kind == Notice.OPENED:
			opened.append(notice.number)
			assert_eq(notice.section(), Notice.Section.VALLEY)
			assert_true(notice.pops())
	var expected: Array[int] = []
	for feature in Unlocks.Feature.values():
		var at: int = rules.unlock_progress[feature]
		if at > 1 and at <= 4:
			expected.append(feature)
	assert_false(expected.is_empty(), "the rules open something by stage 4")
	assert_eq(opened, expected)
	# Going on within the same peak opens nothing again.
	var again := Notices.marks(state, [])
	_note(again)
	assert_eq(state.notices.size(), 1 + expected.size())


func test_what_is_open_from_the_start_is_never_told() -> void:
	state.progress_peak = 1
	var before := Notices.marks(state, [])
	state.character.stage = 2
	_note(before, 1)
	for notice in state.notices:
		if notice.kind == Notice.OPENED:
			assert_gt(rules.unlock_progress[notice.number], 1)


func test_coming_back_below_the_peak_opens_nothing() -> void:
	state.progress_peak = 6
	state.character.stage = 4
	var before := Notices.marks(state, [])
	state.character.stage = 5
	_note(before, 1)
	assert_eq(_kinds(), [Notice.STAGE_UP] as Array[String], "all was open already")


# --- the family --------------------------------------------------------------

func test_one_relative_rising_is_told_by_who_and_to_what_stage() -> void:
	_member(4, 3)
	var family := FamilyAdvance.new()
	family.stages_by_member[4] = 1
	_note(Notices.marks(state, []), 0, false, family)
	var notice := state.notices[0]
	assert_eq(notice.kind, Notice.MEMBER_ROSE)
	assert_eq(notice.member, 4)
	assert_eq(notice.number, 3)
	assert_eq(notice.section(), Notice.Section.FAMILY)
	assert_false(notice.pops(), "only counted on the bubble")


func test_several_relatives_rising_are_one_notice() -> void:
	_member(4)
	_member(5)
	_member(6)
	var family := FamilyAdvance.new()
	family.stages_by_member[4] = 1
	family.stages_by_member[5] = 2
	family.stages_by_member[6] = 1
	_note(Notices.marks(state, []), 0, false, family)
	assert_eq(state.notices.size(), 1)
	assert_eq(state.notices[0].member, 0, "about no one alone")
	assert_eq(state.notices[0].count, 3)


func test_injuries_healing_and_flames_are_told_gathered() -> void:
	_member(4)
	_member(5)
	var family := FamilyAdvance.new()
	family.injured.append(4)
	family.injuries_ended = 2
	family.flames_rose = 3
	family.flames_fell = 1
	_note(Notices.marks(state, []), 0, false, family)
	assert_eq(_kinds(), [Notice.MEMBER_INJURED, Notice.MEMBERS_HEALED, Notice.FLAMES_ROSE, Notice.FLAMES_FELL] as Array[String])
	assert_eq(state.notices[0].member, 4)
	assert_eq(state.notices[1].count, 2)
	assert_eq(state.notices[2].count, 3)
	assert_eq(state.notices[3].count, 1)
	family = FamilyAdvance.new()
	family.injured.append(4)
	family.injured.append(5)
	_note(Notices.marks(state, []), 0, false, family)
	assert_eq(state.notices[4].member, 0)
	assert_eq(state.notices[4].count, 2)


# --- what waits ---------------------------------------------------------------

func test_a_new_event_waits_drops_down_and_goes_once_decided() -> void:
	var before := Notices.marks(state, [])
	var event := _event("lost_child", [3] as Array[int])
	state.events.append(event)
	_note(before)
	var notice := state.notices[0]
	assert_eq(notice.kind, Notice.EVENT)
	assert_true(notice.pending)
	assert_true(notice.pops())
	assert_eq(notice.section(), Notice.Section.EVENTS)
	assert_eq(notice.key, Notices.event_key(event))
	# Still there: not told again, still waiting.
	_note(Notices.marks(state, []))
	assert_eq(state.notices.size(), 1)
	assert_true(notice.pending)
	assert_false(notice.read)
	# Decided: it no longer waits and counts as read.
	state.events.clear()
	_note(Notices.marks(state, []))
	assert_false(notice.pending)
	assert_true(notice.read)


func test_two_events_of_one_kind_about_different_people_are_two() -> void:
	var before := Notices.marks(state, [])
	state.events.append(_event("lost_child", [3] as Array[int]))
	state.events.append(_event("lost_child", [4] as Array[int]))
	_note(before)
	assert_eq(state.notices.size(), 2)
	state.events.remove_at(0)
	_note(Notices.marks(state, []))
	assert_false(state.notices[0].pending, "the one decided")
	assert_true(state.notices[1].pending, "the other still waits")


func test_a_relative_asking_to_break_through_waits_until_they_no_longer_ask() -> void:
	_member(7, 9)
	_note(Notices.marks(state, []), 0, false, null, [7] as Array[int])
	var notice := state.notices[0]
	assert_eq(notice.kind, Notice.ASKS)
	assert_eq(notice.member, 7)
	assert_true(notice.pending)
	assert_true(notice.pops())
	_note(Notices.marks(state, [7] as Array[int]), 0, false, null, [7] as Array[int])
	assert_eq(state.notices.size(), 1, "asking still is not asking again")
	_note(Notices.marks(state, [7] as Array[int]))
	assert_false(notice.pending)
	assert_true(notice.read)


# --- reading ------------------------------------------------------------------

func test_unread_is_counted_by_section_and_reading_one_leaves_the_rest() -> void:
	_member(4)
	var family := FamilyAdvance.new()
	family.stages_by_member[4] = 1
	var before := Notices.marks(state, [])
	state.character.stage = 2
	_note(before, 1, false, family)
	assert_eq(Notices.unread(state), 2)
	assert_eq(Notices.unread(state, Notice.Section.CULTIVATION), 1)
	assert_eq(Notices.unread(state, Notice.Section.FAMILY), 1)
	assert_eq(Notices.unread(state, Notice.Section.EVENTS), 0)
	Notices.read_section(state, Notice.Section.FAMILY)
	assert_eq(Notices.unread(state, Notice.Section.FAMILY), 0)
	assert_eq(Notices.unread(state), 1)


func test_reading_a_section_leaves_what_waits_unread() -> void:
	var before := Notices.marks(state, [])
	state.events.append(_event("lost_child", [3] as Array[int]))
	_note(before)
	Notices.read_section(state, Notice.Section.EVENTS)
	assert_eq(Notices.unread(state, Notice.Section.EVENTS), 1, "done by deciding it")


func test_a_section_lists_what_waits_first_then_the_newest() -> void:
	_member(7, 9)
	var family := FamilyAdvance.new()
	family.flames_rose = 1
	_note(Notices.marks(state, []), 0, false, family)
	_note(Notices.marks(state, []), 0, false, null, [7] as Array[int])
	family = FamilyAdvance.new()
	family.flames_fell = 1
	_note(Notices.marks(state, [7] as Array[int]), 0, false, family, [7] as Array[int])
	var kinds: Array[String] = []
	for notice in Notices.of_section(state, Notice.Section.FAMILY):
		kinds.append(notice.kind)
	assert_eq(kinds, [Notice.ASKS, Notice.FLAMES_FELL, Notice.FLAMES_ROSE] as Array[String])


func test_only_sections_with_something_show() -> void:
	assert_eq(Notices.sections(state), [] as Array[Notice.Section])
	var family := FamilyAdvance.new()
	family.flames_rose = 1
	var before := Notices.marks(state, [])
	state.character.stage = 2
	_note(before, 1, false, family)
	assert_eq(Notices.sections(state), [Notice.Section.CULTIVATION, Notice.Section.FAMILY] as Array[Notice.Section])


func test_read_ones_go_below_the_unread() -> void:
	for i in 3:
		var family := FamilyAdvance.new()
		family.flames_rose = 1
		_note(Notices.marks(state, []), 0, false, family)
	var oldest := state.notices[0]
	var newest := state.notices[2]
	Notices.mark_read(newest)
	var order := Notices.of_section(state, Notice.Section.FAMILY)
	assert_eq(order[0], state.notices[1], "the newest unread first")
	assert_eq(order[1], oldest)
	assert_eq(order[2], newest, "read, last")


func test_opening_a_notice_reads_it_but_not_what_waits() -> void:
	var before := Notices.marks(state, [])
	var event := _event("lost_child", [3] as Array[int])
	state.events.append(event)
	_note(before, 0, true)
	var waiting := state.notices[1]
	Notices.mark_read(state.notices[0])
	Notices.mark_read(waiting)
	assert_true(state.notices[0].read)
	assert_false(waiting.read, "done by deciding it")
	assert_eq(Notices.event_index(state, waiting), 0)
	assert_eq(Notices.event_index(state, state.notices[0]), -1, "not an event")
	state.events.clear()
	assert_eq(Notices.event_index(state, waiting), -1, "decided")


func test_what_drops_down_does_so_once_oldest_first() -> void:
	var family := FamilyAdvance.new()
	family.flames_rose = 1
	var before := Notices.marks(state, [])
	state.character.stage = 2
	_note(before, 1, false, family)
	before = Notices.marks(state, [])
	state.events.append(_event("lost_child", [3] as Array[int]))
	_note(before)
	var drops := Notices.take_drops(state)
	assert_eq(drops.size(), 2, "the stage and the event, not the flame")
	assert_eq(drops[0].kind, Notice.STAGE_UP)
	assert_eq(drops[1].kind, Notice.EVENT)
	assert_eq(Notices.take_drops(state).size(), 0, "never twice")


# --- keeping -----------------------------------------------------------------

func test_ids_grow_and_never_repeat() -> void:
	for i in 3:
		_note(Notices.marks(state, []), 0, true)
	assert_eq(state.notices[0].id, 1)
	assert_eq(state.notices[2].id, 3)
	assert_eq(state.next_notice_id, 4)


func test_past_the_limit_the_oldest_read_go_first_and_what_waits_stays() -> void:
	var before := Notices.marks(state, [])
	state.events.append(_event("lost_child", [3] as Array[int]))
	_note(before)
	var waiting := state.notices[0]
	for i in Notices.KEEP - 1:
		_note(Notices.marks(state, []), 0, true)
	assert_eq(state.notices.size(), Notices.KEEP)
	# The second oldest is read: it goes before older unread ones.
	state.notices[5].read = true
	var read_id := state.notices[5].id
	_note(Notices.marks(state, []), 0, true)
	assert_eq(state.notices.size(), Notices.KEEP)
	for notice in state.notices:
		assert_ne(notice.id, read_id, "the read one went")
	# Many more: the unread go oldest first, but never what waits.
	for i in Notices.KEEP:
		_note(Notices.marks(state, []), 0, true)
	assert_eq(state.notices.size(), Notices.KEEP)
	assert_true(state.notices.has(waiting), "still waiting, still kept")
	assert_eq(state.notices[0], waiting)


# --- the moments of the story --------------------------------------------------

func test_a_moment_that_comes_waits_in_its_own_section_and_drops_down() -> void:
	var before := Notices.marks(state, [])
	state.story_unread.append("uncles_challenge")
	_note(before)
	assert_eq(_kinds(), [Notice.STORY] as Array[String])
	var notice := state.notices[0]
	assert_true(notice.pending, "it waits to be read")
	assert_eq(notice.section(), Notice.Section.STORY)
	assert_true(notice.pops())
	assert_eq(Notices.moment_of(notice), "uncles_challenge")


func test_a_moment_read_waits_no_more_and_is_noted_once() -> void:
	var before := Notices.marks(state, [])
	state.story_unread.append("uncles_challenge")
	_note(before)
	_note(Notices.marks(state, []))
	assert_eq(state.notices.size(), 1, "not noted again while it waits")
	state.story_unread.clear()
	_note(Notices.marks(state, []))
	assert_false(state.notices[0].pending)
	assert_true(state.notices[0].read)


func test_a_moment_waiting_in_an_older_game_gets_its_notice() -> void:
	# kept before the moments became notices: unread, but never noted
	state.story_unread.append("stream_cut")
	_note(Notices.marks(state, []))
	assert_eq(_kinds(), [Notice.STORY] as Array[String])
	assert_eq(Notices.moment_of(state.notices[0]), "stream_cut")


func test_only_a_story_notice_names_a_moment() -> void:
	var before := Notices.marks(state, [])
	_note(before, 1)
	assert_eq(Notices.moment_of(state.notices[0]), "", "a stage notice has no moment")
