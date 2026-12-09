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
## flies (1 right, -1 left), direction the painting faces, colour of the
## trail, size at the left edge, size at the right edge: they come closer or
## fly away as they cross.
const FLYERS := [
	["flyer_big", 450.0, 13.0, 0.15, 1, 1, Color(0.75, 0.95, 1.0), 0.7, 1.2],
	["flyer_high", 385.0, 17.0, 0.6, -1, -1, Color(0.55, 0.85, 1.0), 1.1, 0.65],
	["flyer_low", 545.0, 11.0, 0.85, 1, 1, Color(1.0, 0.85, 0.5), 0.6, 0.95],
]
## Flyers start and end this far outside the painting, so they never pop in.
const FLYER_MARGIN := 90.0
const FLYER_SWAY := 14.0
## How much lower a flyer is drawn for each unit of size it gains: closer is lower.
const FLYER_DROP := 60.0
const TRAIL_POINTS := 14
const TRAIL_STEP := 0.035

## height, seconds to cross, offset, direction it flies, size
const CRANES := [
	[345.0, 34.0, 0.1, 1, 1.0],
	[380.0, 29.0, 0.45, 1, 0.9],
	[425.0, 40.0, 0.7, -1, 0.7],
	[470.0, 37.0, 0.3, -1, 0.8],
	[330.0, 45.0, 0.9, 1, 0.6],
]
const CRANE_MARGIN := 60.0
## Two painted cranes make the wingbeat: one with the wings up, one with them
## down. Each folds its wings onto the line of its body, where the other
## unfolds them.
const WINGS_UP := "crane_a"
const WINGS_DOWN := "crane_b"
## Where the body runs across each painting, as a part of its height.
const BODY_LINE := {"crane_a": 0.8, "crane_b": 0.35}
const WINGBEAT := 0.9
const FOLDED := 0.15

## Where the duel happens: the point between the two, and how far apart they
## stand. They never change sides: they circle a little, come and go, and
## trade blows.
const DUEL_CENTRE := Vector2(548, 840)
const DUEL_GAP := 72.0
const DUEL_LOOP := 16.0
const DRIFT := Vector2(12, 5)
const LUNGE := 34.0
const RECOIL := 8.0
const FLINCH := 12.0
const PRESS := 16.0
## The exchanges of one loop: when, who attacks (0 left, 1 right), and how.
const MOVES := [
	[1.0, 0, "lunge"], [3.0, 1, "feint"], [4.0, 1, "lunge"], [6.5, 0, "double"],
	[9.0, 1, "press"], [11.5, 0, "feint"], [12.3, 0, "lunge"], [14.3, 1, "double"],
]
const MOVE_SECONDS := {"lunge": 1.0, "feint": 0.6, "double": 1.2, "press": 1.8}
const SPARK_SECONDS := 0.35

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
	// How far the water has fallen, stretched so it speeds up as it falls:
	// a streak keeps its value of fallen - TIME * speed, so it moves down.
	float fallen = sqrt(max(spot.y - 820.0, 0.0)) * 30.0;
	float flow = fallen - TIME * 260.0;
	float streak = noise(vec2(spot.x * 0.35, flow * 0.02));
	float fine = noise(vec2(spot.x * 0.9 + 7.0, flow * 0.05));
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
	_world.add_child(_make_spray())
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
	var sway := sin(along * TAU * 1.5 + flyer) * FLYER_SWAY
	return Vector2(x, data[1] + sway + (flyer_size(flyer, time) - 1.0) * FLYER_DROP)


## How big a flyer looks at `time`: bigger when closer.
static func flyer_size(flyer: int, time: float) -> float:
	var data: Array = FLYERS[flyer]
	return lerpf(data[7], data[8], _along(time, data[2], data[3], data[4]))


## 1 when the painted flyer must be drawn as painted, -1 mirrored.
static func flyer_facing(flyer: int) -> int:
	var data: Array = FLYERS[flyer]
	return data[4] * data[5]


## Where a crane is at `time`.
static func crane_position(crane: int, time: float) -> Vector2:
	var data: Array = CRANES[crane]
	var along := _along(time, data[1], data[2], data[3])
	var x := lerpf(-CRANE_MARGIN, PICTURE_SIZE.x + CRANE_MARGIN, along)
	return Vector2(x, data[0] + sin(time * 0.7 + crane) * 6.0)


## The wings of a crane at `time`: which painting ("figure") and how far its
## wings are unfolded ("open", from FOLDED to 1). A beat goes up, folding,
## down, folding, up.
static func crane_wings(crane: int, time: float) -> Dictionary:
	var beat := fposmod(time / WINGBEAT + crane * 0.37, 1.0)
	var quarter := int(beat * 4.0)
	var within := beat * 4.0 - quarter
	var unfolding := quarter == 1 or quarter == 3
	var open := lerpf(FOLDED, 1.0, smoothstep(0.0, 1.0, within if unfolding else 1.0 - within))
	return {"figure": WINGS_DOWN if quarter == 1 or quarter == 2 else WINGS_UP, "open": open}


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
	var t := fposmod(time, DUEL_LOOP)
	var turn := TAU / DUEL_LOOP
	# They circle a little and come and go, always facing each other.
	var centre := DUEL_CENTRE + Vector2(sin(turn * t) * DRIFT.x, -(0.5 + 0.5 * sin(2.0 * turn * t + 1.0)) * DRIFT.y)
	var gap := DUEL_GAP + sin(3.0 * turn * t) * 8.0
	var a := centre + Vector2(-gap / 2.0, 3.5 - absf(sin(turn * t * 12.0)) * 2.0)
	var b := centre + Vector2(gap / 2.0, -3.5 - absf(sin(turn * t * 12.0 + 1.0)) * 2.0)
	var slash_side := -1
	var slash_progress := 0.0
	var sparks := 0.0
	for move: Array in MOVES:
		var since: float = t - move[0]
		if since < 0.0 or since >= MOVE_SECONDS[move[2]]:
			continue
		var now := duel_move(move[2], since)
		var towards := 1.0 if move[1] == 0 else -1.0
		var attacker := Vector2(towards * (now["reach"] * LUNGE + now["shift"]), 0)
		var defender := Vector2(towards * (now["back"] + now["shift"]), -now["back"] * 0.6)
		if move[1] == 0:
			a += attacker
			b += defender
		else:
			b += attacker
			a += defender
		if now["slash"] >= 0.0:
			slash_side = move[1]
			slash_progress = now["slash"]
		sparks = maxf(sparks, now["sparks"])
	return {
		"left": a, "right": b, "left_faces": 1, "right_faces": -1,
		"slash": slash_side, "slash_progress": slash_progress,
		"sparks": sparks, "spark_at": (a + b) / 2.0 + Vector2(0, -26) if sparks > 0.0 else Vector2.ZERO,
	}


## One exchange, `since` seconds after it starts. Keys: reach (how far the
## attacker has stepped in, 0-1), back (how far the other gives way), shift
## (both pushed along together), slash (progress of a cut, -1 when none) and
## sparks.
static func duel_move(kind: String, since: float) -> Dictionary:
	var reach := 0.0
	var shift := 0.0
	var slash := -1.0
	var sparks := 0.0
	match kind:
		"lunge":
			if since < 0.4:
				slash = since / 0.4
				reach = ease(slash, 0.4)
			else:
				reach = 1.0 - smoothstep(0.0, 1.0, (since - 0.4) / 0.6)
			sparks = _spark(since - 0.4)
		"feint":
			reach = 0.5 * sin(PI * since / 0.6)
			return {"reach": reach, "back": reach * FLINCH, "shift": 0.0, "slash": -1.0, "sparks": 0.0}
		"double":
			if since < 0.25:
				slash = since / 0.25
				reach = 0.7 * ease(slash, 0.4)
			elif since < 0.35:
				reach = 0.7
			elif since < 0.6:
				slash = (since - 0.35) / 0.25
				reach = 0.7 + 0.3 * ease(slash, 0.4)
			else:
				reach = 1.0 - smoothstep(0.0, 1.0, (since - 0.6) / 0.6)
			sparks = maxf(_spark(since - 0.25), _spark(since - 0.6))
		"press":
			shift = PRESS * (smoothstep(0.0, 1.2, since) if since < 1.2 else 1.0 - smoothstep(1.2, 1.8, since))
			for cut_at: float in [0.15, 0.65]:
				var into := since - cut_at
				if into >= 0.0 and into < 0.25:
					slash = into / 0.25
					reach = 0.5 * sin(PI * slash)
				sparks = maxf(sparks, _spark(into - 0.25))
	return {"reach": reach, "back": smoothstep(0.6, 1.0, reach) * RECOIL, "shift": shift, "slash": slash, "sparks": sparks}


static func _spark(since_hit: float) -> float:
	return 1.0 - since_hit / SPARK_SECONDS if since_hit >= 0.0 and since_hit < SPARK_SECONDS else 0.0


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
		var wings := crane_wings(crane, seconds)
		var figure: String = wings["figure"]
		var size: float = data[4]
		_draw_figure(canvas, _figures[figure], crane_position(crane, seconds), Vector2(0.5, BODY_LINE[figure]), Vector2(size * data[3], size * wings["open"]))
	for flyer in FLYERS.size():
		var data: Array = FLYERS[flyer]
		var colour: Color = data[6]
		var last := flyer_position(flyer, seconds)
		for step in range(1, TRAIL_POINTS):
			var then := seconds - step * TRAIL_STEP
			var point := flyer_position(flyer, then)
			if point.distance_to(last) > 100.0:
				break  # the flyer has just wrapped around: no trail across the sky
			var fade := 1.0 - float(step) / TRAIL_POINTS
			var size := flyer_size(flyer, then)
			canvas.draw_line(last + Vector2(0, 6 * size), point + Vector2(0, 6 * size), Color(colour, 0.6 * fade), (1.0 + 3.0 * fade) * size)
			last = point
		var grown := flyer_size(flyer, seconds)
		_draw_figure(canvas, _figures[data[0]], flyer_position(flyer, seconds), Vector2(0.5, 0.5), Vector2(grown * flyer_facing(flyer), grown))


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
		canvas.draw_set_transform(feet + Vector2(0, 1), 0.0, Vector2(1, 0.3))
		canvas.draw_circle(Vector2.ZERO, 16.0, Color(0, 0, 0, 0.25))
	canvas.draw_set_transform(Vector2.ZERO)
	# fighter_left is painted looking right, fighter_right looking left.
	_draw_figure(canvas, _figures["fighter_left"], now["left"], Vector2(0.5, 1.0), Vector2(now["left_faces"], 1))
	_draw_figure(canvas, _figures["fighter_right"], now["right"], Vector2(0.5, 1.0), Vector2(-now["right_faces"], 1))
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


## Draws a cut-out figure with the point `anchor` (a part of its width and
## height) at `spot`, scaled by `scaling`; a negative x mirrors it.
func _draw_figure(canvas: _Painter, texture: Texture2D, spot: Vector2, anchor: Vector2, scaling: Vector2) -> void:
	canvas.draw_set_transform(spot, 0.0, scaling)
	canvas.draw_texture(texture, -anchor * texture.get_size())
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


## Spray where the waterfall falls into the clouds.
func _make_spray() -> CPUParticles2D:
	var spray := CPUParticles2D.new()
	spray.position = Vector2(290, 1150)
	spray.texture = _glow
	spray.amount = 16
	spray.lifetime = 1.8
	spray.preprocess = 1.8
	spray.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	spray.emission_rect_extents = Vector2(32, 6)
	spray.direction = Vector2.UP
	spray.spread = 70.0
	spray.gravity = Vector2(0, 10)
	spray.initial_velocity_min = 10.0
	spray.initial_velocity_max = 26.0
	spray.scale_amount_min = 0.3
	spray.scale_amount_max = 0.6
	var fade := Gradient.new()
	fade.set_color(0, Color(0.92, 0.96, 1.0, 0.0))
	fade.set_color(1, Color(0.92, 0.96, 1.0, 0.0))
	fade.add_point(0.3, Color(0.92, 0.96, 1.0, 0.35))
	spray.color_ramp = fade
	return spray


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
