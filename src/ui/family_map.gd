class_name FamilyMap
extends Control
## Provisional: the family's home seen from above in 3D, with the player and
## every relative going about their day. Everyone is drawn with the young
## man's pieces until the other bodies are painted. Touching someone opens
## their portrait, drawn from the same look as their figure.

signal closed

## What people do, in turn: some walk around the hall, the rest stay busy.
const ACTIVITIES: Array[String] = ["walk", "Idle_Talking", "Sword_Regular_Combo", "walk",
	"Farm_Watering", "Idle_FoldArms", "Idle", "walk", "Idle_Talking"]
const SPOTS: Array[Vector3] = [Vector3(-5.0, 0, 6.2), Vector3(4.6, 0, 6.8), Vector3(5.8, 0, 11.0),
	Vector3(-4.0, 0, 7.4), Vector3(-1.2, 0.8, 4.6), Vector3(-5.5, 0, 11.5), Vector3(1.5, 0, 12.5),
	Vector3(7.5, 0, 3.0), Vector3(-7.5, 0, 3.5), Vector3(3.0, 0, 4.2), Vector3(-2.5, 0, 13.5)]
## The walkers go round the yard in front of the hall.
const YARD_CENTER := Vector3(0, 0, 9.0)
const WALK_SPEED := 1.2
const TOUCH_RADIUS := 60.0
const PLAYER_ID := -1

var people: Array[Dictionary] = []
var camera: Camera3D
var card: Control
var _game: Game
var _view: SubViewport
var _world: Node3D
var _time := 0.0


func _init(game: Game) -> void:
	_game = game


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := SubViewportContainer.new()
	box.stretch = true
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_view = SubViewport.new()
	_view.msaa_3d = Viewport.MSAA_4X
	box.add_child(_view)
	_world = Node3D.new()
	_view.add_child(_world)
	_scenery()
	_people()
	camera = Camera3D.new()
	camera.fov = 50.0
	_world.add_child(camera)
	camera.look_at_from_position(Vector3(3, 26, 30), Vector3(0, 0, 5.5))
	var close := Style.word_button("Cerrar mapa ›", Style.SIZE_LARGE, Style.GOLD, true)
	close.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	close.position -= Vector2(40, 40)
	close.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	close.grow_vertical = Control.GROW_DIRECTION_BEGIN
	close.pressed.connect(func() -> void: closed.emit())
	add_child(close)
	var hint := Label.new()
	hint.text = "Mapa provisional · toca a alguien para ver su retrato"
	hint.add_theme_color_override("font_color", Style.INK)
	hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	hint.add_theme_constant_override("outline_size", 6)
	hint.position = Vector2(24, 20)
	add_child(hint)


## Everyone shown, the player first: id, name and look.
func _people() -> void:
	var everyone: Array[Dictionary] = [{"id": PLAYER_ID, "name": _game.state.player_full_name()}]
	for member in _game.state.family:
		everyone.append({"id": member.id, "name": member.character.name})
	var still := 0
	for i in everyone.size():
		var who := everyone[i]
		var look := CharacterLook.draw("young_man", hash([_game.state.family_name, who["id"]]))
		var figure := CharacterFigure.new(look)
		_world.add_child(figure)
		var activity: String = ACTIVITIES[i % ACTIVITIES.size()]
		who["look"] = look
		who["figure"] = figure
		who["activity"] = activity
		who["phase"] = float(i) * 1.7
		who["radius"] = 4.0 + float(i % 3) * 1.2
		if activity == "walk":
			figure.play("Walk", who["phase"])
		else:
			figure.play(activity, who["phase"])
			figure.position = SPOTS[still % SPOTS.size()]
			still += 1
			figure.rotation_degrees.y = float(i * 67 % 360)
		people.append(who)
	_move(0.0)


func _process(delta: float) -> void:
	_time += delta
	_move(_time)


func _move(t: float) -> void:
	for who in people:
		if who["activity"] != "walk":
			continue
		var r: float = who["radius"]
		var a: float = (t * WALK_SPEED / r) + float(who["phase"])
		var pos := YARD_CENTER + Vector3(cos(a) * r * 1.4, 0, sin(a) * r * 0.6)
		var ahead := YARD_CENTER + Vector3(cos(a + 0.05) * r * 1.4, 0, sin(a + 0.05) * r * 0.6)
		var figure: Node3D = who["figure"]
		figure.position = pos
		figure.basis = Basis.looking_at(ahead - pos, Vector3.UP, true)


## The person under a point of the screen, or an empty dictionary.
func person_at(point: Vector2) -> Dictionary:
	var best := {}
	var best_d := TOUCH_RADIUS
	for who in people:
		var figure: Node3D = who["figure"]
		var screen := camera.unproject_position(figure.global_position + Vector3(0, 0.9, 0))
		var d := screen.distance_to(point * _scale())
		if d < best_d:
			best_d = d
			best = who
	return best


func _scale() -> float:
	return float(_view.size.x) / maxf(1.0, size.x)


func _gui_input(event: InputEvent) -> void:
	var press := event as InputEventMouseButton
	if press == null or not press.pressed or press.button_index != MOUSE_BUTTON_LEFT:
		return
	var who := person_at(press.position)
	if not who.is_empty():
		open_card(who)
		accept_event()


## The portrait of one person over the map.
func open_card(who: Dictionary) -> void:
	if card != null:
		card.queue_free()
	card = Panel.new()
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := StyleBoxFlat.new()
	shade.bg_color = Color(0.03, 0.04, 0.06, 0.97)
	card.add_theme_stylebox_override("panel", shade)
	add_child(card)
	var portrait := CharacterPortrait.new(who["look"])
	portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	portrait.offset_top = 90
	portrait.offset_bottom = -120
	card.add_child(portrait)
	var name_label := Label.new()
	name_label.text = who["name"]
	name_label.add_theme_font_size_override("font_size", Style.SIZE_LARGE)
	name_label.add_theme_color_override("font_color", Style.GOLD)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	name_label.offset_top = 30
	card.add_child(name_label)
	var back := Style.word_button("Volver al mapa", Style.SIZE_LARGE, Style.GOLD, true)
	back.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	back.position.y -= 80
	back.pressed.connect(close_card)
	card.add_child(back)


func close_card() -> void:
	if card != null:
		card.queue_free()
		card = null


func _scenery() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.72, 0.78, 0.80)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.58, 0.65)
	env.ambient_light_energy = 0.8
	env.fog_enabled = true
	env.fog_light_color = Color(0.75, 0.80, 0.82)
	env.fog_density = 0.006
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.92, 0.80)
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.shadow_enabled = true
	_world.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(90, 90)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.42, 0.52, 0.34)
	ground.material_override = gm
	_world.add_child(ground)
	var house := (load("res://assets/map/house.glb") as PackedScene).instantiate()
	_world.add_child(house)
	_toon_all(house)


func _toon_all(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if src and not src.emission_enabled:
				mi.set_surface_override_material(s, CharacterFigure.toon(src.albedo_color))
	for child in node.get_children():
		_toon_all(child)
