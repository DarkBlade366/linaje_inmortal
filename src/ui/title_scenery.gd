class_name TitleScenery
extends Control
## The picture behind the title: a sect among the clouds, painted, brought to
## life by code. The waterfall runs, mist drifts, lanterns flicker, the light
## of the door breathes, those who meditate glow and give off qi, cultivators
## fly on their swords, cranes cross the sky and two more duel on the terrace.
## Every motion is a function of `seconds`, so tests can ask where anything is
## at any moment.
##
## Positions are in pixels of the painting (PICTURE_SIZE); `_world` scales the
## painting to cover the screen. The figures were cut out of the painting by
## tools/art/cut_title.py.

const PICTURE_SIZE := Vector2(756, 1344)
const FOLDER := "res://assets/title/"
const FIGURES: Array[String] = [
	"flyer_big", "flyer_high", "flyer_low", "crane_a", "crane_b", "crane_c",
	"fighter_left", "fighter_right",
]

const LANTERNS: Array[Vector2] = [
	Vector2(255, 592), Vector2(333, 596), Vector2(493, 592),
	Vector2(229, 657), Vector2(326, 671), Vector2(520, 657),
]
const DOOR := Vector2(410, 702)
## Those who meditate on the island: where their glow sits.
const MEDITATORS: Array[Vector2] = [
	Vector2(250, 774), Vector2(389, 758), Vector2(500, 750), Vector2(396, 826),
]
const WATERFALL: Array[Vector2] = [
	Vector2(272, 845), Vector2(330, 835), Vector2(316, 900), Vector2(315, 1000),
	Vector2(320, 1100), Vector2(324, 1175), Vector2(255, 1175), Vector2(260, 1080),
	Vector2(264, 980), Vector2(268, 900),
]

## figure, height, seconds to cross, offset of the start (0-1), direction it
## flies (1 right, -1 left), direction the painting faces, colour of the trail
const FLYERS := [
	["flyer_big", 450.0, 13.0, 0.15, 1, 1, Color(0.75, 0.95, 1.0)],
	["flyer_high", 385.0, 17.0, 0.6, -1, -1, Color(0.55, 0.85, 1.0)],
	["flyer_low", 545.0, 11.0, 0.85, 1, 1, Color(1.0, 0.85, 0.5)],
]
## Flyers start and end this far outside the painting, so they never pop in.
const FLYER_MARGIN := 90.0
const FLYER_SWAY := 14.0
const TRAIL_POINTS := 14
const TRAIL_STEP := 0.035

## figure, height, seconds to cross, offset, direction it flies
const CRANES := [
	["crane_a", 345.0, 34.0, 0.1, 1],
	["crane_b", 380.0, 29.0, 0.45, 1],
	["crane_c", 425.0, 40.0, 0.7, -1],
	["crane_a", 470.0, 37.0, 0.3, -1],
	["crane_c", 330.0, 45.0, 0.9, 1],
]
const CRANE_MARGIN := 60.0

## Where the duel happens: the feet of the one on the left and on the right.
const DUEL_LEFT := Vector2(512, 843)
const DUEL_RIGHT := Vector2(584, 836)
## One exchange: guard, the left one attacks, guard, the right one attacks,
## and both leap over each other to change sides. Two exchanges bring them
## back where they started.
const DUEL_CYCLE := 6.0
const LUNGE := 34.0
const RECOIL := 8.0
const LEAP_HEIGHT := 26.0
## when the attack starts, and which side attacks (0 left, 1 right)
const ATTACKS := [[1.2, 0], [3.2, 1]]
const ATTACK_SECONDS := 0.4
const RECOVER_SECONDS := 0.6
const SPARK_SECONDS := 0.35
const LEAP_START := 4.6
const LEAP_SECONDS := 1.0

const STARS := 34
const STAR_SKY_BOTTOM := 330.0

const WATER := "
shader_type canvas_item;
render_mode blend_add;
varying vec2 spot;
void vertex() { spot = VERTEX; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
void fragment() {
	// Streaks that fall, faster lower down.
	float fall = TIME * (160.0 + (spot.y - 840.0) * 0.25);
	float streak = noise(vec2(spot.x * 0.35, (spot.y - fall) * 0.025));
	float fine = noise(vec2(spot.x * 0.9, (spot.y - fall * 1.3) * 0.06));
	float light = smoothstep(0.55, 0.95, streak * 0.7 + fine * 0.5);
	float fade = smoothstep(840.0, 870.0, spot.y) * (1.0 - smoothstep(1110.0, 1175.0, spot.y));
	COLOR = vec4(vec3(0.85, 0.95, 1.0) * light * fade * 0.55, 1.0);
}
"

const MIST := "
shader_type canvas_item;
uniform float speed = 0.01;
uniform float strength = 0.5;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) { float t = 0.0; float s = 0.5; for (int i = 0; i < 5; i++) { t += s * noise(p); p *= 2.03; s *= 0.5; } return t; }
void fragment() {
	vec2 p = vec2(UV.x * 2.6 + TIME * speed, UV.y * 2.0);
	float c = fbm(p + fbm(p * 0.7 + TIME * speed * 0.6));
	float edges = smoothstep(0.0, 0.4, UV.y) * (1.0 - smoothstep(0.75, 1.0, UV.y));
	float density = smoothstep(0.45, 0.8, c) * edges;
	COLOR = vec4(vec3(0.86, 0.88, 0.95), density * strength);
}
"

## Seconds since the picture appeared: everything moves from it.
var seconds := 0.0
var picture: Sprite2D
var shade: TextureRect
var _world: Node2D
var _figures := {}
var _glow: Texture2D
var _noise := FastNoiseLite.new()
var _stars: Array[Vector3] = []
var _painters: Array[_Painter] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_noise.seed = 11
	_noise.frequency = 0.9
	_glow = _make_glow()
	for figure in FIGURES:
		_figures[figure] = load(FOLDER + figure + ".png")
	_make_stars()

	_world = Node2D.new()
	add_child(_world)
	picture = Sprite2D.new()
	picture.texture = load(FOLDER + "background.jpg")
	picture.centered = false
	_world.add_child(picture)
	_world.add_child(_make_waterfall())
	_painter(_draw_sky, false)
	_painter(_draw_lights, true)
	for spot in MEDITATORS:
		_world.add_child(_make_qi(spot))
	_painter(_draw_duel, false)
	_world.add_child(_make_mist(Vector2(-40, 880), Vector2(836, 300), 0.012, 0.35))
	_world.add_child(_make_mist(Vector2(-40, 1060), Vector2(836, 320), 0.02, 0.55))
	shade = _make_shade()
	add_child(shade)
	resized.connect(_fit)
	_fit()


func _process(delta: float) -> void:
	seconds += delta
	for canvas in _painters:
		canvas.queue_redraw()


## How much the painting is scaled to cover the screen.
func picture_scale() -> float:
	return _world.scale.x


func _fit() -> void:
	var area := size if size.x > 0.0 else Vector2(720, 1280)
	var factor := maxf(area.x / PICTURE_SIZE.x, area.y / PICTURE_SIZE.y)
	_world.scale = Vector2.ONE * factor
	_world.position = (area - PICTURE_SIZE * factor) / 2.0


# --- What moves, as functions of time -----------------------------------------

## Where a flyer is at `time`, in pixels of the painting.
static func flyer_position(flyer: int, time: float) -> Vector2:
	var data: Array = FLYERS[flyer]
	var along := _along(time, data[2], data[3], data[4])
	var x := lerpf(-FLYER_MARGIN, PICTURE_SIZE.x + FLYER_MARGIN, along)
	return Vector2(x, data[1] + sin(along * TAU * 1.5 + flyer) * FLYER_SWAY)


## 1 when the painted flyer must be drawn as painted, -1 mirrored.
static func flyer_facing(flyer: int) -> int:
	var data: Array = FLYERS[flyer]
	return data[4] * data[5]


## Where a crane is at `time`.
static func crane_position(crane: int, time: float) -> Vector2:
	var data: Array = CRANES[crane]
	var along := _along(time, data[2], data[3], data[4])
	var x := lerpf(-CRANE_MARGIN, PICTURE_SIZE.x + CRANE_MARGIN, along)
	return Vector2(x, data[1] + sin(time * 0.7 + crane) * 6.0 + crane_flap(crane, time) * 2.0)


## How open the wings of a crane are: 0.55 closed to 1 open.
static func crane_flap(crane: int, time: float) -> float:
	return 0.55 + 0.45 * absf(sin(time * 2.6 + crane * 1.3))


## How bright the glow of one who meditates is: slow breathing, 0.35 to 1.
static func aura(meditator: int, time: float) -> float:
	return 0.675 + 0.325 * sin(time * 1.1 + meditator * 1.7)


## How far along its crossing something is, 0 at the left edge, 1 at the right.
static func _along(time: float, crossing: float, offset: float, direction: int) -> float:
	var along := fposmod(time / crossing + offset, 1.0)
	return along if direction > 0 else 1.0 - along


## The duel at `time`. Keys:
## - left, right: feet of fighter_left and fighter_right (Vector2);
## - left_faces, right_faces: where each looks (1 right, -1 left);
## - slash: who slashes (-1 nobody, 0 fighter_left, 1 fighter_right);
## - slash_progress: how far along the slash is (0-1);
## - sparks: strength of the sparks of a clash (0 none, up to 1);
## - spark_at: where the swords meet.
static func duel(time: float) -> Dictionary:
	var cycle := int(floor(time / DUEL_CYCLE))
	var t := fposmod(time, DUEL_CYCLE)
	# Work with the one on the left side (a) and on the right side (b).
	var a := DUEL_LEFT
	var b := DUEL_RIGHT
	var a_faces := 1
	var b_faces := -1
	var sway := sin(t * TAU / DUEL_CYCLE * 3.0) * 3.0
	a += Vector2(sway, -absf(sin(t * TAU / DUEL_CYCLE * 4.0)) * 2.0)
	b += Vector2(-sway, -absf(sin(t * TAU / DUEL_CYCLE * 4.0 + 1.0)) * 2.0)
	var slash_side := -1
	var slash_progress := 0.0
	var sparks := 0.0
	for attack: Array in ATTACKS:
		var start: float = attack[0]
		var reach := 0.0
		if t >= start and t < start + ATTACK_SECONDS:
			slash_progress = (t - start) / ATTACK_SECONDS
			reach = ease(slash_progress, 0.4)
			slash_side = attack[1]
		elif t >= start + ATTACK_SECONDS and t < start + ATTACK_SECONDS + RECOVER_SECONDS:
			reach = 1.0 - smoothstep(0.0, 1.0, (t - start - ATTACK_SECONDS) / RECOVER_SECONDS)
		var since_hit := t - start - ATTACK_SECONDS
		if since_hit >= 0.0 and since_hit < SPARK_SECONDS:
			sparks = 1.0 - since_hit / SPARK_SECONDS
		var recoil := smoothstep(0.6, 1.0, reach) * RECOIL
		if attack[1] == 0:
			a.x += reach * LUNGE
			b += Vector2(recoil, -recoil * 0.6)
		else:
			b.x -= reach * LUNGE
			a += Vector2(-recoil, -recoil * 0.6)
	var spark_at := (a + b) / 2.0 + Vector2(0, -26) if sparks > 0.0 else Vector2.ZERO
	# The leap: both jump over each other and land on the other side.
	if t >= LEAP_START:
		var leap := smoothstep(0.0, 1.0, minf(1.0, (t - LEAP_START) / LEAP_SECONDS))
		var height := sin(leap * PI) * LEAP_HEIGHT
		var from := a
		a = from.lerp(b, leap) + Vector2(0, -height)
		b = b.lerp(from, leap) + Vector2(0, -height * 0.8)
		if leap >= 0.5:
			a_faces = -1
			b_faces = 1
	# Every other exchange the painted fighters stand the other way round.
	var swapped := cycle % 2 == 1
	return {
		"left": b if swapped else a,
		"right": a if swapped else b,
		"left_faces": b_faces if swapped else a_faces,
		"right_faces": a_faces if swapped else b_faces,
		"slash": (1 - slash_side if swapped else slash_side) if slash_side != -1 else -1,
		"slash_progress": slash_progress,
		"sparks": sparks,
		"spark_at": spark_at,
	}


## Brightness of a lantern: a flame that flickers, 0.7 to 1.
func lantern(index: int, time: float) -> float:
	return 0.85 + 0.15 * _noise.get_noise_2d(time * 3.0, index * 17.0)


# --- Drawing --------------------------------------------------------------------

func _draw_sky(canvas: _Painter) -> void:
	for star in _stars:
		var twinkle := pow(maxf(0.0, sin(seconds * star.z + star.x)), 3.0)
		canvas.draw_circle(Vector2(star.x, star.y), 1.1 + twinkle * 0.6, Color(1, 0.97, 0.85, 0.15 + twinkle * 0.6))
	for crane in CRANES.size():
		var data: Array = CRANES[crane]
		_draw_figure(canvas, _figures[data[0]], crane_position(crane, seconds), data[4], Vector2(1, crane_flap(crane, seconds)), true)
	for flyer in FLYERS.size():
		var data: Array = FLYERS[flyer]
		var colour: Color = data[6]
		var last := flyer_position(flyer, seconds)
		for step in range(1, TRAIL_POINTS):
			var point := flyer_position(flyer, seconds - step * TRAIL_STEP)
			if point.distance_to(last) > 100.0:
				break  # the flyer has just wrapped around: no trail across the sky
			var fade := 1.0 - float(step) / TRAIL_POINTS
			canvas.draw_line(last + Vector2(0, 6), point + Vector2(0, 6), Color(colour, 0.6 * fade), 1.0 + 3.0 * fade)
			last = point
		_draw_figure(canvas, _figures[data[0]], flyer_position(flyer, seconds), flyer_facing(flyer), Vector2.ONE, true)


func _draw_lights(canvas: _Painter) -> void:
	for index in LANTERNS.size():
		var bright := lantern(index, seconds)
		_draw_glow(canvas, LANTERNS[index], 30.0 * bright, Color(1.0, 0.7, 0.3, 0.55 * bright))
	_draw_glow(canvas, DOOR, 70.0, Color(1.0, 0.75, 0.35, 0.45 * (0.75 + 0.25 * sin(seconds * 0.8))))
	for index in MEDITATORS.size():
		var glow := aura(index, seconds)
		_draw_glow(canvas, MEDITATORS[index], 34.0 + glow * 10.0, Color(1.0, 0.82, 0.35, 0.6 * glow))


func _draw_duel(canvas: _Painter) -> void:
	var now := duel(seconds)
	for side: String in ["left", "right"]:
		var feet: Vector2 = now[side]
		var ground := lerpf(DUEL_LEFT.y, DUEL_RIGHT.y, clampf((feet.x - DUEL_LEFT.x) / (DUEL_RIGHT.x - DUEL_LEFT.x), 0.0, 1.0))
		var lift := clampf((ground - feet.y) / LEAP_HEIGHT, 0.0, 1.0)
		canvas.draw_set_transform(Vector2(feet.x, ground), 0.0, Vector2(1, 0.3))
		canvas.draw_circle(Vector2.ZERO, 16.0 * (1.0 - lift * 0.4), Color(0, 0, 0, 0.25 * (1.0 - lift * 0.5)))
	canvas.draw_set_transform(Vector2.ZERO)
	# fighter_left is painted looking right, fighter_right looking left.
	_draw_figure(canvas, _figures["fighter_left"], now["left"], now["left_faces"], Vector2.ONE, false)
	_draw_figure(canvas, _figures["fighter_right"], now["right"], -now["right_faces"], Vector2.ONE, false)
	if now["slash"] != -1:
		# A short crescent sweeping down in front of the attacker.
		var who: String = "left" if now["slash"] == 0 else "right"
		var faces: int = now[who + "_faces"]
		var shoulder: Vector2 = now[who] + Vector2(faces * 14.0, -30.0)
		var progress: float = now["slash_progress"]
		var head := lerpf(-1.9, 0.6, progress)
		var tail := maxf(-1.9, head - 1.2)
		if faces < 0:
			var mirrored := PI - head
			head = PI - tail
			tail = mirrored
		var alpha := 0.9 * (1.0 - progress * 0.4)
		canvas.draw_arc(shoulder, 20.0, tail, head, 12, Color(0.8, 0.95, 1.0, alpha), 3.0)
		canvas.draw_arc(shoulder, 17.0, tail, head, 12, Color(1, 1, 1, alpha * 0.6), 1.2)
	var sparks: float = now["sparks"]
	if sparks > 0.0:
		var centre: Vector2 = now["spark_at"]
		for ray in 8:
			var direction := Vector2.from_angle(ray * TAU / 8.0 + 0.3)
			var inner := (1.0 - sparks) * 14.0
			canvas.draw_line(centre + direction * inner, centre + direction * (inner + 4.0 + sparks * 8.0), Color(1.0, 0.9, 0.55, sparks), 1.5)
		_draw_glow(canvas, centre, 22.0 * sparks, Color(1.0, 0.9, 0.6, sparks))


## Draws a cut-out figure with its feet (or its centre, when `centred`) at
## `spot`; a negative `facing` mirrors it.
func _draw_figure(canvas: _Painter, texture: Texture2D, spot: Vector2, facing: int, stretch: Vector2, centred: bool) -> void:
	var figure := texture.get_size()
	var anchor := Vector2(figure.x / 2.0, figure.y / 2.0 if centred else figure.y)
	canvas.draw_set_transform(spot, 0.0, Vector2(stretch.x * signf(facing), stretch.y))
	canvas.draw_texture(texture, -anchor)
	canvas.draw_set_transform(Vector2.ZERO)


func _draw_glow(canvas: _Painter, centre: Vector2, radius: float, colour: Color) -> void:
	canvas.draw_texture_rect(_glow, Rect2(centre - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), false, colour)


# --- Building the layers ----------------------------------------------------------

func _painter(how: Callable, additive: bool) -> void:
	var canvas := _Painter.new()
	canvas.paint = how
	if additive:
		var material := CanvasItemMaterial.new()
		material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		canvas.material = material
	_world.add_child(canvas)
	_painters.append(canvas)


func _make_glow() -> Texture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(1, 1, 1, 0))
	gradient.add_point(0.35, Color(1, 1, 1, 0.35))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 64
	texture.height = 64
	return texture


func _make_stars() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	for star in STARS:
		_stars.append(Vector3(dice.randf_range(10, PICTURE_SIZE.x - 10), dice.randf_range(10, STAR_SKY_BOTTOM), dice.randf_range(0.6, 1.8)))


func _make_waterfall() -> Polygon2D:
	var water := Polygon2D.new()
	water.polygon = PackedVector2Array(WATERFALL)
	water.material = _shader_material(WATER)
	return water


func _make_qi(spot: Vector2) -> CPUParticles2D:
	var qi := CPUParticles2D.new()
	qi.position = spot
	qi.texture = _glow
	qi.amount = 7
	qi.lifetime = 2.4
	qi.preprocess = 2.4
	qi.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	qi.emission_sphere_radius = 12.0
	qi.direction = Vector2.UP
	qi.spread = 25.0
	qi.gravity = Vector2(0, -6)
	qi.initial_velocity_min = 8.0
	qi.initial_velocity_max = 16.0
	qi.scale_amount_min = 0.05
	qi.scale_amount_max = 0.1
	var fade := Gradient.new()
	fade.set_color(0, Color(1.0, 0.85, 0.4, 0.0))
	fade.set_color(1, Color(1.0, 0.85, 0.4, 0.0))
	fade.add_point(0.25, Color(1.0, 0.85, 0.4, 0.9))
	qi.color_ramp = fade
	var material := CanvasItemMaterial.new()
	material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	qi.material = material
	return qi


func _make_mist(at: Vector2, extent: Vector2, speed: float, strength: float) -> ColorRect:
	var mist := ColorRect.new()
	mist.position = at
	mist.size = extent
	mist.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := _shader_material(MIST)
	material.set_shader_parameter("speed", speed)
	material.set_shader_parameter("strength", strength)
	mist.material = material
	return mist


func _shader_material(code: String) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = code
	var material := ShaderMaterial.new()
	material.shader = shader
	return material


## A shadow rising from the bottom, so the menu reads over the painting.
func _make_shade() -> TextureRect:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(Style.NIGHT, 0.0))
	gradient.set_color(1, Color(Style.NIGHT, 0.72))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0, 0)
	texture.fill_to = Vector2(0, 1)
	texture.width = 4
	texture.height = 128
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.anchor_top = 0.55
	rect.offset_top = 0.0
	return rect


## A layer that draws with a function of the scenery.
class _Painter:
	extends Node2D
	var paint: Callable

	func _draw() -> void:
		paint.call(self)
