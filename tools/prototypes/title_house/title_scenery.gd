class_name TitleScenery
extends Control
## The picture behind the title: a sect among the clouds. Floating islands, a
## pavilion with lit lanterns, a waterfall falling into a sea of clouds,
## cranes crossing and sparks of qi rising. Drawn in ink, all by code, in
## layers, so each layer can later be swapped for a painting.

## centre x, top y, width, depth, phase of the bobbing, layer (0 far, 1 near)
const ISLANDS := [
	[120.0, 560.0, 150.0, 170.0, 0.0, 0],
	[610.0, 520.0, 130.0, 150.0, 1.7, 0],
	[360.0, 610.0, 330.0, 290.0, 0.8, 1],
]
const MAIN_ISLAND := 2
const CRANES := 3
const WATERFALL_LENGTH := 330.0

const CLOUDS := "
shader_type canvas_item;
uniform float speed = 0.01;
uniform float brightness = 1.0;
uniform vec4 shade : source_color;
uniform vec4 light : source_color;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) { float t = 0.0; float s = 0.5; for (int i = 0; i < 5; i++) { t += s * noise(p); p *= 2.03; s *= 0.5; } return t; }
void fragment() {
	vec2 p = vec2(UV.x * 3.2 + TIME * speed, UV.y * 2.6);
	float c = fbm(p + fbm(p * 0.7 + TIME * speed * 0.5));
	// Soft at the top and at the bottom, so no band ever shows an edge.
	float edges = smoothstep(0.0, 0.35, UV.y) * (1.0 - smoothstep(0.8, 1.0, UV.y));
	float density = smoothstep(0.38, 0.75, c + UV.y * 0.35) * edges;
	vec3 colour = mix(shade.rgb, light.rgb, smoothstep(0.45, 0.9, c)) * brightness;
	COLOR = vec4(colour, density * 0.92);
}
"

## Seconds since the picture appeared: everything moves from it.
var seconds := 0.0
var _far: _Layer
var _near: _Layer
var _sparks: CPUParticles2D
var _noise := FastNoiseLite.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_noise.seed = 5
	_noise.frequency = 0.05
	add_child(_clouds(Vector2(-20, 600), Vector2(760, 420), 0.006, 0.7))
	_far = _layer(0)
	add_child(_clouds(Vector2(-20, 760), Vector2(760, 600), 0.010, 1.0))
	_near = _layer(1)
	_sparks = _make_sparks()
	add_child(_sparks)
	add_child(_clouds(Vector2(-20, 900), Vector2(760, 440), 0.016, 1.15))
	_place_sparks()


func _process(delta: float) -> void:
	seconds += delta
	_far.queue_redraw()
	_near.queue_redraw()
	_place_sparks()


## How far an island has floated up or down at this moment.
func bob(island: int) -> float:
	return sin(seconds * 0.45 + ISLANDS[island][4]) * 6.0


func _place_sparks() -> void:
	_sparks.position = Vector2(ISLANDS[MAIN_ISLAND][0], ISLANDS[MAIN_ISLAND][1] + bob(MAIN_ISLAND) - 190.0)


func _layer(depth: int) -> _Layer:
	var layer := _Layer.new()
	layer.scenery = self
	layer.depth = depth
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layer)
	return layer


func _clouds(at: Vector2, area: Vector2, speed: float, brightness: float) -> ColorRect:
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = CLOUDS
	var cloud_material := ShaderMaterial.new()
	cloud_material.shader = shader
	cloud_material.set_shader_parameter("speed", speed)
	cloud_material.set_shader_parameter("brightness", brightness)
	cloud_material.set_shader_parameter("shade", Style.CLOUD_SHADE)
	cloud_material.set_shader_parameter("light", Style.CLOUD_LIGHT)
	rect.material = cloud_material
	rect.position = at
	rect.size = area
	return rect


func _make_sparks() -> CPUParticles2D:
	var sparks := CPUParticles2D.new()
	sparks.amount = 36
	sparks.lifetime = 5.0
	sparks.preprocess = 5.0
	sparks.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = 40.0
	sparks.direction = Vector2(0, -1)
	sparks.spread = 35.0
	sparks.gravity = Vector2(0, -6)
	sparks.initial_velocity_min = 10.0
	sparks.initial_velocity_max = 30.0
	sparks.scale_amount_min = 1.5
	sparks.scale_amount_max = 3.0
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(Style.PULSE, 0.0), Color(Style.GOLD, 0.95), Color(Style.GOLD, 0.0)])
	fade.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	sparks.color_ramp = fade
	return sparks


func draw_layer(canvas: CanvasItem, depth: int) -> void:
	if depth == 0:
		for crane in CRANES:
			var x := fmod(seconds * (14.0 + crane * 3.0) + crane * 260.0, 900.0) - 90.0
			var y := 300.0 + crane * 55.0 + sin(seconds * 0.5 + crane) * 8.0
			_draw_crane(canvas, Vector2(x, y), 11.0 - crane * 1.5, seconds * 3.2 + crane * 1.3, Color(Style.INK, 0.45))
	for index in ISLANDS.size():
		if ISLANDS[index][5] == depth:
			_draw_island(canvas, index)


func _draw_island(canvas: CanvasItem, index: int) -> void:
	var island: Array = ISLANDS[index]
	var cx: float = island[0]
	var top: float = island[1] + bob(index)
	var width: float = island[2]
	var depth: float = island[3]
	var far: bool = island[5] == 0
	var fill := Style.ROCK_FAR if far else Style.ROCK_NEAR
	var ink := Color(Style.INK, 0.18 if far else 0.32)
	# The rock: a flat top and an underside that narrows to a jagged point.
	var rock := PackedVector2Array()
	var steps := 24
	for i in steps + 1:
		var x := cx - width * 0.5 + width * float(i) / steps
		rock.append(Vector2(x, top + _noise.get_noise_1d(x * 2.0 + cx) * 4.0))
	# The ends of the underside are the ends of the top: they are not repeated.
	for i in range(steps - 1, 0, -1):
		var t := float(i) / steps
		var x := cx - width * 0.5 + width * t
		var down := pow(sin(t * PI), 0.8) * depth * (0.75 + 0.25 * absf(_noise.get_noise_1d(x * 4.0 + cx)))
		rock.append(Vector2(lerpf(x, cx, 0.25 * (1.0 - sin(t * PI))), top + down))
	canvas.draw_colored_polygon(rock, fill)
	var outline := rock.duplicate()
	outline.append(rock[0])
	canvas.draw_polyline(outline, ink, 1.5, true)
	# Strata on the rock face.
	for k in 3:
		var y := top + depth * (0.18 + 0.2 * k)
		var span := width * (0.42 - 0.11 * k)
		canvas.draw_line(Vector2(cx - span, y), Vector2(cx + span * 0.7, y + 4), Color(ink, ink.a * 0.5), 1.0, true)
	if far:
		_draw_pine(canvas, Vector2(cx + width * 0.18, top), 0.8, ink)
		return
	_draw_waterfall(canvas, Vector2(cx + width * 0.36, top + 4))
	_draw_pine(canvas, Vector2(cx - width * 0.38, top), 1.2, ink)
	_draw_pavilion(canvas, Vector2(cx, top))


func _draw_pine(canvas: CanvasItem, base: Vector2, scale_by: float, ink: Color) -> void:
	var trunk := base + Vector2(0, -60 * scale_by)
	canvas.draw_line(base, trunk, ink, 2.0, true)
	for k in 3:
		var y := trunk.y + k * 16.0 * scale_by
		var w := (18.0 + k * 9.0) * scale_by
		var crown := PackedVector2Array([Vector2(base.x - w, y + 6), Vector2(base.x - w * 0.2, y - 7 * scale_by), Vector2(base.x + w, y + 3), Vector2(base.x + w * 0.3, y + 8)])
		canvas.draw_colored_polygon(crown, Style.SILHOUETTE)
		canvas.draw_polyline(PackedVector2Array([crown[0], crown[1], crown[2]]), ink, 1.2, true)


func _draw_waterfall(canvas: CanvasItem, start: Vector2) -> void:
	for k in 5:
		var x := start.x + k * 3.0
		canvas.draw_line(Vector2(x, start.y), Vector2(x + 2, start.y + WATERFALL_LENGTH), Color(Style.INK, 0.10), 2.0, true)
	for k in 14:
		var y := fmod(seconds * 110.0 + k * 41.0, WATERFALL_LENGTH)
		var x := start.x + float(k % 5) * 3.0 + y * 0.006
		canvas.draw_line(Vector2(x, start.y + y), Vector2(x, start.y + y + 18), Color(Style.INK, 0.35 * (1.0 - y / WATERFALL_LENGTH)), 1.5, true)
	Style.draw_glow(canvas, start + Vector2(6, WATERFALL_LENGTH), 60, Style.INK, 0.5)


func _draw_pavilion(canvas: CanvasItem, base: Vector2) -> void:
	var fill := Style.SILHOUETTE
	var line := Color(Style.INK, 0.55)
	var flicker := 0.9 + 0.1 * sin(seconds * 6.0) * sin(seconds * 2.3)
	# Platform.
	canvas.draw_rect(Rect2(base.x - 90, base.y - 14, 180, 14), fill)
	canvas.draw_rect(Rect2(base.x - 90, base.y - 14, 180, 14), line, false, 1.2)
	# Ground floor: columns and a lit doorway.
	var floor_top := base.y - 70
	canvas.draw_rect(Rect2(base.x - 70, floor_top, 140, 56), fill)
	for x: float in [-64.0, -22.0, 22.0, 64.0]:
		canvas.draw_line(Vector2(base.x + x, floor_top), Vector2(base.x + x, base.y - 14), line, 2.0, true)
	canvas.draw_rect(Rect2(base.x - 16, floor_top + 14, 32, 42), Color(Style.GOLD, 0.55 * flicker))
	Style.draw_glow(canvas, Vector2(base.x, floor_top + 34), 120, Style.GOLD, 0.9 * flicker)
	_draw_roof(canvas, Vector2(base.x, floor_top), 190, 46, fill, line)
	# Upper floor, its roof and the finial.
	var upper_top := floor_top - 84
	canvas.draw_rect(Rect2(base.x - 40, upper_top + 4, 80, 40), fill)
	canvas.draw_rect(Rect2(base.x - 40, upper_top + 4, 80, 40), line, false, 1.2)
	canvas.draw_rect(Rect2(base.x - 10, upper_top + 14, 20, 22), Color(Style.GOLD, 0.6 * flicker))
	_draw_roof(canvas, Vector2(base.x, upper_top + 4), 120, 40, fill, line)
	canvas.draw_line(Vector2(base.x, upper_top - 36), Vector2(base.x, upper_top - 62), line, 2.0, true)
	canvas.draw_circle(Vector2(base.x, upper_top - 64), 4.0, line)
	# Lanterns hanging from the eaves, swaying.
	for side: float in [-1.0, 1.0]:
		var hook := Vector2(base.x + side * 96, floor_top - 12)
		var lantern := hook + Vector2(sin(seconds * 1.4 + side) * 2.0, 26)
		canvas.draw_line(hook, lantern, Color(line, 0.4), 1.0, true)
		Style.draw_glow(canvas, lantern, 38, Style.GOLD, 1.3 * flicker)
		canvas.draw_rect(Rect2(lantern - Vector2(5, 7), Vector2(10, 14)), Color(Style.EMBER.lerp(Style.GOLD, 0.5), 0.95))


## A curved roof with upturned eaves, its eave line centred on [param at].
func _draw_roof(canvas: CanvasItem, at: Vector2, width: float, height: float, fill: Color, line: Color) -> void:
	var half := width * 0.5
	var left_tip := at + Vector2(-half * 1.12, -height * 0.42)
	var right_tip := at + Vector2(half * 1.12, -height * 0.42)
	var ridge_left := at + Vector2(-half * 0.42, -height)
	var ridge_right := at + Vector2(half * 0.42, -height)
	var points := PackedVector2Array()
	# The slopes sag between the ridge and the tips.
	for step in range(9):
		var t := step / 8.0
		points.append(left_tip.lerp(ridge_left, t) + Vector2(0, sin(t * PI) * height * 0.16))
	points.append(ridge_right)
	for step in range(1, 9):
		var t := step / 8.0
		points.append(ridge_right.lerp(right_tip, t) + Vector2(0, sin(t * PI) * height * 0.16))
	# The eave line curls up at both ends, which are the tips already placed.
	for step in range(1, 8):
		var x := lerpf(half * 1.12, -half * 1.12, step / 8.0)
		points.append(at + Vector2(x, -pow(absf(x) / (half * 1.12), 3.0) * height * 0.42))
	canvas.draw_colored_polygon(points, fill)
	var outline := points.duplicate()
	outline.append(points[0])
	canvas.draw_polyline(outline, line, 1.5, true)
	canvas.draw_line(ridge_left + Vector2(-6, 0), ridge_right + Vector2(6, 0), line, 2.0, true)


## A crane seen from afar: a body and two wings that beat.
func _draw_crane(canvas: CanvasItem, at: Vector2, size_by: float, beat: float, colour: Color) -> void:
	var wing := sin(beat) * 0.6
	var left := PackedVector2Array([at + Vector2(-size_by, -size_by * wing), at + Vector2(-size_by * 0.45, -size_by * (0.25 + wing * 0.5)), at])
	var right := PackedVector2Array([at, at + Vector2(size_by * 0.45, -size_by * (0.25 + wing * 0.5)), at + Vector2(size_by, -size_by * wing)])
	canvas.draw_polyline(left, colour, 1.6, true)
	canvas.draw_polyline(right, colour, 1.6, true)
	canvas.draw_line(at + Vector2(-size_by * 0.2, 0), at + Vector2(size_by * 0.55, size_by * 0.08), colour, 1.4, true)


class _Layer:
	extends Control
	var scenery: TitleScenery
	var depth := 0

	func _draw() -> void:
		scenery.draw_layer(self, depth)
