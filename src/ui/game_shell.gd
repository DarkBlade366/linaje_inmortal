class_name GameShell
extends VBoxContainer
## The game being played: the place the player is in, and the bar that moves
## between places. Time passes here, whichever place is on screen.

const PLACE_CULTIVATION := "cultivation"
const PLACE_FAMILY := "family"
const PLACE_HALL := "hall"
const PLACE_VALLEY := "valley"
## What has to be open for each place to be visited.
const PLACE_FEATURES: Dictionary[String, Unlocks.Feature] = {
	PLACE_CULTIVATION: Unlocks.Feature.CULTIVATE,
	PLACE_FAMILY: Unlocks.Feature.FAMILY,
	PLACE_HALL: Unlocks.Feature.HALL,
	# The valley opens with its events.
	PLACE_VALLEY: Unlocks.Feature.EVENTS,
}

var cultivation: CultivationScreen
var family: FamilyScreen
var hall: HallScreen
var valley: ValleyScreen
var nav: NavBar
## The written story. Set by whoever makes the shell; without it the
## moments of the story come without being told.
var story: Story

var _game: Game
var _table: RealmTable
var _rules: GameRules
var _family_rules: FamilyRules
var _panel: ModalPanel
var _places: Dictionary[String, Control] = {}
var _stage: Control
var _resources: Label
# Who is in the family and as what: when it changes, its places are built again.
var _family_mark: String = ""
# Moments of the story on their way through the panel.
var _telling: Array[String] = []
# Events that were waiting the last time it was looked at; -1 before the
# first look, so that a game opened with events waiting makes no sound.
var _events_waiting: int = -1


func _init(game: Game, table: RealmTable, rules: GameRules, family_rules: FamilyRules, panel: ModalPanel) -> void:
	_game = game
	_table = table
	_rules = rules
	_family_rules = family_rules
	_panel = panel


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_theme_constant_override("separation", 0)

	_resources = Label.new()
	_resources.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_resources.add_theme_font_size_override("font_size", Style.SIZE_TINY)
	_resources.add_theme_color_override("font_color", Style.INK_DIM)
	_resources.custom_minimum_size = Vector2(0, 34)
	_resources.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	add_child(_resources)

	var stage := Control.new()
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.clip_contents = true
	add_child(stage)

	cultivation = CultivationScreen.new()
	cultivation.embed(_game, _table, _rules, _panel)
	cultivation.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.add_child(cultivation)
	cultivation.restarted.connect(_build_family_places)
	_stage = stage
	valley = ValleyScreen.new(_game, _rules)
	valley.panel = _panel
	valley.visible = false
	stage.add_child(valley)
	_build_family_places()

	nav = NavBar.new()
	add_child(nav)
	nav.add_place(PLACE_CULTIVATION, "Cultivo", false)
	nav.add_place(PLACE_FAMILY, "Familia", false)
	nav.add_place(PLACE_HALL, "Salón", false)
	nav.add_place(PLACE_VALLEY, "Valle", false)
	_open_places()
	nav.closed_place_touched.connect(_on_closed_place)
	nav.place_chosen.connect(_on_place_chosen)
	nav.choose(PLACE_CULTIVATION)
	_resources.text = Words.resources(_game.state)


# The places that show the relatives are built for the family of the game.
# When another game begins (development only) they are built again.
func _build_family_places() -> void:
	for old: Control in [family, hall]:
		if old != null:
			old.visible = false
			old.queue_free()
	family = FamilyScreen.new(_game, _table, _rules, _family_rules)
	family.panel = _panel
	_stage.add_child(family)
	hall = HallScreen.new(_game, _family_rules)
	hall.member_chosen.connect(show_member)
	_stage.add_child(hall)
	_places = {PLACE_CULTIVATION: cultivation, PLACE_FAMILY: family, PLACE_HALL: hall, PLACE_VALLEY: valley}
	_family_mark = _mark_of_family()
	if nav != null:
		nav.choose(PLACE_CULTIVATION)
	else:
		family.visible = false
		hall.visible = false


func _process(delta: float) -> void:
	advance(delta)


## One frame of play: time passes for everyone and the place on screen shows it.
func advance(delta: float) -> void:
	if _game.is_blocked():
		return
	var report := _game.tick(delta)
	cultivation.show_tick(report, delta)
	_open_places()
	_keep_up_with_family()
	var waiting := _game.events().size()
	if _events_waiting >= 0 and (waiting > _events_waiting or report.events_appeared > 0):
		SoundBoard.cue("event")
	_events_waiting = waiting
	nav.set_title(PLACE_VALLEY, "Valle" if waiting == 0 else "Valle · %d" % waiting)
	_tell_moments()
	var asking := _game.breakthrough_requests().size()
	nav.set_title(PLACE_FAMILY, "Familia" if asking == 0 else "Familia · %d" % asking)
	_resources.text = Words.resources(_game.state)
	if family.visible:
		family.refresh()
	if hall.visible:
		hall.refresh()
	if valley.visible:
		valley.refresh()


# Tells the moments of the story that came, page by page. A moment counts
# as read when its last page is closed.
func _tell_moments() -> void:
	for id in _game.unread_moments().duplicate():
		if _telling.has(id):
			continue
		var told := story.moment(id) if story != null else null
		if told == null:
			_game.moment_read(id)
			continue
		_telling.append(id)
		SoundBoard.cue("moment")
		var paid: bool = id == ChapterRules.MOMENT_DEMAND and _game.duel_kind() != Chapter.Duel.FOR_THE_DEBT
		var pages := told.pages_for(_story_names(), paid)
		for index in range(pages.size()):
			var last := index == pages.size() - 1
			_panel.ask(told.title, pages[index], "Continuar", _moment_told.bind(id) if last else Callable())


func _moment_told(id: String) -> void:
	_telling.erase(id)
	_game.moment_read(id)


# The names the story writes in.
func _story_names() -> Dictionary[String, String]:
	var names: Dictionary[String, String] = {
		"nombre": _game.state.character.name,
		"apellido": _game.state.family_name,
		"mayor_vena": Words.kin(null), "mayor_otro": Words.kin(null), "mayor_abuelo": Words.kin(null),
	}
	for member in _game.state.family:
		match member.elder:
			FamilyMember.Elder.HIGHER_UNCLE:
				names["mayor_vena"] = Words.kin(member)
			FamilyMember.Elder.LOWER_UNCLE:
				names["mayor_otro"] = Words.kin(member)
			FamilyMember.Elder.GREAT_UNCLE:
				names["mayor_abuelo"] = Words.kin(member)
	return names


# A relative who joins the path or leaves the family changes the lists.
func _keep_up_with_family() -> void:
	var mark := _mark_of_family()
	if mark == _family_mark:
		return
	var place := nav.current()
	_build_family_places()
	if place != PLACE_CULTIVATION:
		nav.choose(place)


func _mark_of_family() -> String:
	var parts: PackedStringArray = []
	for member in _game.state.family:
		parts.append("%d:%d" % [member.id, member.role])
	return ",".join(parts)


## What the family owns, as written at the top.
func resources_text() -> String:
	return _resources.text


## Goes to the family and opens the sheet of that relative.
func show_member(id: int) -> void:
	nav.choose(PLACE_FAMILY)
	family.open_member(id)


func _on_place_chosen(id: String) -> void:
	for place: String in _places:
		_places[place].visible = place == id
	# The pulse does not go on by itself while the player looks elsewhere.
	if id != PLACE_CULTIVATION and cultivation.runner != null:
		cultivation.runner.stop()
	if id == PLACE_FAMILY:
		family.close_member()
		family.refresh()
	elif id == PLACE_HALL:
		hall.refresh()
	elif id == PLACE_VALLEY:
		valley.close_event()
		valley.refresh()


# Places open on the bar as the player reaches the stage that opens them.
func _open_places() -> void:
	for place: String in PLACE_FEATURES:
		nav.set_open(place, _game.is_open(PLACE_FEATURES[place]))


func _on_closed_place(id: String) -> void:
	var needed := _rules.unlock_progress[PLACE_FEATURES[id]]
	_panel.notice("Todavía no", "Este lugar se abre en la etapa %d." % needed, "Cerrar")
