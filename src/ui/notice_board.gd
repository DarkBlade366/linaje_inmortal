class_name NoticeBoard
extends Control
## The list of notices, over the screen with the veil of the cards: a tab per
## section that has any, each with its unread; the notices of the one chosen,
## what waits first, then the unread, then the read ones dimmer. Touching one
## opens it whole: what it tells, and its way there, or, for an event, its
## choices right there. Opening one reads it.

## Asks the game to go somewhere: a place, or a relative's sheet ("member").
signal go_asked(place: String, member: int)
signal closed

const VEIL := Color(0.10, 0.06, 0.03, 0.78)
## How much a read notice is dimmed.
const READ_DIM := 0.5
const DOT := 7.0
const ROW_HEIGHT := 78.0
## The space between what a notice says and what can be done.
const ACTIONS_GAP := 28.0
## What marks a line as something to do.
const ACTION_MARK := "› "
const ACTION_COLOUR := Color("ffe39a")

var section: Notice.Section = Notice.Section.CULTIVATION
## The notice open whole, or null while the list shows.
var shown: Notice

var tabs: HBoxContainer
var rows_box: VBoxContainer
var list_view: Control
var detail_view: Control
var detail_title: Label
var detail_text: Label
var detail_result: Label
var options_box: VBoxContainer
var go_button: Button
var back_button: Button
var close_button: Button
var empty_note: Label

var _game: Game


func _init(game: Game) -> void:
	_game = game
	name = "NoticeBoard"
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build()


## Opens the list at the first section with anything unread, else the first.
func open() -> void:
	var sections := Notices.sections(_game.state)
	section = sections[0] if not sections.is_empty() else Notice.Section.CULTIVATION
	for each in sections:
		if Notices.unread(_game.state, each) > 0:
			section = each
			break
	shown = null
	visible = true
	refresh()


func close() -> void:
	var was := visible
	visible = false
	shown = null
	if was:
		closed.emit()


func show_section(which: Notice.Section) -> void:
	section = which
	shown = null
	refresh()


## Opens a notice whole; that reads it.
func open_notice(notice: Notice) -> void:
	shown = notice
	Notices.mark_read(notice)
	detail_result.visible = false
	refresh()


func back_to_list() -> void:
	shown = null
	refresh()


## Draws what is shown again, after the game moved on.
func refresh() -> void:
	if not visible:
		return
	_fill_tabs()
	list_view.visible = shown == null
	detail_view.visible = shown != null
	if shown == null:
		_fill_rows()
	else:
		_fill_detail()


func row_buttons() -> Array[Button]:
	var found: Array[Button] = []
	for child in rows_box.get_children():
		if child is Button:
			found.append(child)
	return found


func tab_buttons() -> Array[Button]:
	var found: Array[Button] = []
	for child in tabs.get_children():
		found.append(child as Button)
	return found


func option_buttons() -> Array[Button]:
	var found: Array[Button] = []
	for child in options_box.get_children():
		if child is Button:
			found.append(child)
	return found


## Answers the event open with the option at that place.
func answer(option: int) -> void:
	if shown == null:
		return
	var index := Notices.event_index(_game.state, shown)
	if index < 0:
		return
	var outcome := _game.choose_event(index, option)
	if outcome.is_empty():
		return
	# Decided: it waits no more.
	Notices.settle(_game.state, _game.notice_marks())
	detail_result.text = outcome
	refresh()
	detail_result.visible = true


func _go() -> void:
	if shown == null:
		return
	var where := NoticeWords.place(shown, _game.state)
	var member := shown.member
	if where == NoticeWords.PLACE_STORY:
		where = Notices.story_key(Notices.moment_of(shown))
	close()
	go_asked.emit(where, member)


func _fill_tabs() -> void:
	for old in tabs.get_children():
		tabs.remove_child(old)
		old.queue_free()
	for each: Notice.Section in Notices.sections(_game.state):
		var tab := Button.new()
		var unread := Notices.unread(_game.state, each)
		tab.text = NoticeWords.SECTIONS[each] + ("  %d" % unread if unread > 0 else "")
		tab.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
		var lit := each == section
		for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			tab.add_theme_color_override(state, Style.CREAM_GOLD if lit else Color(Style.CREAM, 0.6))
		Style.make_plain(tab)
		tab.set_meta("section", each)
		tab.pressed.connect(show_section.bind(each))
		tabs.add_child(tab)


func _fill_rows() -> void:
	for old in rows_box.get_children():
		rows_box.remove_child(old)
		old.queue_free()
	var notices := Notices.of_section(_game.state, section)
	empty_note.visible = notices.is_empty()
	for notice in notices:
		rows_box.add_child(_row(notice))


func _row(notice: Notice) -> Button:
	var row := Button.new()
	row.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	row.focus_mode = Control.FOCUS_ALL
	Style.make_plain(row)
	row.set_meta("notice", notice)
	row.pressed.connect(open_notice.bind(notice))
	var line := HBoxContainer.new()
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.add_theme_constant_override("separation", 14)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(line)
	var dot := Control.new()
	dot.name = "Dot"
	dot.custom_minimum_size = Vector2(DOT * 2.0 + 4.0, 0)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not notice.read:
		dot.draw.connect(func() -> void: dot.draw_circle(Vector2(dot.size.x / 2.0, dot.size.y / 2.0), DOT, Color("e2553f")))
	line.add_child(dot)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(words)
	var said := _label(words, Style.SIZE_SMALL, Style.CREAM)
	said.text = NoticeWords.line(notice, _game.state, _game)
	said.autowrap_mode = TextServer.AUTOWRAP_OFF
	said.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	said.clip_text = true
	var when := _label(words, Style.SIZE_TINY, Color(Style.CREAM, 0.6))
	when.text = NoticeWords.ago(notice.at, _game.now())
	if notice.pending:
		when.text += "  ·  Pendiente"
		when.add_theme_color_override("font_color", Style.CREAM_GOLD)
	if notice.read:
		row.modulate = Color(1, 1, 1, READ_DIM)
	return row


func _fill_detail() -> void:
	detail_title.text = NoticeWords.line(shown, _game.state, _game)
	detail_text.text = NoticeWords.detail(shown, _game.state, _game)
	for old in options_box.get_children():
		options_box.remove_child(old)
		old.queue_free()
	var index := Notices.event_index(_game.state, shown)
	if index >= 0:
		var options := _game.event_options(index)
		for place in options.size():
			var option := options[place]
			var button := _action(option.label if option.chance < 0.0 else "%s  (sale bien el %s)" % [option.label, Format.percent(option.chance)])
			button.disabled = not option.enabled
			button.pressed.connect(answer.bind(place))
			var why := option.why
			WhyNot.attach(button, func() -> String: return why)
			options_box.add_child(button)
			if not option.stake.is_empty():
				_label(options_box, Style.SIZE_TINY, Color(Style.CREAM, 0.7)).text = option.stake
	var words := NoticeWords.go_words(shown, _game.state)
	go_button.text = ACTION_MARK + words
	go_button.visible = not words.is_empty()


func _build() -> void:
	var veil := ColorRect.new()
	veil.color = VEIL
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)

	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.offset_left = 32
	column.offset_right = -32
	column.offset_top = 96
	column.offset_bottom = -40
	column.add_theme_constant_override("separation", 14)
	add_child(column)

	tabs = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 18)
	column.add_child(tabs)
	var rule := ColorRect.new()
	rule.color = Color(Style.WOOD_EDGE, 0.4)
	rule.custom_minimum_size = Vector2(0, 1)
	column.add_child(rule)

	# The list.
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	list_view = scroll
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	empty_note = _label(list, Style.SIZE_SMALL, Color(Style.CREAM, 0.6))
	empty_note.text = "Nada por aquí todavía."
	rows_box = VBoxContainer.new()
	rows_box.add_theme_constant_override("separation", 4)
	list.add_child(rows_box)

	# One notice, whole.
	var detail_scroll := ScrollContainer.new()
	detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_scroll.visible = false
	column.add_child(detail_scroll)
	detail_view = detail_scroll
	var detail := VBoxContainer.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.add_theme_constant_override("separation", 16)
	detail_scroll.add_child(detail)
	back_button = Style.word_button("‹", Style.SIZE_TITLE, Style.CREAM, true)
	back_button.tooltip_text = "Volver"
	back_button.name = "BackToList"
	back_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back_button.pressed.connect(back_to_list)
	detail.add_child(back_button)
	detail_title = _label(detail, Style.SIZE_LARGE, Style.CREAM_GOLD)
	detail_text = _label(detail, Style.SIZE_SMALL, Style.CREAM)
	detail_result = _label(detail, Style.SIZE_SMALL, Style.CREAM_GOLD)
	detail_result.visible = false
	# What can be done, a little below the words and written like them, only
	# a touch brighter: the way there, or an event's choices.
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, ACTIONS_GAP)
	detail.add_child(gap)
	options_box = VBoxContainer.new()
	options_box.add_theme_constant_override("separation", 14)
	detail.add_child(options_box)
	go_button = _action("")
	go_button.name = "GoButton"
	go_button.pressed.connect(_go)
	detail.add_child(go_button)

	close_button = Button.new()
	close_button.name = "CloseButton"
	close_button.text = "✕"
	close_button.tooltip_text = "Cerrar"
	close_button.add_theme_font_size_override("font_size", Style.SIZE_TITLE)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		close_button.add_theme_color_override(state, Style.CREAM)
	close_button.add_theme_color_override("font_outline_color", Style.WOOD_DARK)
	close_button.add_theme_constant_override("outline_size", 8)
	close_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	close_button.offset_left = -84
	close_button.offset_right = -16
	# On the line of the tabs, clear of the menu's button above.
	close_button.offset_top = 78
	close_button.offset_bottom = 146
	Style.make_plain(close_button)
	close_button.pressed.connect(close)
	add_child(close_button)


# Something to do, written like the notice's words: the same size, a touch
# brighter, marked at its start; a choice that cannot be taken, faded.
func _action(words: String) -> Button:
	var button := Button.new()
	button.text = words if words.is_empty() or words.begins_with(ACTION_MARK) else ACTION_MARK + words
	Style.make_plain(button)
	button.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, ACTION_COLOUR)
	button.add_theme_color_override("font_disabled_color", Color(Style.CREAM, 0.35))
	button.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.5))
	button.add_theme_constant_override("outline_size", 3)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.size_flags_horizontal = Control.SIZE_FILL
	button.focus_mode = Control.FOCUS_ALL
	return button


func _label(parent: Control, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label
