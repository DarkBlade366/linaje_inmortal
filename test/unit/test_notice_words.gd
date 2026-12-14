extends GutTest
## What each notice says, and where it leads.

var state: GameState


func before_each() -> void:
	state = GameState.new()


func _notice(kind: String, member := 0, count := 1, number := 0) -> Notice:
	var notice := Notice.new()
	notice.kind = kind
	notice.member = member
	notice.count = count
	notice.number = number
	return notice


func _member(id: int) -> FamilyMember:
	var member := FamilyMember.new()
	member.id = id
	member.role = FamilyMember.Role.UNCLE
	member.sex = FamilyMember.Sex.FEMALE
	member.character.name = "Ai"
	state.family.append(member)
	return member


func test_every_kind_has_a_line() -> void:
	for kind: String in Notice.KINDS:
		assert_ne(NoticeWords.line(_notice(kind, 0, 2, 3), state), "", kind)


func test_the_players_stage_says_where_it_reached() -> void:
	assert_eq(NoticeWords.line(_notice(Notice.STAGE_UP, 0, 1, 2), state), "Llegaste a la etapa 2")
	assert_eq(NoticeWords.line(_notice(Notice.STAGE_UP, 0, 3, 5), state), "Subiste 3 etapas: ya estás en la etapa 5")
	assert_eq(NoticeWords.place(_notice(Notice.STAGE_UP), state), GameShell.PLACE_CULTIVATION)
	assert_eq(NoticeWords.go_words(_notice(Notice.STAGE_UP), state), "Ir a Cultivo")


func test_one_relative_is_named_several_are_counted() -> void:
	_member(4)
	var one := _notice(Notice.MEMBER_ROSE, 4, 1, 3)
	assert_eq(NoticeWords.line(one, state), "Ai llegó a la etapa 3", "by name, saying nothing of gender")
	assert_eq(NoticeWords.place(one, state), "member")
	assert_eq(NoticeWords.go_words(one, state), "Ver su ficha")
	var several := _notice(Notice.MEMBER_ROSE, 0, 3)
	assert_eq(NoticeWords.line(several, state), "3 parientes subieron de etapa")
	assert_eq(NoticeWords.place(several, state), GameShell.PLACE_FAMILY)


func test_a_relative_gone_from_the_family_is_not_a_sheet() -> void:
	var gone := _notice(Notice.MEMBER_INJURED, 9)
	assert_eq(NoticeWords.place(gone, state), GameShell.PLACE_FAMILY)


func test_the_words_of_relatives_in_numbers_say_no_gender() -> void:
	for kind: String in [Notice.MEMBERS_HEALED, Notice.FLAMES_ROSE, Notice.FLAMES_FELL]:
		for count: int in [1, 4]:
			var line := NoticeWords.line(_notice(kind, 0, count), state)
			assert_string_contains(line, "pariente", "%s %d" % [kind, count])


func test_each_part_that_opens_says_itself_and_leads_there() -> void:
	for feature: int in NoticeWords.OPENED:
		var notice := _notice(Notice.OPENED, 0, 1, feature)
		assert_eq(NoticeWords.line(notice, state), NoticeWords.OPENED[feature][0])
		assert_ne(NoticeWords.detail(notice, state), "")
		assert_ne(NoticeWords.go_words(notice, state), "", "a way there for %d" % feature)
	var rules := GameRules.load_from_file("res://data/rules.json")
	for feature in Unlocks.Feature.values():
		if rules.unlock_progress[feature] > 1:
			assert_true(NoticeWords.OPENED.has(feature), "every part that opens later has words: %d" % feature)


func test_an_event_decided_says_so_and_has_no_button() -> void:
	var notice := _notice(Notice.EVENT)
	notice.key = "event:lost_child:3"
	assert_eq(NoticeWords.line(notice, state), "Un suceso ya decidido")
	assert_eq(NoticeWords.detail(notice, state), "Ya lo decidiste.")
	assert_eq(NoticeWords.go_words(notice, state), "")


func test_how_long_ago() -> void:
	var now := 1000000.0
	assert_eq(NoticeWords.ago(now - 10.0, now), "hace un momento")
	assert_eq(NoticeWords.ago(now - 150.0, now), "hace 2 min")
	assert_eq(NoticeWords.ago(now - 3.0 * 3600.0, now), "hace 3 h")
	assert_eq(NoticeWords.ago(now - 86400.0 * 1.5, now), "hace 1 día")
	assert_eq(NoticeWords.ago(now - 86400.0 * 4.0, now), "hace 4 días")
	assert_eq(NoticeWords.ago(now + 50.0, now), "hace un momento", "a clock gone back says now")
