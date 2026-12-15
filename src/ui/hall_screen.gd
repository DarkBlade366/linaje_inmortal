class_name HallScreen
extends Control
## The Hall of Lamps: one lamp for each member of the family. A lamp shows
## how bright its owner's flame burns, and nothing more exact than that.
##
## The player's own lamp stands alone at the top, larger; the family's
## follow in their groups (elders, adults, youths, the little ones), each
## lamp with its owner's face. A legend says what each brightness looks like.
##
## The Hall begins run-down: only the player's own lamp can be told clearly,
## the others drift in smoke. Once it is repaired, every lamp can.
##
## As in the family's list, the lamps can be narrowed: by group with a
## drop-down, by name with a search, and (once the Hall is repaired) by how
## they burn with three pills. A dimmed pill says why when touched.

signal member_chosen(id: int)

const COLUMNS := 3
const PLAYER := 0
# How strongly each brightness is drawn.
const BURNING := [0.55, 0.8, 1.0]
# A lamp that cannot be told clearly: lit, and that is all.
const UNCLEAR_BURNING := 0.45
## The player's lamp is this much taller than the others.
const OWN_HEIGHT := 240
const OWN_WIDTH := 260
const LEGEND_ICON := 52.0
const GROUP_ICON := 40.0
## The picture of each brightness in the legend, in the order of
## FamilyRules.Lamp.
const LEGEND_ICONS: Array[String] = ["lamp_dim", "lamp", "lamp_bright"]

var _game: Game
var _family_rules: FamilyRules
## Who takes the faces of the family (none in tests without the looks).
var faces: FacePhotos
var _title: Label
var _note: Label
var _cells: Dictionary[int, LampCell] = {}
var _groups: Dictionary[String, Control] = {}
var _legend_smoke: Control
## The group shown ("all" for everyone), the words searched for and the
## brightness kept (-1 for any).
var group := FamilyScreen.GROUP_ALL
var search := ""
var brightness := -1
var group_pick: PickList
var _search_field: LineEdit
var _bright_buttons: Dictionary[int, Button] = {}
var _nobody: Label


func _init(game: Game, family_rules: FamilyRules) -> void:
	_game = game
	_family_rules = family_rules


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	refresh()


## The lamp of that relative, or of the player with [constant PLAYER].
## What the guide spark can point at here: "mine" (the player's lamp) or
## "legend", or null.
func guide_part(part: String) -> Control:
	match part:
		"mine":
			return _cells.get(PLAYER)
		"legend":
			return find_child("Legend", true, false) as Control
	return null


func cell(id: int) -> LampCell:
	return _cells.get(id)


func cell_count() -> int:
	return _cells.size()


func note_text() -> String:
	return _note.text


## The group headings shown, in order (only groups with someone in them).
func group_names() -> PackedStringArray:
	var out := PackedStringArray()
	for key: String in _groups:
		if _groups[key].visible:
			out.append(_groups[key].get_meta("words", ""))
	return out


## Whether the legend tells of the smoke (only while the Hall is run-down).
func legend_tells_smoke() -> bool:
	return _legend_smoke.visible


## Brightness of the player's own lamp.
func player_lamp() -> FamilyRules.Lamp:
	return _family_rules.lamp_of(_game.state.character.flame)


## Shows only one group ("all" for everyone).
func show_group(key: String) -> void:
	group = key
	_arrange()


## Keeps only the lamps whose owner's name has these words.
func set_search(words: String) -> void:
	search = words
	if _search_field.text != words:
		_search_field.text = words
	_arrange()


## Keeps only the lamps that burn so; the same again, or -1, shows all. Only
## once the Hall is repaired: before, the smoke hides how they burn.
func set_brightness(which: int) -> void:
	if not _game.state.hall_repaired:
		which = -1
	brightness = -1 if which == brightness else which
	for each: int in _bright_buttons:
		_bright_buttons[each].set_pressed_no_signal(each == brightness)
	_arrange()


## Whether a relative's lamp is shown with the choices made.
func is_shown(id: int) -> bool:
	var lamp := _cells.get(id) as LampCell
	return lamp != null and lamp.visible and lamp.get_parent().get_parent().visible


## Why the brightness pills cannot be pressed, or "".
func brightness_refusal() -> String:
	if _game.state.hall_repaired:
		return ""
	if _game.is_open(Unlocks.Feature.BUILDINGS):
		return "El humo no deja distinguir cómo arden: repara el Salón en Sucesos, en la pestaña Edificios."
	return "El humo no deja distinguir cómo arden: podrás reparar el Salón cuando se abran los edificios."


func refresh() -> void:
	_title.text = "Salón de las Lámparas"
	var brightness := player_lamp()
	_cells[PLAYER].burning = BURNING[brightness]
	_show_face(_cells[PLAYER], _game.state.character.look)
	var repaired := _game.state.hall_repaired
	for member in _game.state.family:
		var lamp := _cells.get(member.id) as LampCell
		if lamp == null:
			continue
		lamp.clear = repaired
		lamp.burning = BURNING[_family_rules.lamp_of(member.character.flame)] if repaired else UNCLEAR_BURNING
		_show_face(lamp, member.character.look)
	_legend_smoke.visible = not repaired
	for each: int in _bright_buttons:
		_bright_buttons[each].disabled = not repaired
	if not repaired and brightness != -1:
		set_brightness(-1)
	_arrange()
	var mine := "Tu lámpara arde %s." % Words.lamp(brightness).to_lower()
	if repaired:
		_note.text = "%s\n\nEl Salón está reparado: se distingue cómo arde la lámpara de cada uno. Toca una para ver de quién es." % mine
	else:
		_note.text = "%s\n\nEl Salón está en mal estado: el humo y el polvo no dejan distinguir cómo arden las demás." % mine


func _show_face(lamp: LampCell, look: Dictionary) -> void:
	if lamp.face_disc == null:
		return
	var photo := faces.photo(look) if faces != null and not look.is_empty() else null
	if lamp.face_disc.face != photo:
		lamp.face_disc.face = photo


func _build() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	margin.add_theme_constant_override("margin_top", 28)
	# Room for the round buttons of the places at the foot.
	margin.add_theme_constant_override("margin_bottom", NavBar.MENU_DISC + NavBar.MARGIN + 16)
	scroll.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)

	_title = Label.new()
	_title.add_theme_font_override("font", Style.display())
	_title.add_theme_font_size_override("font_size", Style.SIZE_TITLE)
	_title.add_theme_color_override("font_color", Style.CREAM_GOLD)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_title)

	# The player's own lamp, alone and larger.
	var own := _add_cell(null, PLAYER, "%s (tú)" % _game.state.character.name, true)
	own.cell_size = Vector2(OWN_WIDTH, OWN_HEIGHT)
	own.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(own)

	_note = Label.new()
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	_note.add_theme_color_override("font_color", Style.INK_DIM)
	column.add_child(_note)

	column.add_child(_build_legend())
	_build_tools(column)

	for each: Dictionary in FamilyScreen.GROUPS:
		var roles: Array = each["roles"]
		if roles.is_empty():
			continue
		var members: Array[FamilyMember] = []
		for member in _game.state.family:
			if roles.has(member.role):
				members.append(member)
		if members.is_empty():
			continue
		var box := VBoxContainer.new()
		box.name = "Group_" + str(each["key"])
		box.set_meta("words", each["name"])
		box.add_theme_constant_override("separation", 6)
		column.add_child(box)
		box.add_child(_heading(each["icon"], each["name"]))
		var grid := GridContainer.new()
		grid.columns = COLUMNS
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 10)
		box.add_child(grid)
		for member in members:
			_add_cell(grid, member.id, member.character.name, false)
		_groups[each["key"]] = box


# The group drop-down, the search and the brightness pills, as in the
# family's list.
func _build_tools(column: VBoxContainer) -> void:
	group_pick = PickList.new()
	group_pick.name = "GroupPick"
	group_pick.tooltip_text = "Elegir qué grupo ver"
	group_pick.picked.connect(show_group)
	column.add_child(group_pick)
	var pill := PanelContainer.new()
	pill.add_theme_stylebox_override("panel", FamilyScreen.pill_box(false))
	column.add_child(pill)
	var inside := HBoxContainer.new()
	inside.add_theme_constant_override("separation", 8)
	pill.add_child(inside)
	var lens := GameIcons.view("search")
	lens.name = "Lens"
	lens.custom_minimum_size = Vector2(34, 34)
	lens.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	inside.add_child(lens)
	_search_field = LineEdit.new()
	_search_field.name = "Search"
	_search_field.placeholder_text = "Buscar por nombre"
	_search_field.clear_button_enabled = true
	_search_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_field.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	_search_field.add_theme_color_override("font_color", Style.CREAM)
	_search_field.add_theme_color_override("font_placeholder_color", Color(Style.CREAM, 0.45))
	_search_field.add_theme_color_override("caret_color", Style.CREAM_GOLD)
	for state: String in ["normal", "focus", "read_only"]:
		_search_field.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_search_field.text_changed.connect(set_search)
	inside.add_child(_search_field)
	var pills := HFlowContainer.new()
	pills.add_theme_constant_override("h_separation", 8)
	pills.add_theme_constant_override("v_separation", 8)
	column.add_child(pills)
	for each in range(LEGEND_ICONS.size()):
		var button := FamilyScreen.pill_button(LEGEND_ICONS[each], Words.lamp(each as FamilyRules.Lamp))
		button.toggle_mode = true
		button.name = "Bright%d" % each
		button.pressed.connect(set_brightness.bind(each))
		WhyNot.attach(button, brightness_refusal)
		pills.add_child(button)
		_bright_buttons[each] = button
	_nobody = Label.new()
	_nobody.name = "Nobody"
	_nobody.text = "Ninguna lámpara así."
	_nobody.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nobody.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	_nobody.add_theme_color_override("font_color", Style.INK_DIM)
	_nobody.visible = false
	column.add_child(_nobody)


# Shows the lamps that pass the group, the search and the brightness; a
# group with none left is hidden whole.
func _arrange() -> void:
	if group_pick == null:
		return
	var wanted := FamilyScreen.fold(search.strip_edges())
	var any := false
	for key: String in _groups:
		var box := _groups[key]
		var shown_here := 0
		var in_group := group == FamilyScreen.GROUP_ALL or group == key
		for member in _game.state.family:
			var lamp := _cells.get(member.id) as LampCell
			if lamp == null or lamp.get_parent().get_parent() != box:
				continue
			var keep := in_group
			if keep and not wanted.is_empty():
				keep = FamilyScreen.fold(member.character.name).contains(wanted)
			if keep and brightness >= 0:
				keep = _family_rules.lamp_of(member.character.flame) == brightness
			if lamp.visible != keep:
				lamp.visible = keep
			if keep:
				shown_here += 1
		box.visible = shown_here > 0
		any = any or shown_here > 0
	_nobody.visible = not any
	_show_groups()


# The groups in the drop-down: everyone, and each group with someone, with
# how many lamps it has.
func _show_groups() -> void:
	var choices: Array = []
	for each in FamilyScreen.GROUPS:
		var key := String(each["key"])
		var count := 0
		for member in _game.state.family:
			var roles: Array = each["roles"]
			if roles.is_empty() or roles.has(member.role):
				count += 1
		if key == FamilyScreen.GROUP_ALL or count > 0:
			choices.append({"key": key, "words": String(each["name"]), "icon": String(each["icon"]), "count": count})
	group_pick.set_choices(choices, group)


func _heading(icon_name: String, words: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var picture := GameIcons.view(icon_name)
	picture.custom_minimum_size = Vector2(GROUP_ICON, GROUP_ICON)
	row.add_child(picture)
	var label := Label.new()
	label.text = words
	label.add_theme_font_override("font", Style.display())
	label.add_theme_font_size_override("font_size", Style.SIZE_BODY)
	label.add_theme_color_override("font_color", Style.GOLD)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	return row


# Three lamps, from dim to bright, and the smoke while the Hall is run-down.
func _build_legend() -> PanelContainer:
	var card := PanelContainer.new()
	card.name = "Legend"
	var box := StyleBoxFlat.new()
	box.bg_color = Color(Color("1a0f08"), 0.7)
	box.border_color = Color(Style.WOOD_EDGE, 0.3)
	box.set_border_width_all(1)
	box.set_corner_radius_all(16)
	for side: String in ["left", "right", "top", "bottom"]:
		box.set("content_margin_" + side, 10)
	card.add_theme_stylebox_override("panel", box)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	card.add_child(row)
	for brightness in range(LEGEND_ICONS.size()):
		row.add_child(_legend_item(LEGEND_ICONS[brightness], Words.lamp(brightness as FamilyRules.Lamp)))
	_legend_smoke = _legend_item("smoke", "Sin distinguir")
	row.add_child(_legend_smoke)
	return card


func _legend_item(icon_name: String, words: String) -> VBoxContainer:
	var item := VBoxContainer.new()
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item.add_theme_constant_override("separation", 2)
	var picture := GameIcons.view(icon_name)
	picture.custom_minimum_size = Vector2(LEGEND_ICON, LEGEND_ICON)
	picture.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	item.add_child(picture)
	var label := Label.new()
	label.text = words
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", Style.SIZE_TINY)
	label.add_theme_color_override("font_color", Style.CREAM)
	item.add_child(label)
	return item


func _add_cell(grid: GridContainer, id: int, owner_name: String, clear: bool) -> LampCell:
	var lamp := LampCell.new()
	lamp.owner_name = owner_name
	lamp.clear = clear
	lamp.burning = UNCLEAR_BURNING
	lamp.beat = id * 1.7
	var member := _game.state.member(id) if id != PLAYER else null
	lamp.face_disc = IconDisc.new(FamilyScreen.AVATARS[member.role] if member != null else "cultivation", "", LampCell.FACE)
	if id != PLAYER:
		lamp.pressed.connect(func() -> void: member_chosen.emit(id))
	if grid != null:
		grid.add_child(lamp)
	_cells[id] = lamp
	return lamp
