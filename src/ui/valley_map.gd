class_name ValleyMap
extends Control
## The valley seen in 3D, to move around and touch. Touching a building
## shows a card with its name and what can be done there: going to the place
## it belongs to, or to the list where buildings are improved.
##
## The world is built the first time the map is shown, not before: it takes
## a few seconds.

## Asks to show one of the game's places (GameShell.PLACE_*).
signal place_asked(place: String)
## Asks to show the valley's list: its events and the buildings to improve.
signal list_asked
## Asks to show the sheet of a person of the force (0 the player).
signal member_asked(id: int)

const LOOK := preload("res://src/world/look.gd")
## Where the built models are read from: as Godot imported them into
## assets/valley/ (tools/art/sync_valley_art.sh), else straight from
## art_bases/, slower, until they move into assets/ for good.
const MODELS := "res://assets/valley"
const MODELS_RAW := "res://art_bases/map/built"
## The generator's packed library, until it moves into assets/ too.
const PEOPLE_PACK := "res://art_bases/generador/paquete_nuevo"

## What each building is called and where its button leads: [name, button,
## place]. A place "list" is the valley's list.
const SITES := {
	"hall": ["Salón de las Lámparas", "Entrar", "hall"],
	"meditation": ["Sala de meditación", "Meditar", "cultivation"],
	"vein": ["Vena espiritual", "Repartir trabajos", "family"],
	"fields": ["Campos de hierbas", "Repartir trabajos", "family"],
	"storehouse": ["Almacén", "Entrar", "storage"],
	"house": ["Casa de la familia", "Ver a la familia", "family"],
}
## The building of the game each site is, for those that can be raised.
const BUILDINGS := {
	"hall": BuildingRules.Building.HALL,
	"meditation": BuildingRules.Building.MEDITATION,
	"vein": BuildingRules.Building.VEIN,
	"fields": BuildingRules.Building.FIELDS,
}
## How high above its floor a building is touched (its walls' middle).
const TOUCH_HEIGHT := 2.0
## How near to a person's middle on the screen a touch has to be, as a share
## of the screen's height (48 pixels on a 960 one).
const TOUCH_SHARE := 0.05

var world: ValleyWorld
## The people walking the valley, or null without the generator's library.
var people: ValleyPeople
var camera: ValleyCamera
var view: SubViewport
## The building whose card is shown, or "".
var shown := ""
var _game: Game
# The levels the world was built with, to build it again when they change.
var _built_for := ""
var _lit := false
var _dresser: CharacterDresser
var _people_for := ""
var _models_dir: String
var _card: PanelContainer
var _card_title: Label
var _card_line: Label
var _card_go: Button
var _card_text: Label
var _card_improve: Button
var _card_why: Label
var _rules: GameRules
var _table: RealmTable
## The person whose card is shown (their id), or -1.
var shown_person := -1
var _person_card: PanelContainer
var _person_name: Label
var _person_lines: Label
var _portrait_box: SubViewportContainer
var _portrait_view: SubViewport
var _portrait_figure: Node3D
var _events: Button
var _holder: Node3D


## `models_dir` is the folder of the built .glb files (with textures/ in
## it); empty, the buildings are left out and only the ground shows.
func _init(game: Game, rules: GameRules, table: RealmTable, models_dir: String) -> void:
	_game = game
	_rules = rules
	_table = table
	_models_dir = models_dir


## The folder the models are in on this machine, or "" if it is not there.
static func models_dir() -> String:
	if ResourceLoader.exists(MODELS.path_join("props.glb")):
		return MODELS
	var dir := ProjectSettings.globalize_path(MODELS_RAW)
	return dir if DirAccess.dir_exists_absolute(dir) else ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var box := SubViewportContainer.new()
	box.stretch = true
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	view = SubViewport.new()
	view.msaa_3d = Viewport.MSAA_2X
	box.add_child(view)
	_holder = Node3D.new()
	view.add_child(_holder)
	camera = ValleyCamera.new()
	_holder.add_child(camera)
	camera.tapped.connect(_on_tapped)
	_build_card()
	_build_person_card()
	_build_list_button()


## Builds the valley if it is not built yet.
func ensure_built() -> void:
	if world != null:
		return
	if not _lit:
		LOOK.environment(_holder)
		_lit = true
	_built_for = levels_key(_game.state)
	world = ValleyWorld.new()
	world.name = "Valley"
	_holder.add_child(world)
	var loader := ValleyWorld.glb_loader(_models_dir) if not _models_dir.is_empty() else func(_m: String) -> Node3D: return null
	var tex := _models_dir.path_join("textures") if not _models_dir.is_empty() else ""
	world.build(_game.state, loader, tex)
	_add_people()
	if not tex.is_empty() and camera.get_child_count() == 0:
		LOOK.outline(camera)


## Draws the valley's people with the generator and sets them walking.
func _add_people() -> void:
	var pack := ProjectSettings.globalize_path(PEOPLE_PACK)
	if _models_dir.is_empty() or not DirAccess.dir_exists_absolute(pack):
		return
	if _dresser == null:
		_dresser = CharacterDresser.new(pack)
	var cur := CharacterDraw.load_curation()
	var pal := CharacterDraw.load_palette()
	if ForceLooks.fill(_game.state, pack, cur, pal) > 0:
		_game.save_now()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_game.state.family_name, "walks"])
	people = ValleyPeople.new(world.terrain, rng, func(f: Node3D, anim: String) -> void: CharacterDresser.play(f, anim))
	world.add_child(people)
	# One a frame: the valley shows at once and each person steps out in turn.
	# Their pictures are decoded first, all at once on other threads.
	var everyone := force(_game)
	_dresser.prefetch(everyone.map(func(p: Dictionary) -> Dictionary: return p.look))
	people.add_people_later(everyone, func(person: Dictionary) -> Node3D: return _dresser.dress(person.look),
		func() -> bool: return not _dresser.prefetching())
	_people_for = family_key(_game.state)


## Everyone in the force, as the map walks them: the player (id 0) and each
## relative, with their look and the door of their work.
static func force(game: Game) -> Array:
	var out := [{"id": ForceLooks.PLAYER, "look": game.state.character.look, "work": "", "player": true}]
	for member in game.state.family:
		out.append({"id": member.id, "look": member.character.look, "work": work_of(member)})
	return out.filter(func(p: Dictionary) -> bool: return not (p.look as Dictionary).is_empty())


## A relative's job on the map, by their task: working at the vein or the
## fields, in the mountains (out by the gate), guarding the bridge, teaching
## at home, keeping the hall. The injured rest at home. Who only cultivates,
## or does not cultivate yet, has none: they do as they please (meditate,
## stroll, sit by the lake, visit the hall, sleep at home).
static func work_of(member: FamilyMember) -> String:
	if member.character.is_injured():
		return "house"
	if not member.cultivates:
		return ""
	match member.task:
		FamilyMember.Task.VEIN:
			return "vein"
		FamilyMember.Task.FIELDS:
			return "fields"
		FamilyMember.Task.MOUNTAINS:
			return "gate"
		FamilyMember.Task.GUARD:
			return "guard"
		FamilyMember.Task.TEACH:
			return "house"
		FamilyMember.Task.HALL:
			return "hall"
	return ""


## Who is in the force: when it changes, the people are put out again.
static func family_key(state: GameState) -> String:
	var ids := PackedStringArray()
	for member in state.family:
		ids.append(str(member.id))
	return ",".join(ids)


# Each one goes where their task now sends them.
func _update_works() -> void:
	if people == null:
		return
	if family_key(_game.state) != _people_for:
		people.queue_free()
		people = null
		_add_people()
		return
	for p: Dictionary in force(_game):
		people.set_work(people.index_of(p.id), p.work)


## Builds the valley again if a building changed level since it was built.
func refresh() -> void:
	if world == null:
		return
	_update_works()
	if levels_key(_game.state) == _built_for:
		return
	_built_for = levels_key(_game.state)
	world.rebuild_buildings(_game.state)


## What the buildings look like in this state: the same key, the same valley.
static func levels_key(state: GameState) -> String:
	return "%s/%d/%d/%d" % [state.hall_repaired, state.vein_level, state.fields_level, state.meditation_level]


func _gui_input(event: InputEvent) -> void:
	# A touch also comes as a mouse event made from it: only one of them.
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if camera.handle(event):
		accept_event()


## The building under a point of the screen, or "".
func building_at(screen_point: Vector2) -> String:
	return site_hit(camera.project_ray_origin(screen_point), camera.project_ray_normal(screen_point))


## The building a ray from the camera meets first, or "": each building is
## taken as a level rectangle, its footprint, at TOUCH_HEIGHT over its floor.
static func site_hit(origin: Vector3, dir: Vector3) -> String:
	var best := ""
	var nearest := INF
	if dir.y >= -0.0001:
		return best
	for s in ValleyLayout.sites():
		if not SITES.has(s.name):
			continue
		var t := (s.rise + TOUCH_HEIGHT - origin.y) / dir.y
		if t <= 0.0:
			continue
		var hit := origin + dir * t
		if s.rect().grow(0.5).has_point(Vector2(hit.x, hit.z)) and t < nearest:
			nearest = t
			best = s.name
	return best


func _on_tapped(at: Vector2) -> void:
	var id := person_at(at)
	if id != -1:
		close_card()
		show_person(id)
		return
	close_person()
	var site := building_at(at)
	if site.is_empty():
		close_card()
	else:
		show_card(site)


## Shows the card of a building.
func show_card(site: String) -> void:
	close_person()
	var info: Array = SITES[site]
	shown = site
	_card_title.text = info[0]
	_card_go.text = info[1]
	_fill_card()
	_card.visible = true


# What the card of the building shown says now.
func _fill_card() -> void:
	if shown.is_empty():
		return
	_card_line.text = level_line(shown, _game)
	_card_line.visible = not _card_line.text.is_empty()
	_card_text.text = card_text(shown, _game)
	_card_text.visible = not _card_text.text.is_empty()
	var raised := BUILDINGS.has(shown) and not BuildingInfo.finished(_game, BUILDINGS[shown])
	_card_improve.visible = raised
	_card_why.visible = false
	if raised:
		var which: BuildingRules.Building = BUILDINGS[shown]
		_card_improve.text = BuildingInfo.improve_text(_game, which)
		var why := BuildingInfo.refusal_text(_game, _rules, which)
		_card_improve.disabled = not why.is_empty()
		_card_why.text = why
		_card_why.visible = not why.is_empty()


func improve_button() -> Button:
	return _card_improve


func card_text_shown() -> String:
	return _card_text.text


func card_why() -> String:
	return _card_why.text if _card_why.visible else ""


func _improve() -> void:
	if not BUILDINGS.has(shown):
		return
	if _game.improve(BUILDINGS[shown]) == BuildingRules.Refusal.NONE:
		SoundBoard.cue("coins")
		refresh()
	_fill_card()


func close_card() -> void:
	shown = ""
	_card.visible = false


func card_visible() -> bool:
	return _card.visible


func card_title() -> String:
	return _card_title.text


func card_line_text() -> String:
	return _card_line.text


func card_button() -> Button:
	return _card_go


## What the card says of a building's state, or "" for one without levels.
## Where a building stands (its level, or its state), or "" for one with no
## levels.
static func level_line(site: String, game: Game) -> String:
	if BUILDINGS.has(site):
		return BuildingInfo.status(game, BUILDINGS[site])
	return ""


## What the card says about a building: what it gives, or what it holds.
static func card_text(site: String, game: Game) -> String:
	if BUILDINGS.has(site):
		return BuildingInfo.gives(game, BUILDINGS[site])
	match site:
		"storehouse":
			var lines: PackedStringArray = []
			for thing: Array in StorageScreen.THINGS:
				lines.append("%s: %s" % [thing[1], ResourceBar.amount(game.state, thing[0])])
			if game.state.debt > 0.0:
				lines.append("Deuda con los Shen: %s piedras" % Format.whole(game.state.debt))
			return "\n".join(lines)
		"house":
			var n := game.state.family.size() + 1
			return "Aquí vive la familia: %d %s." % [n, "persona" if n == 1 else "personas"]
	return ""


func _go() -> void:
	var place: String = SITES[shown][2]
	close_card()
	if place == "list":
		list_asked.emit()
	else:
		place_asked.emit(place)


func _build_card() -> void:
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", Style.sheet())
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_card.offset_left = -260
	_card.offset_right = 260
	_card.offset_top = -40
	_card.offset_bottom = -40
	_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_card.visible = false
	add_child(_card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	_card.add_child(column)
	_card_title = Label.new()
	_card_title.add_theme_font_size_override("font_size", Style.SIZE_HEADING)
	_card_title.add_theme_color_override("font_color", Style.GOLD)
	column.add_child(_card_title)
	_card_line = Label.new()
	_card_line.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	_card_line.add_theme_color_override("font_color", Style.INK_DIM)
	column.add_child(_card_line)
	_card_text = Label.new()
	_card_text.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	_card_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_text.custom_minimum_size = Vector2(480, 0)
	column.add_child(_card_text)
	_card_improve = Button.new()
	_card_improve.add_theme_font_size_override("font_size", Style.SIZE_BODY)
	_card_improve.pressed.connect(_improve)
	column.add_child(_card_improve)
	_card_why = Label.new()
	_card_why.add_theme_font_size_override("font_size", Style.SIZE_TINY)
	_card_why.add_theme_color_override("font_color", Style.EMBER)
	_card_why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_card_why)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	column.add_child(row)
	_card_go = Button.new()
	_card_go.add_theme_font_size_override("font_size", Style.SIZE_BODY)
	_card_go.pressed.connect(_go)
	row.add_child(_card_go)
	var close := Button.new()
	close.text = "Cerrar"
	close.add_theme_font_size_override("font_size", Style.SIZE_BODY)
	close.pressed.connect(close_card)
	row.add_child(close)


## The person of the force under a point of the screen (their id), or -1:
## the nearest whose middle shows within TOUCH_SHARE of the screen of it.
func person_at(screen_point: Vector2) -> int:
	if people == null:
		return -1
	var best := -1
	var nearest := TOUCH_SHARE * camera.get_viewport().get_visible_rect().size.y
	for f in people.figures:
		var middle := f.global_position + Vector3.UP * 0.8
		if camera.is_position_behind(middle):
			continue
		var d := camera.unproject_position(middle).distance_to(screen_point)
		if d < nearest:
			nearest = d
			best = f.get_meta("person_id", -1)
	return best


## Shows the card of a person: their portrait in large and who they are.
func show_person(id: int) -> void:
	var look := _look_of(id)
	shown_person = id
	_person_name.text = person_name(_game, id)
	_person_lines.text = "\n".join(person_lines(_game, _table, id))
	if _portrait_figure != null:
		_portrait_figure.queue_free()
		_portrait_figure = null
	_portrait_box.visible = false
	if _dresser != null and not look.is_empty():
		_portrait_figure = _dresser.dress(look)
		if _portrait_figure != null:
			_portrait_view.add_child(_portrait_figure)
			CharacterDresser.play(_portrait_figure, "idle")
			_frame_portrait(look)
			_portrait_box.visible = true
	_person_card.visible = true


func close_person() -> void:
	shown_person = -1
	if _person_card != null:
		_person_card.visible = false
	if _portrait_figure != null:
		_portrait_figure.queue_free()
		_portrait_figure = null


func person_card_visible() -> bool:
	return _person_card.visible


func person_text() -> String:
	return _person_name.text + "\n" + _person_lines.text


func _look_of(id: int) -> Dictionary:
	if id == ForceLooks.PLAYER:
		return _game.state.character.look
	var m := _game.state.member(id)
	return m.character.look if m != null else {}


## The name a person is called by on their card.
static func person_name(game: Game, id: int) -> String:
	if id == ForceLooks.PLAYER:
		return "%s %s" % [game.state.family_name, game.state.character.name]
	var m := game.state.member(id)
	return m.character.name if m != null else ""


## What the card says of a person, line by line: who they are in the
## family, where they stand on the path, their root and what they do now.
static func person_lines(game: Game, table: RealmTable, id: int) -> PackedStringArray:
	var lines := PackedStringArray()
	if id == ForceLooks.PLAYER:
		lines.append("Cabeza de familia")
		var character := game.state.character
		var realm := table.realm(character.realm_order) if table != null else null
		var stage := realm.stage(character.stage) if realm != null else null
		if stage != null:
			lines.append("%s · Etapa %d: %s" % [realm.name, stage.number, stage.name])
		lines.append("Raíz espiritual: %s" % Words.talent(character.talent))
		return lines
	var member := game.state.member(id)
	if member == null:
		return lines
	lines.append("%s · %s" % [Words.role(member), Words.years(member.age)])
	if table != null:
		lines.append(Words.stage_line(member, table))
	lines.append("Raíz espiritual: %s" % (Words.talent(member.character.talent) if member.talent_known else "sin revelar"))
	lines.append("Ahora: %s" % Words.task_doing(member.task).to_lower())
	return lines


# The portrait's camera on the chest and head, wherever this body has them:
# a child's head is lower.
func _frame_portrait(look: Dictionary) -> void:
	var tall := 1.0 if look.get("body", "") in ["nino", "nina"] else 1.55
	var cam := _portrait_view.get_node("Camera") as Camera3D
	cam.look_at_from_position(Vector3(0, tall * 0.88, 1.5 * tall / 1.55 + 0.3), Vector3(0, tall * 0.82, 0))


func _build_person_card() -> void:
	_person_card = PanelContainer.new()
	_person_card.add_theme_stylebox_override("panel", Style.sheet())
	_person_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_person_card.offset_left = -280
	_person_card.offset_right = 280
	_person_card.offset_top = -40
	_person_card.offset_bottom = -40
	_person_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_person_card.visible = false
	add_child(_person_card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_person_card.add_child(column)
	_portrait_box = SubViewportContainer.new()
	_portrait_box.stretch = true
	_portrait_box.custom_minimum_size = Vector2(520, 460)
	column.add_child(_portrait_box)
	_portrait_view = SubViewport.new()
	_portrait_view.own_world_3d = true
	_portrait_view.transparent_bg = true
	_portrait_view.msaa_3d = Viewport.MSAA_4X
	_portrait_box.add_child(_portrait_view)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(1, 1, 1)
	e.ambient_light_energy = 0.6
	env.environment = e
	_portrait_view.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-30, 25, 0)
	_portrait_view.add_child(sun)
	var cam := Camera3D.new()
	cam.name = "Camera"
	cam.fov = 30.0
	_portrait_view.add_child(cam)
	_person_name = Label.new()
	_person_name.add_theme_font_size_override("font_size", Style.SIZE_HEADING)
	_person_name.add_theme_color_override("font_color", Style.GOLD)
	column.add_child(_person_name)
	_person_lines = Label.new()
	_person_lines.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	_person_lines.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_person_lines)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	column.add_child(row)
	var sheet := Button.new()
	sheet.name = "SheetButton"
	sheet.text = "Ver ficha"
	sheet.add_theme_font_size_override("font_size", Style.SIZE_BODY)
	sheet.pressed.connect(func() -> void:
		var id := shown_person
		close_person()
		member_asked.emit(id))
	row.add_child(sheet)
	var close := Button.new()
	close.text = "Cerrar"
	close.add_theme_font_size_override("font_size", Style.SIZE_BODY)
	close.pressed.connect(close_person)
	row.add_child(close)


func person_sheet_button() -> Button:
	return _person_card.find_child("SheetButton", true, false) as Button


## Shows how many events wait in the valley: a banner that opens them, or
## nothing when none wait.
func set_events(count: int) -> void:
	_events.visible = count > 0
	_events.text = "Sucesos (%d)" % count


func events_button() -> Button:
	return _events


func _build_list_button() -> void:
	_events = Button.new()
	_events.name = "EventsButton"
	_events.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	_events.add_theme_color_override("font_color", Style.GOLD)
	_events.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_events.offset_left = 16
	_events.offset_right = 230
	_events.offset_top = 70
	_events.offset_bottom = 124
	_events.visible = false
	_on_paper(_events)
	_events.pressed.connect(func() -> void: list_asked.emit())
	add_child(_events)
	var b := Button.new()
	b.name = "ListButton"
	b.text = "Sucesos y edificios"
	b.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	b.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	b.offset_left = -300
	b.offset_right = -16
	b.offset_top = 16
	b.offset_bottom = 70
	b.pressed.connect(func() -> void: list_asked.emit())
	_on_paper(b)
	add_child(b)


# A button over the map stands on the game's dark paper, to read over clouds
# and grass alike.
static func _on_paper(b: Button) -> void:
	for state in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, Style.sheet())
	b.add_theme_color_override("font_color", Style.GOLD)
	b.add_theme_color_override("font_hover_color", Style.GOLD)
