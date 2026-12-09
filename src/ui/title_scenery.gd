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
##
## Depth: going up the picture is going away. Whatever flies is smaller the
## further it is; those far away pass behind the pavilion (a copy of the
## pavilion is drawn over them), those close pass in front.

const PICTURE_SIZE := Vector2(756, 1344)
const FOLDER := "res://assets/title/"
const FIGURES: Array[String] = [
	"flyer_big", "flyer_high", "flyer_low", "crane_a", "crane_b",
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
## The outline of the pavilion, both roofs and its body down to the terrace:
## what is far away passes behind it.
const PAVILION: Array[Vector2] = [
	Vector2(236, 553), Vector2(270, 548), Vector2(296, 535), Vector2(312, 510),
	Vector2(320, 492), Vector2(330, 500), Vector2(418, 504), Vector2(426, 495),
	Vector2(440, 515), Vector2(458, 535), Vector2(486, 548), Vector2(513, 553),
	Vector2(508, 563), Vector2(472, 568), Vector2(472, 608),
	# the lantern hanging from the right of the upper roof
	Vector2(487, 609), Vector2(487, 570), Vector2(500, 570), Vector2(500, 610),
	Vector2(545, 614), Vector2(540, 640),
	# the lantern hanging from the right of the lower roof
	Vector2(527, 643), Vector2(527, 670), Vector2(520, 670),
	Vector2(520, 735), Vector2(250, 735), Vector2(250, 648),
	# the lantern hanging from the left of the lower roof
	Vector2(236, 646), Vector2(236, 670), Vector2(222, 670), Vector2(222, 643),
	Vector2(212, 640), Vector2(207, 614),
	# the lantern hanging from the left of the upper roof
	Vector2(249, 610), Vector2(249, 570), Vector2(262, 570), Vector2(262, 609),
	Vector2(280, 608), Vector2(280, 568), Vector2(243, 563),
]
## Size from which something flying counts as close: it passes in front.
const CLOSE := 1.0

## figure, from (x, y, size), to (x, y, size), seconds to cross, offset of the
## start (0-1), direction the painting faces, colour of the trail, how far the
## path bends to one side.
const FLYERS := [
	["flyer_high", Vector3(846, 640, 0.72), Vector3(-90, 420, 0.42), 16.0, 0.6, -1, Color(0.55, 0.85, 1.0), 40.0],
	["flyer_big", Vector3(-90, 440, 1.02), Vector3(846, 700, 1.3), 12.0, 0.15, 1, Color(0.75, 0.95, 1.0), -30.0],
	["flyer_low", Vector3(-90, 335, 0.75), Vector3(846, 255, 0.45), 14.0, 0.85, 1, Color(1.0, 0.85, 0.5), 25.0],
]
## Flyers start and end this far outside the painting, so they never pop in.
const FLYER_MARGIN := 90.0
const FLYER_SWAY := 6.0
const TRAIL_POINTS := 14
const TRAIL_STEP := 0.035

## from (x, y, size), to (x, y, size), seconds to cross, offset. Cranes are
## always far: they pass behind the pavilion.
const CRANES := [
	[Vector3(-60, 300, 0.6), Vector3(816, 400, 0.9), 34.0, 0.1],
	[Vector3(-60, 430, 0.9), Vector3(816, 330, 0.6), 29.0, 0.45],
	[Vector3(816, 350, 0.55), Vector3(-60, 470, 0.85), 40.0, 0.7],
	[Vector3(816, 480, 0.8), Vector3(-60, 380, 0.5), 37.0, 0.3],
	[Vector3(-60, 262, 0.5), Vector3(816, 312, 0.65), 45.0, 0.9],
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
## trade blows in an order drawn at random for every round.
const DUEL_CENTRE := Vector2(548, 840)
const DUEL_GAP := 72.0
const DUEL_LOOP := 16.0
const DRIFT := Vector2(12, 5)
const LUNGE := 34.0
const RECOIL := 8.0
const FLINCH := 12.0
const PRESS := 16.0
const MOVE_SECONDS := {"lunge": 1.0, "feint": 0.6, "double": 1.2, "press": 1.8}
## How often each kind of exchange is drawn, out of 100.
const MOVE_WEIGHTS := {"lunge": 35, "double": 25, "feint": 20, "press": 20}
const PAUSE := Vector2(0.3, 1.4)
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
## The copy of the pavilion drawn over what flies far away.
var pavilion: Polygon2D
## What flies far away (drawn before the pavilion) and close by (after it).
var far_layer: Node2D
var close_layer: Node2D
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
	far_layer = _painter(_draw_far, false)
	pavilion = _make_pavilion()
	_world.add_child(pavilion)
	_painter(_draw_lights, true)
	for spot in MEDITATORS:
		_world.add_child(_make_qi(spot))
	_painter(_draw_duel, false)
	_world.add_child(_make_mist(Vector2(-40, 880), Vector2(836, 300), 0.012, 0.35))
	_world.add_child(_make_mist(Vector2(-40, 1060), Vector2(836, 320), 0.02, 0.55))
	close_layer = _painter(_draw_close, false)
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

## Where a flyer is at `time` (x, y in pixels of the painting) and how big it
## looks (z): bigger is closer.
static func flyer_at(flyer: int, time: float) -> Vector3:
	var data: Array = FLYERS[flyer]
	var along := fposmod(time / data[3] + data[4], 1.0)
	var spot := _on_path(data[1], data[2], along, data[7])
	spot.y += sin(along * TAU * 3.0 + flyer) * FLYER_SWAY * spot.z
	return spot


## 1 when the painted flyer must be drawn as painted, -1 mirrored.
static func flyer_facing(flyer: int) -> int:
	var data: Array = FLYERS[flyer]
	var going := 1 if data[2].x > data[1].x else -1
	return going * data[5]


## Whether a flyer is close enough to pass in front of the pavilion.
static func flyer_is_close(flyer: int, time: float) -> bool:
	return flyer_at(flyer, time).z >= CLOSE


## Where a crane is at `time` (x, y) and how big it looks (z).
static func crane_at(crane: int, time: float) -> Vector3:
	var data: Array = CRANES[crane]
	var along := fposmod(time / data[2] + data[3], 1.0)
	var spot := _on_path(data[0], data[1], along, 0.0)
	spot.y += sin(along * TAU * 4.0 + crane) * 5.0 * spot.z
	return spot


## 1 when a crane flies right, -1 left (the cranes are painted looking right).
static func crane_facing(crane: int) -> int:
	var data: Array = CRANES[crane]
	return 1 if data[1].x > data[0].x else -1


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


## A point `along` a path from `from` to `to`, bent to one side by `bend`.
static func _on_path(from: Vector3, to: Vector3, along: float, bend: float) -> Vector3:
	var spot := from.lerp(to, along)
	var across := Vector2(to.x - from.x, to.y - from.y).orthogonal().normalized()
	var bulge := across * sin(PI * along) * bend
	return Vector3(spot.x + bulge.x, spot.y + bulge.y, spot.z)


## The duel at `time`. Keys:
## - left, right: feet of fighter_left and fighter_right (Vector2);
## - left_faces, right_faces: where each looks (1 right, -1 left);
## - slash: who cuts (-1 nobody, 0 fighter_left, 1 fighter_right);
## - slash_progress: how far along the cut is (0-1);
## - cut: "thrust" (a straight stab, in a lunge) or "sweep" (a curved cut);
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
	var cut := "sweep"
	var sparks := 0.0
	for move: Array in duel_moves(int(floor(time / DUEL_LOOP))):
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
			cut = "thrust" if move[2] == "lunge" else "sweep"
		sparks = maxf(sparks, now["sparks"])
	return {
		"left": a, "right": b, "left_faces": 1, "right_faces": -1,
		"slash": slash_side, "slash_progress": slash_progress, "cut": cut,
		"sparks": sparks, "spark_at": (a + b) / 2.0 + Vector2(0, -26) if sparks > 0.0 else Vector2.ZERO,
	}


## The exchanges of one round of the duel, drawn at random but always the
## same for the same round: [start, who attacks (0 left, 1 right), kind].
## Who attacks and how are drawn each time, so the same one may attack
## several times running, and an answer does not copy the attack.
static func duel_moves(round_number: int) -> Array:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(round_number * 7919 + 13)
	var moves := []
	var start := dice.randf_range(0.4, 1.0)
	while true:
		var kind := _draw_kind(dice)
		if start + MOVE_SECONDS[kind] > DUEL_LOOP - 0.2:
			break
		moves.append([start, dice.randi_range(0, 1), kind])
		start += MOVE_SECONDS[kind] + dice.randf_range(PAUSE.x, PAUSE.y)
	return moves


static func _draw_kind(dice: RandomNumberGenerator) -> String:
	var roll := dice.randi_range(1, 100)
	for kind: String in MOVE_WEIGHTS:
		roll -= MOVE_WEIGHTS[kind]
		if roll <= 0:
			return kind
	return "lunge"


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

## Behind the pavilion: the stars, the cranes and the flyers far away.
func _draw_far(canvas: _Painter) -> void:
	for star in _stars:
		var twinkle := pow(maxf(0.0, sin(seconds * star.z + star.x)), 3.0)
		canvas.draw_circle(Vector2(star.x, star.y), 1.1 + twinkle * 0.6, Color(1, 0.97, 0.85, 0.15 + twinkle * 0.6))
	for crane in CRANES.size():
		var wings := crane_wings(crane, seconds)
		var figure: String = wings["figure"]
		var spot := crane_at(crane, seconds)
		_draw_figure(canvas, _figures[figure], Vector2(spot.x, spot.y), Vector2(0.5, BODY_LINE[figure]), Vector2(spot.z * crane_facing(crane), spot.z * wings["open"]))
	for flyer in FLYERS.size():
		if not flyer_is_close(flyer, seconds):
			_draw_flyer(canvas, flyer)


## In front of everything: the flyers close by.
func _draw_close(canvas: _Painter) -> void:
	for flyer in FLYERS.size():
		if flyer_is_close(flyer, seconds):
			_draw_flyer(canvas, flyer)


func _draw_flyer(canvas: _Painter, flyer: int) -> void:
	var data: Array = FLYERS[flyer]
	var colour: Color = data[6]
	var last := flyer_at(flyer, seconds)
	for step in range(1, TRAIL_POINTS):
		var point := flyer_at(flyer, seconds - step * TRAIL_STEP)
		if Vector2(point.x, point.y).distance_to(Vector2(last.x, last.y)) > 100.0:
			break  # the flyer has just wrapped around: no trail across the sky
		var fade := 1.0 - float(step) / TRAIL_POINTS
		canvas.draw_line(Vector2(last.x, last.y + 6.0 * last.z), Vector2(point.x, point.y + 6.0 * point.z), Color(colour, 0.6 * fade), (1.0 + 3.0 * fade) * point.z)
		last = point
	var spot := flyer_at(flyer, seconds)
	_draw_figure(canvas, _figures[data[0]], Vector2(spot.x, spot.y), Vector2(0.5, 0.5), Vector2(spot.z * flyer_facing(flyer), spot.z))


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
		var who: String = "left" if now["slash"] == 0 else "right"
		var faces: int = now[who + "_faces"]
		var progress: float = now["slash_progress"]
		if now["cut"] == "thrust":
			_draw_thrust(canvas, now[who] + Vector2(faces * 10.0, -27.0), faces, progress)
		else:
			_draw_sweep(canvas, now[who] + Vector2(faces * 14.0, -30.0), faces, progress)
	var sparks: float = now["sparks"]
	if sparks > 0.0:
		var centre: Vector2 = now["spark_at"]
		for ray in 8:
			var direction := Vector2.from_angle(ray * TAU / 8.0 + 0.3)
			var inner := (1.0 - sparks) * 14.0
			canvas.draw_line(centre + direction * inner, centre + direction * (inner + 4.0 + sparks * 8.0), Color(1.0, 0.9, 0.55, sparks), 1.5)
		_draw_glow(canvas, centre, 22.0 * sparks, Color(1.0, 0.9, 0.6, sparks))


## A stab: a streak of light shooting straight ahead, brightest at its tip.
func _draw_thrust(canvas: _Painter, hand: Vector2, faces: int, progress: float) -> void:
	var length := 12.0 + 30.0 * ease(progress, 0.5)
	var tip := hand + Vector2(faces * length, -2.0)
	var alpha := 0.95 * (1.0 - progress * 0.3)
	canvas.draw_line(hand, tip, Color(0.75, 0.93, 1.0, alpha * 0.55), 6.0)
	canvas.draw_line(hand, tip, Color(1, 1, 1, alpha), 2.0)
	_draw_glow(canvas, tip, 10.0, Color(0.85, 0.97, 1.0, alpha))


## A cut: a crescent sweeping down in front of the attacker.
func _draw_sweep(canvas: _Painter, shoulder: Vector2, faces: int, progress: float) -> void:
	var head := lerpf(-1.9, 0.6, progress)
	var tail := maxf(-1.9, head - 1.2)
	if faces < 0:
		var mirrored := PI - head
		head = PI - tail
		tail = mirrored
	var alpha := 0.95 * (1.0 - progress * 0.4)
	canvas.draw_arc(shoulder, 22.0, tail, head, 14, Color(0.8, 0.95, 1.0, alpha), 3.5)
	canvas.draw_arc(shoulder, 19.0, tail, head, 14, Color(1, 1, 1, alpha * 0.7), 1.5)


## Draws a cut-out figure with the point `anchor` (a part of its width and
## height) at `spot`, scaled by `scaling`; a negative x mirrors it.
func _draw_figure(canvas: _Painter, texture: Texture2D, spot: Vector2, anchor: Vector2, scaling: Vector2) -> void:
	canvas.draw_set_transform(spot, 0.0, scaling)
	canvas.draw_texture(texture, -anchor * texture.get_size())
	canvas.draw_set_transform(Vector2.ZERO)


func _draw_glow(canvas: _Painter, centre: Vector2, radius: float, colour: Color) -> void:
	canvas.draw_texture_rect(_glow, Rect2(centre - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), false, colour)


# --- Building the layers ----------------------------------------------------------

func _painter(how: Callable, additive: bool) -> _Painter:
	var canvas := _Painter.new()
	canvas.paint = how
	if additive:
		var material := CanvasItemMaterial.new()
		material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		canvas.material = material
	_world.add_child(canvas)
	_painters.append(canvas)
	return canvas


## The pavilion cut out of the painting, laid exactly over itself.
func _make_pavilion() -> Polygon2D:
	var copy := Polygon2D.new()
	copy.texture = picture.texture
	copy.polygon = PackedVector2Array(PAVILION)
	copy.uv = PackedVector2Array(PAVILION)
	return copy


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
