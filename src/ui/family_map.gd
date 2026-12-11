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
## Where the people who stay put stand: on the ground, out of the hall, well
## apart from each other and off the rounds the walkers make (in the middle
## of the yard or outside it).
const SPOTS: Array[Vector3] = [Vector3(-5.0, 0, 6.2), Vector3(5.0, 0, 6.0), Vector3(-2.4, 0, 9.6),
	Vector3(2.6, 0, 9.4), Vector3(-2.8, 0, 5.6), Vector3(0.2, 0, 10.4), Vector3(-2.5, 0, 14.4),
	Vector3(7.5, 0, 3.0), Vector3(-7.5, 0, 3.5), Vector3(3.2, 0, 5.8), Vector3(2.6, 0, 14.6)]
## The walkers go round the yard in front of the hall, on rings far enough
## apart that two neighbours never brush, every other ring the other way.
const YARD_CENTER := Vector3(0, 0, 10.0)
const RINGS: Array[float] = [3.6, 5.0, 6.4]
## How a ring stretches: wide across, short in depth.
const RING_X := 1.4
const RING_Z := 0.6
const WALK_SPEED := 1.2
## Each person takes a circle of this radius on the ground: nobody ever
## gets inside another's, nor inside the hall.
const BODY_RADIUS := 0.35
## How far ahead a walker starts to give way to someone.
const NOTICE := 1.6
## The map moves in steps of this length, so it always does the same.
const STEP := 1.0 / 30.0
## How far a walker may drift from its round and still have it move on.
const KEEP_UP := 1.6
## How far ahead on its round a walker aims.
const LOOK_AHEAD := 1.4
## How quickly a walker's step follows where it wants to go (per second).
const EASE := 4.0
## How fast a walker turns to face where it goes (per second).
const TURN := 8.0
const TOUCH_RADIUS := 60.0
const PLAYER_ID := -1

var people: Array[Dictionary] = []
var camera: Camera3D
var card: Control
var _game: Game
var _table: RealmTable
var _view: SubViewport
var _world: Node3D
var _time := 0.0
var _left := 0.0
## The ground the hall stands on (its base and its steps), seen from above.
var footprints: Array[Rect2] = []


func _init(game: Game, table: RealmTable) -> void:
	_game = game
	_table = table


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
	var everyone: Array[Dictionary] = [{"id": PLAYER_ID, "name": _game.state.player_full_name(), "member": null}]
	for member in _game.state.family:
		everyone.append({"id": member.id, "name": member.character.name, "member": member})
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
		who["radius"] = RINGS[i % RINGS.size()]
		who["way"] = 1.0 if (i % RINGS.size()) % 2 == 0 else -1.0
		who["velocity"] = Vector3.ZERO
		if activity == "walk":
			figure.play("Walk", who["phase"])
			who["angle"] = float(who["phase"])
			who["yaw"] = 0.0
			figure.position = _path(who, who["angle"])
			who["last"] = figure.position
			who["stride"] = Vector3.ZERO
		else:
			figure.play(activity, who["phase"])
			figure.position = SPOTS[still % SPOTS.size()]
			still += 1
			figure.rotation_degrees.y = float(i * 67 % 360)
		people.append(who)
	_keep_apart()


func _process(delta: float) -> void:
	_left += delta
	while _left >= STEP:
		_left -= STEP
		step(STEP)


## Where a walker's round goes at a given angle.
func _path(who: Dictionary, angle: float) -> Vector3:
	var r: float = who["radius"]
	return YARD_CENTER + Vector3(cos(angle) * r * RING_X, 0, sin(angle) * r * RING_Z)


## How far along its ring a walker is, the way it walks.
func ring_angle(who: Dictionary) -> float:
	return float(who["angle"]) * float(who["way"])


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


## Moves everyone one step: walkers follow their round, give way to whoever
## is in front (stepping aside and slowing down), and nobody ever ends up
## inside someone else or inside the hall.
func step(dt: float) -> void:
	_time += dt
	for who in people:
		if who["activity"] == "walk":
			# People do not change course in an instant: the wish to go
			# somewhere turns into a step bit by bit.
			who["stride"] = (who["stride"] as Vector3).lerp(_steer(who), clampf(EASE * dt, 0.0, 1.0))
	for who in people:
		if who["activity"] == "walk":
			var figure: Node3D = who["figure"]
			figure.position += who["stride"] * dt
	_keep_apart()
	for who in people:
		if who["activity"] == "walk":
			# What counts is how it really moved, giving way included.
			var figure: Node3D = who["figure"]
			who["velocity"] = _flat(figure.position - who["last"]) / dt
			who["last"] = figure.position
			_face(who, dt)


func _steer(who: Dictionary) -> Vector3:
	var figure: Node3D = who["figure"]
	var pos := _flat(figure.position)
	var r: float = who["radius"]
	var way: float = who["way"]
	# The round only moves on while the walker keeps up with it, and the
	# walker heads for a point a little further on, so it gets past whoever
	# it stepped aside for instead of circling round them.
	if pos.distance_to(_path(who, who["angle"])) < KEEP_UP:
		who["angle"] = float(who["angle"]) + way * WALK_SPEED * STEP / (r * RING_X)
	var aim := _path(who, float(who["angle"]) + way * LOOK_AHEAD / (r * RING_X))
	var want := (aim - pos).normalized() * WALK_SPEED if pos.distance_to(aim) > 0.01 else Vector3.ZERO
	var push := Vector3.ZERO
	var pace := 1.0
	var reach := 2.0 * BODY_RADIUS + NOTICE
	for other in people:
		if other == who:
			continue
		var to := _flat((other["figure"] as Node3D).position) - pos
		var d := to.length()
		if d >= reach or d < 0.0001:
			continue
		var weight := (reach - d) / reach
		var away := -to / d
		# Step to the side away from them, as people do, not just back; when
		# they are dead ahead, both keep to their right.
		var side := Vector3(-want.z, 0, want.x).normalized() if want.length() > 0.01 else away
		if side.dot(to) > 0.05:
			side = -side
		push += (away * 0.5 + side) * weight * WALK_SPEED
		if want.dot(to) > 0.0:
			pace = minf(pace, clampf((d - 2.0 * BODY_RADIUS) / NOTICE, 0.2, 1.0))
	for rect in footprints:
		var near := _nearest_in(rect, pos)
		var to_wall := pos - near
		var d := to_wall.length()
		if d < reach and d > 0.0001:
			push += to_wall / d * (reach - d) / reach * WALK_SPEED
	var v := want * pace + push
	return v.limit_length(WALK_SPEED)


## Pushes apart anyone who overlaps someone else or the hall: walkers move,
## those standing still stay put.
func _keep_apart() -> void:
	for _pass in 4:
		for i in people.size():
			for j in range(i + 1, people.size()):
				var a: Dictionary = people[i]
				var b: Dictionary = people[j]
				var fa: Node3D = a["figure"]
				var fb: Node3D = b["figure"]
				var to := _flat(fb.position - fa.position)
				var d := to.length()
				var need := 2.0 * BODY_RADIUS + 0.001
				if d >= need:
					continue
				var dir := to / d if d > 0.0001 else Vector3(1, 0, 0)
				var a_moves: bool = a["activity"] == "walk"
				var b_moves: bool = b["activity"] == "walk"
				if not a_moves and not b_moves:
					continue
				var gap := need - d
				if a_moves and b_moves:
					fa.position -= dir * gap / 2.0
					fb.position += dir * gap / 2.0
				elif a_moves:
					fa.position -= dir * gap
				else:
					fb.position += dir * gap
		for who in people:
			if who["activity"] != "walk":
				continue
			var figure: Node3D = who["figure"]
			for rect in footprints:
				figure.position = _out_of(rect.grow(BODY_RADIUS), figure.position)


static func _nearest_in(rect: Rect2, p: Vector3) -> Vector3:
	return Vector3(clampf(p.x, rect.position.x, rect.end.x), 0, clampf(p.z, rect.position.y, rect.end.y))


## A point moved out of a rectangle by the shortest way, or as it was.
static func _out_of(rect: Rect2, p: Vector3) -> Vector3:
	if not rect.has_point(Vector2(p.x, p.z)):
		return p
	var left := p.x - rect.position.x
	var right := rect.end.x - p.x
	var top := p.z - rect.position.y
	var bottom := rect.end.y - p.z
	var least := minf(minf(left, right), minf(top, bottom))
	if least == left:
		return Vector3(rect.position.x - 0.001, p.y, p.z)
	if least == right:
		return Vector3(rect.end.x + 0.001, p.y, p.z)
	if least == top:
		return Vector3(p.x, p.y, rect.position.y - 0.001)
	return Vector3(p.x, p.y, rect.end.y + 0.001)


## Turns a walker smoothly toward where it goes, and slows its steps when
## it slows down, so the feet do not slide.
func _face(who: Dictionary, dt: float) -> void:
	var v: Vector3 = who["velocity"]
	var figure: CharacterFigure = who["figure"]
	var speed := v.length()
	figure.animation_player.speed_scale = clampf(speed / WALK_SPEED, 0.3, 1.0)
	if speed < 0.05:
		return
	var target := atan2(v.x, v.z)
	who["yaw"] = lerp_angle(float(who["yaw"]), target, clampf(TURN * dt, 0.0, 1.0))
	figure.rotation = Vector3(0, float(who["yaw"]), 0)


## Which way a walker faces, on the ground.
static func facing(figure: Node3D) -> Vector3:
	return Vector3(sin(figure.rotation.y), 0, cos(figure.rotation.y))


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
	portrait.offset_top = 210
	var name_label := Label.new()
	name_label.name = "Name"
	name_label.text = who["name"]
	name_label.add_theme_font_size_override("font_size", Style.SIZE_LARGE)
	name_label.add_theme_color_override("font_color", Style.GOLD)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	name_label.offset_top = 30
	card.add_child(name_label)
	var facts := Label.new()
	facts.name = "Facts"
	facts.text = "\n".join(card_lines(who))
	facts.add_theme_color_override("font_color", Style.INK)
	facts.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	facts.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	facts.offset_top = 80
	card.add_child(facts)
	var back := Style.word_button("Volver al mapa", Style.SIZE_LARGE, Style.GOLD, true)
	back.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	back.position.y -= 80
	back.pressed.connect(close_card)
	card.add_child(back)


## What the card says of a person, line by line: who they are in the
## family, where they stand on the path, their root and what they do now.
func card_lines(who: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	var member: FamilyMember = who["member"]
	if member == null:
		lines.append("Cabeza de familia")
		var character := _game.state.character
		var realm := _table.realm(character.realm_order)
		var stage := realm.stage(character.stage) if realm != null else null
		if stage != null:
			lines.append("%s · Etapa %d: %s" % [realm.name, stage.number, stage.name])
		lines.append("Raíz espiritual: %s" % Words.talent(character.talent))
		return lines
	lines.append("%s · %s" % [Words.role(member), Words.years(member.age)])
	lines.append(Words.stage_line(member, _table))
	lines.append("Raíz espiritual: %s" % (Words.talent(member.character.talent) if member.talent_known else "sin revelar"))
	lines.append("Ahora: %s" % Words.task_doing(member.task).to_lower())
	return lines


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
	# Nobody walks into the hall: its base and its steps are kept clear.
	for m in house.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.name == "base" or mi.name.to_lower().begins_with("step"):
			var box := mi.global_transform * mi.get_aabb()
			footprints.append(Rect2(box.position.x, box.position.z, box.size.x, box.size.z))


func _toon_all(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if src and not src.emission_enabled:
				mi.set_surface_override_material(s, CharacterFigure.toon(src.albedo_color))
	for child in node.get_children():
		_toon_all(child)
