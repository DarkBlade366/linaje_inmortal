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

const LOOK := preload("res://src/world/look.gd")
## Where the built models are read from until they move into assets/.
const MODELS := "res://art_bases/map/built"
## The generator's packed library, until it moves into assets/ too.
const PEOPLE_PACK := "res://art_bases/generador/paquete_nuevo"
## How many people walk the valley.
const PEOPLE := 14
## The same people every time, for now.
const PEOPLE_SEED := 1

## What each building is called and where its button leads: [name, button,
## place]. A place "list" is the valley's list.
const SITES := {
	"hall": ["Salón de las Lámparas", "Entrar", "hall"],
	"meditation": ["Sala de meditación", "Meditar", "cultivation"],
	"vein": ["Vena espiritual", "Mejorar", "list"],
	"fields": ["Campos de hierbas", "Mejorar", "list"],
	"storehouse": ["Almacén", "Entrar", "storage"],
	"house": ["Casa de la familia", "Ver a la familia", "family"],
}
## How high above its floor a building is touched (its walls' middle).
const TOUCH_HEIGHT := 2.0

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
var _models_dir: String
var _card: PanelContainer
var _card_title: Label
var _card_line: Label
var _card_go: Button
var _events: Button
var _holder: Node3D


## `models_dir` is the folder of the built .glb files (with textures/ in
## it); empty, the buildings are left out and only the ground shows.
func _init(game: Game, models_dir: String) -> void:
	_game = game
	_models_dir = models_dir


## The folder the models are in on this machine, or "" if it is not there.
static func models_dir() -> String:
	var dir := ProjectSettings.globalize_path(MODELS)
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
	var rng := RandomNumberGenerator.new()
	rng.seed = PEOPLE_SEED
	var cur := CharacterDraw.load_curation()
	var pal := CharacterDraw.load_palette()
	var chances := CharacterDraw.group_chances(rng)
	var drawn := []
	var seen := {}
	var tries := 0
	while drawn.size() < PEOPLE and tries < PEOPLE * 50:
		tries += 1
		var person := CharacterDraw.draw(pack, cur, pal, rng, -1, "", chances)
		if person.has("error"):
			push_error("drawing a person: %s" % person.error)
			break
		var key := CharacterDraw.look(person)
		if seen.has(key):
			continue
		seen[key] = true
		drawn.append(person)
	var dresser := CharacterDresser.new(pack)
	people = ValleyPeople.new(world.terrain, rng, func(f: Node3D, anim: String) -> void: CharacterDresser.play(f, anim))
	world.add_child(people)
	people.add_people(drawn, dresser.dress)


## Builds the valley again if a building changed level since it was built.
func refresh() -> void:
	if world == null or levels_key(_game.state) == _built_for:
		return
	world.free()
	world = null
	ensure_built()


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
	var site := building_at(at)
	if site.is_empty():
		close_card()
	else:
		show_card(site)


## Shows the card of a building.
func show_card(site: String) -> void:
	var info: Array = SITES[site]
	shown = site
	_card_title.text = info[0]
	_card_line.text = level_line(site, _game.state)
	_card_line.visible = not _card_line.text.is_empty()
	_card_go.text = info[1]
	_card.visible = true


func close_card() -> void:
	shown = ""
	_card.visible = false


func card_visible() -> bool:
	return _card.visible


func card_title() -> String:
	return _card_title.text


func card_button() -> Button:
	return _card_go


## What the card says of a building's state, or "" for one without levels.
static func level_line(site: String, state: GameState) -> String:
	match site:
		"hall":
			return "Reparado" if state.hall_repaired else "En mal estado"
		"vein":
			return "Nivel %d" % state.vein_level
		"fields":
			return "Nivel %d" % state.fields_level
		"meditation":
			return "Nivel %d" % state.meditation_level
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
	_card.offset_top = -260
	_card.offset_bottom = -40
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
	column.add_child(_card_line)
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
