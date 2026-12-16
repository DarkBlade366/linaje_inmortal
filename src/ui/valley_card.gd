class_name ValleyCard
extends Control
## A card over the whole map, for a building or a person: the map shows
## through a dark veil, the building (or the person) floats above in 3D,
## slowly turning, and what there is to know of it is written below, with
## its buttons.
##
## Its parts are public for the map to fill: title, line (where it stands),
## medals (a person's, as on their sheet), text (what it gives, holds or
## is), improve with why (the improvement and why it cannot be done yet),
## and go (where it leads).

## How dark the veil over the map is.
const VEIL := Color(0.10, 0.06, 0.03, 0.62)

## The 3D stage's share of the card's height, from the top.
const STAGE_SHARE := 0.42
## Radians a second the building turns.
const TURN_SPEED := 0.35
## How far a person sways each way, radians, and how fast.
const SWAY := 0.45
const SWAY_SPEED := 0.5
## How high the model rises and sinks, as a share of its size, and how fast.
const BOB := 0.025
const BOB_SPEED := 1.3
## How far down the stage's camera looks, degrees.
const PITCH := 20.0
## The stage's camera's field of view, degrees (vertical).
const FOV := 30.0

signal closed

var title: Label
var line: Label
var text: Label
## What a person is, as the medallions of their sheet; hidden on a
## building's card.
var medals: PersonMedals
var improve: RoundButton
var why: Label
var go: RoundButton
var close_button: Button
var stage: SubViewport
var stage_box: SubViewportContainer

## The model shown, under the pivot that turns it.
var model: Node3D
## Whether it sways (a person) rather than turning round (a building).
var sways := false

var _pivot: Node3D
var _camera: Camera3D
var _time := 0.0
var _size := 1.0


func _init() -> void:
	name = "ValleyCard"
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build()


## Shows the card with this model floating above (it is taken: freed on
## closing), or with none. sway: a person, who faces the viewer and turns a
## little each way, rather than a building turning round.
func open(shown: Node3D, sway := false) -> void:
	_drop_model()
	sways = sway
	_time = 0.0
	stage_box.visible = shown != null
	if shown != null:
		model = shown
		_pivot.add_child(model)
		_frame()
	visible = true
	set_process(true)


func close() -> void:
	var was := visible
	visible = false
	set_process(false)
	_drop_model()
	if was:
		closed.emit()


func _drop_model() -> void:
	if model != null:
		model.queue_free()
		model = null
	_pivot.rotation = Vector3.ZERO
	_pivot.position = Vector3.ZERO


func _process(delta: float) -> void:
	_time += delta
	if sways:
		_pivot.rotation.y = sin(_time * SWAY_SPEED) * SWAY
	else:
		_pivot.rotation.y = _time * TURN_SPEED
	_pivot.position.y = sin(_time * BOB_SPEED) * BOB * _size


## The box round every mesh under node, in node's own space.
static func bounds(node: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var t := Transform3D.IDENTITY
		var n: Node = mi
		while n != node and n is Node3D:
			t = (n as Node3D).transform * t
			n = n.get_parent()
		var box := t * mi.get_aabb()
		out = box if first else out.merge(box)
		first = false
	return out


## How much of the view the model may take at most, each way.
const FILL := 0.9


## The points a model in box shows as it moves on the card: round the
## turning axis for a building (its top and bottom swept into circles), or a
## person's box swayed each way.
static func outline(box: AABB, sway: bool) -> PackedVector3Array:
	var out := PackedVector3Array()
	var c := box.get_center()
	if sway:
		for turn: float in [-SWAY, 0.0, SWAY]:
			for i in 8:
				var corner := box.get_endpoint(i)
				var flat := Vector2(corner.x - c.x, corner.z - c.z).rotated(-turn)
				out.append(Vector3(c.x + flat.x, corner.y, c.z + flat.y))
		return out
	var reach := Vector2(box.size.x, box.size.z).length() * 0.5
	for i in 24:
		var a := TAU * i / 24.0
		for y: float in [box.position.y, box.end.y]:
			out.append(Vector3(c.x + cos(a) * reach, y, c.z + sin(a) * reach))
	return out


## Where the stage's camera stands to show these points whole: looking down
## PITCH degrees at the middle of box, as near as it can be with every point
## within FILL of the view, the view being aspect times as wide as high.
static func camera_place(box: AABB, aspect: float, points: PackedVector3Array) -> Vector3:
	var p := deg_to_rad(PITCH)
	var back := Vector3(0, sin(p), cos(p))
	var aim := box.get_center()
	var tan_h := tan(deg_to_rad(FOV) * 0.5) * FILL
	var tan_w := tan(deg_to_rad(FOV) * 0.5) * aspect * FILL
	var forward := -back
	var right := Vector3.RIGHT
	var up := right.cross(forward)
	var near := 0.01
	var far := maxf(box.size.length(), 0.1) * 50.0
	for step in 40:
		var d := (near + far) * 0.5
		var at := aim + back * d
		var fits := true
		for q in points:
			var v := q - at
			var z := v.dot(forward)
			if z <= 0.0 or absf(v.dot(right)) > z * tan_w or absf(v.dot(up)) > z * tan_h:
				fits = false
				break
		if fits:
			far = d
		else:
			near = d
	return aim + back * far


# The model put with its middle on the pivot, and the camera on it.
func _frame() -> void:
	var box := bounds(model)
	if box.size == Vector3.ZERO:
		box = AABB(Vector3(-0.5, 0, -0.5), Vector3.ONE)
	if sways:
		# A person is measured with their arms held out, as they were made:
		# standing, they are about as wide as a third of their height.
		var wide := minf(box.size.x, box.size.y * 0.36)
		box = AABB(Vector3(box.get_center().x - wide * 0.5, box.position.y, box.position.z),
			Vector3(wide, box.size.y, box.size.z))
	model.position = -Vector3(box.get_center().x, box.position.y, box.get_center().z)
	var centred := AABB(Vector3(-box.size.x * 0.5, 0, -box.size.z * 0.5), box.size)
	_size = box.size.length()
	var view := stage_box.size if stage_box.size.y > 0 else Vector2(640, 500)
	var aspect := view.x / maxf(view.y, 1.0)
	var at := camera_place(centred, aspect, outline(centred, sways))
	_camera.look_at_from_position(at, centred.get_center())
	# Near and far planes close round the model: a phone's depth buffer is
	# coarse, and with the defaults far parts could cut through near ones.
	var reach := centred.size.length() * 0.5 * (1.0 + BOB) + 0.01
	var away := at.distance_to(centred.get_center())
	_camera.near = maxf(away - reach * 1.5, 0.01)
	_camera.far = away + reach * 1.5


func _build() -> void:
	var veil := ColorRect.new()
	veil.name = "Veil"
	veil.color = VEIL
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)

	stage_box = SubViewportContainer.new()
	stage_box.name = "Stage"
	stage_box.stretch = true
	stage_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_box.anchor_left = 0.0
	stage_box.anchor_right = 1.0
	stage_box.anchor_top = 0.0
	stage_box.anchor_bottom = STAGE_SHARE
	stage_box.offset_top = 70
	stage_box.resized.connect(func() -> void:
		if model != null:
			_frame())
	add_child(stage_box)
	stage = SubViewport.new()
	stage.own_world_3d = true
	stage.transparent_bg = true
	stage.msaa_3d = Viewport.MSAA_4X
	stage_box.add_child(stage)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(1, 0.97, 0.9)
	e.ambient_light_energy = 0.65
	env.environment = e
	stage.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	sun.light_energy = 1.1
	stage.add_child(sun)
	var back := DirectionalLight3D.new()
	back.rotation_degrees = Vector3(-20, 200, 0)
	back.light_energy = 0.35
	back.light_color = Color(1, 0.85, 0.6)
	stage.add_child(back)
	_camera = Camera3D.new()
	_camera.fov = FOV
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	stage.add_child(_camera)
	_pivot = Node3D.new()
	_pivot.name = "Pivot"
	stage.add_child(_pivot)

	close_button = Button.new()
	close_button.name = "CloseButton"
	close_button.text = "✕"
	close_button.tooltip_text = "Cerrar"
	close_button.add_theme_font_size_override("font_size", Style.SIZE_TITLE)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		close_button.add_theme_color_override(state, Style.CREAM)
	close_button.add_theme_color_override("font_outline_color", Style.WOOD_DARK)
	close_button.add_theme_constant_override("outline_size", 8)
	close_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	close_button.offset_left = -84
	close_button.offset_right = -16
	# Under the top bar, clear of the message and menu buttons that stay
	# above everything (they hid it there before).
	close_button.offset_top = 78
	close_button.offset_bottom = 146
	Style.make_plain(close_button)
	close_button.pressed.connect(close)
	add_child(close_button)

	var sheet := PanelContainer.new()
	sheet.name = "Sheet"
	# No panel: the words stand on the veil itself.
	sheet.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	sheet.anchor_left = 0.0
	sheet.anchor_right = 1.0
	sheet.anchor_top = STAGE_SHARE
	sheet.anchor_bottom = 1.0
	sheet.offset_left = 24
	sheet.offset_right = -24
	sheet.offset_top = 12
	sheet.offset_bottom = -24
	add_child(sheet)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	sheet.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)
	title = Label.new()
	title.name = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", Style.display())
	title.add_theme_font_size_override("font_size", Style.SIZE_TITLE)
	title.add_theme_color_override("font_color", Style.CREAM_GOLD)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	title.add_theme_constant_override("shadow_offset_y", 2)
	column.add_child(title)
	line = Label.new()
	line.name = "Line"
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_theme_font_size_override("font_size", Style.SIZE_BODY)
	line.add_theme_color_override("font_color", Style.WOOD_EDGE)
	column.add_child(line)
	var rule := HSeparator.new()
	var rule_line := StyleBoxLine.new()
	rule_line.color = Color(Style.WOOD_EDGE, 0.4)
	rule_line.thickness = 2
	rule.add_theme_stylebox_override("separator", rule_line)
	column.add_child(rule)
	medals = PersonMedals.new()
	medals.visible = false
	column.add_child(medals)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	text = Label.new()
	text.name = "Text"
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_font_size_override("font_size", Style.SIZE_LARGE)
	text.add_theme_color_override("font_color", Style.CREAM)
	text.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
	text.add_theme_constant_override("shadow_offset_y", 1)
	text.add_theme_constant_override("line_spacing", 6)
	scroll.add_child(text)
	# At the foot: why it cannot be improved yet, small, on the left; the
	# round buttons on the right.
	var foot := HBoxContainer.new()
	foot.name = "Foot"
	foot.add_theme_constant_override("separation", 8)
	foot.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(foot)
	why = Label.new()
	why.name = "Why"
	why.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	why.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	why.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	why.add_theme_color_override("font_color", Color("ffb08f"))
	foot.add_child(why)
	improve = RoundButton.new("up", "Mejorar")
	improve.name = "Improve"
	foot.add_child(improve)
	go = RoundButton.new()
	go.name = "Go"
	foot.add_child(go)
