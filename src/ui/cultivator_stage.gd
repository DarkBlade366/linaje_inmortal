class_name CultivatorStage
extends Control
## The player seated in meditation, in 3D, in the middle of the cultivation
## screen, with motes of qi drifting into them. A drag turns the figure all the
## way round and it stays where it is left; a double touch faces it again.
## Whatever lies on top (the circuit) lets the drags it does not use fall
## through to here.

## How far a pixel dragged turns the figure, and how long facing it takes.
const TURN_PER_PIXEL := 0.012
const FACE_SECONDS := 0.45
const FOV := 30.0
## Where the camera looks from and at: a seated figure, a little from above.
const EYE := Vector3(0, 1.3, 3.7)
const AT := Vector3(0, 0.42, 0)
## The motes of qi: how many, and the shell they start from round the chest.
const MOTES := 42
const MOTE_SHELL := 1.05
const MOTE_CENTRE := Vector3(0, 0.55, 0)

var stage: SubViewport
var stage_box: SubViewportContainer
var figure: Node3D
## How warm the qi runs, 0 to 1: the motes flow faster and brighter with it.
var warmth := 0.0:
	set(value):
		warmth = clampf(value, 0.0, 1.0)
		if _motes != null:
			_motes.speed_scale = 0.7 + 1.3 * warmth
var turn := 0.0

var _pivot: Node3D
var _camera: Camera3D
var _motes: CPUParticles3D
var _turn_tween: Tween


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	stage_box = SubViewportContainer.new()
	stage_box.name = "Stage"
	stage_box.stretch = true
	stage_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
	e.ambient_light_color = Color(1, 0.96, 0.88)
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	stage.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 25, 0)
	sun.light_energy = 0.95
	stage.add_child(sun)
	# A warm light from behind, as if the qi glowed round them.
	var glow := DirectionalLight3D.new()
	glow.rotation_degrees = Vector3(-20, 200, 0)
	glow.light_energy = 0.35
	glow.light_color = Color(1, 0.85, 0.6)
	stage.add_child(glow)
	_camera = Camera3D.new()
	_camera.fov = FOV
	stage.add_child(_camera)
	_camera.look_at_from_position(EYE, AT)
	_pivot = Node3D.new()
	stage.add_child(_pivot)
	_motes = _make_motes()
	stage.add_child(_motes)


## Seats this figure in the middle, in place of the one there was (null leaves
## the stage empty but for the qi).
func show_figure(new_figure: Node3D) -> void:
	if figure != null:
		figure.queue_free()
	figure = new_figure
	if figure != null:
		_pivot.add_child(figure)
		CharacterDresser.play(figure, "meditate")


func face_front() -> void:
	if _turn_tween != null:
		_turn_tween.kill()
	var target := roundf(turn / TAU) * TAU
	_turn_tween = create_tween()
	_turn_tween.tween_method(func(t: float) -> void: turn = t, turn, target, FACE_SECONDS) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func turn_by(pixels: float) -> void:
	if _turn_tween != null:
		_turn_tween.kill()
	turn += pixels * TURN_PER_PIXEL


func motes() -> CPUParticles3D:
	return _motes


func _process(_delta: float) -> void:
	_pivot.rotation.y = turn


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).double_click:
		face_front()
	elif event is InputEventScreenTouch and (event as InputEventScreenTouch).double_tap:
		face_front()
	elif event is InputEventMouseMotion and (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT:
		turn_by((event as InputEventMouseMotion).relative.x)
	elif event is InputEventScreenDrag:
		turn_by((event as InputEventScreenDrag).relative.x)


# Little golden lights that start on a shell round the chest and are drawn in.
func _make_motes() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Qi"
	p.amount = MOTES
	p.lifetime = 2.4
	p.preprocess = 2.4
	p.position = MOTE_CENTRE
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
	p.emission_sphere_radius = MOTE_SHELL
	p.direction = Vector3.ZERO
	p.spread = 0.0
	p.initial_velocity_min = 0.0
	p.initial_velocity_max = 0.0
	p.gravity = Vector3.ZERO
	p.radial_accel_min = -0.9
	p.radial_accel_max = -0.6
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var fade := Curve.new()
	fade.add_point(Vector2(0.0, 0.0))
	fade.add_point(Vector2(0.25, 1.0))
	fade.add_point(Vector2(0.85, 0.8))
	fade.add_point(Vector2(1.0, 0.0))
	p.scale_amount_curve = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(0.035, 0.035)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = Color(1.0, 0.82, 0.4)
	mat.albedo_texture = _dot()
	quad.material = mat
	p.mesh = quad
	return p


# A soft round dot for the motes.
static func _dot() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 32
	t.height = 32
	return t
