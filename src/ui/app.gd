class_name App
extends Control
## The whole game on screen: it starts the game and takes the player from the
## title to the place where they play.

const REALMS_FILE := "res://data/mortal_plane.json"
const RULES_FILE := "res://data/rules.json"
const STORY_FILE := "res://data/story.json"
const NAMES_FILE := "res://data/names.json"
const FAMILY_FILE := "res://data/family.json"
const TASKS_FILE := "res://data/tasks.json"
const BUILDINGS_FILE := "res://data/buildings.json"
const FLAME_FILE := "res://data/flame.json"
const POWER_FILE := "res://data/power.json"
const AUTHORITY_FILE := "res://data/authority.json"
const EVENTS_FILE := "res://data/events.json"
const CHAPTER_FILE := "res://data/chapter.json"
const FADE_SECONDS := 0.4

## Where the saves and the settings live: each slot is a folder inside it.
## Tests and screenshots point it somewhere else.
var save_folder: String = "user://"
## The save slots, and the one being played.
var slots: SaveSlots
var slot: int = 1
## Replaced by tests to control time and chance.
var clock: Clock
var dice: Dice
## Chance for the relatives. Dice of their own unless a test sets them.
var family_dice: Dice
## Chance for the player's streaks. The real game rolls them; a test that
## decides the other dice gets none unless it sets these.
var pace_dice: Dice
## Chance for the tide of the valley, the same way.
var tide_dice: Dice
## Development only: read from the command line unless a test sets it.
var arguments: DevArguments

var game: Game
var panel: ModalPanel
## Everything that is heard, and the panel that sets how loud.
var sound: SoundBoard
var sound_panel: SoundPanel
var erase_window: EraseWindow
# Where "Volver" leads from the names ("slots" or the title), and the slot
# that was open before a free one was opened to begin in it.
var _names_back_to := ""
var _slot_before_names := 0
## The button in the top corner: "Menú" while playing, "Ajustes" elsewhere.
var corner_button: CornerIcon
## The screen being shown. Only one of these is set at a time.
var title: TitleScreen
var slots_screen: SlotsScreen
var new_game: NewGameScreen
## Where the player makes their own look, before the names: only when the
## character generator's pack is on this machine (look_pack).
var creator: LookCreatorScreen
## The generator's pack the player's look is made from; "" to begin without
## making one (the look is drawn later, as for anyone).
var look_pack: String = CharacterMaker.pack_dir()
var story: StoryScreen
## The card of the chapter between the opening and the game, while shown.
var chapter_card: ChapterCard
var shell: GameShell

var _table: RealmTable
var _rules: GameRules
var _family_rules: FamilyRules
var _task_rules: TaskRules
var _building_rules: BuildingRules
var _flame_rules: FlameRules
var _power_rules: PowerRules
var _authority_rules: AuthorityRules
var _event_rules: EventRules
var _chapter_rules: ChapterRules
var _story: Story
var _names: NameLists
var _report: StartReport
var _stage: Control
var _chosen_given: String = ""
var _chosen_family: String = ""
## The look the player made, kept for when the game begins.
var _chosen_look: Dictionary = {}
var _maker: CharacterMaker
var _dresser: CharacterDresser


func _ready() -> void:
	theme = Style.theme()
	add_child(Backdrop.new())
	_stage = Control.new()
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_stage)
	panel = ModalPanel.new()
	add_child(panel)

	if arguments == null:
		arguments = DevArguments.read()
	if arguments.save_folder != "":
		save_folder = arguments.save_folder

	_build_sound()
	if arguments.shot_path != "":
		_take_shot_later(arguments.shot_path, arguments.shot_after)

	_table = RealmTable.load_from_file(REALMS_FILE)
	_rules = GameRules.load_from_file(RULES_FILE)
	_story = Story.load_from_file(STORY_FILE)
	_names = NameLists.load_from_file(NAMES_FILE)
	_family_rules = FamilyRules.load_from_file(FAMILY_FILE)
	_task_rules = TaskRules.load_from_file(TASKS_FILE)
	_building_rules = BuildingRules.load_from_file(BUILDINGS_FILE)
	_flame_rules = FlameRules.load_from_file(FLAME_FILE)
	_power_rules = PowerRules.load_from_file(POWER_FILE)
	_authority_rules = AuthorityRules.load_from_file(AUTHORITY_FILE)
	_event_rules = EventRules.load_from_file(EVENTS_FILE)
	_chapter_rules = ChapterRules.load_from_file(CHAPTER_FILE)
	var data_errors := _table.errors + _rules.errors + _story.errors + _names.errors + _family_rules.errors + _task_rules.errors + _building_rules.errors + _flame_rules.errors + _power_rules.errors + _authority_rules.errors + _event_rules.errors + _chapter_rules.errors
	if not data_errors.is_empty():
		panel.notice("El juego no puede empezar", "Hay errores en las tablas de datos:\n\n" + "\n".join(data_errors), "Cerrar")
		return
	if clock == null:
		clock = Clock.new()
	if dice == null:
		dice = RiggedDice.new()
		if pace_dice == null:
			pace_dice = Dice.new()
		if tide_dice == null:
			tide_dice = Dice.new()
	slots = SaveSlots.new(save_folder)
	slots.move_old_save()
	open_slot(slots.slot_to_open())
	_open_first_screen()


## Opens the game kept in a slot: reads it and counts the time away. The game
## that was open before is dropped without saving: it was saved when the
## player left it, and saving again would lose the time not yet counted.
func open_slot(chosen: int) -> void:
	if not slots.is_slot(chosen):
		return
	slot = chosen
	game = Game.new(_table, _rules, _family_rules, _names, _task_rules, _building_rules, _flame_rules, _power_rules, _authority_rules, _event_rules, _chapter_rules, slots.store(slot), clock, dice, family_dice)
	game.pace_dice = pace_dice
	game.tide_dice = tide_dice
	_report = game.start()
	var is_fresh := _report.status == StartReport.Status.NEW_GAME or _report.status == StartReport.Status.STARTED_OVER
	if is_fresh and game.state.begun:
		game.wait_for_beginning()
	if _report.status == StartReport.Status.STARTED_OVER:
		panel.notice("No se pudo leer tu partida", "El guardado y su copia de respaldo estaban dañados. No se han borrado: quedaron apartados en la carpeta del juego.\n\nEmpieza una partida nueva.")


# --- sound --------------------------------------------------------------------

func _build_sound() -> void:
	sound = SoundBoard.new()
	sound.settings = SoundSettings.load_from(save_folder)
	add_child(sound)
	# Every button of the game clicks, wherever it is made.
	get_tree().node_added.connect(_give_click)

	corner_button = CornerIcon.new()
	corner_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	corner_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	corner_button.position += Vector2(-12, 10)
	corner_button.pressed.connect(_on_corner_pressed)
	add_child(corner_button)
	move_child(corner_button, panel.get_index())

	sound_panel = SoundPanel.new()
	sound_panel.changed.connect(_on_sound_changed)
	add_child(sound_panel)

	erase_window = EraseWindow.new()
	erase_window.confirmed.connect(_erase)
	add_child(erase_window)


## Opens the sound settings.
func open_sound() -> void:
	sound_panel.open(sound.settings)


func _on_corner_pressed() -> void:
	if shell != null:
		open_menu()
	else:
		open_sound()


## The menu of the game being played. While it is open the pulse waits, as
## with any panel.
## How many lessons heard are listed at once in the menu; more go by groups.
const LESSONS_AT_ONCE := 8
## The groups of lessons in the menu, by how their ids start.
const LESSON_GROUPS := {
	"El valle": ["inicio.", "mapa.", "avisos.", "historia.", "regreso.", "porque.", "vuelta."],
	"Cultivo y rupturas": ["cultivo.", "abre.banos", "abre.preparacion", "abre.ruptura", "ruptura.", "reino."],
	"La familia": ["familia.", "abre.tareas", "abre.mayores", "trato.", "abre.informe"],
	"Salón y Almacén": ["salon.", "abre.salon", "almacen."],
	"Sucesos y los Shen": ["valle.", "abre.valle", "suceso.", "shen.", "abre.edificios"],
}


func open_menu() -> void:
	var choices: Array[Dictionary] = [{"text": "Ajustes", "action": open_sound}]
	if shell != null and shell.guide_book != null:
		if not shell.guide_book.heard().is_empty():
			choices.append({"text": "Lo que dijo la chispa", "action": open_lessons})
		choices.append({"text": "Guía de la chispa: %s" % ("sí" if sound.settings.guide else "no"), "action": switch_guide})
	choices.append({"text": "Volver al menú principal", "action": return_to_title})
	choices.append({"text": "Seguir jugando"})
	panel.choose("Menú", "", choices)


## The lessons of the guide spark already heard, to hear one again where it
## belongs. A few are listed at once; more go by the part of the game they
## speak of, so the list always fits the screen.
func open_lessons() -> void:
	var heard := shell.guide_book.heard()
	if heard.size() <= LESSONS_AT_ONCE:
		_list_lessons("Lo que dijo la chispa", heard)
		return
	var choices: Array[Dictionary] = []
	for group: String in LESSON_GROUPS:
		var ids := _lessons_of(group, heard)
		if not ids.is_empty():
			choices.append({"text": "%s (%d)" % [group, ids.size()], "action": _list_lessons.bind(group, ids)})
	choices.append({"text": "Volver"})
	panel.choose("Lo que dijo la chispa", "Elige de qué parte del juego.", choices)


## The group of the menu a lesson goes in, by the start of its id.
static func lesson_group(id: String) -> String:
	for group: String in LESSON_GROUPS:
		for start: String in LESSON_GROUPS[group]:
			if id.begins_with(start):
				return group
	return LESSON_GROUPS.keys()[0]


func _lessons_of(group: String, heard: Array[String]) -> Array[String]:
	var ids: Array[String] = []
	for id in heard:
		if lesson_group(id) == group:
			ids.append(id)
	return ids


func _list_lessons(title: String, ids: Array[String]) -> void:
	var choices: Array[Dictionary] = []
	for id in ids:
		choices.append({"text": shell.guide_book.lessons.lesson(id).title, "action": shell.replay_lesson.bind(id)})
	choices.append({"text": "Volver"})
	panel.choose(title, "Toca una para oírla de nuevo.", choices)


## Switches the guide spark's explanations on or off; off, it still speaks of
## what asks for a decision. Kept with the settings of the device.
func switch_guide() -> void:
	sound.settings.guide = not sound.settings.guide
	sound.settings.save_to(save_folder)
	if shell != null and shell.guide != null:
		shell.guide.enabled = sound.settings.guide


## Leaves the game for the title. The game is saved first, so the time spent
## on the title is counted when the player continues.
func return_to_title() -> void:
	if shell == null:
		return
	game.save_now()
	show_title()


func _on_sound_changed() -> void:
	sound.apply(sound.settings)
	sound.settings.save_to(save_folder)


func _give_click(node: Node) -> void:
	if node is BaseButton and is_ancestor_of(node):
		(node as BaseButton).pressed.connect(sound.play.bind("button"))


func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_give_click):
		get_tree().node_added.disconnect(_give_click)


func _notification(what: int) -> void:
	var leaving := what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT
	# On the title nothing has moved since the save was read: saving there
	# would only push the save time forward and lose the time not yet counted.
	if leaving and game != null and shell != null:
		game.save_now()


# --- moving between screens -------------------------------------------------

func show_title() -> void:
	title = TitleScreen.new()
	if game.is_blocked():
		title.mode = TitleScreen.Mode.BLOCKED
	elif game.state.begun:
		title.mode = TitleScreen.Mode.CONTINUE
		title.summary = _where_the_player_is()
	title.continue_pressed.connect(continue_game)
	title.new_game_pressed.connect(choose_new_game)
	title.settings_pressed.connect(open_sound)
	_show(title)


## "Nueva partida": with nothing in any slot there is nothing to choose, and
## the names come straight away; otherwise the slots are shown.
func choose_new_game() -> void:
	if slots.all_empty() and not game.is_blocked():
		_names_back_to = ""
		show_new_game()
	else:
		show_slots()


func show_slots() -> void:
	slots_screen = SlotsScreen.new()
	slots_screen.summaries = slots.summaries()
	slots_screen.current = slot if game.state.begun and not game.is_blocked() else 0
	slots_screen.table = _table
	slots_screen.now = clock.now()
	slots_screen.play_pressed.connect(play_slot)
	slots_screen.start_pressed.connect(start_in_slot)
	slots_screen.erase_pressed.connect(ask_to_erase)
	slots_screen.back_pressed.connect(show_title)
	_show(slots_screen)


## Enters the game of a slot.
func play_slot(chosen: int) -> void:
	if not slots.summary(chosen).is_playable():
		return
	if chosen != slot or not game.state.begun or game.is_blocked():
		open_slot(chosen)
	continue_game()


## Starts a new game in a free slot, or in a damaged one (its files are set
## aside, never deleted). A slot with a game must be erased first.
func start_in_slot(chosen: int) -> void:
	var status := slots.summary(chosen).status
	if status != SlotSummary.Status.EMPTY and status != SlotSummary.Status.DAMAGED:
		return
	_names_back_to = "slots"
	_slot_before_names = slot
	open_slot(chosen)
	show_new_game()


func ask_to_erase(chosen: int) -> void:
	var summary := slots.summary(chosen)
	if not summary.is_playable() and summary.status != SlotSummary.Status.DAMAGED:
		return
	var now := clock.now()
	erase_window.open(chosen, summary, SlotsScreen.place_of(summary, _table), SlotsScreen.when_of(summary, now))


func _erase(chosen: int) -> void:
	slots.erase(chosen)
	# The open game was in that slot: a fresh one stands in its place.
	if chosen == slot:
		open_slot(chosen)
	show_slots()


## A new game begins with the player's look, when it can be made, then the
## names.
func show_new_game() -> void:
	_chosen_look = {}
	_maker = null
	if look_pack.is_empty():
		show_names()
	else:
		show_creator()


## The player makes their look (kept while going back and forth from the names).
func show_creator() -> void:
	if _maker == null:
		_maker = CharacterMaker.new(look_pack, CharacterDraw.load_curation(), CharacterDraw.load_palette(),
			hash([Time.get_ticks_usec(), "look"]))
		if not _chosen_look.is_empty():
			_maker.take(_chosen_look)
	if _dresser == null:
		_dresser = CharacterDresser.shared(look_pack)
	creator = LookCreatorScreen.new()
	creator.maker = _maker
	creator.dresser = _dresser
	creator.made.connect(_on_look_made)
	creator.back_pressed.connect(_on_names_back)
	_show(creator)


func _on_look_made(look: Dictionary) -> void:
	_chosen_look = look
	show_names()


## The names, with the lamp that lights to begin.
func show_names() -> void:
	new_game = NewGameScreen.new()
	new_game.lists = _names
	new_game.dice = dice
	new_game.names_chosen.connect(_on_names_chosen)
	new_game.back_pressed.connect(func() -> void:
		if look_pack.is_empty():
			_on_names_back()
		else:
			show_creator())
	_show(new_game)


## "Volver" from the names: back to the slots if they led there, else to the
## title. A slot opened only to begin in it gives way to the game that was
## open before, so "Continuar" is still there.
func _on_names_back() -> void:
	if _names_back_to == "slots":
		if not game.state.begun and slots.is_slot(_slot_before_names) and _slot_before_names != slot and slots.summary(_slot_before_names).is_playable():
			open_slot(_slot_before_names)
		show_slots()
	else:
		show_title()


func show_story(first_page: int = 1) -> void:
	story = StoryScreen.new()
	story.pages = _story.opening
	story.given_name = _chosen_given
	story.family_name = _chosen_family
	story.first_page = first_page
	story.finished.connect(_on_story_finished)
	_show(story)


## Enters the game that was already going, and tells what happened meanwhile.
func continue_game() -> void:
	if game.is_blocked() or not game.state.begun:
		return
	# The time spent on the title also counts.
	game.resume()
	slots.remember(slot)
	_show_shell()
	shell.cultivation.announce_start(_report)
	_start_told()


func _on_names_chosen(given_name: String, family_name: String) -> void:
	_chosen_given = given_name
	_chosen_family = family_name
	show_story()


# The game begins only when the opening has been seen, so leaving halfway
# brings the player back to choosing the names, with nothing lost.
func _on_story_finished() -> void:
	if not game.begin(_chosen_given, _chosen_family):
		show_new_game()
		return
	if not _chosen_look.is_empty():
		game.state.character.look = _chosen_look.duplicate(true)
		game.save_now()
	slots.remember(slot)
	chapter_card = ChapterCard.new()
	chapter_card.finished.connect(_on_chapter_card_finished)
	_show(chapter_card)


# The game begins under the card; it is shown when the card ends.
func _on_chapter_card_finished() -> void:
	if chapter_card == null:
		return
	_show_shell()
	shell.cultivation.announce_stage()
	_start_told()


## Ends the card of the chapter at once, as a touch does.
func finish_chapter_card() -> void:
	if chapter_card != null:
		chapter_card.finish()


# What happened when the game opened is told once: coming back from the
# title later tells nothing again.
func _start_told() -> void:
	_report = StartReport.new()
	_report.status = StartReport.Status.CONTINUED


func _show_shell() -> void:
	shell = GameShell.new(game, _table, _rules, _family_rules, panel)
	shell.story = _story
	shell.guide_on = arguments == null or not arguments.no_guide
	shell.guide_explains = sound.settings.guide
	# The valley's 3D map, with the models read from art_bases/ while that is
	# on this machine (until they move into assets/); --map3d=dir reads others.
	var custom := arguments != null and not arguments.map3d in ["", "default"]
	shell.valley_models = arguments.map3d if custom else ValleyMap.models_dir()
	# The game opens in the place it was left in; the first time, on the map.
	var left_in := slots.place(slot)
	if left_in != "":
		shell.start_place = left_in
	_show(shell)
	var playing := slot
	# The menu's button lies under the notices' veil like the rest: dimmed,
	# not answering, until the notices are left.
	var dim_corner := func() -> void:
		var covered := shell.notice_board.visible or shell.path_sheet.visible \
				or (shell.guide != null and shell.guide.leading())
		corner_button.disabled = covered
		corner_button.release_focus()
		corner_button.modulate = Color(1, 1, 1, 0.35) if covered else Color.WHITE
	shell.notice_board.visibility_changed.connect(dim_corner)
	shell.path_sheet.visibility_changed.connect(dim_corner)
	# While the guide spark leads the opening, the menu waits too.
	shell.guide.leading_changed.connect(func(_on: bool) -> void: dim_corner.call())
	dim_corner.call()
	shell.nav.place_chosen.connect(func(id: String) -> void: slots.remember_place(playing, id))
	# The pulse waits under the settings window as under any panel.
	shell.cultivation.other_cover = sound_panel.is_open
	# Over the sound or the erasing window, Escape and the phone's back close
	# that window, not the place under it.
	shell.other_cover = func() -> bool: return sound_panel.is_open() or erase_window.is_open()
	# Provisional: the 3D map of the family opens over the game. It only
	# draws, so it is left out where nothing is drawn (the tests).
	# With the valley's 3D map the provisional one is not needed: it only opens
	# where the models are not.
	if DisplayServer.get_name() != "headless" and shell.valley_models.is_empty():
		open_map()


## Provisional: shows the family's 3D map over the game.
func open_map() -> FamilyMap:
	var map := FamilyMap.new(game, _table)
	map.top_level = true
	shell.add_child(map)
	map.closed.connect(map.queue_free)
	return map


func _show(screen: Control) -> void:
	# The screen being left fades away under the new one: it stops at once
	# (nothing in it runs or can be touched) and is freed when it has faded.
	for old in _stage.get_children():
		_fade_away(old as Control)
	if screen != title:
		title = null
	if screen != slots_screen:
		slots_screen = null
	if screen != new_game:
		new_game = null
	if screen != creator:
		creator = null
	if screen != story:
		story = null
	if screen != chapter_card:
		chapter_card = null
	if screen != shell:
		shell = null
	sound.play_music(_track_for(screen))
	corner_button.kind = CornerIcon.Kind.MENU if screen == shell else CornerIcon.Kind.GEAR
	# The title has "Ajustes" in its own menu; the story and its card are
	# left clear, nothing over the pictures.
	corner_button.visible = not (screen == title or screen == story or screen == chapter_card)
	_stage.add_child(screen)
	screen.modulate.a = 0.0
	create_tween().tween_property(screen, "modulate:a", 1.0, FADE_SECONDS)


## The music under a screen: the valley in the game, the sad track through
## the story and its chapter card, the calm one everywhere else.
func _track_for(screen: Control) -> String:
	if screen == shell:
		return "valley"
	if screen == story or screen == chapter_card:
		return "story"
	return "title"


func _fade_away(old: Control) -> void:
	if old.has_meta("leaving"):
		return
	old.set_meta("leaving", true)
	old.process_mode = Node.PROCESS_MODE_DISABLED
	var blocker := Control.new()
	blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	old.add_child(blocker)
	var tween := create_tween()
	tween.tween_property(old, "modulate:a", 0.0, FADE_SECONDS)
	tween.tween_callback(old.queue_free)


func _where_the_player_is() -> String:
	var character := game.state.character
	var realm := _table.realm(character.realm_order)
	if realm == null:
		return game.state.player_full_name()
	return "%s · %s, etapa %d" % [game.state.player_full_name(), realm.name, character.stage]


# --- development ------------------------------------------------------------

func _open_first_screen() -> void:
	match arguments.screen:
		"new":
			show_new_game()
			if creator != null:
				if arguments.look_body != "":
					_maker.set_body(arguments.look_body)
					creator._changed()
				if arguments.look_part != "":
					creator.show_part(arguments.look_part)
		"slots":
			show_slots()
		"story":
			_chosen_given = Game.DEFAULT_NAME
			_chosen_family = Game.DEFAULT_FAMILY_NAME
			show_story(arguments.story_page)
		"play":
			if not game.state.begun:
				game.begin(Game.DEFAULT_NAME, Game.DEFAULT_FAMILY_NAME)
			if arguments.stage > 0:
				game.state.character.stage = arguments.stage
			if arguments.event != "":
				game.force_event(arguments.event)
			_apply_dev_storehouse()
			if arguments.away_hours > 0.0:
				game.simulate_absence(arguments.away_hours * 3600.0)
			if arguments.skip_panels:
				# The moments of the story that the stage brings are taken
				# as read, so the screen asked for is seen.
				game.tick(0.001)
				for id in game.unread_moments().duplicate():
					game.moment_read(id)
			continue_game()
		"title":
			show_title()
		_:
			# With a game going, the game opens straight into it.
			if game.state.begun and not game.is_blocked():
				continue_game()
			else:
				show_title()
	while arguments.skip_panels and panel.is_open():
		panel.press()
	if shell != null and arguments.place != "":
		shell.nav.choose(arguments.place)
		var map := shell.map
		if map != null and map.camera != null and arguments.map_look.size() >= 3:
			map.camera.focus = Vector2(arguments.map_look[0], arguments.map_look[1])
			map.camera.zoom = clampf(arguments.map_look[2], 0.0, 1.0)
			if arguments.map_look.size() == 4:
				map.camera.yaw = deg_to_rad(arguments.map_look[3])
			map.camera.place()
		if map != null and ValleyMap.SITES.has(arguments.map_card):
			map.show_card(arguments.map_card)
		if map != null and arguments.map_person >= 0:
			map.show_person(arguments.map_person)
		if arguments.map_menu:
			shell.nav.set_unfolded(true)
		if arguments.notices:
			shell.open_notices()
			var rows := shell.notice_board.row_buttons()
			if arguments.notice_open and not rows.is_empty():
				rows[0].pressed.emit()
		if arguments.member > 0:
			shell.family.open_member(arguments.member)
	if arguments.start_pulse and shell != null:
		shell.cultivation.runner.start()


# Development only: what the storehouse holds and who asks for a breakthrough.
func _apply_dev_storehouse() -> void:
	if arguments.stones >= 0:
		game.state.stones = arguments.stones
	if arguments.roots >= 0:
		game.state.roots = arguments.roots
	if arguments.pills >= 0:
		game.state.support_pills = arguments.pills
	var asking := game.state.member(arguments.asks)
	if asking != null and asking.cultivates and asking.character.realm_order == 1:
		asking.character.stage = RealmDef.STAGES_PER_REALM
		asking.character.qi = _table.realm(1).stage(RealmDef.STAGES_PER_REALM).qi_cost
		asking.character.injury_seconds_left = 0.0


func _take_shot_later(path: String, seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	get_tree().quit()
