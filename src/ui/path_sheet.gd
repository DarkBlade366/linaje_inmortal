class_name PathSheet
extends Control
## The path of cultivation, over everything with the veil of the cards: the
## realms the force knows, each with its nine stages, their power and how many
## of the force stand in each (a touch shows who, ranked); and the rankings of
## power, of the whole force or of one realm. At the foot, the power of the
## whole force.

signal closed

enum Tab { REALMS, RANKING }

const VEIL := Color(0.08, 0.05, 0.03, 0.9)
const ROW_HEIGHT := 64.0
## The stages already left behind, the player's own and those still ahead.
const PASSED := Color("e9b24c")
const AHEAD := Color(1.0, 0.96, 0.87, 0.45)
const HERE_FILL := Color(Color("e9b24c"), 0.16)
## The ranking shows the whole force (0) or a single realm (its order).
const WHOLE_FORCE := 0
## The player's own line is picked out with a white frame.
const MINE_FILL := Color(1.0, 1.0, 1.0, 0.1)
const MINE_RIM := Color(1.0, 1.0, 1.0, 0.85)
## The widths of the columns of a ranking: place, name, realm, stage.
const COLUMNS := [36, 180, 196, 86]
## The emblem of each realm painted so far; any other shows the closed gate.
const EMBLEMS := {1: "realm_body", 2: "realm_qi"}
const EMBLEM_UNKNOWN := "realm_unknown"
## The head of a realm: a bar of the valley's wood with its emblem.
const HEAD_HEIGHT := 76.0
const HEAD_EMBLEM := 56
## The whole force, in the realm picker: the fist of power.
const WHOLE_FORCE_ICON := "power"

var tab := Tab.REALMS
## The stage opened to show who stands in it: [realm, stage], or empty.
var opened: Array = []
var ranked_realm := WHOLE_FORCE
## The realms folded away, their stages hidden: realm order -> true.
var folded := {}

var tabs: HBoxContainer
var realms_box: VBoxContainer
var ranking_view: Control
var realms_view: Control
## Which realm the ranking shows: the whole force or one realm.
var realm_pick: PickList
var ranking_box: VBoxContainer
var force_line: PowerTag
var close_button: Button

var _game: Game
var _table: RealmTable
## What the sheet was last built from: the shell refreshes it every frame, and
## rebuilding its buttons then would lose every touch (the press landing on one
## button and the release on its replacement), so it is rebuilt only when this
## changes.
var _shown := ""


func _init(game: Game, table: RealmTable) -> void:
	_game = game
	_table = table
	name = "PathSheet"
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build()


func open(which: Tab = Tab.REALMS) -> void:
	tab = which
	opened = []
	ranked_realm = WHOLE_FORCE
	# Only the player's own realm opens unfolded.
	folded = {}
	for realm in CultivationPath.known_realms(_game, _table):
		if realm.order != _game.state.character.realm_order:
			folded[realm.order] = true
	_shown = ""
	visible = true
	refresh()


func close() -> void:
	var was := visible
	visible = false
	if was:
		closed.emit()


func show_tab(which: Tab) -> void:
	tab = which
	refresh()


## Opens a stage to show who stands in it, or closes it when it was open.
func toggle_stage(realm: int, stage: int) -> void:
	opened = [] if opened == [realm, stage] else [realm, stage]
	refresh()


## Folds a realm away, hiding its stages, or unfolds it.
func toggle_realm(realm: int) -> void:
	if folded.has(realm):
		folded.erase(realm)
	else:
		folded[realm] = true
	refresh()


func realm_heads() -> Array[Button]:
	var out: Array[Button] = []
	for child in realms_box.get_children():
		if child.has_meta("realm"):
			out.append(child as Button)
	return out


func rank_realm(realm: int) -> void:
	ranked_realm = realm
	refresh()


## The painted emblem of a realm.
static func emblem(realm: int) -> String:
	return EMBLEMS.get(realm, EMBLEM_UNKNOWN)


func refresh() -> void:
	if not visible:
		return
	var walkers := CultivationPath.walkers(_game)
	var showing := _what_shows(walkers)
	if showing == _shown:
		return
	_shown = showing
	_fill_tabs()
	realms_view.visible = tab == Tab.REALMS
	ranking_view.visible = tab == Tab.RANKING
	if tab == Tab.REALMS:
		_fill_realms(walkers)
	else:
		_fill_ranking(walkers)
	force_line.show_power(_game.family_power(), "Poder de la %s: " % Words.force_kind(_game.state).to_lower())


# Everything the sheet shows, in one string: the view chosen and, for each of
# the force, where they stand and their power.
func _what_shows(walkers: Array[CultivationPath.Walker]) -> String:
	var parts := PackedStringArray([str(tab), str(opened), str(ranked_realm), str(folded.keys()), str(_game.family_power())])
	for w in walkers:
		parts.append("%d:%s:%d:%d:%d" % [w.id, w.name, w.realm, w.stage, w.power])
	return "|".join(parts)


## The text of every row the sheet shows now, top to bottom (for tests).
func rows_text() -> PackedStringArray:
	var out := PackedStringArray()
	var box := realms_box if tab == Tab.REALMS else ranking_box
	for row in box.find_children("*", "Label", true, false):
		if (row as Label).is_visible_in_tree() and (row as Label).text != "":
			out.append((row as Label).text)
	return out


func stage_rows() -> Array[Button]:
	var out: Array[Button] = []
	for child in realms_box.find_children("*", "Button", true, false):
		if child.has_meta("stage"):
			out.append(child as Button)
	return out


## The choices of the realm picker, as [key, words] pairs (for tests).
func ranking_choices() -> Array:
	return realm_pick.choices.map(func(each: Dictionary) -> Array: return [each["key"], each["words"]])


# --- filling ----------------------------------------------------------------

func _fill_tabs() -> void:
	for button: Button in tabs.get_children():
		var lit: bool = button.get_meta("tab") == tab
		for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			button.add_theme_color_override(state, Style.CREAM_GOLD if lit else Color(Style.CREAM, 0.6))


func _fill_realms(walkers: Array[CultivationPath.Walker]) -> void:
	_clear(realms_box)
	var me := game_player(walkers)
	for realm in CultivationPath.known_realms(_game, _table):
		realms_box.add_child(_realm_head(realm, CultivationPath.in_realm(walkers, realm.order).size()))
		if folded.has(realm.order):
			var gap_folded := Control.new()
			gap_folded.custom_minimum_size = Vector2(0, 8)
			realms_box.add_child(gap_folded)
			continue
		var meaning := _label(realms_box, Style.SIZE_TINY, Color(Style.CREAM, 0.6))
		meaning.text = realm.meaning
		for stage in range(1, RealmDef.STAGES_PER_REALM + 1):
			var here := CultivationPath.at_stage(walkers, realm.order, stage)
			realms_box.add_child(_stage_row(realm, stage, here, me))
			if opened == [realm.order, stage]:
				_fill_who(here)
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(0, 18)
		realms_box.add_child(gap)


# The head of a realm: a wooden bar with its emblem, its name, how many of
# the force stand in it and an arrow that says whether it is unfolded.
func _realm_head(realm: RealmDef, people: int) -> Button:
	var head := Button.new()
	head.name = "Realm%d" % realm.order
	head.focus_mode = Control.FOCUS_NONE
	head.set_meta("realm", realm.order)
	head.tooltip_text = "Plegar" if not folded.has(realm.order) else "Desplegar"
	head.custom_minimum_size = Vector2(0, HEAD_HEIGHT)
	head.pressed.connect(toggle_realm.bind(realm.order))
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(Style.WOOD, 0.55) if state != "hover" else Color(Style.WOOD, 0.75)
		box.border_color = Color(Style.WOOD_EDGE, 0.7)
		box.set_border_width_all(1)
		box.set_corner_radius_all(16)
		box.shadow_color = Color(0, 0, 0, 0.3)
		box.shadow_size = 3
		head.add_theme_stylebox_override(state, box)
	var line := HBoxContainer.new()
	line.name = "Line"
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 10
	line.offset_right = -16
	line.add_theme_constant_override("separation", 12)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(line)
	var picture := GameIcons.view(emblem(realm.order))
	picture.name = "Emblem"
	picture.custom_minimum_size = Vector2(HEAD_EMBLEM, HEAD_EMBLEM)
	picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(picture)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 0)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(words)
	var small := _label(words, Style.SIZE_TINY, Color(Style.CREAM, 0.65))
	small.autowrap_mode = TextServer.AUTOWRAP_OFF
	small.text = "Reino %d" % realm.order
	var big := _label(words, Style.SIZE_LARGE, Style.CREAM_GOLD)
	big.name = "Name"
	big.autowrap_mode = TextServer.AUTOWRAP_OFF
	big.add_theme_font_override("font", Style.display())
	big.text = realm.name
	var count := _label(line, Style.SIZE_SMALL, Style.CREAM if people > 0 else Color(Style.CREAM, 0.35))
	count.name = "Count"
	count.autowrap_mode = TextServer.AUTOWRAP_OFF
	count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	count.text = "%d" % people
	count.tooltip_text = "De tu %s, en este reino" % Words.force_kind(_game.state).to_lower()
	var arrow := _label(line, Style.SIZE_HEADING, Style.WOOD_EDGE)
	arrow.name = "Arrow"
	arrow.autowrap_mode = TextServer.AUTOWRAP_OFF
	arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	arrow.text = "▸" if folded.has(realm.order) else "▾"
	return head


## The arrow a realm's head shows now: ▸ folded, ▾ unfolded.
func head_arrow(head: Button) -> String:
	return (head.get_node("Line/Arrow") as Label).text


func game_player(walkers: Array[CultivationPath.Walker]) -> CultivationPath.Walker:
	for w in walkers:
		if w.player:
			return w
	return null


func _stage_row(realm: RealmDef, stage: int, here: Array[CultivationPath.Walker], me: CultivationPath.Walker) -> Button:
	var row := Button.new()
	row.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	Style.make_plain(row)
	row.set_meta("stage", [realm.order, stage])
	row.pressed.connect(toggle_stage.bind(realm.order, stage))
	var mine := me != null and me.realm == realm.order and me.stage == stage
	var passed := me != null and (realm.order < me.realm or (realm.order == me.realm and stage < me.stage))
	var colour := Style.CREAM_GOLD if mine else (PASSED if passed else AHEAD)
	if mine:
		var lit := StyleBoxFlat.new()
		lit.bg_color = HERE_FILL
		lit.border_color = Color(Style.GOLD, 0.6)
		lit.set_border_width_all(1)
		lit.set_corner_radius_all(12)
		for state: String in ["normal", "hover", "pressed", "focus"]:
			row.add_theme_stylebox_override(state, lit)
	var line := HBoxContainer.new()
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 12
	line.offset_right = -12
	line.add_theme_constant_override("separation", 12)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(line)
	var name_words := _label(line, Style.SIZE_SMALL, colour)
	name_words.text = "%d · %s" % [stage, realm.stage_name(stage)]
	name_words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_words.autowrap_mode = TextServer.AUTOWRAP_OFF
	var power_words := PowerTag.new(Style.SIZE_TINY, colour)
	line.add_child(power_words)
	power_words.show_power(_power_at(realm.order, stage))
	var count := _label(line, Style.SIZE_SMALL, Style.CREAM if not here.is_empty() else Color(Style.CREAM, 0.3))
	count.autowrap_mode = TextServer.AUTOWRAP_OFF
	count.text = "%d" % here.size()
	count.custom_minimum_size = Vector2(44, 0)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return row


# Who stands in the stage opened, ranked.
func _fill_who(here: Array[CultivationPath.Walker]) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 36)
	margin.add_theme_constant_override("margin_bottom", 8)
	margin.add_child(box)
	realms_box.add_child(margin)
	if here.is_empty():
		var none := _label(box, Style.SIZE_TINY, Color(Style.CREAM, 0.6))
		none.text = "Nadie de tu %s está en esta etapa." % Words.force_kind(_game.state).to_lower()
		return
	for i in here.size():
		box.add_child(_ranked_line(i + 1, here[i], false))


func _fill_ranking(walkers: Array[CultivationPath.Walker]) -> void:
	var choices: Array = [{"key": str(WHOLE_FORCE), "words": "Toda la %s" % Words.force_kind(_game.state).to_lower(), "icon": WHOLE_FORCE_ICON, "count": walkers.size()}]
	for realm in CultivationPath.known_realms(_game, _table):
		choices.append({"key": str(realm.order), "words": realm.name, "icon": emblem(realm.order),
			"count": CultivationPath.in_realm(walkers, realm.order).size()})
	realm_pick.set_choices(choices, str(ranked_realm))
	_clear(ranking_box)
	var list := walkers if ranked_realm == WHOLE_FORCE else CultivationPath.in_realm(walkers, ranked_realm)
	for i in list.size():
		ranking_box.add_child(_ranked_line(i + 1, list[i], true))


# One line of a ranking, in columns that line up from row to row: the place,
# the name, and with [param with_stage] the realm and the stage; the power on
# the right. The player's own line is framed in white.
func _ranked_line(place: int, who: CultivationPath.Walker, with_stage: bool) -> PanelContainer:
	var frame := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(10)
	box.content_margin_left = 8
	box.content_margin_right = 10
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	box.bg_color = MINE_FILL if who.player else Color(0, 0, 0, 0)
	box.border_color = MINE_RIM
	box.set_border_width_all(2 if who.player else 0)
	frame.add_theme_stylebox_override("panel", box)
	frame.set_meta("mine", who.player)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	frame.add_child(line)
	var colour := Style.CREAM
	_cell(line, "%d" % place, COLUMNS[0], Color(colour, 0.7))
	var name_cell := _cell(line, who.name, COLUMNS[1], colour)
	if with_stage:
		var realm := _table.realm(who.realm)
		_cell(line, realm.name if realm != null else "", COLUMNS[2], Color(colour, 0.8))
		_cell(line, "Etapa %d" % who.stage, COLUMNS[3], Color(colour, 0.8))
	else:
		name_cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var power := PowerTag.new(Style.SIZE_SMALL, Style.CREAM_GOLD)
	power.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	power.alignment = BoxContainer.ALIGNMENT_END
	line.add_child(power)
	power.show_power(who.power)
	return frame


func _cell(line: HBoxContainer, words: String, width: int, colour: Color) -> Label:
	var cell := _label(line, Style.SIZE_SMALL, colour)
	cell.autowrap_mode = TextServer.AUTOWRAP_OFF
	cell.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	cell.clip_text = true
	cell.custom_minimum_size = Vector2(width, 0)
	cell.text = words
	return cell


func _power_at(realm: int, stage: int) -> int:
	return _game.base_power(realm, stage)


static func _clear(box: Node) -> void:
	for old in box.get_children():
		box.remove_child(old)
		old.queue_free()


# --- building ---------------------------------------------------------------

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
	column.offset_bottom = -32
	column.add_theme_constant_override("separation", 12)
	add_child(column)

	tabs = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 22)
	column.add_child(tabs)
	for each: Array in [[Tab.REALMS, "Camino", "path"], [Tab.RANKING, "Clasificación", "ranking"]]:
		var button := Button.new()
		button.text = each[1]
		button.icon = GameIcons.texture(each[2])
		button.add_theme_constant_override("icon_max_width", 40)
		button.add_theme_constant_override("h_separation", 8)
		button.add_theme_font_size_override("font_size", Style.SIZE_BODY)
		Style.make_plain(button)
		button.set_meta("tab", each[0])
		button.pressed.connect(show_tab.bind(each[0]))
		tabs.add_child(button)
	var rule := ColorRect.new()
	rule.color = Color(Style.WOOD_EDGE, 0.4)
	rule.custom_minimum_size = Vector2(0, 1)
	column.add_child(rule)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	realms_view = scroll
	realms_box = VBoxContainer.new()
	realms_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	realms_box.add_theme_constant_override("separation", 2)
	scroll.add_child(realms_box)

	var ranking := VBoxContainer.new()
	ranking.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ranking.add_theme_constant_override("separation", 10)
	ranking.visible = false
	column.add_child(ranking)
	ranking_view = ranking
	realm_pick = PickList.new()
	realm_pick.name = "RealmPick"
	realm_pick.tooltip_text = "Elegir qué clasificación ver"
	realm_pick.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	realm_pick.picked.connect(func(key: String) -> void: rank_realm(int(key)))
	ranking.add_child(realm_pick)
	var ranking_scroll := ScrollContainer.new()
	ranking_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ranking_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ranking.add_child(ranking_scroll)
	ranking_box = VBoxContainer.new()
	ranking_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ranking_box.add_theme_constant_override("separation", 8)
	ranking_scroll.add_child(ranking_box)

	var foot_rule := ColorRect.new()
	foot_rule.color = Color(Style.WOOD_EDGE, 0.4)
	foot_rule.custom_minimum_size = Vector2(0, 1)
	column.add_child(foot_rule)
	force_line = PowerTag.new(Style.SIZE_BODY, Style.CREAM_GOLD)
	column.add_child(force_line)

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
	close_button.offset_top = 78
	close_button.offset_bottom = 146
	Style.make_plain(close_button)
	close_button.pressed.connect(close)
	add_child(close_button)


func _label(parent: Control, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label
