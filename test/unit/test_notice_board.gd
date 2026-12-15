extends GutTest
## The notices on screen: their round button with the unread count, and their
## list by sections, each notice opened whole with its way there or, for an
## event, its choices right there.

const FOLDER := "user://test_notice_board/"

var app: App
var shell: GameShell
var board: NoticeBoard
var rules: GameRules


func before_each() -> void:
	_clear()
	rules = GameRules.load_from_file("res://data/rules.json")
	app = load("res://src/ui/app.tscn").instantiate()
	app.look_pack = ""  # straight to the names: the look-maker has its own tests
	app.save_folder = FOLDER
	app.clock = FixedClock.new()
	app.dice = FixedDice.new([0.0, 0.0])
	app.family_dice = SeededDice.new(21)
	add_child(app)
	app.title.main_button.pressed.emit()
	app.new_game.set_names("Mei", "Zhao")
	app.new_game.begin_button.pressed.emit()
	app.new_game.finish_lighting()
	app.story.skip()
	app.finish_chapter_card()
	app.panel.press()
	shell = app.shell
	board = shell.notice_board


func after_each() -> void:
	remove_child(app)
	app.free()


func after_all() -> void:
	_clear()
	DirAccess.remove_absolute(FOLDER)


func _clear() -> void:
	if DirAccess.dir_exists_absolute(FOLDER):
		TestFolders.clear(FOLDER)


# Something happens: the player rises, and so does a relative.
func _some_news() -> FamilyMember:
	var state := app.game.state
	var before := app.game.notice_marks()
	state.character.stage = 2
	var relative := state.family[0]
	var family := FamilyAdvance.new()
	family.stages_by_member[relative.id] = 1
	Notices.note(state, rules, before, app.game.notice_marks(), 1, false, family, app.game.now())
	return relative


func _event_waiting() -> Notice:
	var before := app.game.notice_marks()
	assert_true(app.game.force_event("beast"))
	Notices.note(app.game.state, rules, before, app.game.notice_marks(), 0, false, null, app.game.now())
	return app.game.state.notices[-1]


func _row_notices() -> Array[Notice]:
	var found: Array[Notice] = []
	for row in board.row_buttons():
		found.append(row.get_meta("notice"))
	return found


# --- the button ---------------------------------------------------------------

func test_the_button_counts_whats_unread_and_shows_nothing_with_none() -> void:
	shell.advance(0.001)
	assert_eq(shell.message_button.count(), 0)
	_some_news()
	shell.advance(0.001)
	assert_eq(shell.message_button.count(), Notices.unread(app.game.state))
	assert_gt(shell.message_button.count(), 0)


func test_the_button_stands_left_of_the_menus_on_every_screen() -> void:
	shell.show_map()
	await wait_frames(2)
	var own := shell.message_button.get_global_rect()
	var menu := app.corner_button.get_global_rect()
	assert_lt(own.end.x, menu.position.x, "left of it")
	assert_almost_eq(own.get_center().y, menu.get_center().y, 6.0, "on its line")
	shell.nav.choose(GameShell.PLACE_FAMILY)
	assert_true(shell.message_button.is_visible_in_tree(), "inside a place too")


func test_touching_the_button_opens_the_list() -> void:
	_some_news()
	shell.message_button.pressed.emit()
	assert_true(board.visible)
	assert_null(board.shown, "the list, not one notice")


# --- the list -----------------------------------------------------------------

func test_the_list_has_a_tab_per_section_with_anything_and_their_unread() -> void:
	_some_news()
	shell.open_notices()
	var names: Array[String] = []
	for tab in board.tab_buttons():
		names.append(tab.text)
	var cultivation := Notices.unread(app.game.state, Notice.Section.CULTIVATION)
	var family := Notices.unread(app.game.state, Notice.Section.FAMILY)
	assert_eq(names.slice(0, 2), ["Cultivo  %d" % cultivation, "Familia  %d" % family])
	assert_false(names.has("Sucesos"), "nothing there, no tab")


func test_it_opens_where_something_is_unread() -> void:
	_some_news()
	for notice in Notices.of_section(app.game.state, Notice.Section.CULTIVATION):
		Notices.mark_read(notice)
	shell.open_notices()
	assert_eq(board.section, Notice.Section.FAMILY)


func test_read_ones_are_dimmed_and_go_last() -> void:
	_some_news()
	var family := FamilyAdvance.new()
	family.flames_rose = 1
	Notices.note(app.game.state, rules, app.game.notice_marks(), app.game.notice_marks(), 0, false, family, app.game.now())
	var risen := Notices.of_section(app.game.state, Notice.Section.FAMILY)[1]
	Notices.mark_read(risen)
	shell.open_notices()
	board.show_section(Notice.Section.FAMILY)
	var rows := board.row_buttons()
	assert_eq(_row_notices()[-1], risen, "read, last")
	assert_eq(rows[-1].modulate.a, NoticeBoard.READ_DIM)
	assert_eq(rows[0].modulate.a, 1.0)


# --- one notice ---------------------------------------------------------------

func test_touching_a_notice_opens_it_whole_and_reads_it() -> void:
	var relative := _some_news()
	shell.open_notices()
	board.show_section(Notice.Section.FAMILY)
	var notice := _row_notices()[0]
	board.row_buttons()[0].pressed.emit()
	assert_eq(board.shown, notice)
	assert_true(notice.read)
	assert_true(board.detail_view.visible)
	assert_false(board.list_view.visible)
	assert_string_contains(board.detail_title.text, relative.character.name)
	assert_ne(board.detail_text.text, "")
	assert_eq(board.go_button.text, "› Ver su ficha")
	board.back_button.pressed.emit()
	assert_null(board.shown)
	assert_true(board.list_view.visible)


func test_its_way_there_closes_the_list_and_goes() -> void:
	var relative := _some_news()
	shell.open_notices()
	board.show_section(Notice.Section.FAMILY)
	board.row_buttons()[0].pressed.emit()
	board.go_button.pressed.emit()
	assert_false(board.visible)
	assert_eq(shell.nav.current(), GameShell.PLACE_FAMILY)
	assert_eq(shell.family.shown_member(), relative.id)


func test_the_players_stage_leads_to_cultivation() -> void:
	_some_news()
	shell.show_map()
	shell.open_notices()
	board.show_section(Notice.Section.CULTIVATION)
	board.row_buttons()[0].pressed.emit()
	assert_eq(board.go_button.text, "› Ir a Cultivo")
	board.go_button.pressed.emit()
	assert_eq(shell.nav.current(), GameShell.PLACE_CULTIVATION)


func test_an_event_is_decided_right_there() -> void:
	var notice := _event_waiting()
	assert_true(notice.pending)
	shell.open_notices()
	assert_eq(board.section, Notice.Section.EVENTS)
	board.row_buttons()[0].pressed.emit()
	assert_false(notice.read, "it waits until decided")
	assert_eq(board.detail_title.text, app.game.event_title(0))
	assert_eq(board.detail_text.text, app.game.event_text(0))
	assert_false(board.go_button.visible, "decided here, not elsewhere")
	var options := board.option_buttons()
	assert_eq(options.size(), app.game.event_options(0).size())
	var enabled := -1
	for i in options.size():
		if not options[i].disabled:
			enabled = i
			break
	assert_gt(enabled, -1, "something can be chosen")
	options[enabled].pressed.emit()
	assert_eq(app.game.events().size(), 0, "decided")
	assert_false(notice.pending)
	assert_true(notice.read)
	assert_true(board.detail_result.visible, "what came of it")
	assert_ne(board.detail_result.text, "")
	assert_eq(board.option_buttons().size(), 0)


func test_the_cross_closes_it_and_the_count_follows() -> void:
	_some_news()
	shell.open_notices()
	board.show_section(Notice.Section.FAMILY)
	board.row_buttons()[0].pressed.emit()
	board.close_button.pressed.emit()
	assert_false(board.visible)
	assert_eq(shell.message_button.count(), Notices.unread(app.game.state))


func test_new_notices_show_in_the_open_list() -> void:
	shell.open_notices()
	assert_eq(board.tab_buttons().size(), 0)
	assert_true(board.empty_note.visible)
	_some_news()
	shell.advance(0.001)
	assert_gt(board.tab_buttons().size(), 0)
	assert_gt(board.row_buttons().size(), 0)


func test_dev_options_open_the_list_after_hours_away() -> void:
	var parsed := DevArguments.parse(PackedStringArray(["--notices", "--away=30"]))
	assert_true(parsed.notices)
	assert_eq(parsed.away_hours, 30.0)
	assert_eq(DevArguments.parse(PackedStringArray(["--away=-3"])).away_hours, 0.0)


# --- how it looks ---------------------------------------------------------------

func test_no_big_title_and_the_way_back_is_a_mark_alone() -> void:
	for label: Label in board.find_children("*", "Label", true, false):
		assert_ne(label.text, "Avisos", "no title")
	assert_eq(board.back_button.text, "‹")


func test_what_can_be_done_is_written_like_the_words_below_them() -> void:
	_event_waiting()
	shell.open_notices()
	board.row_buttons()[0].pressed.emit()
	var choices := board.option_buttons()
	assert_gt(choices.size(), 1)
	for choice in choices:
		assert_true(choice.get_theme_stylebox("normal") is StyleBoxEmpty, "no button's box")
		assert_eq(choice.get_theme_font_size("font_size"), Style.SIZE_SMALL, "the size of the words")
		assert_true(choice.text.begins_with(NoticeBoard.ACTION_MARK))
	await wait_frames(2)
	assert_gt(choices[0].get_global_rect().position.y, board.detail_text.get_global_rect().end.y + NoticeBoard.ACTIONS_GAP - 1.0, "a little below")
	assert_true(board.go_button.get_theme_stylebox("normal") is StyleBoxEmpty)


func test_the_menus_button_lies_under_the_veil_until_the_notices_close() -> void:
	shell.open_notices()
	assert_true(app.corner_button.disabled)
	assert_lt(app.corner_button.modulate.a, 1.0, "dimmed like the rest")
	board.close()
	assert_false(app.corner_button.disabled)
	assert_eq(app.corner_button.modulate, Color.WHITE)


func test_its_cross_stays_clear_of_the_menus_button() -> void:
	shell.open_notices()
	await wait_frames(2)
	assert_false(board.close_button.get_global_rect().intersects(app.corner_button.get_global_rect()))
	assert_false(board.close_button.get_global_rect().intersects(shell.message_button.get_global_rect()))


# --- what drops down on its own ---------------------------------------------------

func _stage_notice() -> Notice:
	var state := app.game.state
	# Only the stage is told: the stage itself is left as it is, so no
	# page of the story comes with it and nothing else opens.
	var before := app.game.notice_marks()
	Notices.note(state, rules, before, app.game.notice_marks(), 1, false, null, app.game.now())
	return state.notices[-1]


func _touch(at: Vector2, pressed: bool) -> void:
	var touch := InputEventMouseButton.new()
	touch.button_index = MOUSE_BUTTON_LEFT
	touch.pressed = pressed
	touch.position = at
	shell.notice_toast.strip.gui_input.emit(touch)


func test_what_matters_drops_down_says_itself_and_goes_after_a_while() -> void:
	var toast := shell.notice_toast
	var notice := _stage_notice()
	shell.advance(0.01)
	assert_true(toast.showing)
	assert_eq(toast.current, notice)
	assert_eq(toast.line.text, NoticeWords.line(notice, app.game.state, app.game))
	shell.advance(NoticeToast.STAY)
	assert_true(toast.showing, "still there")
	shell.advance(NoticeToast.SLIDE * 2.0 + 0.1)
	assert_false(toast.showing, "gone after about four seconds")
	assert_true(notice.popped)
	assert_false(notice.read, "dropping is not reading")


func test_what_only_counts_never_drops() -> void:
	var family := FamilyAdvance.new()
	family.flames_rose = 1
	Notices.note(app.game.state, rules, app.game.notice_marks(), app.game.notice_marks(), 0, false, family, app.game.now())
	shell.advance(0.01)
	assert_false(shell.notice_toast.showing)


func test_they_drop_one_at_a_time() -> void:
	var toast := shell.notice_toast
	var first := _stage_notice()
	var second := _stage_notice()
	shell.advance(0.01)
	assert_eq(toast.current, first)
	shell.advance(NoticeToast.STAY + NoticeToast.SLIDE * 2.0 + 0.1)
	shell.advance(0.01)
	assert_eq(toast.current, second, "then the next")


func test_many_at_once_are_told_together_and_open_the_list() -> void:
	var toast := shell.notice_toast
	for i in NoticeToast.MANY + 1:
		_stage_notice()
	shell.advance(0.01)
	assert_true(toast.showing)
	assert_null(toast.current)
	assert_eq(toast.line.text, "Tienes %d avisos nuevos" % (NoticeToast.MANY + 1))
	toast.open_shown()
	assert_true(board.visible)
	assert_null(board.shown, "the list")
	assert_true(toast.queue.is_empty())


func test_touching_it_opens_that_notice_whole() -> void:
	var notice := _stage_notice()
	shell.advance(0.01)
	_touch(Vector2(40, 30), true)
	_touch(Vector2(42, 32), false)
	assert_false(shell.notice_toast.showing)
	assert_true(board.visible)
	assert_eq(board.shown, notice)
	assert_true(notice.read)


func test_sliding_it_up_sends_it_away_unopened() -> void:
	var notice := _stage_notice()
	shell.advance(0.01)
	_touch(Vector2(40, 50), true)
	_touch(Vector2(40, 50 - NoticeToast.SEND_AWAY - 5), false)
	assert_false(shell.notice_toast.showing)
	assert_false(board.visible)
	assert_false(notice.read)


func test_nothing_drops_over_a_window_until_it_closes() -> void:
	_stage_notice()
	app.panel.notice("Un aviso", "Algo")
	shell.advance(0.01)
	assert_false(shell.notice_toast.showing, "held under the window")
	app.panel.press()
	shell.advance(0.01)
	assert_true(shell.notice_toast.showing)


func test_with_the_list_open_nothing_drops_and_it_does_not_drop_later() -> void:
	shell.open_notices()
	var notice := _stage_notice()
	shell.advance(0.01)
	assert_false(shell.notice_toast.showing)
	assert_true(notice.popped, "the list shows it already")
	board.close()
	shell.advance(0.01)
	assert_false(shell.notice_toast.showing)


func test_it_drops_under_the_resources_inside_the_screen() -> void:
	_stage_notice()
	shell.advance(0.01)
	shell.advance(NoticeToast.SLIDE)
	await wait_frames(2)
	var strip := shell.notice_toast.strip.get_global_rect()
	assert_gte(strip.position.y, float(ResourceBar.HEIGHT), "under the resources")
	var bubble := shell.message_button.get_global_rect()
	assert_gte(strip.position.y, bubble.end.y + 12.0, "clear of the round buttons' rims")
	assert_lt(strip.end.x, shell.size.x, "inside the screen")
	assert_gt(strip.position.x, 0.0)


func test_a_moment_of_the_story_is_read_from_its_notice() -> void:
	app.game.state.character.stage = 3
	shell.advance(0.001)
	assert_false(app.panel.is_open(), "nothing opens by itself")
	shell.open_notices()
	board.show_section(Notice.Section.STORY)
	assert_eq(board.row_buttons().size(), 1)
	board.row_buttons()[0].pressed.emit()
	assert_eq(board.detail_title.text, "La voz de los mayores")
	assert_eq(board.go_button.text, "› Leer")
	board.go_button.pressed.emit()
	assert_false(board.visible)
	assert_true(app.panel.is_open(), "its pages, one after another")
	assert_eq(app.panel.title_text(), "La voz de los mayores")
	while app.panel.is_open():
		app.panel.press()
	assert_eq(app.game.unread_moments(), [] as Array[String])
	shell.advance(0.001)
	assert_false(app.game.state.notices.filter(func(n: Notice) -> bool: return n.kind == Notice.STORY)[0].pending)
