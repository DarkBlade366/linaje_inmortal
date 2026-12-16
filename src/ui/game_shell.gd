class_name GameShell
extends VBoxContainer
## The game being played: the place the player is in, over the valley's map,
## and the round buttons on the map that move between places. Time passes
## here, whichever place is on screen.

const GUIDE_FILE := "res://data/guide.json"
const PLACE_CULTIVATION := "cultivation"
const PLACE_FAMILY := "family"
const PLACE_HALL := "hall"
const PLACE_VALLEY := "valley"
const PLACE_STORAGE := "storage"
## The valley's map: the place under all the others. Closing any of them
## comes back to it; it has no button of its own on the bar.
const PLACE_MAP := "map"
## What has to be open for each place to be visited.
const PLACE_FEATURES: Dictionary[String, Unlocks.Feature] = {
	PLACE_CULTIVATION: Unlocks.Feature.CULTIVATE,
	PLACE_FAMILY: Unlocks.Feature.FAMILY,
	PLACE_HALL: Unlocks.Feature.HALL,
	# The valley opens with its events, and the storehouse with it.
	PLACE_VALLEY: Unlocks.Feature.EVENTS,
	PLACE_STORAGE: Unlocks.Feature.EVENTS,
}

var cultivation: CultivationScreen
var family: FamilyScreen
var hall: HallScreen
var valley: ValleyScreen
var storage: StorageScreen
var nav: NavBar
## The photos of each person's face, for the portraits.
var faces: FacePhotos
## The place to show first: the one the player was in last time. If it is
## not open (or not known), and the first time, the game starts on the map.
var start_place: String = PLACE_MAP
## The folder of the valley's 3D models; empty, the map shows its ground
## and water without buildings.
var valley_models: String = ""
## Whether the map builds its valley when shown. Off where nothing is drawn
## (the tests), where building it would only take time.
var build_map: bool = DisplayServer.get_name() != "headless"
var map: ValleyMap
var back_button: Button
## Says whether a window of the app (the sound, the erasing) is over the
## game: then stepping back is that window's to do.
var other_cover: Callable = Callable()
## The written story. Set by whoever makes the shell (it also names the
## moments in the notices); without it the moments are not told.
var story: Story:
	set(value):
		story = value
		NoticeWords.story = value

var _game: Game
var _table: RealmTable
var _rules: GameRules
var _family_rules: FamilyRules
var _panel: ModalPanel
var _places: Dictionary[String, Control] = {}
var _stage: Control
var resources: ResourceBar
var message_button: MessageButton
var notice_board: NoticeBoard
## The path of cultivation and the rankings of power, over everything.
var path_sheet: PathSheet
var notice_toast: NoticeToast
## The line that says why a dimmed button cannot be pressed.
var why_not: WhyNot
## The guide spark and what it has to tell (data/guide.json).
var guide: GuideDirector
var guide_book: GuideBook
## Whether the guide speaks at all (off with --no-guide, for pictures and tries).
var guide_on := true
## Whether it explains what is new, or only what asks for a decision (Menú).
var guide_explains := true
# The notices the list was last drawn with, to draw it again when more come.
var _notices_seen_id := 0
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

	var stage := Control.new()
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.clip_contents = true
	add_child(stage)

	cultivation = CultivationScreen.new()
	cultivation.embed(_game, _table, _rules, _panel)
	# The player sits in 3D when the pack of looks is here (not in headless runs).
	if DisplayServer.get_name() != "headless":
		cultivation.look_pack = CharacterMaker.pack_dir()
	# Each person's own face for the portraits, when the pack is here.
	faces = FacePhotos.new()
	faces.name = "FacePhotos"
	add_child(faces)
	if DisplayServer.get_name() != "headless":
		faces.pack = CharacterMaker.pack_dir()
	_draw_looks()
	cultivation.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.add_child(cultivation)
	_under_bar(cultivation)
	cultivation.restarted.connect(_start_over)
	_stage = stage
	valley = ValleyScreen.new(_game, _rules)
	valley.panel = _panel
	valley.visible = false
	stage.add_child(valley)
	_under_bar(valley)
	map = ValleyMap.new(_game, _rules, _table, valley_models)
	map.member_asked.connect(func(id: int) -> void:
		if id == ForceLooks.PLAYER:
			nav.choose(PLACE_CULTIVATION)
		else:
			show_member(id))
	map.visible = false
	map.place_asked.connect(func(place: String) -> void: nav.choose(place))
	map.cards_changed.connect(func() -> void:
		if nav != null:
			_show_nav())
	map.list_asked.connect(func() -> void: nav.choose(PLACE_VALLEY))
	stage.add_child(map)
	stage.move_child(map, 0)
	storage = StorageScreen.new(_game)
	storage.visible = false
	stage.add_child(storage)
	_under_bar(storage)
	_build_family_places()

	# The way back to the valley: a round disc with the valley painted on
	# it, at the bottom left where the thumb reaches, the mirror of the
	# places' disc at the bottom right of the map.
	back_button = IconDisc.new(PLACE_VALLEY, "Volver al valle", NavBar.MENU_DISC)
	back_button.name = "BackToValley"
	back_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	back_button.offset_left = NavBar.MARGIN
	back_button.offset_right = NavBar.MARGIN + NavBar.MENU_DISC
	back_button.offset_top = -(NavBar.MARGIN + NavBar.MENU_DISC)
	back_button.offset_bottom = -NavBar.MARGIN
	back_button.pressed.connect(show_map)
	stage.add_child(back_button)

	# What the family has floats over the top, with no band: the map shows
	# through to the very top.
	resources = ResourceBar.new()
	resources.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	resources.offset_bottom = ResourceBar.HEIGHT
	stage.add_child(resources)

	# The notices: their round button left of the menu's, and their list.
	message_button = MessageButton.new()
	message_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	message_button.offset_left = -(12.0 + CornerIcon.SIZE + 10.0 + MessageButton.SIZE)
	message_button.offset_right = -(12.0 + CornerIcon.SIZE + 10.0)
	message_button.offset_top = 10
	message_button.offset_bottom = 10 + MessageButton.SIZE
	message_button.pressed.connect(open_notices)
	stage.add_child(message_button)
	notice_toast = NoticeToast.new(_game)
	notice_toast.opened.connect(_on_toast_opened)
	stage.add_child(notice_toast)
	why_not = WhyNot.new()
	stage.add_child(why_not)
	notice_board = NoticeBoard.new(_game)
	notice_board.go_asked.connect(_on_notice_go)
	notice_board.closed.connect(_show_notice_count)
	stage.add_child(notice_board)
	path_sheet = PathSheet.new(_game, _table)
	stage.add_child(path_sheet)
	resources.power_pressed.connect(open_path.bind(PathSheet.Tab.RANKING))
	cultivation.path_asked.connect(open_path.bind(PathSheet.Tab.REALMS))

	nav = NavBar.new()
	stage.add_child(nav)
	nav.home = PLACE_MAP
	nav.add_place(PLACE_MAP, "Valle", true)
	nav.hide_place(PLACE_MAP)
	# Nearest the round button first.
	nav.add_place(PLACE_CULTIVATION, "Cultivo", false)
	nav.add_place(PLACE_FAMILY, "Familia", false)
	nav.add_place(PLACE_HALL, "Salón", false)
	nav.add_place(PLACE_STORAGE, "Almacén", false)
	# The valley's events, until they find their place.
	nav.add_place(PLACE_VALLEY, "Sucesos", false)
	_open_places()
	nav.closed_place_touched.connect(_on_closed_place)
	nav.place_chosen.connect(_on_place_chosen)
	_add_guide(stage)
	var first := PLACE_MAP if start_place == PLACE_VALLEY else start_place
	nav.choose(first if nav.is_open(first) else PLACE_MAP)
	resources.show_state(_game.state)
	resources.show_power(_game.family_power())


# The guide spark over everything of the game but the panels: it greets a game
# kept before it spoke, and starts a new game with its first lessons.
func _add_guide(stage: Control) -> void:
	guide_book = GuideBook.new(GuideLessons.load_from_file(GUIDE_FILE), _game.state)
	guide = GuideDirector.new()
	guide.book = guide_book
	guide.values = _game.guide_values
	guide.finder = guide_target
	guide.may_speak = _guide_may_speak
	guide.fits = _guide_fits
	guide.is_at = func(place: String) -> bool: return nav.current() == place and not notice_board.visible
	guide.enabled = guide_explains
	guide.visible = guide_on
	stage.add_child(guide)
	guide.set_process(guide_on)
	if not _game.state.guide_begun:
		guide_book.begin_old_game(_rules, Unlocks.peak_of(_game.state))
	else:
		guide_book.happen("start")
	guide_book.catch_up(_rules, Unlocks.peak_of(_game.state))
	map.lead_site = guide.asked_site
	# To move the valley the spark hands its touches to the map, and the map
	# says when the player moved it.
	guide.hand_on = func(event: InputEvent) -> void:
		var offset := guide.get_global_rect().position - map.get_global_rect().position
		map.take_input(event.xformed_by(Transform2D(0.0, offset)))
	map.moved.connect(func() -> void: guide.done("map:move"))
	cultivation.guide_happened.connect(_on_guide_happened)
	family.guide_happened.connect(_on_guide_happened)
	valley.guide_happened.connect(_on_guide_happened)
	storage.guide_happened.connect(_on_guide_happened)
	why_not.told.connect(func(_words: String) -> void: guide_book.happen("why_not"))


## Tells a lesson heard before again, in the place it speaks of.
func replay_lesson(id: String) -> void:
	var told := guide_book.lessons.lesson(id)
	if told == null:
		return
	var where := ""
	if told.when.begins_with("enter:") or told.when.begins_with("again:"):
		where = told.when.split(":")[1]
	else:
		for target in told.targets:
			var part := target.split(":")[0]
			where = {"cultivation": PLACE_CULTIVATION, "family": PLACE_FAMILY, "sheet": PLACE_FAMILY,
				"hall": PLACE_HALL, "storage": PLACE_STORAGE, "valley": PLACE_VALLEY, "map": PLACE_MAP}.get(part, "")
			if not where.is_empty():
				break
	if where == "notices":
		open_notices()
	elif not where.is_empty() and nav.is_open(where) and nav.current() != where:
		nav.choose(where)
	guide.tell(id)


# Something a lesson may wait for, or come with, happened.
func _on_guide_happened(what: String) -> void:
	guide.done(what)
	if GuideLessons.is_known_when(what):
		guide_book.happen(what)


# Looks each moment for what a lesson comes with but nothing announces (an
# injury), only until its lesson is heard, and for what the opening asks the
# player to do (a card opened, a sheet opened, a sheet of figures or the path
# closed). A relative who cannot be recognised today does not hold a line
# that asks for it.
func _guide_watch() -> void:
	if guide_book == null:
		return
	if not guide_book.was_heard("familia.curar") and _anyone_injured():
		guide_book.happen("injury")
	if map.card_up() and not map.shown.is_empty():
		guide.done("card:building")
	if family.visible and family.shown_member() != FamilyScreen.SHEET_NONE:
		guide.done("sheet")
		if _game.recognition_refusal(family.shown_member()) != Flames.Refusal.NONE:
			guide.done("recognize")
	if not path_sheet.visible:
		guide.done("path:closed")
	if not cultivation.info.is_visible_in_tree():
		guide.done("info:closed")
	_guide_watch_places()


# What shows in the places and on the map, and what the valley brings.
func _guide_watch_places() -> void:
	var state := _game.state
	var seen := func(id: String) -> bool: return guide_book.was_heard(id)
	if family.visible and family.shown_member() != FamilyScreen.SHEET_NONE:
		var tasks := family.guide_part("tasks")
		if tasks != null and tasks.is_visible_in_tree() and not seen.call("familia.tareas"):
			_guide_now("task_grid")
		var dealing := family.guide_part("dealing")
		if dealing != null and dealing.is_visible_in_tree() and not seen.call("trato.primera"):
			_guide_now("tab:dealing")
		var pact := family.pact_button()
		if pact != null and pact.is_visible_in_tree() and not seen.call("trato.pacto"):
			_guide_now("pact_shown")
	if state.hall_repaired and not seen.call("salon.reparado"):
		guide_book.happen("hall_repaired")
	if not _game.events().is_empty():
		if not seen.call("suceso.primero"):
			guide_book.happen("event")
	if not state.story_unread.is_empty() and not seen.call("historia.primera"):
		guide_book.happen("story_moment")
	# Only while the water is cut: once settled there is nothing to explain.
	if state.stream in [ChapterRules.Stream.DIVERTED, ChapterRules.Stream.DIGGING] and not seen.call("shen.arroyo"):
		guide_book.happen("stream")
	if not seen.call("ruptura.pariente") and not _game.breakthrough_requests().is_empty():
		guide_book.happen("kin_asks")
	if not seen.call("shen.duelo") and valley.duel_button() != null and valley.duel_button().visible:
		guide_book.happen("duel")


# A lesson about what is on screen right now: it comes soon.
func _guide_now(when: String) -> void:
	if not guide_book.happen(when).is_empty():
		guide.soon()


func _anyone_injured() -> bool:
	if _game.state.character.is_injured():
		return true
	for member in _game.state.family:
		if member.character.is_injured():
			return true
	return false


## Where what a line of the guide points at is, in the guide's space, or an
## empty Rect2 when it is not on screen now.
func guide_target(target: String) -> Rect2:
	var control: Control = null
	var parts := target.split(":")
	match parts[0]:
		"bar":
			control = message_button if parts[1] == "notices" else resources.chip(parts[1])
		"nav":
			# The places' disc, the way back, or a place once the disc unfolds.
			match parts[1]:
				"menu":
					control = nav.menu
				"back":
					control = back_button
				_:
					control = nav.place(parts[1]) if nav.unfolded and nav.shown(parts[1]) else null
		"cultivation":
			control = cultivation.guide_part(parts[1]) if cultivation.visible else null
		"family", "sheet":
			control = family.guide_part(parts[1]) if family.visible else null
		"hall":
			control = hall.guide_part(parts[1]) if hall.visible else null
		"storage":
			control = storage.guide_part(parts[1]) if storage.visible else null
		"valley":
			control = valley.guide_part(parts[1]) if valley.visible else null
		"card":
			control = map.guide_part(parts[1] if parts.size() > 1 else "card")
		"notices":
			# Its tabs: the list itself is the whole screen.
			control = notice_board.tabs if notice_board.visible else null
		"path":
			# The path opened: the whole sheet, its tabs or its cross.
			if path_sheet.visible:
				control = {"sheet": path_sheet, "tabs": path_sheet.tabs, "close": path_sheet.close_button}.get(parts[1])
		"info":
			# A sheet of figures of Cultivo (the speed, the "i"): its rows or its cross.
			if cultivation.info.is_visible_in_tree():
				control = {"sheet": cultivation.info.rows_box, "close": cultivation.info.close_button}.get(parts[1])
		"heal":
			control = cultivation.guide_part("heal") if cultivation.visible else (family.guide_part("heal") if family.visible else null)
		"map":
			if not map.is_visible_in_tree():
				return Rect2()
			if parts.size() < 2:
				# The whole valley.
				control = map
			else:
				var site := map.site_rect(parts[1])
				if not site.has_area():
					# Out of view: the camera glides over it, and the spark
					# follows once it shows.
					if not map.camera.is_gliding():
						map.look_at_site(parts[1])
					return Rect2()
				site.position += map.get_global_rect().position - guide.get_global_rect().position
				return site
	if control == null or not control.is_visible_in_tree():
		return Rect2()
	var rect := control.get_global_rect()
	rect.position -= guide.get_global_rect().position
	return rect


func _guide_may_speak() -> bool:
	if _panel.is_open() or not _telling.is_empty() or path_sheet.visible or cultivation.info.is_visible_in_tree():
		return false
	if other_cover.is_valid() and bool(other_cover.call()):
		return false
	return is_visible_in_tree() and not _game.is_blocked()


## Closes the place on screen and shows the valley's map.
func show_map() -> void:
	nav.choose(PLACE_MAP)


## One step back, as the phone's back gesture or Escape asks: a relative's
## sheet closes to the list, a place closes to the valley. Over a sheet,
## a window or a page of the story, or on the map, it does nothing: those
## close by their own buttons. Says whether it stepped back.
func go_back() -> bool:
	if guide != null and guide.leading():
		return false
	if _panel.is_open() or not _telling.is_empty() or path_sheet.visible or notice_board.visible:
		return false
	if other_cover.is_valid() and bool(other_cover.call()):
		return false
	var place := nav.current()
	if place == PLACE_MAP:
		# A card on the map (a building's, a person's) closes first.
		if map.card_up():
			map.close_card()
			map.close_person()
			return true
		return false
	if place == PLACE_FAMILY and family.power_info.visible:
		family.power_info.close()
		return true
	if place == PLACE_FAMILY and family.shown_member() != FamilyScreen.SHEET_NONE:
		family.close_member()
		return true
	show_map()
	return true


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and go_back():
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back()


# The places that show the relatives are built for the family of the game,
# and again when someone joins or leaves it or another game begins.
func _build_family_places() -> void:
	var sheet := family.shown_member() if family != null else FamilyScreen.SHEET_NONE
	for old: Control in [family, hall]:
		if old != null:
			old.visible = false
			old.queue_free()
	family = FamilyScreen.new(_game, _table, _rules, _family_rules)
	family.panel = _panel
	family.faces = faces
	_stage.add_child(family)
	_under_bar(family)
	hall = HallScreen.new(_game, _family_rules)
	hall.faces = faces
	valley.faces = faces
	hall.member_chosen.connect(show_member)
	_stage.add_child(hall)
	_under_bar(hall)
	_places = {PLACE_CULTIVATION: cultivation, PLACE_FAMILY: family, PLACE_HALL: hall, PLACE_VALLEY: valley, PLACE_STORAGE: storage, PLACE_MAP: map}
	_family_mark = _mark_of_family()
	if guide != null:
		family.guide_happened.connect(_on_guide_happened)
	# Built again while playing: the place shown stays, and so does the
	# sheet opened, without going through another place.
	var place := nav.current() if nav != null else ""
	family.visible = place == PLACE_FAMILY
	hall.visible = place == PLACE_HALL
	if nav == null:
		return
	_raise_overlays()
	if family.visible:
		family.refresh()
		if sheet != FamilyScreen.SHEET_NONE and _game.state.member(sheet) != null:
			family.open_member(sheet)
	elif hall.visible:
		hall.refresh()


## The longest a single frame may count. A phone coming back from the
## background can hand over one huge frame; the time away is counted by the
## return (with its cap and its summary), never a second time here.
const LONGEST_FRAME := 1.0


func _process(delta: float) -> void:
	advance(minf(delta, LONGEST_FRAME))


# A first visit to a place brings its lesson; a later one, the lesson kept
# for the second visit.
func _guide_entered(place: String) -> void:
	if guide_book == null:
		return
	var first := guide_book.lessons.coming_with("enter:" + place)
	var heard := true
	for id in first:
		heard = heard and guide_book.was_heard(id)
	if not guide_book.happen(("again:" if heard and not first.is_empty() else "enter:") + place).is_empty():
		guide.soon()


# A lesson is told where what it speaks of is: a first (or second) visit in
# that place, a card while it is up, a sheet while it is open; over the list
# of notices, only the lesson about it.
func _guide_fits(id: String) -> bool:
	var told := guide_book.lessons.lesson(id)
	if told.when == "enter:notices":
		return notice_board.visible
	if told.when == "enter:family":
		return nav.current() == PLACE_FAMILY and family.shown_member() == FamilyScreen.SHEET_NONE
	if notice_board.visible:
		return false
	for prefix: String in ["enter:", "again:"]:
		if told.when.begins_with(prefix):
			return nav.current() == told.when.trim_prefix(prefix)
	match told.when:
		"card:building":
			return map.card_up() and not map.shown.is_empty()
		"card:person":
			return map.card_up() and map.shown_person != -1
		"sheet", "task_grid", "tab:dealing", "pact_shown":
			return family.visible and family.shown_member() != FamilyScreen.SHEET_NONE
	# A lesson that follows on is told where its first line points: a card's
	# with the card up, Cultivo's in Cultivo, the list's with the list, a
	# sheet's with a sheet open.
	var first := told.targets[0].split("|")[0] if not told.targets.is_empty() else ""
	match first.split(":")[0]:
		"card":
			return map.card_up()
		"cultivation":
			return nav.current() == PLACE_CULTIVATION
		"family":
			return nav.current() == PLACE_FAMILY and family.shown_member() == FamilyScreen.SHEET_NONE
		"sheet":
			return family.visible and family.shown_member() != FamilyScreen.SHEET_NONE
		"hall", "valley", "storage":
			return nav.current() == first.split(":")[0]
	return true


## One frame of play: time passes for everyone and the place on screen shows it.
func advance(delta: float) -> void:
	if _game.is_blocked():
		return
	var report := _game.tick(delta)
	cultivation.show_tick(report, delta)
	_open_places()
	if guide_book != null:
		guide_book.catch_up(_rules, Unlocks.peak_of(_game.state))
		_guide_watch()
	_keep_up_with_family()
	var waiting := _game.events().size()
	if _events_waiting >= 0 and (waiting > _events_waiting or report.events_appeared > 0):
		SoundBoard.cue("event")
	_events_waiting = waiting
	nav.set_badge(PLACE_VALLEY, waiting)
	var asking := _game.breakthrough_requests().size()
	nav.set_badge(PLACE_FAMILY, asking)
	resources.show_state(_game.state)
	resources.show_power(_game.family_power())
	_show_notice_count()
	_drop_notices(delta)
	if notice_board.visible and _notices_seen_id != _game.state.next_notice_id:
		_notices_seen_id = _game.state.next_notice_id
		notice_board.refresh()
	if path_sheet.visible:
		path_sheet.refresh()
	if family.visible:
		family.refresh()
	if hall.visible:
		hall.refresh()
	if valley.visible:
		valley.refresh()
	if storage.visible:
		storage.refresh()


## Tells a moment of the story, page by page, when the player asks for it
## (from its notice): moments never come on their own, so coming back after a
## while does not open a string of pages. It counts as read when its last
## page is closed; one already read can be read again.
func tell_moment(id: String) -> void:
	if _telling.has(id):
		return
	var told := story.moment(id) if story != null else null
	if told == null:
		_game.moment_read(id)
		return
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
	_draw_looks()
	_build_family_places()


# Everyone of the force without a look yet gets one drawn (and kept), so
# their face can be photographed; only when the pack of looks is here.
func _draw_looks() -> void:
	if faces == null or faces.pack.is_empty():
		return
	if ForceLooks.fill(_game.state, faces.pack, CharacterDraw.load_curation(), CharacterDraw.load_palette()) > 0:
		_game.save_now()


func _mark_of_family() -> String:
	var parts: PackedStringArray = []
	for member in _game.state.family:
		parts.append("%d:%d" % [member.id, member.role])
	return ",".join(parts)


## How much of one kind the family owns, as written at the top.
func resource_amount(kind: String) -> String:
	return resources.amount_text(kind)


## Goes to the family and opens the sheet of that relative.
func show_member(id: int) -> void:
	nav.choose(PLACE_FAMILY)
	family.open_member(id)


func _on_place_chosen(id: String) -> void:
	for place: String in _places:
		_places[place].visible = place == id
	back_button.visible = id != PLACE_MAP
	_raise_overlays()
	# What a button of the place left said does not follow into the next.
	why_not.hush()
	if guide != null:
		guide.done("enter:" + id)
		_guide_entered(id)
	_show_nav()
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
	elif id == PLACE_MAP:
		if build_map:
			map.ensure_built()
			map.refresh()
	elif id == PLACE_STORAGE:
		storage.refresh()


# Another game began (development only): its family is built and the game
# starts again in Cultivo.
func _start_over() -> void:
	_build_family_places()
	if nav != null:
		nav.choose(PLACE_CULTIVATION)


# What floats over every place stays over it, in this order.
func _raise_overlays() -> void:
	_stage.move_child(back_button, -1)
	_stage.move_child(resources, -1)
	_stage.move_child(message_button, -1)
	_stage.move_child(notice_toast, -1)
	_stage.move_child(nav, -1)
	_stage.move_child(why_not, -1)
	_stage.move_child(notice_board, -1)
	_stage.move_child(path_sheet, -1)
	if guide != null:
		_stage.move_child(guide, -1)


## Opens the path of cultivation over whatever is shown: its realms, or the
## rankings of power.
func open_path(tab: PathSheet.Tab) -> void:
	path_sheet.open(tab)
	_stage.move_child(path_sheet, -1)
	if guide != null:
		_stage.move_child(guide, -1)
		guide.done("path:open")


## Opens the list of notices over whatever is shown.
func open_notices() -> void:
	_notices_seen_id = _game.state.next_notice_id
	notice_board.open()
	_stage.move_child(notice_board, -1)
	if guide != null:
		_stage.move_child(guide, -1)
		guide.done("notices:open")


# What drops down on its own: nothing while the list is open (it shows them
# already) and nothing new over a window or a page of the story.
func _drop_notices(delta: float) -> void:
	var drops := Notices.take_drops(_game.state)
	if notice_board.visible:
		notice_toast.dismiss()
		notice_toast.queue.clear()
		return
	notice_toast.add(drops)
	notice_toast.step(delta, _panel.is_open() or not _telling.is_empty() or path_sheet.visible)


# A dropped notice touched: the list, open at it (or whole when many came).
func _on_toast_opened(notice: Notice) -> void:
	open_notices()
	if notice != null:
		notice_board.section = notice.section()
		notice_board.open_notice(notice)


func _show_notice_count() -> void:
	message_button.set_count(Notices.unread(_game.state))


# A notice's way there: a relative's sheet, or a place once it is open.
func _on_notice_go(place: String, member: int) -> void:
	_show_notice_count()
	if place.begins_with(NoticeWords.PLACE_STORY + ":"):
		tell_moment(place.trim_prefix(NoticeWords.PLACE_STORY + ":"))
	elif place == "member":
		show_member(member)
	elif place == PLACE_MAP:
		show_map()
	elif not place.is_empty() and nav.is_open(place):
		nav.choose(place)


# A place other than the map starts below the resources, which float over
# it; the map alone reaches the very top.
func _under_bar(place: Control) -> void:
	place.offset_top = ResourceBar.HEIGHT


# The round button of the places shows everywhere: over the map (but not
# under a card of it) and inside every place, to go straight to another.
func _show_nav() -> void:
	nav.visible = not (nav.current() == PLACE_MAP and map.card_up())


# Places open on the bar as the player reaches the stage that opens them.
func _open_places() -> void:
	for place: String in PLACE_FEATURES:
		nav.set_open(place, _game.is_open(PLACE_FEATURES[place]))


func _on_closed_place(id: String) -> void:
	var needed := _rules.unlock_progress[PLACE_FEATURES[id]]
	_panel.notice("Todavía no", "Este lugar se abre en la etapa %d." % needed, "Cerrar")
