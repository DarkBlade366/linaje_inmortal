class_name FamilyScreen
extends Control
## The force: the list of its people and, when one is chosen, their sheet.
## The flame is never written here: it is the one thing the player has to
## find out.
##
## Over the list, a pill says which group is shown (all, elders, adults,
## youths, the little ones; the clan's groups will add theirs) and drops the
## list of them, each with its picture and how many; a search by name, an
## order and a filter by what is happening to them. Each person is a row of glass with
## their painted portrait, their power, their stage and small pictures of
## what is happening to them.
##
## The sheet covers the list: the person with their power, the stage, their
## medallions (root, loyalty, foundation, lamp), what is happening to them,
## what can be done for them as round buttons, and tabs for their task,
## their character, their flame and, for the elders, how to win them over.

const SHEET_NONE := 0
## How many lines of history the sheet shows.
const HISTORY_SHOWN := 6
## A person's row is dark glass with a cream rim, like the chips over the
## map; it lights a little under the finger.
const ROW_FILL := Color(Color("1a0f08"), 0.55)
const ROW_RIM := Color(Color("fff4de"), 0.22)
const ROW_RADIUS := 14
## The sheet covers the list and the map with this.
const VEIL := Color(0.07, 0.045, 0.03, 0.97)
const AVATAR := 64.0
const STATE_ICON := 28.0

const GROUP_ALL := "all"
## The groups of the picker, in order: their picture, their name and the roles
## in them. "all" has every one.
const GROUPS: Array[Dictionary] = [
	{"key": GROUP_ALL, "icon": "family", "name": "Todos", "roles": []},
	{"key": "elders", "icon": "elders", "name": "Mayores",
		"roles": [FamilyMember.Role.GREAT_UNCLE, FamilyMember.Role.UNCLE]},
	{"key": "adults", "icon": "adults", "name": "Adultos", "roles": [FamilyMember.Role.ADULT]},
	{"key": "youths", "icon": "youths", "name": "Jóvenes", "roles": [FamilyMember.Role.YOUTH]},
	{"key": "little", "icon": "little", "name": "Los más pequeños", "roles": [FamilyMember.Role.CHILD]},
]
## The portrait of each role, in the order of FamilyMember.Role.
const AVATARS: Array[String] = ["elders", "elders", "adults", "youths", "little"]
## The picture of each task, in the order of FamilyMember.Task.
const TASK_ICONS: Array[String] = [
	"cultivation", "task_vein", "task_fields", "task_mountains", "task_guard", "task_teach", "task_hall",
]
## The picture of each trait, in the order of FamilyMember.Trait.
const TRAIT_ICONS: Array[String] = [
	"trait_disciplined", "trait_lazy", "trait_patient", "trait_reckless",
	"trait_loyal", "trait_ambitious", "trait_serene", "trait_proud",
	"trait_generous", "trait_envious", "trait_prudent", "trait_resentful",
]

enum Sort { FAMILY, POWER, NAME }
const SORT_NAMES: Array[String] = ["Por familia", "Por poder", "Por nombre"]
enum Filter { NONE, INJURED, ASKS, WORKING }
const FILTERS: Array[Dictionary] = [
	{"filter": Filter.INJURED, "icon": "injury", "name": "Con lesión"},
	{"filter": Filter.ASKS, "icon": "breakthrough", "name": "Piden ruptura"},
	{"filter": Filter.WORKING, "icon": "task_mountains", "name": "En tarea"},
]

enum Tab { TASK, CHARACTER, FLAME, DEALING }
## How the guide spark names each tab ("tab:character", "sheet:tab_character").
const TAB_KEYS: Dictionary[Tab, String] = {Tab.TASK: "task", Tab.CHARACTER: "character", Tab.FLAME: "flame", Tab.DEALING: "dealing"}

## Something the guide spark may speak of happened here ("elder_refuses"),
## or something a line of it asked for ("group", "medal", "tab:<tab>",
## "recognize").
signal guide_happened(what: String)
const TABS: Array[Dictionary] = [
	{"tab": Tab.TASK, "icon": "task_fields", "name": "Tarea"},
	{"tab": Tab.CHARACTER, "icon": "character", "name": "Carácter"},
	{"tab": Tab.FLAME, "icon": "lamp", "name": "Llama"},
	{"tab": Tab.DEALING, "icon": "authority", "name": "Trato"},
]

## What happens to a person, as small pictures on their row and as chips
## on their sheet.
const STATES: Array[String] = ["injury", "asks", "peak", "bottleneck", "insight", "bath", "report"]
const STATE_ICONS := {
	"injury": "injury", "asks": "breakthrough", "peak": "breakthrough",
	"bottleneck": "bottleneck", "insight": "insight", "bath": "bath", "report": "report",
}

## Set by whoever shows this screen, to ask before something that cannot be undone.
var panel: ModalPanel
## What the elders say. Loaded with the screen.
var talks := TalkLines.load_from_file()
## Which group of the picker is shown.
var group := GROUP_ALL
var sort := Sort.FAMILY
var filter := Filter.NONE
## The words searched for in the names; empty shows everyone.
var search := ""
var tab := Tab.TASK

var _game: Game
var _table: RealmTable
var _family_rules: FamilyRules
var _cultivation: Cultivation
var _tasks_stage: int

# --- the list ---
var _list_view: Control
var _list: ScrollContainer
var _rows_box: VBoxContainer
var _title: Label
var _subtitle: Label
var _standing_box: HBoxContainer
var _standing: Label
var _force_power: PowerTag
var _search_field: LineEdit
var _sort_button: Button
var _filter_buttons: Dictionary[int, Button] = {}
var _nobody: Label
var _foot: Control
## The pill that says which group is shown and drops the list of them.
var group_pick: PickList
var _headings: Dictionary[String, Control] = {}
var _row_frames: Dictionary[int, Control] = {}
var _rows: Dictionary[int, Button] = {}
var _row_faces: Dictionary[int, IconDisc] = {}
## Each person's own face, when there is a photo of it (else the group's
## painted bust).
var faces: FacePhotos
var _row_name: Dictionary[int, Label] = {}
var _row_who: Dictionary[int, Label] = {}
var _row_power: Dictionary[int, PowerTag] = {}
var _row_stage: Dictionary[int, Label] = {}
var _row_bar: Dictionary[int, StageBar] = {}
## The time an injury still lasts, beside its picture on the row.
var _row_note: Dictionary[int, Label] = {}
var _row_states: Dictionary[int, Dictionary] = {}
var _row_task: Dictionary[int, TextureRect] = {}
var _row_report_box: Dictionary[int, Control] = {}
var _row_report: Dictionary[int, Label] = {}
# What each row says in words, for whoever needs to read it whole.
var _row_words: Dictionary[int, String] = {}
var _order: Array[int] = []

# --- the sheet ---
var _shown_id: int = SHEET_NONE
var _sheet: Control
var _sheet_scroll: ScrollContainer
var _back_button: Button
var _sheet_avatar: IconDisc
var _sheet_name: Label
var _sheet_role: Label
var _sheet_power: PowerTag
## The sheet of power of the relative shown, over the screen.
var power_info: InfoSheet
var _sheet_stage: Label
var _sheet_share: Label
var _sheet_bar: StageBar
var _sheet_qi: Label
var _medals: PersonMedals
var _hint: Label
var _chips: HFlowContainer
var _chip: Dictionary[String, Control] = {}
var _chip_words: Dictionary[String, Label] = {}
var _heal_button: RoundButton
var _bath_button: RoundButton
var _recognize_button: RoundButton
var _bath_note: Label
var _recognize_note: Label
## What recognising does, always under the round buttons.
var _recognize_rule: Label
## Under the task tiles: how to give a task, or why it cannot be changed.
var _task_note: Label
var _request_box: PanelContainer
var _request_stones: Label
var _request_roots: Label
var _request_wait: Label
var _request_text: Label
var _request_more: Button
var _grant_button: Button
var _request_note: Label
var _tab_buttons: Dictionary[int, Button] = {}
var _tabs_drawn := ""
var _pages: Dictionary[int, Control] = {}
var _task_icon: TextureRect
var _task_title: Label
var _sheet_task: Label
var _task_grid: GridContainer
var _task_buttons: Dictionary[int, Button] = {}
var _task_names: Dictionary[int, Label] = {}
var _task_slots: Dictionary[int, Label] = {}
var _tile_plain := _tile_box(false)
var _tile_chosen := _tile_box(true)
var _traits_box: VBoxContainer
var _traits_for: int = SHEET_NONE
var _sheet_lamp: Label
var _lamp_icon: TextureRect
var _history_box: VBoxContainer
var _history_drawn := ""
var _elder_box: VBoxContainer
# Whether the open sheet's relative is an elder the player can deal with:
# then the sheet has its tab.
var _dealing := false
var _elder_standing: Label
var _elder_numbers: Label
var _demand_big: Label
var _have_big: Label
var _elder_gauge: StageBar
var _ways_box: VBoxContainer
var _talk_button: WideButton
var _pact_button: WideButton
var _elder_note: Label
# What the sheet says in words, part by part, for whoever reads it whole.
var _words := {}


func _init(game: Game, table: RealmTable, rules: GameRules, family_rules: FamilyRules) -> void:
	_game = game
	_table = table
	_family_rules = family_rules
	_cultivation = Cultivation.new(table, rules)
	_tasks_stage = rules.unlock_progress[Unlocks.Feature.TASKS]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_list()
	_build_sheet()
	power_info = InfoSheet.new()
	add_child(power_info)
	close_member()
	refresh()


# --- what the player does ---------------------------------------------------

## Opens the sheet of that relative. Does nothing when there is no such one.
func open_member(id: int) -> void:
	if _game.state.member(id) == null:
		return
	_shown_id = id
	tab = Tab.TASK
	_hint.text = ""
	_hint.visible = false
	_request_text.visible = false
	_list_view.visible = false
	_list.visible = false
	_sheet.visible = true
	_sheet_scroll.scroll_vertical = 0
	refresh()


## The sheet of power of the relative shown.
func open_power() -> void:
	if _shown_id == SHEET_NONE:
		return
	PowerRows.open(power_info, _game, _table, _shown_id)
	power_info.move_to_front()
	guide_happened.emit("info:power")


func close_member() -> void:
	if power_info != null:
		power_info.close()
	_shown_id = SHEET_NONE
	_sheet.visible = false
	_list_view.visible = true
	_list.visible = true


## What the guide spark can point at here, by its name in data/guide.json
## ("list", "groups", "standing", "medals", "tabs", "tab_<tab>", "recognize",
## "tasks", "dealing", "talk", "pact", "heal"), or null. A part of the sheet
## out of its view is scrolled into it.
func guide_part(part: String) -> Control:
	var found := _guide_part(part)
	if found != null and _sheet.visible and _sheet_scroll.is_ancestor_of(found) and found.is_visible_in_tree():
		var view := _sheet_scroll.get_global_rect()
		if not view.encloses(found.get_global_rect()):
			_sheet_scroll.ensure_control_visible(found)
	return found


func _guide_part(part: String) -> Control:
	for which: Tab in TAB_KEYS:
		if part == "tab_" + TAB_KEYS[which]:
			return _tab_buttons.get(which)
	match part:
		"list":
			return _list
		"groups":
			return group_pick
		"standing":
			return _standing_box
		"medals":
			return _medals
		"tabs":
			return _tab_buttons[Tab.TASK].get_parent()
		"recognize":
			return _recognize_button
		"tasks":
			return _task_grid
		"dealing":
			return _pages[Tab.DEALING]
		"talk":
			return talk_button()
		"pact":
			return pact_button()
		"heal":
			return _heal_button
	return null


## Id of the relative whose sheet is open, or [constant SHEET_NONE].
func shown_member() -> int:
	return _shown_id


func row(id: int) -> Button:
	return _rows.get(id)


func row_count() -> int:
	return _rows.size()


## The ids of the rows the list shows now, top to bottom.
func shown_rows() -> Array[int]:
	var out: Array[int] = []
	for id in _order:
		if _row_frames[id].visible:
			out.append(id)
	return out


## Shows only one group ("all" for everyone).
func show_group(key: String) -> void:
	group = key
	_show_groups()
	_arrange()


## Keeps only the people whose name has these words.
func set_search(words: String) -> void:
	search = words
	if _search_field.text != words:
		_search_field.text = words
	_arrange()


## The next order: by family, by power, by name.
func next_sort() -> void:
	set_sort(((sort + 1) % Sort.size()) as Sort)


func set_sort(which: Sort) -> void:
	sort = which
	_sort_button.text = SORT_NAMES[sort]
	_arrange()


## Keeps only who is injured, who asks for their breakthrough or who is on
## a task; the same filter again, or NONE, shows everyone.
func set_filter(which: Filter) -> void:
	filter = Filter.NONE if which == filter else which
	for each: int in _filter_buttons:
		_filter_buttons[each].set_pressed_no_signal(each == filter)
	_arrange()


## How many people are in a group.
func group_count(key: String) -> int:
	var count := 0
	for member in _game.state.family:
		if _in_group(member, key):
			count += 1
	return count


# The groups in the picker: everyone, and each group that has someone.
func _show_groups() -> void:
	var choices: Array = []
	for each in GROUPS:
		var key := String(each["key"])
		var count := group_count(key)
		if key == GROUP_ALL or count > 0:
			choices.append({"key": key, "words": String(each["name"]), "icon": String(each["icon"]), "count": count})
	group_pick.set_choices(choices, group)


func show_tab(which: Tab) -> void:
	tab = which
	_show_pages()
	guide_happened.emit("tab:" + TAB_KEYS[which])


## Everything written on the open sheet, for whoever needs to read it whole.
func sheet_text() -> String:
	if _shown_id == SHEET_NONE:
		return ""
	var parts: PackedStringArray = []
	for key: String in ["name", "role", "stage", "qi", "power", "state", "facts", "task", "traits", "lamp", "history"]:
		var said := String(_words.get(key, ""))
		if not said.is_empty():
			parts.append(said)
	return "\n".join(parts)


## Everything a relative's row says, line by line (the fist of their power
## is not written; what their pictures mean is).
func row_text(id: int) -> String:
	return _row_words.get(id, "")


## The force's power as its header shows it.
func power_tag() -> PowerTag:
	return _force_power


## The power a relative's row shows.
func row_power(id: int) -> PowerTag:
	return _row_power.get(id)


## The power the open sheet shows.
func sheet_power() -> PowerTag:
	return _sheet_power


func medals() -> PersonMedals:
	return _medals


## The line that says what the last medallion touched means.
func hint_text() -> String:
	return _hint.text if _hint.visible else ""


## The words of a state chip of the sheet, or "" when it is not shown.
func chip_text(key: String) -> String:
	return _chip_words[key].text if _chip[key].visible else ""


# --- drawing the state ------------------------------------------------------

func refresh() -> void:
	_title.text = Words.force_title(_game.state)
	_subtitle.text = "Cabeza de familia: %s · %d parientes" % [_game.state.player_full_name(), _game.state.family.size()]
	_force_power.show_power(_game.family_power(), "Poder de la %s: " % Words.force_kind(_game.state).to_lower())
	_standing_box.visible = _game.is_open(Unlocks.Feature.ELDERS)
	_standing.text = Words.authority(_game.authority()) if _standing_box.visible else ""
	for member in _game.state.family:
		if _rows.has(member.id):
			_refresh_row(member)
	_show_groups()
	if sort == Sort.POWER or filter != Filter.NONE:
		_arrange()
	if _shown_id != SHEET_NONE:
		_refresh_sheet(_game.state.member(_shown_id))


func _refresh_row(member: FamilyMember) -> void:
	var id := member.id
	_show_face(_row_faces[id], member)
	_row_power[id].visible = member.cultivates
	if member.cultivates:
		_row_power[id].show_power(_game.power_of(id))
	_row_stage[id].text = Words.stage_line(member, _table)
	_fill_bar(_row_bar[id], member)
	var states := _states(member)
	var pictures: Dictionary = _row_states[id]
	for key: String in pictures:
		var picture: TextureRect = pictures[key]
		picture.visible = states.has(key)
		picture.tooltip_text = String(states.get(key, ""))
	_row_note[id].visible = states.has("injury")
	_row_note[id].text = Format.duration(member.character.injury_seconds_left) if _row_note[id].visible else ""
	_row_task[id].visible = member.cultivates and member.is_working()
	if _row_task[id].visible:
		_row_task[id].texture = GameIcons.texture(TASK_ICONS[member.task])
	_row_task[id].tooltip_text = Words.task_doing(member.task) if _row_task[id].visible else ""
	# The list only carries a report that says something; the sheet also
	# says when there is none yet.
	_row_report[id].text = String(states.get("report", ""))
	_row_report_box[id].visible = not _row_report[id].text.is_empty()
	var lines: PackedStringArray = [_row_name[id].text, _row_who[id].text, _row_stage[id].text]
	if _row_task[id].visible:
		lines.append(_row_task[id].tooltip_text)
	if member.cultivates:
		lines.append(_row_power[id].text)
	var note := _state_text(member, " · ")
	if not note.is_empty():
		lines.append(note)
	if _row_report_box[id].visible:
		lines.append(_row_report[id].text)
	_row_words[id] = "\n".join(lines)


# A portrait shows the person's own face once there is a photo of it.
func _show_face(disc: IconDisc, member: FamilyMember) -> void:
	var photo := faces.photo(member.character.look) if faces != null else null
	if disc.face != photo:
		disc.face = photo


## The portrait of a row (for tests).
func row_face(id: int) -> IconDisc:
	return _row_faces.get(id)


func _refresh_sheet(member: FamilyMember) -> void:
	if member == null:
		close_member()
		return
	var character := member.character
	if _sheet_avatar.picture != AVATARS[member.role]:
		_sheet_avatar.picture = AVATARS[member.role]
	_show_face(_sheet_avatar, member)
	_sheet_name.text = _full_name(member)
	_sheet_role.text = "%s · %s" % [Words.role(member), Words.years(member.age)]
	_sheet_power.visible = member.cultivates
	_sheet_power.show_power(_game.power_of(member.id))
	_sheet_stage.text = Words.stage_line(member, _table)
	_fill_bar(_sheet_bar, member)
	var cost := _cultivation.stage_cost(character)
	_sheet_share.visible = _sheet_bar.visible
	_sheet_share.text = Format.percent(clampf(character.qi / cost, 0.0, 1.0)) if cost > 0 else ""
	_sheet_qi.visible = member.cultivates
	if cost > 0:
		_sheet_qi.text = "%s / %s de qi" % [Format.whole(floorf(character.qi)), Format.whole(cost)]
	else:
		_sheet_qi.text = "Ya no avanza."
	_words["name"] = _sheet_name.text
	_words["role"] = _sheet_role.text
	_words["stage"] = _sheet_stage.text
	_words["qi"] = _sheet_qi.text if member.cultivates else ""
	_words["power"] = "Poder: %s" % _sheet_power.text if member.cultivates else ""
	_words["state"] = _state_text(member, "\n")
	_medals.show_member(member, _lamp_word(member))
	var facts: PackedStringArray = []
	facts.append("Raíz espiritual: %s" % (Words.talent(character.talent) if member.talent_known else "sin revelar"))
	if member.cultivates:
		facts.append("Fundamento: %d" % roundi(character.foundation()))
	facts.append("Lealtad: %d" % roundi(member.loyalty))
	if not _report_text(member).is_empty():
		facts.append("Informe: %s" % _report_text(member))
	_words["facts"] = "\n".join(facts)
	_refresh_chips(member)
	_refresh_actions(member)
	_refresh_tasks(member)
	_refresh_traits(member)
	_refresh_flame(member)
	_refresh_elder(member)
	_refresh_request(member)
	_show_pages()


# The chips under the medallions: what is happening to them now.
func _refresh_chips(member: FamilyMember) -> void:
	var states := _states(member)
	var short := {
		"injury": "Lesión · %s" % Format.duration(member.character.injury_seconds_left),
		"asks": "Pide la ruptura",
		"peak": "En la cima del reino",
		"bottleneck": "Cuello de botella",
		"insight": "Iluminación",
		"bath": "Baño · %s" % Format.duration(member.bath_seconds_left),
		"report": String(states.get("report", "")),
	}
	for key: String in _chip:
		_chip[key].visible = states.has(key)
		_chip[key].tooltip_text = String(states.get(key, ""))
		if _chip[key].visible and _chip_words[key].text != short[key]:
			_chip_words[key].text = short[key]
	_chips.visible = not states.is_empty()


# The round buttons: heal, bathe, recognise; each only when it can matter.
func _refresh_actions(member: FamilyMember) -> void:
	var character := member.character
	_heal_button.visible = character.is_injured()
	_set_caption(_heal_button, "Curar\n%s hierbas" % Format.whole(_game.heal_cost()))
	_heal_button.tooltip_text = "Curar su lesión con %s hierbas" % Format.whole(_game.heal_cost())
	_heal_button.disabled = _game.heal_refusal(member.id) != TaskRules.Refusal.NONE
	_bath_button.visible = _game.is_open(Unlocks.Feature.BATHS) and member.cultivates
	_bath_button.disabled = _game.bath_refusal(member.id) != TaskRules.Refusal.NONE
	if member.bath_seconds_left > 0.0:
		_set_caption(_bath_button, "En el baño\n%s" % Format.duration(member.bath_seconds_left))
		_bath_button.tooltip_text = "En el baño medicinal: queda %s (qi + %s)" % [Format.duration(member.bath_seconds_left), Format.percent(_game.bath_bonus())]
		_bath_note.text = ""
	else:
		_set_caption(_bath_button, "Baño\n%s hierbas" % Format.whole(_game.bath_cost()))
		_bath_button.tooltip_text = "Darle un baño medicinal: %s hierbas, qi + %s durante %s" % [Format.whole(_game.bath_cost()), Format.percent(_game.bath_bonus()), Format.duration(_game.bath_seconds())]
		_bath_note.text = "El baño da qi + %s durante %s." % [Format.percent(_game.bath_bonus()), Format.duration(_game.bath_seconds())]
	_bath_note.visible = _bath_button.visible and not _bath_note.text.is_empty()
	var refusal := _game.recognition_refusal(member.id)
	_recognize_button.disabled = refusal != Flames.Refusal.NONE
	_recognize_note.text = Words.recognition_refusal(refusal)
	_recognize_note.visible = not _recognize_note.text.is_empty()
	_recognize_rule.text = "Reconocer: una vez al día, y nunca a la misma persona dos días seguidos. Aviva su llama y le da +%d de lealtad." % _game.recognition_loyalty()


# A round button's words, changed only when they change (setting them also
# sets its tooltip).
static func _set_caption(button: RoundButton, words: String) -> void:
	if button.caption != words:
		button.caption = words


func _refresh_flame(member: FamilyMember) -> void:
	var lamp := _lamp_word(member)
	if not lamp.is_empty():
		_sheet_lamp.text = "Su lámpara arde %s en el Salón." % lamp.to_lower()
	else:
		_sheet_lamp.text = "Su lámpara arde en el Salón, pero está en tan mal estado que no se distingue cuánto."
	_lamp_icon.modulate = Color(1, 1, 1, 0.45) if lamp.is_empty() else Color.WHITE
	_words["lamp"] = _sheet_lamp.text
	var lines: PackedStringArray = []
	var rose: Array[bool] = []
	for index in range(member.history.size() - 1, maxi(member.history.size() - 1 - HISTORY_SHOWN, -1), -1):
		lines.append(Words.flame_note(member, member.history[index]))
		rose.append(member.history[index].rose)
	_words["history"] = "\n".join(lines) if not lines.is_empty() else "Todavía no ha pasado nada que la cambie."
	var mark := "%d:%s" % [member.id, _words["history"]]
	if _history_drawn == mark:
		return
	_history_drawn = mark
	for old in _history_box.get_children():
		old.free()
	if lines.is_empty():
		_label(_history_box, Style.SIZE_SMALL, Color(Style.CREAM, 0.6)).text = _words["history"]
		return
	for index in range(lines.size()):
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		_history_box.add_child(line)
		var arrow := _label(line, Style.SIZE_SMALL, Style.JADE if rose[index] else Style.EMBER)
		arrow.text = "▲" if rose[index] else "▼"
		arrow.autowrap_mode = TextServer.AUTOWRAP_OFF
		var said := _label(line, Style.SIZE_SMALL, Style.INK)
		said.text = lines[index]
		said.size_flags_horizontal = Control.SIZE_EXPAND_FILL


# The word of how a lamp burns, or "" while the Hall is too broken to tell.
func _lamp_word(member: FamilyMember) -> String:
	if not _game.state.hall_repaired:
		return ""
	return Words.lamp(_family_rules.lamp_of(member.character.flame))


func _refresh_traits(member: FamilyMember) -> void:
	var texts: PackedStringArray = []
	for one in member.traits:
		texts.append("%s. %s" % [Words.trait_name(member, one), Words.trait_meaning(one)])
	_words["traits"] = "\n\n".join(texts)
	if _traits_for == member.id:
		return
	_traits_for = member.id
	for old in _traits_box.get_children():
		old.free()
	for one in member.traits:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 16)
		_traits_box.add_child(line)
		var picture := GameIcons.view(TRAIT_ICONS[one])
		picture.custom_minimum_size = Vector2(76, 76)
		line.add_child(picture)
		var words := VBoxContainer.new()
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.alignment = BoxContainer.ALIGNMENT_CENTER
		line.add_child(words)
		var title := _label(words, Style.SIZE_BODY, Style.CREAM_GOLD)
		title.add_theme_font_override("font", Style.display())
		title.text = Words.trait_name(member, one)
		_label(words, Style.SIZE_SMALL, Color(Style.CREAM, 0.75)).text = Words.trait_meaning(one)


# What an elder demands and the ways to win them over. Hidden until the
# player can deal with the elders.
func _refresh_elder(member: FamilyMember) -> void:
	_dealing = member.elder != FamilyMember.Elder.NONE and _game.is_open(Unlocks.Feature.ELDERS)
	if not _dealing:
		_words["elder"] = ""
		return
	var rules := _game.authority_rules()
	var have := _game.authority().total()
	var demand := _game.elder_demand(member.id)
	_elder_standing.text = Words.standing(_game.elder_standing(member.id))
	_elder_numbers.text = "Exige %d de autoridad. Tienes %d." % [roundi(demand), roundi(have)]
	_demand_big.text = str(roundi(demand))
	_have_big.text = str(roundi(have))
	_have_big.add_theme_color_override("font_color", Style.JADE if have >= demand else Style.EMBER)
	_elder_gauge.value = 1.0 if demand <= 0.0 else clampf(have / demand, 0.0, 1.0)
	# Each way: its picture, what it says, and whether it already helps
	# (1), hurts (-1) or not yet (0).
	var ways: Array[Array] = []
	if member.role == FamilyMember.Role.UNCLE:
		ways.append(["power", ("Demostración: ya alcanzaste su etapa, y exige %d menos." if member.demonstrated else "Demostración: cuando alcances su etapa exigirá %d menos.") % roundi(rules.demonstration), 1 if member.demonstrated else 0])
	if member.elder == FamilyMember.Elder.HIGHER_UNCLE:
		match member.pact:
			FamilyMember.Pact.NONE:
				ways.append(["pact", "Pacto: quiere encargarse de la vena y quedarse ahí. Mientras se cumpla exigirá %d menos." % roundi(rules.pact), 0])
			FamilyMember.Pact.KEPT:
				ways.append(["pact", "Pacto en pie: cuida la vena y exige %d menos. Darle otra tarea lo rompe para siempre." % roundi(rules.pact), 1])
			FamilyMember.Pact.BROKEN:
				ways.append(["pact", "Rompiste el pacto: exige %d más." % roundi(rules.pact_broken), -1])
	if member.elder == FamilyMember.Elder.GREAT_UNCLE:
		if _game.shares_goal(member.id):
			ways.append(["hall", "Meta compartida: ve al linaje levantarse, y exige %d menos." % roundi(rules.shared_goal), 1])
		else:
			ways.append(["hall", "Meta compartida: con el Salón reparado y tú en la etapa %d, exigirá %d menos." % [rules.shared_goal_stage, roundi(rules.shared_goal)], 0])
	ways.append(["favour", "Favor: te debe uno, y eso sube tu autoridad ante todos." if member.favor_owed else "Favor: si le curas una lesión con hierbas o le das los materiales de su ruptura, te lo deberá.", 1 if member.favor_owed else 0])
	if member.wait_demand > 0.0:
		ways.append(["bottleneck", "Espera: aguardó sus materiales sin obedecerte, y exige %d más." % roundi(member.wait_demand), -1])
	if member.surpassed:
		ways.append(["breakthrough", "Rompió el reino sin obedecerte: exige %d más." % roundi(rules.surpassed), -1])
	var bond := _game.elder_bond(member.id)
	var toward := rules.talks_per_step if bond >= rules.bond_max else member.talks % rules.talks_per_step
	ways.append(["bond", "Vínculo: %d conversaciones. Cada %d exige %d menos, hasta %d. Ahora: %d menos." % [member.talks, rules.talks_per_step, roundi(rules.bond_step), roundi(rules.bond_max), roundi(bond)], 1 if bond > 0.0 else 0, [toward, rules.talks_per_step]])
	var lines: PackedStringArray = [_elder_standing.text, _elder_numbers.text, ""]
	for way in ways:
		lines.append(String(way[1]))
	_words["elder"] = "\n".join(lines)
	_draw_ways(ways)
	var talk := _game.talk_refusal(member.id)
	_talk_button.disabled = talk != Elders.Refusal.NONE
	_talk_button.says = "Una vez al día. Cada %d conversaciones exige %d menos." % [rules.talks_per_step, roundi(rules.bond_step)]
	_pact_button.says = "Se queda en la vena y exige %d menos. Si luego le das otra tarea, se rompe para siempre y exigirá %d más." % [roundi(rules.pact), roundi(rules.pact_broken)]
	var pact := _game.pact_refusal(member.id)
	_pact_button.visible = member.elder == FamilyMember.Elder.HIGHER_UNCLE and member.pact == FamilyMember.Pact.NONE
	_pact_button.disabled = pact != Elders.Refusal.NONE
	var notes: PackedStringArray = []
	for why: Elders.Refusal in [talk, pact]:
		if not Words.elder_refusal(why).is_empty():
			notes.append(Words.elder_refusal(why))
	_elder_note.text = " ".join(notes)
	_elder_note.visible = not notes.is_empty()


# The ways to win an elder over, one row each, drawn again only when what
# they say changes.
func _draw_ways(ways: Array[Array]) -> void:
	var mark := str(ways)
	if _ways_box.get_meta("drawn", "") == mark:
		return
	_ways_box.set_meta("drawn", mark)
	for old in _ways_box.get_children():
		old.free()
	for way in ways:
		var helps: int = way[2]
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _way_box(helps))
		_ways_box.add_child(card)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 14)
		card.add_child(line)
		var picture := GameIcons.view(String(way[0]))
		picture.custom_minimum_size = Vector2(56, 56)
		picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(picture)
		if helps == 0:
			GameIcons.fade(picture, 0.5, 0.85)
		var words := VBoxContainer.new()
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.alignment = BoxContainer.ALIGNMENT_CENTER
		words.add_theme_constant_override("separation", 2)
		line.add_child(words)
		var said := String(way[1])
		var cut := said.find(": ")
		var title := _label(words, Style.SIZE_SMALL, Style.CREAM_GOLD if helps > 0 else (Style.EMBER if helps < 0 else Style.CREAM))
		title.add_theme_font_override("font", Style.bold())
		title.text = said.substr(0, cut) if cut > 0 else said
		if cut > 0:
			var rest := _label(words, Style.SIZE_TINY, Color(Style.CREAM, 0.78))
			var after := said.substr(cut + 2)
			rest.text = after.left(1).to_upper() + after.substr(1)
		if way.size() > 3:
			# How far the talks have gone toward the next step.
			var dots := HBoxContainer.new()
			dots.add_theme_constant_override("separation", 6)
			words.add_child(dots)
			var toward: Array = way[3]
			for n in int(toward[1]):
				var dot := Label.new()
				dot.text = "●" if n < int(toward[0]) else "○"
				dot.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
				dot.add_theme_color_override("font_color", Style.GOLD if n < int(toward[0]) else Color(Style.CREAM, 0.4))
				dots.add_child(dot)
		var stamp := GameIcons.view("seal_done" if helps > 0 else "seal_missing")
		stamp.name = "Seal"
		stamp.custom_minimum_size = Vector2(44, 44)
		stamp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		stamp.tooltip_text = "Ya lo tienes" if helps > 0 else ("En contra" if helps < 0 else "Todavía no")
		if helps < 0:
			stamp.modulate = Color(1.0, 0.55, 0.45)
		elif helps == 0:
			stamp.modulate = Color(1, 1, 1, 0.55)
		line.add_child(stamp)


static func _way_box(helps: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(Color("1a0f08"), 0.6)
	box.border_color = Color(Style.GOLD, 0.7) if helps > 0 else (Color(Style.EMBER, 0.7) if helps < 0 else ROW_RIM)
	box.set_border_width_all(1)
	box.set_corner_radius_all(ROW_RADIUS)
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_top = 10
	box.content_margin_bottom = 10
	return box


# A relative at the peak of the realm asks for the materials to break through.
func _refresh_request(member: FamilyMember) -> void:
	_request_box.visible = _game.asks_breakthrough(member)
	if not _request_box.visible:
		return
	var lines: PackedStringArray = []
	var stones := _game.breakthrough_cost_stones(member.id)
	var roots := _game.breakthrough_cost_roots(member.id)
	var same := member.character.realm_order == _game.state.character.realm_order and _game.has_next_realm()
	lines.append("Completó la última etapa y te pide los materiales de la ruptura: %s piedras y %d raíces de niebla%s. La intentaría ahora mismo." % [Format.whole(stones), roots, ", los mismos que pide la tuya" if same else ""])
	lines.append("Sus posibilidades dependen de su llama, su fundamento y su raíz. Si falla se pierden las piedras y %d de las raíces, y se lleva una lesión." % _game.breakthrough_roots_lost(member.id))
	if member.waiting_days == 0:
		lines.append("Cada día entero de espera le pesa en la llama.")
	else:
		lines.append("Lleva %s esperando, y cada uno le pesa en la llama." % ("1 día" if member.waiting_days == 1 else "%d días" % member.waiting_days))
	if member.elder != FamilyMember.Elder.NONE:
		var rules := _game.authority_rules()
		if not member.favor_owed:
			lines.append("Dárselos es un favor que te deberá.")
		if _game.elder_standing(member.id) != Elders.Standing.OBEYS:
			lines.append("Como todavía no te obedece, cada día de espera exigirá %d más, hasta %d; y si lo logra, %d más." % [roundi(rules.wait_per_day), roundi(rules.wait_max), roundi(rules.surpassed)])
	_request_text.text = "\n".join(lines)
	_request_stones.text = Format.whole(_game.breakthrough_cost_stones(member.id))
	_request_roots.text = str(_game.breakthrough_cost_roots(member.id))
	_request_wait.text = "Espera: %s" % ("hoy" if member.waiting_days == 0 else ("1 día" if member.waiting_days == 1 else "%d días" % member.waiting_days))
	var refusal := _game.breakthrough_refusal(member.id)
	_grant_button.disabled = refusal != BreakthroughResult.Refusal.NONE
	_request_note.text = Words.breakthrough_refusal(refusal)
	_request_note.visible = not _request_note.text.is_empty()


## Gives the relative of the open sheet the materials, asking first when
## there is a panel to ask with.
func grant_shown() -> void:
	if _shown_id == SHEET_NONE or _game.breakthrough_refusal(_shown_id) != BreakthroughResult.Refusal.NONE:
		return
	var id := _shown_id
	if panel == null:
		_grant(id)
		return
	panel.ask("Darle los materiales", "Se gastan %s piedras y, según salga, de %d a %d raíces de niebla. Lo intenta en este momento y no se puede deshacer." % [Format.whole(_game.breakthrough_cost_stones(id)), _game.breakthrough_roots_lost(id), _game.breakthrough_cost_roots(id)], "Dárselos", _grant.bind(id), "Que espere")


func _grant(id: int) -> void:
	var member := _game.state.member(id)
	var result := _game.grant_breakthrough(id)
	refresh()
	if result.was_attempted():
		SoundBoard.cue("breakthrough_won" if result.success else "breakthrough_lost")
	if not result.was_attempted() or panel == null:
		return
	var who := _full_name(member)
	if result.success:
		var text := "%s rompió el límite del reino: la familia tiene a alguien más en %s. Todos lo vieron." % [who, _realm_name(member)]
		if result.root_forged:
			text += "\n\nSu raíz espiritual se forjó de nuevo: ahora es %s." % Words.talent(member.character.talent)
		panel.notice("Ruptura lograda", text, "Cerrar")
		return
	var text := "El qi de %s se dispersó antes de asentarse. Se perdieron %s piedras y %d de las raíces de niebla, y carga con una lesión." % [who, Format.whole(result.stones_spent), result.roots_spent]
	if result.injury.dropped_stage:
		text += "\n\nEra su tercera lesión seguida: bajó una etapa."
	else:
		text += "\n\nCuando se cure volverá a pedirlo."
	panel.notice("Ruptura fallida", text, "Cerrar")


func grant_button() -> Button:
	return _grant_button


## What the open sheet says about the breakthrough that relative asks for,
## or "" when they ask for none.
func request_text() -> String:
	return _request_text.text if _request_box.visible else ""


func request_note() -> String:
	return _request_note.text if _request_box.visible and _request_note.visible else ""


## The button that shows or hides what giving the materials means.
func request_more_button() -> Button:
	return _request_more


func _realm_name(member: FamilyMember) -> String:
	var realm := _table.realm(member.character.realm_order)
	return realm.name if realm != null else "el reino siguiente"


# What the progress report says of that relative, once it is open and they
# can still advance.
func _report_text(member: FamilyMember) -> String:
	if not member.cultivates or not _game.is_open(Unlocks.Feature.PROGRESS_REPORT):
		return ""
	var parts := PackedStringArray()
	if _cultivation.stage_cost(member.character) != 0 and not _cultivation.is_at_realm_peak(member.character):
		parts.append(Words.verdict(_game.progress_verdict(member.id)))
	var change := Words.power_change(_game.power_change(member.id))
	if not change.is_empty():
		parts.append(change)
	return " · ".join(parts)


## Has the day's conversation with the elder of the open sheet.
func talk_shown() -> void:
	if _shown_id == SHEET_NONE:
		return
	var member := _game.state.member(_shown_id)
	if _game.talk(_shown_id) == Elders.Refusal.NONE and panel != null:
		var photo := faces.photo(member.character.look) if faces != null else null
		panel.say(_full_name(member), talks.line(member.elder, member.talks), photo if photo != null else AVATARS[member.role])
	refresh()


## Agrees the pact of the vein with the elder of the open sheet.
func pact_shown() -> void:
	if _shown_id == SHEET_NONE:
		return
	_game.make_pact(_shown_id)
	refresh()


## Why the open relative cannot be given that task now, or "".
func task_refusal_words(task: int) -> String:
	var member := _game.state.member(_shown_id)
	if member == null:
		return ""
	if member.task == task:
		return "Ya está en esa tarea."
	var why := _game.task_refusal(member.id, task as FamilyMember.Task)
	if why == TaskRules.Refusal.ELDER_REFUSES:
		guide_happened.emit("elder_refuses")
		return _task_advice(member)
	if why == TaskRules.Refusal.NO_SLOT:
		return "No quedan puestos en esa tarea: mejora su edificio (tócalo en el valle, o en Sucesos › Edificios) para tener más."
	return Words.refusal(why)


## Why the materials of a breakthrough cannot be given now, or "".
func grant_refusal_words() -> String:
	var why := _game.breakthrough_refusal(_shown_id)
	match why:
		BreakthroughResult.Refusal.NOT_ENOUGH_STONES:
			return WhyNot.short_of("piedras", _game.state.stones, _game.breakthrough_cost_stones(_shown_id))
		BreakthroughResult.Refusal.NOT_ENOUGH_ROOTS:
			return WhyNot.short_of("raíces de niebla", _game.state.roots, _game.breakthrough_cost_roots(_shown_id))
	return Words.breakthrough_refusal(why)


func talk_button() -> Button:
	return _talk_button


func pact_button() -> Button:
	return _pact_button


## What the open sheet says about dealing with that elder, or "" when it
## says nothing.
func elder_text() -> String:
	return String(_words.get("elder", "")) if _shown_id != SHEET_NONE and _dealing else ""


func elder_note() -> String:
	return _elder_note.text if _dealing and _elder_note.visible else ""


## The player's authority under the title, once it shows.
func standing_text() -> String:
	return _standing.text


func _refresh_tasks(member: FamilyMember) -> void:
	var tasks_open := _game.is_open(Unlocks.Feature.TASKS)
	_task_icon.texture = GameIcons.texture(TASK_ICONS[member.task])
	_task_icon.visible = member.cultivates
	if not member.cultivates:
		_task_title.text = "Todavía no puede trabajar."
		_sheet_task.text = ""
		_words["task"] = _task_title.text
	elif not tasks_open:
		_task_title.text = Words.task_doing(member.task)
		_sheet_task.text = "%s\n\nPodrás repartir las tareas en la etapa %d." % [Words.task_meaning(member.task), _tasks_stage]
		_words["task"] = "%s. %s" % [_task_title.text, _sheet_task.text]
	else:
		var note := "" if not member.is_working() else " Mientras tanto cultiva a la mitad."
		_task_title.text = Words.task_doing(member.task)
		_sheet_task.text = "%s%s" % [Words.task_meaning(member.task), note]
		_words["task"] = "%s. %s" % [_task_title.text, _sheet_task.text]
	_sheet_task.visible = not _sheet_task.text.is_empty()
	_task_grid.visible = tasks_open and member.cultivates
	_task_note.text = _task_advice(member) if _task_grid.visible else ""
	_task_note.visible = not _task_note.text.is_empty()
	_task_note.add_theme_color_override("font_color", Style.EMBER if _task_note.text.begins_with("No acepta") else Color(Style.CREAM, 0.7))
	for task: int in _task_buttons:
		var button := _task_buttons[task]
		var which := task as FamilyMember.Task
		button.visible = tasks_open and member.cultivates
		var slots := _game.task_slots(which)
		_task_slots[task].text = "" if slots == TaskRules.UNLIMITED else "%d de %d" % [_game.state.count_on(which), slots]
		_task_slots[task].visible = not _task_slots[task].text.is_empty()
		var chosen := member.task == which
		button.disabled = chosen or _game.task_refusal(member.id, which) != TaskRules.Refusal.NONE
		button.tooltip_text = Words.refusal(_game.task_refusal(member.id, which))
		button.modulate = Color(1, 1, 1, 1.0 if chosen or not button.disabled else 0.42)
		# The task they have reads as chosen, not as unavailable. Its look
		# changes only when it does, not every frame.
		if not button.has_meta("chosen") or bool(button.get_meta("chosen")) != chosen:
			button.set_meta("chosen", chosen)
			button.add_theme_stylebox_override("disabled", _tile_chosen if chosen else _tile_plain)
			_task_names[task].add_theme_color_override("font_color", Style.CREAM_GOLD if chosen else Style.CREAM)


# How to give a task, or why it cannot be changed: an elder who does not
# take orders, or the uncle who keeps the pact of the vein.
func _task_advice(member: FamilyMember) -> String:
	for task in range(FamilyMember.Task.size()):
		if task != member.task and _game.task_refusal(member.id, task as FamilyMember.Task) == TaskRules.Refusal.ELDER_REFUSES:
			# The Trato tab shows only once dealing with the elders opens.
			var where := " Mira la pestaña Trato." if _game.is_open(Unlocks.Feature.ELDERS) else ""
			return "No acepta tus órdenes: no puedes cambiarle de tarea hasta que tu autoridad llegue a %d (tienes %d).%s" % [
				roundi(_game.elder_demand(member.id)), roundi(_game.authority().total()), where]
	if member.pact == FamilyMember.Pact.KEPT:
		var rules := _game.authority_rules()
		return "Tiene el pacto de la vena: si le das otra tarea, el pacto se rompe para siempre y exigirá %d más." % roundi(rules.pact_broken)
	return "Toca una tarea para mandarle ahí."


## What a task's tile says: the task and, when its places are counted, how
## many are taken.
func task_words(task: FamilyMember.Task) -> String:
	if not _task_slots[task].visible:
		return _task_names[task].text
	return "%s · %s" % [_task_names[task].text, _task_slots[task].text]


## Whether the open sheet's relative already does that task.
func task_chosen(task: FamilyMember.Task) -> bool:
	return bool(_task_buttons[task].get_meta("chosen", false))


## Gives the relative of the open sheet that task.
func choose_task(task: FamilyMember.Task) -> void:
	if _shown_id == SHEET_NONE:
		return
	if panel != null and _game.would_break_pact(_shown_id, task) and _game.task_refusal(_shown_id, task) == TaskRules.Refusal.NONE:
		var id := _shown_id
		var rules := _game.authority_rules()
		var warning := "Tiene tu palabra de que seguiría en la vena. Si le das otra tarea, el pacto se rompe para siempre: exigirá %d más y perderás %d de trato." % [roundi(rules.pact_broken), roundi(rules.broken_pact_dealing)]
		panel.ask("Romper el pacto", warning, "Darle otra tarea", func() -> void:
			_game.assign_task(id, task)
			refresh(), "Dejar la vena como está")
		return
	_game.assign_task(_shown_id, task)
	refresh()


## Heals the relative of the open sheet with herbs.
func heal_shown() -> void:
	if _shown_id == SHEET_NONE:
		return
	if _game.heal(_shown_id) == TaskRules.Refusal.NONE:
		SoundBoard.cue("heal")
	refresh()


## Gives the relative of the open sheet a medicinal bath.
func bathe_shown() -> void:
	if _shown_id == SHEET_NONE:
		return
	if _game.bathe(_shown_id) == TaskRules.Refusal.NONE:
		SoundBoard.cue("heal")
	refresh()


## Recognises the relative of the open sheet before the family.
func recognize_shown() -> void:
	if _shown_id == SHEET_NONE:
		return
	if _game.recognize(_shown_id) == Flames.Refusal.NONE:
		SoundBoard.cue("recognize")
		guide_happened.emit("recognize")
	refresh()


func recognize_button() -> Button:
	return _recognize_button


func recognize_note() -> String:
	return _recognize_note.text if _recognize_note.visible else ""


## What recognising does, as the sheet explains it.
func recognize_rule() -> String:
	return _recognize_rule.text


## What the task tab says under the tiles: how to give a task, or why it
## cannot be changed.
func task_note() -> String:
	return _task_note.text if _task_note.visible else ""


## The lines of history written on the open sheet, latest first.
func history_text() -> String:
	return String(_words.get("history", ""))


func task_button(task: FamilyMember.Task) -> Button:
	return _task_buttons.get(task)


func heal_button() -> Button:
	return _heal_button


func bath_button() -> Button:
	return _bath_button


func tab_button(which: Tab) -> Button:
	return _tab_buttons.get(which)


## The page of a tab of the sheet.
func page(which: Tab) -> Control:
	return _pages.get(which)


# What is happening to a relative right now, when it is worth telling: the
# key of each picture and what it says.
func _states(member: FamilyMember) -> Dictionary:
	var out := {}
	var character := member.character
	if not member.cultivates:
		return out
	if character.is_injured():
		out["injury"] = "Lesión: %s" % Format.duration(character.injury_seconds_left)
	if _game.asks_breakthrough(member):
		out["asks"] = "Pide los materiales para romper el reino"
	elif _cultivation.is_at_realm_peak(character) and not _cultivation.has_next_realm(character):
		out["peak"] = "En la cima del plano: ya no puede avanzar más aquí"
	elif _cultivation.is_at_realm_peak(character):
		out["peak"] = "En la cima del reino: pedirá la ruptura cuando se cure"
	elif _cultivation.stage_cost(character) > 0:
		match _family_rules.mood_of(character.pace):
			FamilyRules.Mood.BOTTLENECK:
				out["bottleneck"] = "Pasa por un cuello de botella"
			FamilyRules.Mood.INSIGHT:
				out["insight"] = "Tuvo una iluminación"
	if member.bath_seconds_left > 0.0:
		out["bath"] = "En el baño medicinal: queda %s" % Format.duration(member.bath_seconds_left)
	if _game.progress_verdict(member.id) != FamilyRules.Verdict.UNKNOWN:
		var report := _report_text(member)
		if not report.is_empty():
			out["report"] = report
	return out


# What is happening to a relative, in words, as the rows and the sheet tell it.
func _state_text(member: FamilyMember, separator: String) -> String:
	var parts: PackedStringArray = []
	var states := _states(member)
	for key: String in ["injury", "asks", "peak", "bottleneck", "insight"]:
		if states.has(key):
			parts.append(String(states[key]))
	return separator.join(parts)


func _fill_bar(bar: StageBar, member: FamilyMember) -> void:
	var cost := _cultivation.stage_cost(member.character)
	bar.visible = member.cultivates and cost > 0
	if bar.visible:
		bar.value = member.character.qi / cost


func _full_name(member: FamilyMember) -> String:
	return ("%s %s" % [_game.state.family_name, member.character.name]).strip_edges()


# --- the list: which rows, in which order -----------------------------------

func _in_group(member: FamilyMember, key: String) -> bool:
	for each in GROUPS:
		if each["key"] == key:
			var roles: Array = each["roles"]
			return roles.is_empty() or roles.has(member.role)
	return false


func _passes(member: FamilyMember) -> bool:
	if not _in_group(member, group):
		return false
	var wanted := fold(search.strip_edges())
	if not wanted.is_empty() and not fold(_full_name(member)).contains(wanted):
		return false
	match filter:
		Filter.INJURED:
			return member.cultivates and member.character.is_injured()
		Filter.ASKS:
			return _game.asks_breakthrough(member)
		Filter.WORKING:
			return member.cultivates and member.is_working()
	return true


## Lower case with no accents, so "zhao lin" finds "Zhao Lín".
static func fold(words: String) -> String:
	var out := words.to_lower()
	for pair: Array in [["á", "a"], ["é", "e"], ["í", "i"], ["ó", "o"], ["ú", "u"], ["ü", "u"], ["ñ", "n"]]:
		out = out.replace(pair[0], pair[1])
	return out


func _sorted_ids() -> Array[int]:
	var members: Array[FamilyMember] = []
	for member in _game.state.family:
		if _rows.has(member.id):
			members.append(member)
	match sort:
		Sort.POWER:
			members.sort_custom(func(a: FamilyMember, b: FamilyMember) -> bool:
				var pa := _game.power_of(a.id) if a.cultivates else -1
				var pb := _game.power_of(b.id) if b.cultivates else -1
				return pa > pb if pa != pb else a.id < b.id)
		Sort.NAME:
			members.sort_custom(func(a: FamilyMember, b: FamilyMember) -> bool:
				var na := fold(a.character.name)
				var nb := fold(b.character.name)
				return na < nb if na != nb else a.id < b.id)
	var ids: Array[int] = []
	for member in members:
		ids.append(member.id)
	return ids


# Puts the rows in their order, shows those that pass and their groups'
# headings when the list is in the family's order. Everything stays in the
# list and is only moved and shown or hidden: what joins the tree again is
# taken as new (its touch would be given a second sound).
func _arrange() -> void:
	var ids := _sorted_ids()
	var keep := {}
	for id in ids:
		keep[id] = _passes(_game.state.member(id))
	var mark := "%s|%s|%s|%d" % [ids, keep, group, sort]
	if _rows_box.get_meta("arranged", "") == mark:
		return
	_rows_box.set_meta("arranged", mark)
	_order = ids
	var heading_of := ""
	var used := {}
	var index := 0
	var any := false
	for id in ids:
		var member := _game.state.member(id)
		_row_frames[id].visible = keep[id]
		if keep[id] and sort == Sort.FAMILY and group == GROUP_ALL and Words.role_group(member.role) != heading_of:
			heading_of = Words.role_group(member.role)
			_rows_box.move_child(_headings[heading_of], index)
			used[heading_of] = true
			index += 1
		_rows_box.move_child(_row_frames[id], index)
		index += 1
		any = any or keep[id]
	for heading: String in _headings:
		_headings[heading].visible = used.has(heading)
	_rows_box.move_child(_nobody, -1)
	_nobody.visible = not any
	_rows_box.move_child(_foot, -1)


# --- building the list -------------------------------------------------------

func _build_list() -> void:
	_list_view = Control.new()
	_list_view.name = "ListView"
	_list_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_list_view)

	var main := VBoxContainer.new()
	main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	main.offset_left = 24
	main.offset_right = -24
	main.offset_top = 18
	main.add_theme_constant_override("separation", 10)
	_list_view.add_child(main)
	# The header: the force's name in the title font, its power, who heads
	# it and, once it counts, the player's authority.
	_title = _label(main, Style.SIZE_HEADING, Style.CREAM)
	_title.add_theme_font_override("font", Style.display())
	_force_power = PowerTag.new(Style.SIZE_BODY, Style.CREAM_GOLD)
	main.add_child(_force_power)
	_subtitle = _label(main, Style.SIZE_SMALL, Color(Style.CREAM, 0.6))
	_standing_box = HBoxContainer.new()
	_standing_box.add_theme_constant_override("separation", 12)
	main.add_child(_standing_box)
	var seal := GameIcons.view("authority")
	seal.custom_minimum_size = Vector2(44, 44)
	seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_standing_box.add_child(seal)
	_standing = _label(_standing_box, Style.SIZE_TINY, Color(Style.CREAM, 0.75))
	_standing.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	# The group shown and the order, then the search.
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 10)
	main.add_child(tools)
	group_pick = PickList.new()
	group_pick.name = "GroupPick"
	group_pick.tooltip_text = "Elegir qué grupo ver"
	group_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	group_pick.picked.connect(func(key: String) -> void:
		show_group(key)
		guide_happened.emit("group"))
	tools.add_child(group_pick)
	var pill := PanelContainer.new()
	pill.add_theme_stylebox_override("panel", pill_box(false))
	main.add_child(pill)
	var inside := HBoxContainer.new()
	inside.add_theme_constant_override("separation", 8)
	pill.add_child(inside)
	var lens := GameIcons.view("search")
	lens.name = "Lens"
	lens.custom_minimum_size = Vector2(34, 34)
	lens.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lens.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	_sort_button = pill_button("", SORT_NAMES[sort])
	_sort_button.name = "Sort"
	_sort_button.tooltip_text = "Cambiar el orden"
	_sort_button.pressed.connect(next_sort)
	tools.add_child(_sort_button)

	# The filters, as pills with a picture.
	var filters := HFlowContainer.new()
	filters.add_theme_constant_override("h_separation", 8)
	filters.add_theme_constant_override("v_separation", 8)
	main.add_child(filters)
	for each in FILTERS:
		var which: Filter = each["filter"]
		var button := pill_button(String(each["icon"]), String(each["name"]))
		button.toggle_mode = true
		button.name = "Filter%d" % which
		button.pressed.connect(func() -> void: set_filter(which))
		filters.add_child(button)
		_filter_buttons[which] = button

	_list = ScrollContainer.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	main.add_child(_list)
	_rows_box = VBoxContainer.new()
	_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_box.add_theme_constant_override("separation", 8)
	_list.add_child(_rows_box)
	for member in _game.state.family:
		var heading := Words.role_group(member.role)
		if not _headings.has(heading):
			_headings[heading] = _heading(heading)
			_rows_box.add_child(_headings[heading])
		_build_row(member)
		_rows_box.add_child(_row_frames[member.id])
	_nobody = Label.new()
	_nobody.text = "Nadie coincide."
	_nobody.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nobody.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	_nobody.add_theme_color_override("font_color", Color(Style.CREAM, 0.55))
	# Room at the foot so the last row clears the round buttons.
	_rows_box.add_child(_nobody)
	_foot = Control.new()
	_foot.custom_minimum_size = Vector2(0, 90)
	_rows_box.add_child(_foot)

	_show_groups()
	_arrange()


func _heading(words: String) -> Control:
	var box := VBoxContainer.new()
	box.name = "Heading_" + words.validate_node_name()
	box.add_theme_constant_override("separation", 4)
	var space := Control.new()
	space.custom_minimum_size = Vector2(0, 6)
	box.add_child(space)
	var title := _label(box, Style.SIZE_SMALL, Style.GOLD)
	title.add_theme_font_override("font", Style.display())
	title.text = words
	_rule(box)
	return box


# A relative as a row of glass: their portrait; name and power; who they
# are; where they stand with small pictures of what is happening to them and
# the stage's bar; and the report when there is one. The glass is a panel as
# tall as what it says; a clear button over all of it takes the touch.
func _build_row(member: FamilyMember) -> void:
	var id := member.id
	var frame := PanelContainer.new()
	frame.name = "Row%d" % id
	frame.add_theme_stylebox_override("panel", _row_box(ROW_FILL))
	_row_frames[id] = frame
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	frame.add_child(margin)
	var across := HBoxContainer.new()
	across.add_theme_constant_override("separation", 14)
	across.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(across)
	var face := IconDisc.new(AVATARS[member.role], "", AVATAR)
	face.name = "Face"
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.focus_mode = Control.FOCUS_NONE
	face.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	across.add_child(face)
	_row_faces[member.id] = face
	var inside := VBoxContainer.new()
	inside.add_theme_constant_override("separation", 3)
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	across.add_child(inside)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.add_child(top)
	var name_words := _label(top, Style.SIZE_BODY, Style.CREAM)
	name_words.autowrap_mode = TextServer.AUTOWRAP_OFF
	name_words.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_words.clip_text = true
	name_words.text = _full_name(member)
	name_words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row_name[id] = name_words
	var power := PowerTag.new(Style.SIZE_SMALL, Style.CREAM_GOLD)
	power.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(power)
	_row_power[id] = power
	_row_who[id] = _label(inside, Style.SIZE_SMALL, Color(Style.GOLD, 0.85))
	_row_who[id].text = "%s · %s" % [Words.role(member), Words.years(member.age)]
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.add_child(line)
	_row_stage[id] = _label(line, Style.SIZE_TINY, Color(Style.CREAM, 0.6))
	_row_stage[id].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row_stage[id].size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_row_task[id] = _small_picture(line, "cultivation")
	var pictures := {}
	for key: String in ["injury", "asks", "peak", "bottleneck", "insight", "bath"]:
		pictures[key] = _small_picture(line, STATE_ICONS[key])
	_row_states[id] = pictures
	_row_note[id] = _label(line, Style.SIZE_TINY, Style.EMBER)
	_row_note[id].autowrap_mode = TextServer.AUTOWRAP_OFF
	_row_note[id].size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bar := StageBar.new()
	bar.custom_minimum_size = Vector2(0, 10)
	inside.add_child(bar)
	_row_bar[id] = bar
	var report := HBoxContainer.new()
	report.add_theme_constant_override("separation", 6)
	report.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.add_child(report)
	_small_picture(report, "report").visible = true
	_row_report[id] = _label(report, Style.SIZE_TINY, Color(Style.CREAM, 0.7))
	_row_report[id].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row_report[id].size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_row_report_box[id] = report
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	var clear := StyleBoxEmpty.new()
	for state: String in ["normal", "hover", "focus", "disabled"]:
		button.add_theme_stylebox_override(state, clear)
	var lit := _row_box(Color(1, 0.95, 0.85, 0.06))
	lit.shadow_size = 0
	button.add_theme_stylebox_override("pressed", lit)
	button.pressed.connect(open_member.bind(id))
	frame.add_child(button)
	_rows[id] = button


func _small_picture(parent: Container, icon_name: String) -> TextureRect:
	var picture := GameIcons.view(icon_name)
	picture.custom_minimum_size = Vector2(STATE_ICON, STATE_ICON)
	picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	picture.visible = false
	parent.add_child(picture)
	return picture


static func _row_box(fill: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = ROW_RIM
	box.set_border_width_all(1)
	box.set_corner_radius_all(ROW_RADIUS)
	box.shadow_color = Color(0, 0, 0, 0.25)
	box.shadow_size = 3
	box.shadow_offset = Vector2(0, 2)
	return box


## A pill of glass: the search, the order, the filters. Lit, it has a gold
## rim and a warmer fill. The Hall uses the same.
static func pill_box(lit: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(Color("3a2414"), 0.9) if lit else ROW_FILL
	box.border_color = Style.GOLD if lit else ROW_RIM
	box.set_border_width_all(2 if lit else 1)
	box.set_corner_radius_all(24)
	box.content_margin_left = 14
	box.content_margin_right = 16
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	return box


## A pill that can be pressed, with a picture and words.
static func pill_button(icon_name: String, words: String) -> Button:
	var button := Button.new()
	button.text = words
	button.focus_mode = Control.FOCUS_NONE
	if GameIcons.has(icon_name):
		# Drawn no wider than this; expanded, a pill that only fits its
		# words would leave it no room at all.
		button.icon = GameIcons.texture(icon_name)
		button.add_theme_constant_override("icon_max_width", 30)
		button.add_theme_constant_override("h_separation", 8)
	button.add_theme_font_size_override("font_size", Style.SIZE_TINY)
	for state: String in ["normal", "hover", "disabled", "focus"]:
		button.add_theme_stylebox_override(state, pill_box(false))
	for state: String in ["pressed", "hover_pressed"]:
		button.add_theme_stylebox_override(state, pill_box(true))
	for state: String in ["font_color", "font_hover_color", "font_focus_color"]:
		button.add_theme_color_override(state, Style.CREAM)
	for state: String in ["font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, Style.CREAM_GOLD)
	return button


# --- building the sheet ------------------------------------------------------

func _build_sheet() -> void:
	_sheet = Control.new()
	_sheet.name = "Sheet"
	_sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_sheet)
	var veil := ColorRect.new()
	veil.color = VEIL
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.add_child(veil)
	_sheet_scroll = ScrollContainer.new()
	_sheet_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sheet_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_sheet.add_child(_sheet_scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 32)
	margin.add_theme_constant_override("margin_right", 32)
	margin.add_theme_constant_override("margin_top", 22)
	# Room at the foot for the round way back to the valley.
	margin.add_theme_constant_override("margin_bottom", 110)
	_sheet_scroll.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)

	# The person: portrait, name, who they are and their power.
	var hero := HBoxContainer.new()
	hero.add_theme_constant_override("separation", 18)
	column.add_child(hero)
	_sheet_avatar = IconDisc.new("adults", "", 116.0)
	_sheet_avatar.name = "Face"
	_sheet_avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet_avatar.focus_mode = Control.FOCUS_NONE
	hero.add_child(_sheet_avatar)
	var who := VBoxContainer.new()
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.alignment = BoxContainer.ALIGNMENT_CENTER
	who.add_theme_constant_override("separation", 4)
	hero.add_child(who)
	_sheet_name = _label(who, Style.SIZE_HEADING, Style.CREAM)
	_sheet_name.add_theme_font_override("font", Style.display())
	_sheet_role = _label(who, Style.SIZE_BODY, Style.GOLD)
	_sheet_power = PowerTag.new(Style.SIZE_LARGE, Style.CREAM_GOLD)
	who.add_child(_sheet_power)
	_sheet_power.make_tappable()
	_sheet_power.pressed.connect(open_power)
	# Room for the cross that closes the sheet.
	var room := Control.new()
	room.custom_minimum_size = Vector2(40, 0)
	hero.add_child(room)

	# Where they stand.
	var stage_line := HBoxContainer.new()
	stage_line.add_theme_constant_override("separation", 12)
	column.add_child(stage_line)
	_sheet_stage = _label(stage_line, Style.SIZE_SMALL, Style.CREAM)
	_sheet_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sheet_share = _label(stage_line, Style.SIZE_BODY, Style.CREAM_GOLD)
	_sheet_share.add_theme_font_override("font", Style.bold())
	_sheet_share.autowrap_mode = TextServer.AUTOWRAP_OFF
	_sheet_bar = StageBar.new()
	_sheet_bar.custom_minimum_size = Vector2(0, 14)
	column.add_child(_sheet_bar)
	_sheet_qi = _label(column, Style.SIZE_TINY, Color(Style.CREAM, 0.6))
	_sheet_qi.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	# What they are, as medallions, and what the last one touched means.
	_medals = PersonMedals.new()
	_medals.explained.connect(func(words: String) -> void:
		_hint.text = "" if _hint.text == words else words
		_hint.visible = not _hint.text.is_empty()
		guide_happened.emit("medal"))
	column.add_child(_medals)
	_hint = _label(column, Style.SIZE_SMALL, Color(Style.CREAM, 0.8))
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.visible = false

	# What is happening to them.
	_chips = HFlowContainer.new()
	_chips.alignment = FlowContainer.ALIGNMENT_CENTER
	_chips.add_theme_constant_override("h_separation", 8)
	_chips.add_theme_constant_override("v_separation", 8)
	column.add_child(_chips)
	for key in STATES:
		var chip := PanelContainer.new()
		chip.name = "Chip_" + key
		chip.add_theme_stylebox_override("panel", pill_box(false))
		_chips.add_child(chip)
		var inside := HBoxContainer.new()
		inside.add_theme_constant_override("separation", 8)
		chip.add_child(inside)
		var picture := GameIcons.view(STATE_ICONS[key])
		picture.custom_minimum_size = Vector2(30, 30)
		inside.add_child(picture)
		var urgent := key in ["injury", "asks"]
		var words := _label(inside, Style.SIZE_TINY, Style.EMBER if urgent else (Style.CREAM_GOLD if key == "insight" else Style.CREAM))
		words.autowrap_mode = TextServer.AUTOWRAP_OFF
		words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_chip[key] = chip
		_chip_words[key] = words

	_build_request(column)

	# What can be done for them.
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 18)
	column.add_child(actions)
	_heal_button = RoundButton.new("heal", "Curar")
	_heal_button.name = "Heal"
	_heal_button.pressed.connect(heal_shown)
	WhyNot.attach(_heal_button, func() -> String: return WhyNot.task(_game, _game.heal_refusal(_shown_id), _game.heal_cost()))
	actions.add_child(_heal_button)
	_bath_button = RoundButton.new("bath", "Baño")
	_bath_button.name = "Bath"
	_bath_button.pressed.connect(bathe_shown)
	WhyNot.attach(_bath_button, func() -> String: return WhyNot.task(_game, _game.bath_refusal(_shown_id), _game.bath_cost()))
	actions.add_child(_bath_button)
	_recognize_button = RoundButton.new("salute", "Reconocer")
	_recognize_button.name = "Recognize"
	_recognize_button.tooltip_text = "Reconocer ante la familia"
	_recognize_button.pressed.connect(recognize_shown)
	WhyNot.attach(_recognize_button, func() -> String: return Words.recognition_refusal(_game.recognition_refusal(_shown_id)))
	actions.add_child(_recognize_button)
	_bath_note = _label(column, Style.SIZE_TINY, Color(Style.CREAM, 0.6))
	_bath_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_recognize_note = _label(column, Style.SIZE_TINY, Color(Style.CREAM, 0.6))
	_recognize_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_recognize_rule = _label(column, Style.SIZE_TINY, Color(Style.CREAM, 0.6))
	_recognize_rule.name = "RecognizeRule"
	_recognize_rule.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	# The tabs, and their pages.
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	column.add_child(tabs)
	for each in TABS:
		var which: Tab = each["tab"]
		var button := Button.new()
		button.name = "Tab%d" % which
		button.text = String(each["name"])
		button.icon = GameIcons.texture(String(each["icon"]))
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_constant_override("icon_max_width", 30)
		button.add_theme_constant_override("h_separation", 6)
		button.add_theme_font_override("font", Style.display())
		button.add_theme_font_size_override("font_size", Style.SIZE_TINY)
		button.pressed.connect(show_tab.bind(which))
		tabs.add_child(button)
		_tab_buttons[which] = button
	_rule(column)
	_pages[Tab.TASK] = _build_task_page(column)
	_pages[Tab.CHARACTER] = _build_traits_page(column)
	_pages[Tab.FLAME] = _build_flame_page(column)
	_pages[Tab.DEALING] = _build_elder_page(column)
	# Room at the foot, so the last of the sheet clears the round buttons.
	var foot := Control.new()
	foot.custom_minimum_size = Vector2(0, NavBar.MENU_DISC + NavBar.MARGIN + 16)
	column.add_child(foot)

	_back_button = Button.new()
	_back_button.name = "CloseSheet"
	_back_button.text = "✕"
	_back_button.tooltip_text = "Volver a la lista"
	_back_button.add_theme_font_size_override("font_size", Style.SIZE_TITLE)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		_back_button.add_theme_color_override(state, Style.CREAM)
	_back_button.add_theme_color_override("font_outline_color", Style.WOOD_DARK)
	_back_button.add_theme_constant_override("outline_size", 8)
	_back_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_back_button.offset_left = -72
	_back_button.offset_right = -16
	_back_button.offset_top = 12
	_back_button.offset_bottom = 68
	# A dark round backing, so the cross reads over whatever scrolls under it.
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var disc := StyleBoxFlat.new()
		disc.bg_color = Color(Style.WOOD_DARK, 0.92 if state != "pressed" else 1.0)
		disc.border_color = Color(Style.WOOD_EDGE, 0.7)
		disc.set_border_width_all(2)
		disc.set_corner_radius_all(28)
		disc.content_margin_bottom = 4
		_back_button.add_theme_stylebox_override(state, disc)
	_back_button.add_theme_font_size_override("font_size", Style.SIZE_HEADING)
	_back_button.pressed.connect(close_member)
	_sheet.add_child(_back_button)


# Shows the page of the tab chosen; the elders' tab only when there is one.
func _show_pages() -> void:
	_tab_buttons[Tab.DEALING].visible = _dealing
	if tab == Tab.DEALING and not _dealing:
		tab = Tab.TASK
	for which: int in _pages:
		_pages[which].visible = which == tab
	var mark := "%d" % tab
	if _tabs_drawn == mark:
		return
	_tabs_drawn = mark
	for which: int in _tab_buttons:
		var button := _tab_buttons[which]
		var on := which == tab
		for state: String in ["normal", "hover", "pressed", "focus"]:
			button.add_theme_stylebox_override(state, tab_box(on))
		for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			button.add_theme_color_override(state, Style.CREAM_GOLD if on else Color(Style.CREAM, 0.65))


## A wooden tab: lit when it is the one shown. The valley's tabs use it too.
static func tab_box(on: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(Style.WOOD, 0.85) if on else Color(Style.WOOD_DARK, 0.55)
	box.border_color = Style.WOOD_EDGE if on else Color(Style.WOOD_EDGE, 0.25)
	box.border_width_top = 2
	box.border_width_left = 1
	box.border_width_right = 1
	box.corner_radius_top_left = 14
	box.corner_radius_top_right = 14
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	return box


func _build_request(column: VBoxContainer) -> void:
	_request_box = PanelContainer.new()
	_request_box.name = "Request"
	var box := _row_box(Color(Color("2a160c"), 0.9))
	box.border_color = Style.EMBER
	box.set_border_width_all(2)
	box.content_margin_left = 16
	box.content_margin_right = 16
	box.content_margin_top = 12
	box.content_margin_bottom = 12
	_request_box.add_theme_stylebox_override("panel", box)
	column.add_child(_request_box)
	var inside := VBoxContainer.new()
	inside.add_theme_constant_override("separation", 10)
	_request_box.add_child(inside)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	inside.add_child(head)
	var wall := GameIcons.view("breakthrough")
	wall.custom_minimum_size = Vector2(56, 56)
	head.add_child(wall)
	var title := _label(head, Style.SIZE_BODY, Style.CREAM_GOLD)
	title.add_theme_font_override("font", Style.display())
	title.text = "Pide romper el reino"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var costs := HBoxContainer.new()
	costs.add_theme_constant_override("separation", 10)
	inside.add_child(costs)
	_request_stones = _cost(costs, "stones")
	_request_roots = _cost(costs, "roots")
	_request_wait = _label(costs, Style.SIZE_TINY, Color(Style.CREAM, 0.7))
	_request_wait.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_request_wait.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_request_wait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_grant_button = Button.new()
	_grant_button.text = "Darle los materiales"
	Style.wood_button(_grant_button, Style.SIZE_SMALL)
	_grant_button.pressed.connect(grant_shown)
	WhyNot.attach(_grant_button, func() -> String: return grant_refusal_words())
	inside.add_child(_grant_button)
	_request_note = _label(inside, Style.SIZE_TINY, Color(Style.CREAM, 0.7))
	_request_more = Style.word_button("¿Qué pasa si se los doy?", Style.SIZE_TINY, Color(Style.CREAM, 0.75))
	_request_more.add_theme_font_override("font", Style.italic())
	_request_more.pressed.connect(func() -> void: _request_text.visible = not _request_text.visible)
	inside.add_child(_request_more)
	_request_text = _label(inside, Style.SIZE_TINY, Color(Style.CREAM, 0.8))
	_request_text.visible = false


func _cost(parent: Container, icon_name: String) -> Label:
	var picture := GameIcons.view(icon_name)
	picture.custom_minimum_size = Vector2(34, 34)
	parent.add_child(picture)
	var amount := _label(parent, Style.SIZE_BODY, Style.CREAM)
	amount.add_theme_font_override("font", Style.bold())
	amount.autowrap_mode = TextServer.AUTOWRAP_OFF
	amount.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return amount


func _build_task_page(column: VBoxContainer) -> Control:
	var task_page := VBoxContainer.new()
	task_page.name = "TaskPage"
	task_page.add_theme_constant_override("separation", 14)
	column.add_child(task_page)
	var now := HBoxContainer.new()
	now.add_theme_constant_override("separation", 16)
	task_page.add_child(now)
	_task_icon = GameIcons.view("cultivation")
	_task_icon.custom_minimum_size = Vector2(76, 76)
	_task_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	now.add_child(_task_icon)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	now.add_child(words)
	_task_title = _label(words, Style.SIZE_BODY, Style.CREAM_GOLD)
	_task_title.add_theme_font_override("font", Style.display())
	_sheet_task = _label(words, Style.SIZE_SMALL, Color(Style.CREAM, 0.8))
	_task_note = _label(task_page, Style.SIZE_SMALL, Color(Style.CREAM, 0.7))
	_task_note.name = "TaskNote"
	_task_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_task_grid = GridContainer.new()
	_task_grid.columns = 3
	_task_grid.add_theme_constant_override("h_separation", 10)
	_task_grid.add_theme_constant_override("v_separation", 10)
	task_page.add_child(_task_grid)
	for task in range(FamilyMember.Task.size()):
		var tile := Button.new()
		tile.name = "Task%d" % task
		tile.focus_mode = Control.FOCUS_NONE
		tile.custom_minimum_size = Vector2(0, 150)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for state: String in ["normal", "focus"]:
			tile.add_theme_stylebox_override(state, _tile_plain)
		tile.add_theme_stylebox_override("hover", _tile_box(false, true))
		tile.add_theme_stylebox_override("pressed", _tile_chosen)
		tile.pressed.connect(choose_task.bind(task))
		_task_grid.add_child(tile)
		var inside := VBoxContainer.new()
		inside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inside.offset_top = 8
		inside.offset_bottom = -6
		inside.offset_left = 4
		inside.offset_right = -4
		inside.add_theme_constant_override("separation", 2)
		inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(inside)
		var picture := GameIcons.view(TASK_ICONS[task])
		picture.custom_minimum_size = Vector2(0, 58)
		inside.add_child(picture)
		var title := _label(inside, Style.SIZE_TINY, Style.CREAM)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.text = Words.task(task as FamilyMember.Task)
		var slots := _label(inside, Style.SIZE_TINY, Color(Style.CREAM, 0.55))
		slots.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_task_buttons[task] = tile
		WhyNot.attach(tile, task_refusal_words.bind(task))
		_task_names[task] = title
		_task_slots[task] = slots
	return task_page


static func _tile_box(chosen: bool, lit := false) -> StyleBoxFlat:
	var box := _row_box(Color(Color("3a2414"), 0.85) if chosen else (Color(Color("2a1a10"), 0.75) if lit else ROW_FILL))
	box.border_color = Style.GOLD if chosen else ROW_RIM
	box.set_border_width_all(3 if chosen else 1)
	return box


func _build_traits_page(column: VBoxContainer) -> Control:
	_traits_box = VBoxContainer.new()
	_traits_box.name = "CharacterPage"
	_traits_box.add_theme_constant_override("separation", 16)
	column.add_child(_traits_box)
	return _traits_box


func _build_flame_page(column: VBoxContainer) -> Control:
	var flame_page := VBoxContainer.new()
	flame_page.name = "FlamePage"
	flame_page.add_theme_constant_override("separation", 14)
	column.add_child(flame_page)
	var lamp := HBoxContainer.new()
	lamp.add_theme_constant_override("separation", 16)
	flame_page.add_child(lamp)
	_lamp_icon = GameIcons.view("lamp")
	_lamp_icon.custom_minimum_size = Vector2(76, 76)
	lamp.add_child(_lamp_icon)
	_sheet_lamp = _label(lamp, Style.SIZE_SMALL, Style.CREAM)
	_sheet_lamp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sheet_lamp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	flame_page.add_child(head)
	var scroll_picture := GameIcons.view("history")
	scroll_picture.custom_minimum_size = Vector2(36, 36)
	head.add_child(scroll_picture)
	var title := _label(head, Style.SIZE_SMALL, Style.GOLD)
	title.add_theme_font_override("font", Style.display())
	title.text = "Lo que le pasó a su llama"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_history_box = VBoxContainer.new()
	_history_box.add_theme_constant_override("separation", 8)
	flame_page.add_child(_history_box)
	return flame_page


func _build_elder_page(column: VBoxContainer) -> Control:
	_elder_box = VBoxContainer.new()
	_elder_box.name = "DealingPage"
	_elder_box.add_theme_constant_override("separation", 12)
	column.add_child(_elder_box)
	# The card of authority: what they make of you, what they demand and
	# what you have, and the gauge between both.
	var card := PanelContainer.new()
	card.name = "AuthorityCard"
	var card_box := _way_box(0)
	card_box.bg_color = Color(Style.WOOD, 0.35)
	card_box.border_color = Color(Style.WOOD_EDGE, 0.6)
	card_box.content_margin_top = 14
	card_box.content_margin_bottom = 14
	card.add_theme_stylebox_override("panel", card_box)
	_elder_box.add_child(card)
	var inside := VBoxContainer.new()
	inside.add_theme_constant_override("separation", 10)
	card.add_child(inside)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	inside.add_child(head)
	var seal := GameIcons.view("authority")
	seal.custom_minimum_size = Vector2(64, 64)
	head.add_child(seal)
	_elder_standing = _label(head, Style.SIZE_SMALL, Style.CREAM_GOLD)
	_elder_standing.add_theme_font_override("font", Style.bold())
	_elder_standing.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_elder_standing.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_elder_numbers = _label(inside, Style.SIZE_TINY, Color(Style.CREAM, 0.8))
	_elder_numbers.visible = false
	var numbers := HBoxContainer.new()
	numbers.add_theme_constant_override("separation", 12)
	inside.add_child(numbers)
	_demand_big = _number(numbers, "Exige", Style.CREAM_GOLD)
	_have_big = _number(numbers, "Tienes", Style.JADE)
	_elder_gauge = StageBar.new()
	_elder_gauge.custom_minimum_size = Vector2(0, 12)
	inside.add_child(_elder_gauge)

	var ways_title := _label(_elder_box, Style.SIZE_SMALL, Color(Style.CREAM, 0.7))
	ways_title.text = "Cómo ganártelo"
	ways_title.add_theme_font_override("font", Style.display())
	_ways_box = VBoxContainer.new()
	_ways_box.add_theme_constant_override("separation", 8)
	_elder_box.add_child(_ways_box)

	_talk_button = _deal_button("talk", "Conversar")
	_talk_button.name = "Talk"
	_talk_button.pressed.connect(talk_shown)
	WhyNot.attach(_talk_button, func() -> String: return Words.elder_refusal(_game.talk_refusal(_shown_id)))
	_elder_box.add_child(_talk_button)
	_pact_button = _deal_button("pact", "Pacto de la vena")
	_pact_button.name = "Pact"
	_pact_button.pressed.connect(pact_shown)
	WhyNot.attach(_pact_button, func() -> String: return Words.elder_refusal(_game.pact_refusal(_shown_id)))
	_elder_box.add_child(_pact_button)
	_elder_note = _label(_elder_box, Style.SIZE_TINY, Color(Style.CREAM, 0.7))
	_elder_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return _elder_box


# One big number of the card of authority, with its word above it.
func _number(parent: HBoxContainer, words: String, colour: Color) -> Label:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 0)
	parent.add_child(box)
	var small := _label(box, Style.SIZE_TINY, Color(Style.CREAM, 0.6))
	small.text = words.to_upper()
	small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var big := _label(box, Style.SIZE_TITLE, colour)
	big.add_theme_font_override("font", Style.display())
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return big


# A wide wooden button for dealing with an elder: its picture, its name and
# what it gives.
func _deal_button(icon_name: String, title: String) -> WideButton:
	return WideButton.new(icon_name, title)


## What the dealing buttons say they give: talking, then the pact.
func deal_words() -> PackedStringArray:
	return PackedStringArray([_talk_button.says, _pact_button.says if _pact_button.visible else ""])


func back_button() -> Button:
	return _back_button


func _label(column: Container, font_size: int, color: Color = Style.INK) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(label)
	return label


func _rule(column: VBoxContainer) -> void:
	var line := ColorRect.new()
	line.color = Color(Style.GOLD, 0.35)
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(line)
