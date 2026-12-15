class_name ValleyMap
extends Control
## The valley seen in 3D, to move around and touch. Touching a building
## shows its card over the whole map (ValleyCard): the building floating in
## 3D, where it stands, what it gives or holds, its improvement and where it
## leads. Touching a person shows theirs: them large in 3D and who they are.
##
## The world is built the first time the map is shown, not before: it takes
## a few seconds.

## Asks to show one of the game's places (GameShell.PLACE_*).
signal place_asked(place: String)
## Asks to show the valley's list: its events and the buildings to improve.
signal list_asked
## Asks to show the sheet of a person of the force (0 the player).
signal member_asked(id: int)
## A card opened or closed.
signal cards_changed
## The player moved, zoomed or turned the view (ValleyCamera.moved).
signal moved

const LOOK := preload("res://src/world/look.gd")
## Where the built models are read from: as Godot imported them into
## assets/valley/ (tools/art/sync_valley_art.sh), else straight from
## art_bases/, slower, until they move into assets/ for good.
const MODELS := "res://assets/valley"
const MODELS_RAW := "res://art_bases/map/built"
## The generator's packed library, until it moves into assets/ too.
const PEOPLE_PACK := "res://art_bases/generador/paquete_nuevo"

## What each building is called and where its round button leads: [name,
## button's words, place, button's icon]. A place "list" is the valley's list.
const SITES := {
	"hall": ["Salón de las Lámparas", "Entrar", "hall", "hall"],
	"meditation": ["Sala de meditación", "Meditar", "cultivation", "cultivation"],
	"vein": ["Vena espiritual", "Repartir trabajos", "family", "family"],
	"fields": ["Campos de hierbas", "Repartir trabajos", "family", "family"],
	"storehouse": ["Almacén", "Entrar", "storage", "storage"],
	"house": ["Casa de la familia", "Ver a la familia", "family", "family"],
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
var _card: ValleyCard
var _rules: GameRules
var _table: RealmTable
## The person whose card is shown (their id), or -1.
var shown_person := -1
## While the guide spark leads: the one building a touch may open ("-" for
## none); "" when the map is free.
var lead_site: Callable = Callable()
var _person_card: ValleyCard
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
	camera.moved.connect(func() -> void: moved.emit())
	_build_card()
	_build_person_card()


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
		_dresser = CharacterDresser.shared(pack)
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
	if take_input(event):
		accept_event()


## Moves the view as [param event] asks (in this control's space), as a touch
## on the map would; the guide spark hands its touches here while it asks to
## move the valley. Returns true when it used it.
func take_input(event: InputEvent) -> bool:
	# A touch also comes as a mouse event made from it: only one of them.
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return false
	return camera != null and camera.handle(event)


## The building under a point of the screen, or "".
## Where a building stands on the screen, in this control's space: the box
## round its footprint at touch height. Empty when the map is not drawn, the
## building is behind the camera or wholly out of view.
func site_rect(site: String) -> Rect2:
	var s := ValleyLayout.site(site)
	if s == null or camera == null or not camera.is_inside_tree() or not is_visible_in_tree():
		return Rect2()
	var footprint := s.rect()
	var corners: Array[Vector2] = [footprint.position, Vector2(footprint.end.x, footprint.position.y),
		footprint.end, Vector2(footprint.position.x, footprint.end.y)]
	var box := Rect2()
	for index in corners.size():
		var point := Vector3(corners[index].x, s.rise + TOUCH_HEIGHT, corners[index].y)
		if camera.is_position_behind(point):
			return Rect2()
		var on_screen := camera.unproject_position(point)
		box = Rect2(on_screen, Vector2.ZERO) if index == 0 else box.expand(on_screen)
	var seen := box.intersection(Rect2(Vector2.ZERO, size))
	return seen if seen.get_area() > box.get_area() * 0.5 else Rect2()


## Glides the camera over a building, so the guide can speak of it.
func look_at_site(site: String) -> void:
	var s := ValleyLayout.site(site)
	if s != null and camera != null:
		camera.glide_to(s.centre)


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
	# While the guide spark leads, only the building it asks for answers.
	if lead_site.is_valid():
		var only: String = lead_site.call()
		if not only.is_empty():
			if building_at(at) == only:
				close_person()
				show_card(only)
			return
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


## Shows the card of a building, with a copy of it floating above.
func show_card(site: String) -> void:
	close_person()
	var info: Array = SITES[site]
	shown = site
	_card.title.text = info[0]
	_card.go.caption = info[1]
	_card.go.picture = info[3]
	_fill_card()
	_card.open(world.building_copy(site, _game.state) if world != null else null)


# What the card of the building shown says now.
func _fill_card() -> void:
	if shown.is_empty():
		return
	_card.line.text = level_line(shown, _game)
	_card.line.visible = not _card.line.text.is_empty()
	_card.text.text = card_text(shown, _game)
	_card.text.visible = not _card.text.text.is_empty()
	# The bubble is there only while this building can be raised now: not
	# before improving opens, not past its highest level, and never with its
	# price on it. Short of stones it shows, held back, saying what is missing.
	var raised := BUILDINGS.has(shown) and BuildingInfo.can_offer(_game, BUILDINGS[shown])
	_card.improve.visible = raised
	_card.why.visible = false
	if raised:
		var which: BuildingRules.Building = BUILDINGS[shown]
		_card.improve.caption = Words.building_verb(which, _game.building_level(which))
		var why := BuildingInfo.refusal_text(_game, _rules, which)
		_card.improve.disabled = not why.is_empty()
		_card.why.text = why
		_card.why.visible = not why.is_empty()


func improve_button() -> RoundButton:
	return _card.improve


func card_text_shown() -> String:
	return _card.text.text


func card_why() -> String:
	return _card.why.text if _card.why.visible else ""


func _improve() -> void:
	if not BUILDINGS.has(shown):
		return
	if _game.improve(BUILDINGS[shown]) == BuildingRules.Refusal.NONE:
		SoundBoard.cue("coins")
		refresh()
		# The building may have risen a level: show the new one.
		if _card.visible and world != null:
			_card.open(world.building_copy(shown, _game.state))
	_fill_card()


func close_card() -> void:
	shown = ""
	_card.close()


func card_visible() -> bool:
	return _card.visible


## The 3D building the card shows, or null.
func card_model() -> Node3D:
	return _card.model


func card_title() -> String:
	return _card.title.text


func card_line_text() -> String:
	return _card.line.text


func card_button() -> RoundButton:
	return _card.go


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
	_card = ValleyCard.new()
	_card.name = "BuildingCard"
	add_child(_card)
	_card.improve.pressed.connect(_improve)
	WhyNot.attach(_card.improve, func() -> String:
		return BuildingInfo.refusal_text(_game, _rules, BUILDINGS[shown]) if BUILDINGS.has(shown) else "")
	_card.go.pressed.connect(_go)
	_card.closed.connect(func() -> void: shown = "")
	_card.visibility_changed.connect(_show_buttons)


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


## Shows the card of a person: them in large in 3D and who they are.
func show_person(id: int) -> void:
	close_card()
	var look := _look_of(id)
	shown_person = id
	_person_card.title.text = person_name(_game, id)
	# The first line, who they are, goes under the name; the rest below.
	var lines := person_lines(_game, _table, id)
	_person_card.line.text = lines[0] if not lines.is_empty() else ""
	# The root is one of the medallions, the same as on their sheet.
	var rest := PackedStringArray()
	for said in lines.slice(1):
		if not said.begins_with("Raíz espiritual"):
			rest.append(said)
	_person_card.text.text = "\n".join(rest)
	_person_card.medals.visible = true
	if id == ForceLooks.PLAYER:
		_person_card.medals.show_player(_game.state.character)
	elif _game.state.member(id) != null:
		var lamp := _game.lamp_of(id)
		_person_card.medals.show_member(_game.state.member(id), Words.lamp(lamp as FamilyRules.Lamp) if lamp >= 0 else "")
	var figure: Node3D = null
	if _dresser != null and not look.is_empty():
		figure = _dresser.dress(look)
	# The player's sheet is their cultivation.
	_person_card.go.picture = "cultivation" if id == ForceLooks.PLAYER else "family"
	_person_card.open(figure, true)
	if figure != null:
		CharacterDresser.play(figure, "idle")


func close_person() -> void:
	shown_person = -1
	if _person_card != null:
		_person_card.close()


func person_card_visible() -> bool:
	return _person_card.visible


func person_text() -> String:
	return "\n".join([_person_card.title.text, _person_card.line.text, _person_card.text.text])


## The 3D person the card shows, or null.
func person_model() -> Node3D:
	return _person_card.model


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


func _build_person_card() -> void:
	_person_card = ValleyCard.new()
	_person_card.name = "PersonCard"
	_person_card.improve.visible = false
	_person_card.why.visible = false
	_person_card.go.name = "SheetButton"
	_person_card.go.caption = "Ver ficha"
	_person_card.go.picture = "family"
	add_child(_person_card)
	_person_card.go.pressed.connect(func() -> void:
		var id := shown_person
		close_person()
		member_asked.emit(id))
	_person_card.closed.connect(func() -> void: shown_person = -1)
	_person_card.visibility_changed.connect(_show_buttons)


# A card opened or closed.
func _show_buttons() -> void:
	cards_changed.emit()


## Whether a building's or a person's card is up.
## What the guide spark can point at on the card shown: "card" (the card),
## "button" (where it leads) or "medals" (a person's), or null.
func guide_part(part: String) -> Control:
	var card := _card if _card.visible else (_person_card if _person_card.visible else null)
	if card == null:
		return null
	match part:
		"card":
			return card.title
		"button":
			return card.go
		"medals":
			return card.medals
		"close":
			return card.close_button
	return null


func card_up() -> bool:
	return _card.visible or _person_card.visible



func person_sheet_button() -> RoundButton:
	return _person_card.go
