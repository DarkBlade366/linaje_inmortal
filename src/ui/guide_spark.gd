class_name GuideSpark
extends Control
## The guide spark: the faint spark that leapt from the old lamp into the
## player's, and speaks. A small living flame in 3D, pale at the heart, orange
## and red at its rim (it must read over a bright sky), with a soft halo, shedding motes behind it as it flies; it floats over
## whatever is on screen, the story's pictures or the map, and never takes a
## touch. It has no face and no name: it speaks in short lines, in italics,
## under it or above it, and burns brighter while it does. A line waits for
## the spark to land before it shows, and keeps its side while it is said:
## it never jumps from one side of the spark to the other.

signal arrived
signal hushed

## How far from the camera the spark floats, in metres.
const DEPTH := 4.0
## The spark's flame, its halo and its motes, in metres at that depth.
const FLAME_SIZE := 0.46
const HALO_SIZE := 0.75
const MOTE_SIZE := 0.05
## How bright it burns at rest and while it speaks.
const REST := 1.0
const SPEAKING := 1.6
## How much it bobs, in pixels, and how fast.
const BOB := 7.0
const BOB_SPEED := 1.6
## How long a line stays: a base and more for each letter.
const LINE_BASE := 1.6
const LINE_PER_LETTER := 0.055
## The line's box: how wide at most and how far from the spark.
const LINE_WIDTH := 420.0
const LINE_GAP := 46.0
const EDGE := 16.0
const LINE_FONT_SIZE := 26
const GLASS := Color(0.05, 0.05, 0.07, 0.88)
const SHADER := preload("res://src/ui/guide_spark.gdshader")

var stage: SubViewport
var camera: Camera3D
## The spark itself, its flame, halo and the motes it sheds.
var spark: Node3D
var flame: MeshInstance3D
var halo: MeshInstance3D
var motes: CPUParticles3D
## The line it is saying, in its box.
var line_box: PanelContainer
var line_label: Label
## Where the spark is on screen, without its bob.
var point: Vector2 = Vector2.ZERO
## What the line must not cover (what the spark speaks of), or empty.
var keep_clear := Rect2()
var speaking: bool = false
var flying: bool = false
var brightness: float = REST

var _clock: float = 0.0
# The flame has been put in its little world at least once (before that its
# place cannot be read back).
var _put := false
var _line_left: float = 0.0
var _from: Vector2
var _to: Vector2
var _flight: float = 0.0
var _flight_seconds: float = 1.0
# The side the line keeps, chosen when it first shows (under, or above).
var _below := true
var _side_chosen := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()


## Puts the spark at a point on screen at once.
func place_at(where: Vector2) -> void:
	flying = false
	point = where
	_put_spark()


## Flies the spark to a point on screen, rising in a soft arc.
func fly_to(where: Vector2, seconds: float = 1.0) -> void:
	_from = point
	_to = where
	_flight = 0.0
	_flight_seconds = maxf(seconds, 0.01)
	flying = true
	# A line said meanwhile waits for it to land, and chooses its side there.
	_side_chosen = false
	line_box.modulate.a = 0.0


## Says a line beside the spark. It stays a while, longer the longer it is;
## seconds, if given, is how long.
func say(text: String, seconds: float = -1.0) -> void:
	line_label.text = text
	line_box.visible = true
	line_box.modulate.a = 0.0
	speaking = true
	_fit_line()
	_line_left = seconds if seconds > 0.0 else line_seconds(text)
	# INF: the line stays until hush() (a touch moves it on). Its side is
	# chosen on the next frame, once its words have taken their size.
	_side_chosen = false


## How long a line stays on its own: longer the longer it is.
static func line_seconds(text: String) -> float:
	return LINE_BASE + LINE_PER_LETTER * text.length()


## Ends the line at once.
func hush() -> void:
	if not speaking:
		return
	speaking = false
	line_box.visible = false
	hushed.emit()


## Where the spark's flame is drawn on screen now, bob and all.
func drawn_point() -> Vector2:
	if not _can_project() or not _put:
		return point
	return camera.unproject_position(spark.position)


func _process(delta: float) -> void:
	_clock += delta
	if flying:
		_flight = minf(_flight + delta / _flight_seconds, 1.0)
		var s := _flight * _flight * (3.0 - 2.0 * _flight)
		var lift := sin(s * PI) * minf(_from.distance_to(_to) * 0.25, 120.0)
		point = _from.lerp(_to, s) + Vector2(0, -lift)
		if _flight >= 1.0:
			flying = false
			point = _to
			arrived.emit()
	var wanted := SPEAKING + sin(_clock * 7.0) * 0.18 if speaking else REST
	brightness = lerpf(brightness, wanted, minf(delta * 6.0, 1.0))
	_shine(brightness)
	_put_spark()
	if speaking:
		_place_line()
		# The line shows, and its time runs, once the spark has landed.
		if flying:
			return
		_line_left -= delta
		line_box.modulate.a = minf(line_box.modulate.a + delta * 4.0, 1.0)
		if _line_left <= 0.0:
			hush()


func _put_spark() -> void:
	if not _can_project():
		return
	var bob := Vector2(sin(_clock * BOB_SPEED * 0.6) * BOB * 0.5,
			sin(_clock * BOB_SPEED) * BOB)
	spark.position = camera.project_position(point + bob, DEPTH)
	_put = true


func _shine(amount: float) -> void:
	for mesh: MeshInstance3D in [flame, halo]:
		(mesh.material_override as ShaderMaterial).set_shader_parameter("brightness", amount)
	var scale_by := 0.92 + amount * 0.08
	flame.scale = Vector3.ONE * scale_by
	halo.scale = Vector3.ONE * (0.8 + amount * 0.2)


# The spark's own little world can be drawn: a camera in it and some room.
func _can_project() -> bool:
	return camera != null and camera.is_inside_tree() and stage.size.x > 0 and stage.size.y > 0


# Keeps the line on its side of the spark (its steady point, not the bob,
# so the words stand still), choosing that side when the line first shows.
func _place_line() -> void:
	var at := point
	line_box.reset_size()
	var box := line_box.get_combined_minimum_size()
	if flying:
		line_box.modulate.a = 0.0
		return
	if not _side_chosen:
		_below = line_place_clear(at, box, _room(), keep_clear).y >= at.y
		_side_chosen = true
	line_box.position = line_on_side(at, box, _room(), _below)


## Where a line of the given size goes for a spark at a point, in a room:
## centred under it, or above it when there is no room under it. Never
## beside it, so it reads the same wherever the spark goes.
static func line_place(at: Vector2, box: Vector2, room: Vector2) -> Vector2:
	return line_on_side(at, box, room, at.y + LINE_GAP + box.y <= room.y - EDGE)


## As [method line_place], but the line also stays off [param clear] (what
## the spark speaks of): under the spark, or above it when under would cover
## it or leave the screen.
static func line_place_clear(at: Vector2, box: Vector2, room: Vector2, clear: Rect2) -> Vector2:
	if not clear.has_area():
		return line_place(at, box, room)
	var screen := Rect2(Vector2(EDGE, EDGE), room - Vector2(EDGE, EDGE) * 2.0)
	for below: bool in [true, false]:
		var spot := Rect2(line_on_side(at, box, room, below), box)
		if screen.encloses(spot) and not spot.intersects(clear):
			return spot.position
	return line_place(at, box, room)


## The line centred on the spark, under it or above it, inside the screen.
static func line_on_side(at: Vector2, box: Vector2, room: Vector2, below: bool) -> Vector2:
	var x := clampf(at.x - box.x * 0.5, EDGE, maxf(room.x - EDGE - box.x, EDGE))
	var y := at.y + LINE_GAP if below else at.y - LINE_GAP - box.y
	return Vector2(x, clampf(y, EDGE, maxf(room.y - EDGE - box.y, EDGE)))


func _room() -> Vector2:
	return size if size != Vector2.ZERO else get_viewport_rect().size


func _build() -> void:
	var box := SubViewportContainer.new()
	box.name = "Stage"
	box.stretch = true
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# The 3D is drawn as light: added over what lies under it, never a patch.
	var light := CanvasItemMaterial.new()
	light.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	box.material = light
	add_child(box)
	stage = SubViewport.new()
	stage.own_world_3d = true
	stage.transparent_bg = true
	stage.msaa_3d = Viewport.MSAA_4X
	box.add_child(stage)
	camera = Camera3D.new()
	camera.fov = 40.0
	stage.add_child(camera)

	spark = Node3D.new()
	spark.name = "Spark"
	stage.add_child(spark)
	halo = _quad(HALO_SIZE, 1)
	halo.name = "Halo"
	spark.add_child(halo)
	flame = _quad(FLAME_SIZE, 0)
	(flame.mesh as QuadMesh).size = Vector2(FLAME_SIZE * 0.5, FLAME_SIZE)
	flame.name = "Flame"
	flame.position = Vector3(0, FLAME_SIZE * 0.2, 0.01)
	spark.add_child(flame)
	motes = CPUParticles3D.new()
	motes.name = "Motes"
	motes.amount = 36
	motes.lifetime = 0.9
	motes.local_coords = false
	var mote_mesh := QuadMesh.new()
	mote_mesh.size = Vector2.ONE * MOTE_SIZE
	motes.mesh = mote_mesh
	motes.material_override = _material(2)
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	motes.emission_sphere_radius = 0.05
	motes.direction = Vector3.UP
	motes.spread = 60.0
	motes.gravity = Vector3(0, 0.25, 0)
	motes.initial_velocity_min = 0.05
	motes.initial_velocity_max = 0.22
	motes.damping_min = 0.2
	motes.damping_max = 0.6
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 1))
	shrink.add_point(Vector2(1, 0.1))
	motes.scale_amount_curve = shrink
	motes.scale_amount_min = 0.6
	motes.scale_amount_max = 1.3
	var fade := Gradient.new()
	fade.set_color(0, Color(1.0, 0.78, 0.5, 1.0))
	fade.set_color(1, Color(0.95, 0.25, 0.08, 0.0))
	motes.color_ramp = fade
	spark.add_child(motes)

	line_box = PanelContainer.new()
	line_box.name = "Line"
	line_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line_box.visible = false
	var glass := StyleBoxFlat.new()
	glass.bg_color = GLASS
	glass.set_corner_radius_all(14)
	glass.content_margin_left = 18
	glass.content_margin_right = 18
	glass.content_margin_top = 10
	glass.content_margin_bottom = 12
	line_box.add_theme_stylebox_override("panel", glass)
	add_child(line_box)
	line_label = Label.new()
	line_label.add_theme_font_override("font", Style.italic())
	line_label.add_theme_font_size_override("font_size", LINE_FONT_SIZE)
	line_label.add_theme_color_override("font_color", Style.CREAM_GOLD)
	line_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line_label.custom_minimum_size.x = 0
	line_box.add_child(line_label)
	line_label.resized.connect(_fit_line)


## A long line wraps at the box's width; a short one keeps to its own.
func _fit_line() -> void:
	var font := line_label.get_theme_font("font")
	var wide := font.get_string_size(line_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			LINE_FONT_SIZE).x
	var wanted := minf(wide + 2.0, LINE_WIDTH)
	if absf(line_label.custom_minimum_size.x - wanted) > 0.5:
		line_label.custom_minimum_size.x = wanted


func _quad(side: float, look: int) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * side
	mesh.mesh = quad
	mesh.material_override = _material(look)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mesh


func _material(look: int) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("look", look)
	material.set_shader_parameter("seed", randf())
	return material
