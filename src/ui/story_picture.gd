class_name StoryPicture
extends Control
## The painted scene of a story page, made of layers (assets/story/layers/,
## cut by tools/art/cut_story_layers.py) and shown through a window that
## travels slowly over it while the page is read, as when a manhwa is read on
## a phone. The plate behind moves slower than the figures before it, so the
## scene has depth; the lamps light one by one and flicker, the rain falls and
## the fog drifts at the funeral, a hand gives the lamp its qi and it lights,
## the ancient flame leans and lets a spark go into the new lamp, and at night
## that spark comes out and speaks.
##
## Everything that moves is a function of the time the page has been shown,
## so it can be tested.

const FOLDER := "res://assets/story/layers/"
## Every scene was painted at this size; every place below is in its pixels,
## whatever the size of the files.
const PAINTING := Vector2(756, 1344)
## How long the view takes to travel from where a page starts to where it
## ends, and how long a new page takes to come out of the dark.
const PAN_SECONDS := 14.0
const FADE_SECONDS := 0.7

## The plate of each scene: the painting behind everything.
const PLATES: Dictionary[String, String] = {
	"funeral": "funeral_valley",
	"hall_heir": "hall_dark",
	"hall": "hall_dark",
	"qi_lamp": "lamp_dark",
	"old_lamp": "altar",
	"night": "hall_night",
	"shen_messenger": "gate",
}
## The figures before the plate, in the order drawn: the piece, where it
## stands in the painting, how near it is (1 moves with the plate, more moves
## more as the view travels, so it seems nearer) and the light it is in.
const FIGURES: Dictionary[String, Array] = {
	"funeral": [["mourners", Rect2(6, 596, 660, 455), 1.12, Color(0.94, 0.95, 0.97)]],
	"hall_heir": [["heir", Rect2(238, 860, 280, 851), 1.18, Color(0.8, 0.78, 0.75)]],
	"shen_messenger": [["guards", Rect2(408, 690, 115, 180), 1.03, Color(0.86, 0.87, 0.9)],
			["messenger", Rect2(256, 612, 177, 452), 1.08, Color(0.92, 0.93, 0.95)],
			["heir", Rect2(456, 960, 197, 600), 1.2, Color(0.9, 0.91, 0.93)]],
}

## The lights of the hall, in hall_lights.json: the first is the ancient
## lamp on the altar, the rest the lamps of the living.
const OLD_LIGHT := 0
## How long after the hall shows its first lamp lights, and each next.
const LIGHTS_FROM := 0.6
const LIGHTS_EACH := 0.32
const LIGHT_SECONDS := 1.2
## Where the flames stand in each scene, in the painting.
const HALL_OLD_FIRE := Vector2(377, 570)
const HALL_HEAD_FIRE := Vector2(377, 793)
const ALTAR_OLD_FIRE := Vector2(378, 496)
const ALTAR_HEAD_FIRE := Vector2(378, 1012)
const NIGHT_HEAD_FIRE := Vector2(378, 757)
const LAMP_WICK := Vector2(195, 860)

## The ancient flame, its size in the painting at the altar and in the hall.
const OLD_FLAME_SIZE := Vector2(30, 72)
const HALL_FLAME_SIZE := Vector2(14, 34)
## How far the ancient flame leans when it leans toward the new lamp.
const LEAN_ANGLE := 0.28
const LEAN_SECONDS := 2.4

## The hand and its qi: the hand comes in from the side, the qi flows down
## from its palm, and the lamp lights when it arrives.
## Where the hand rests: its box in hand.json, cut from the lamp painted
## with it (a test keeps them equal).
const HAND_RECT := Rect2(233.5, 449.0, 522.5, 402.0)
const HAND_FROM := Vector2(300, 30)
const HAND_SECONDS := 1.2
const QI_FROM := 0.8
const QI_SECONDS := 2.6
const QI_LIGHTS_AT := 2.8
const QI_PATH: Array[Vector2] = [Vector2(266, 502), Vector2(246, 566), Vector2(224, 640), Vector2(208, 720), Vector2(197, 800), Vector2(195, 852)]
const QI_MOTES := 14
const LAMP_FLAME_SIZE := Vector2(34, 84)

## The spark at the altar: it leaves the ancient flame once it leans, and
## goes down into the new lamp; at night it comes out of the new lamp and
## floats beside the one kneeling.
const SPARK_LEAVES_AT := 2.8
const SPARK_FLIGHT := 1.6
const NIGHT_SPARK_AT := 1.0
const NIGHT_SPARK_TO := Vector2(470, 640)
const NIGHT_FIRST_LINE_AT := 2.4
const NIGHT_LINE_GAP := 0.5

## The funeral.
const RAIN_DROPS := 110
const RAIN_SECONDS := 0.9
const RAIN_SLANT := 0.18
const INCENSE_TIP := Vector2(390, 621)
const SMOKE_PUFFS := 9
const SMOKE_SECONDS := 6.0
const SMOKE_RISE := 130.0
## The mist (fog.png) drifting over the valley: where its band lies in the
## painting, how long it takes to drift its own width, and how thick it is.
const FOG_BAND := Rect2(0, 330, 756, 300)
const FOG_SECONDS := 60.0
const FOG_THICKNESS: Dictionary[String, float] = {"funeral": 0.55, "shen_messenger": 0.4}
## At the gate the rain stops while the page is read.
const RAIN_STOPS_SECONDS := 7.0

## How tall the fade into the page below is, in points of the control.
const FADE_EDGE := 90.0

var picture := ""
## How the page wants the lamps: the new lamp lit or not, the ancient one.
var lamp: StoryPage.Lamp = StoryPage.Lamp.OUT
var old_lamp: StoryPage.OldLamp = StoryPage.OldLamp.HIDDEN
var pan := Vector2(0.5, 0.5)
var zoom := Vector2(1.0, 1.0)
## The rain's sound, in res://assets/sounds/.
const RAIN_SOUND := "story_rain"
## How loud the rain is at its hardest, as a share of full: soft, far under
## the words (Orlando found it far too loud).
const RAIN_VOLUME := 0.12
## What the spark says on this page.
var spark_lines: Array[String] = []
## Seconds since the page was shown.
var seconds := 0.0
## The guide spark, over the picture.
var spark: GuideSpark

# The lamps change a little at a time, so it is seen happening.
var _lit := 0.0
var _lean := 0.0
var _textures: Dictionary[String, Texture2D] = {}
var _lights: Array[Rect2] = []
var _spark_started := false
# The new lamp crackled as it caught, on this page.
var _crackled := false
var _next_line := 0
var _line_at := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	spark = GuideSpark.new()
	spark.visible = false
	add_child(spark)
	spark.hushed.connect(_on_hushed)


func _process(delta: float) -> void:
	seconds += delta
	_lit = move_toward(_lit, 1.0 if lamp_wanted(picture, lamp, seconds) else 0.0, delta / LIGHT_SECONDS)
	_lean = move_toward(_lean, 1.0 if old_lamp == StoryPage.OldLamp.LEANING else 0.0, delta / LEAN_SECONDS)
	_move_spark()
	_sound()
	queue_redraw()


## Shows a page from its start: the view goes back to where the page begins
## and the scene comes out of the dark. The lamps keep how they were and
## change from there, unless [param settle] says to show them as they end.
func show_page(page: StoryPage, settle: bool = false) -> void:
	picture = page.picture
	lamp = page.lamp
	old_lamp = page.old_lamp
	pan = page.pan
	zoom = page.zoom
	spark_lines = page.spark
	seconds = 0.0
	if settle:
		_lit = 1.0 if lamp_wanted(picture, lamp, INF) else 0.0
		_lean = 1.0 if old_lamp == StoryPage.OldLamp.LEANING else 0.0
	if picture == "qi_lamp":
		_lit = 0.0
	_spark_started = false
	_crackled = false
	_next_line = 0
	if spark != null:
		spark.hush()
		spark.visible = false
	queue_redraw()


func lit() -> float:
	return _lit


func lean() -> float:
	return _lean


## Whether the new lamp should be burning at a moment of a page: where the
## hand gives it qi, only once the qi has reached it.
static func lamp_wanted(scene: String, page_lamp: StoryPage.Lamp, time: float) -> bool:
	if page_lamp != StoryPage.Lamp.LIT:
		return false
	return scene != "qi_lamp" or time >= QI_LIGHTS_AT


## The texture of a piece of the story (a plate, a light or a figure).
func texture(piece: String) -> Texture2D:
	if not _textures.has(piece):
		var path := FOLDER + piece + ".jpg"
		if not ResourceLoader.exists(path):
			path = FOLDER + piece + ".png"
		_textures[piece] = load(path)
	return _textures[piece]


## The boxes of the hall's lights, in the painting: the ancient lamp first.
func hall_lights() -> Array[Rect2]:
	if _lights.is_empty():
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(FOLDER + "hall_lights.json"))
		for box: Variant in raw:
			_lights.append(Rect2(box[0], box[1], box[2], box[3]))
		_lights.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.get_area() > b.get_area())
	return _lights


## How lit one of the hall's lamps of the living is, 0 to 1: in the hall
## they light one after another, before the heir they all burn.
static func light_share(scene: String, index: int, time: float) -> float:
	if scene == "hall_heir":
		return 1.0
	if scene != "hall":
		return 0.0
	return clampf((time - LIGHTS_FROM - LIGHTS_EACH * (index - 1)) / LIGHT_SECONDS, 0.0, 1.0)


## How dark the picture still is as a page comes out of the dark: 1 when it
## is shown, 0 once it has come out.
static func darkness(time: float) -> float:
	return 1.0 - clampf(time / FADE_SECONDS, 0.0, 1.0)


## How far along its travel the view is, eased so it starts and stops softly.
static func travel(time: float) -> float:
	var share := clampf(time / PAN_SECONDS, 0.0, 1.0)
	return share * share * (3.0 - 2.0 * share)


## The part of the painting shown, in its pixels, for a view of the given
## size at a moment: as wide as the zoom allows, centred across, and as far
## down as the travel says. It never leaves the painting.
static func view_rect(view_size: Vector2, page_pan: Vector2, page_zoom: Vector2, time: float) -> Rect2:
	if view_size.x <= 0.0 or view_size.y <= 0.0:
		return Rect2(Vector2.ZERO, PAINTING)
	var along := travel(time)
	var close := lerpf(page_zoom.x, page_zoom.y, along)
	var width := PAINTING.x / close
	var height := width * view_size.y / view_size.x
	if height > PAINTING.y:
		height = PAINTING.y
		width = height * view_size.x / view_size.y
	var top := lerpf(page_pan.x, page_pan.y, along) * (PAINTING.y - height)
	return Rect2(Vector2((PAINTING.x - width) / 2.0, top), Vector2(width, height))


func current_view() -> Rect2:
	return view_rect(size, pan, zoom, seconds)


## Where a point of the painting is drawn in this control.
func to_screen(point: Vector2) -> Vector2:
	var view := current_view()
	return (point - view.position) * (size.x / view.size.x)


## How far, in points of the control, something of the given nearness is
## pushed past where the plate puts it: the view has travelled, and what is
## nearer slides further.
func depth_shift(nearness: float) -> Vector2:
	var start := view_rect(size, pan, zoom, 0.0)
	var now := current_view()
	return -(now.position - start.position) * (nearness - 1.0) * (size.x / now.size.x)


## Where the hand is at a moment, as an offset from where it rests: it comes
## in from the side and stops softly.
static func hand_offset(time: float) -> Vector2:
	var share := clampf(time / HAND_SECONDS, 0.0, 1.0)
	share = 1.0 - pow(1.0 - share, 3.0)
	return HAND_FROM * (1.0 - share)


## How much of the qi is flowing at a moment, 0 to 1: it starts once the
## hand is there and fades when the lamp has lit.
static func qi_strength(time: float) -> float:
	var rising := clampf((time - QI_FROM) / 0.6, 0.0, 1.0)
	var falling := 1.0 - clampf((time - QI_LIGHTS_AT - 0.4) / 0.8, 0.0, 1.0)
	return rising * falling


## A point along the thread of qi, from the palm (0) to the wick (1).
static func qi_point(share: float) -> Vector2:
	var along := clampf(share, 0.0, 1.0) * (QI_PATH.size() - 1)
	var index := mini(int(along), QI_PATH.size() - 2)
	var part := along - index
	return QI_PATH[index].lerp(QI_PATH[index + 1], part * part * (3.0 - 2.0 * part))


## A mote of qi at a moment: how far down the thread it is, 0 to 1.
static func qi_mote(index: int, time: float) -> float:
	return fposmod(time / QI_SECONDS + float(index) / QI_MOTES, 1.0)


## A rain drop at a moment: where its streak starts, in the painting. Each
## drop falls through the whole picture and comes back at the top.
static func rain_drop(index: int, time: float) -> Vector2:
	var seed_x := fposmod(sin(index * 12.9898) * 43758.5453, 1.0)
	var seed_t := fposmod(sin(index * 78.233) * 12543.123, 1.0)
	var fall := fposmod(time / RAIN_SECONDS + seed_t, 1.0)
	var y := fall * (PAINTING.y + 80.0) - 60.0
	var x := fposmod(seed_x * (PAINTING.x + 200.0) - 100.0 + y * RAIN_SLANT, PAINTING.x + 200.0) - 100.0
	return Vector2(x, y)


## How hard it rains on a scene at a moment, 0 to 1.
static func rain_strength(scene: String, time: float) -> float:
	match scene:
		"funeral":
			return 1.0
		"shen_messenger":
			return 1.0 - clampf(time / RAIN_STOPS_SECONDS, 0.0, 1.0)
	return 0.0


## A puff of incense smoke at a moment: where it is and how strong, 0 to 1.
static func smoke_puff(index: int, time: float) -> Dictionary:
	var age := fposmod(time / SMOKE_SECONDS + float(index) / SMOKE_PUFFS, 1.0)
	var sway := sin(age * TAU * 1.3 + index) * 14.0 * age
	return {
		"at": INCENSE_TIP + Vector2(sway, -age * SMOKE_RISE),
		"strength": sin(age * PI) * 0.55,
		"size": lerpf(5.0, 22.0, age),
	}


## How far the mist has drifted at a moment, in the painting: from 0 to the
## band's width, and then again, as it repeats.
static func fog_drift(time: float) -> float:
	return fposmod(time / FOG_SECONDS, 1.0) * FOG_BAND.size.x


# --- the spark ---------------------------------------------------------------

func _move_spark() -> void:
	if spark == null or size.x <= 0.0:
		return
	match picture:
		"old_lamp":
			if not _spark_started and seconds >= SPARK_LEAVES_AT and old_lamp == StoryPage.OldLamp.LEANING:
				_spark_started = true
				SoundBoard.cue("spark_chime")
				spark.visible = true
				spark.place_at(to_screen(ALTAR_OLD_FIRE))
				spark.fly_to(to_screen(ALTAR_HEAD_FIRE), SPARK_FLIGHT)
			if _spark_started and not spark.flying and spark.visible:
				spark.visible = false
		"night":
			if not _spark_started and seconds >= NIGHT_SPARK_AT:
				_spark_started = true
				SoundBoard.cue("spark_chime")
				spark.visible = true
				spark.place_at(to_screen(NIGHT_HEAD_FIRE))
				spark.fly_to(to_screen(NIGHT_SPARK_TO), SPARK_FLIGHT)
				_line_at = NIGHT_FIRST_LINE_AT
			if _spark_started and not spark.speaking and _next_line < spark_lines.size() \
					and seconds >= _line_at:
				spark.say(spark_lines[_next_line], INF)
				_next_line += 1


# The rain under the scene as hard as it falls, and the crackle of the new
# lamp the moment the qi reaches it.
func _sound() -> void:
	var rain := rain_strength(picture, seconds) if is_visible_in_tree() else 0.0
	SoundBoard.ambient(RAIN_SOUND, rain * RAIN_VOLUME)
	if picture == "qi_lamp" and not _crackled and lamp_wanted(picture, lamp, seconds):
		_crackled = true
		SoundBoard.cue("lamp_crackle")


func _exit_tree() -> void:
	SoundBoard.ambient("", 0.0)


## A touch on the page, for what the spark says: each line stays until a
## touch moves it on, so it can be read at ease. Returns true when the touch
## was for the spark (the page must not turn); false once its last line is
## out, or on a page where it says nothing.
func take_touch() -> bool:
	if picture != "night" or spark_lines.is_empty() or spark == null:
		return false
	if not _spark_started:
		# Not out yet: it comes out now and speaks right away.
		seconds = maxf(seconds, NIGHT_SPARK_AT)
		_move_spark()
	if _next_line >= spark_lines.size():
		return false
	if spark.speaking:
		spark.hush()
	spark.say(spark_lines[_next_line], INF)
	_next_line += 1
	return true


## How many of the spark's lines have been said on this page.
func lines_said() -> int:
	return _next_line


func _on_hushed() -> void:
	_line_at = seconds + NIGHT_LINE_GAP


## How bright the new lamp flares as the spark goes into it, 0 to 1.
func flare() -> float:
	if picture != "old_lamp" or not _spark_started:
		return 0.0
	var since := seconds - SPARK_LEAVES_AT - SPARK_FLIGHT
	if since < 0.0:
		return 0.0
	return clampf(1.0 - since / 1.4, 0.0, 1.0)


# --- drawing -------------------------------------------------------------------

func _draw() -> void:
	if picture.is_empty() or not PLATES.has(picture) or size.x <= 0.0 or size.y <= 0.0:
		return
	var view := current_view()
	var scale := size.x / view.size.x
	var plate := texture(PLATES[picture])
	var texels := plate.get_width() / PAINTING.x
	draw_texture_rect_region(plate, Rect2(Vector2.ZERO, size), Rect2(view.position * texels, view.size * texels))
	match picture:
		"hall", "hall_heir":
			_draw_hall(scale)
		"qi_lamp":
			_draw_qi(scale)
		"old_lamp":
			_draw_altar(scale)
		"night":
			_draw_night(scale)
	_draw_fog()
	_draw_figures()
	match picture:
		"funeral":
			_draw_funeral(scale)
	_draw_rain(scale)
	var edge_top := maxf(size.y - FADE_EDGE, 0.0)
	draw_polygon(
		PackedVector2Array([Vector2(0, edge_top), Vector2(size.x, edge_top), size, Vector2(0, size.y)]),
		PackedColorArray([Color(Style.NIGHT, 0.0), Color(Style.NIGHT, 0.0), Style.NIGHT, Style.NIGHT]))
	var dark := darkness(seconds)
	if dark > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, dark))


func _screen_rect(box: Rect2, shift: Vector2 = Vector2.ZERO) -> Rect2:
	return Rect2(to_screen(box.position) + shift, box.size * (size.x / current_view().size.x))


func _draw_figures() -> void:
	for figure: Array in FIGURES.get(picture, []):
		var piece: String = figure[0]
		draw_texture_rect(texture(piece), _screen_rect(figure[1], depth_shift(figure[2])), false, figure[3])


## A part of a light layer drawn over the plate, as lit as asked.
func _draw_light(layer: String, box: Rect2, amount: float) -> void:
	if amount <= 0.0:
		return
	var lights := texture(layer)
	var texels := lights.get_width() / PAINTING.x
	draw_texture_rect_region(lights, _screen_rect(box), Rect2(box.position * texels, box.size * texels),
			Color(1, 1, 1, clampf(amount, 0.0, 1.0)))


## A flame standing on its foot: it breathes, and leans by the given angle.
func _draw_flame(piece: String, foot: Vector2, flame_size: Vector2, scale: float, angle: float = 0.0, stretch: float = 1.0) -> void:
	var breath := 1.0 + 0.05 * sin(seconds * 2.3 + foot.x)
	draw_set_transform(to_screen(foot), angle, Vector2(1.0, breath * stretch))
	var drawn := flame_size * scale
	draw_texture_rect(texture(piece), Rect2(Vector2(-drawn.x / 2.0, -drawn.y), drawn), false)
	draw_set_transform(Vector2.ZERO)


func _draw_hall(scale: float) -> void:
	var lights := hall_lights()
	for index in range(1, lights.size()):
		var share := light_share(picture, index, seconds)
		if share <= 0.0:
			continue
		var flicker := SoulLamp.flicker(seconds + index * 1.7)
		_draw_light("hall_lights", lights[index], share * (0.7 + 0.3 * flicker))
		Style.draw_glow(self, to_screen(lights[index].get_center()), 26.0 * scale, Style.GOLD, 0.45 * share * flicker)
	if old_lamp == StoryPage.OldLamp.HIDDEN:
		return
	_draw_light("hall_lights", lights[OLD_LIGHT], 0.85 + 0.15 * SoulLamp.flicker(seconds + 3.1))
	_draw_flame("flame_old", HALL_OLD_FIRE + Vector2(0, 6), HALL_FLAME_SIZE, scale)
	Style.draw_glow(self, to_screen(HALL_OLD_FIRE), 40.0 * scale, Color(1.0, 0.95, 0.82), 0.5 * SoulLamp.flicker(seconds + 3.1))


func _draw_qi(scale: float) -> void:
	_draw_light("lamp_lights", Rect2(Vector2.ZERO, PAINTING), _lit)
	if _lit > 0.0:
		var flicker := SoulLamp.flicker(seconds)
		_draw_flame("flame_lamp", LAMP_WICK, LAMP_FLAME_SIZE * (0.6 + 0.4 * _lit), scale)
		Style.draw_glow(self, to_screen(LAMP_WICK - Vector2(0, 30)), 90.0 * scale, Style.GOLD, 0.6 * _lit * flicker)
	var hand := HAND_RECT
	hand.position += hand_offset(seconds)
	draw_texture_rect(texture("hand"), _screen_rect(hand), false)
	var strength := qi_strength(seconds)
	if strength <= 0.0:
		return
	for index in QI_MOTES:
		var share := qi_mote(index, seconds)
		var at := qi_point(share) + Vector2(sin(seconds * 3.0 + index) * 4.0, 0.0)
		Style.draw_glow(self, to_screen(at), 7.0 * scale, Style.GOLD, sin(share * PI) * 0.9 * strength)


func _draw_altar(scale: float) -> void:
	var flicker := SoulLamp.flicker(seconds + 3.1)
	# Behind the flame its light on the stone, then the flame bowing toward
	# the new lamp below it: tilted a little and lower, as one who bows.
	Style.draw_glow(self, to_screen(ALTAR_OLD_FIRE), 90.0 * scale, Color(1.0, 0.93, 0.78), 1.3 * flicker)
	_draw_flame("flame_old", ALTAR_OLD_FIRE + Vector2(0, 26), OLD_FLAME_SIZE, scale,
			_lean * LEAN_ANGLE, 1.0 - 0.22 * _lean)
	Style.draw_glow(self, to_screen(ALTAR_OLD_FIRE + Vector2(0, 8)), 26.0 * scale, Color(1.0, 0.98, 0.92), 1.4 * flicker)
	if lamp == StoryPage.Lamp.LIT:
		var burst := flare()
		_draw_flame("flame_lamp", ALTAR_HEAD_FIRE, Vector2(22, 54) * (1.0 + 0.5 * burst), scale)
		Style.draw_glow(self, to_screen(ALTAR_HEAD_FIRE - Vector2(0, 20)), (60.0 + 80.0 * burst) * scale,
				Style.GOLD, 0.5 * SoulLamp.flicker(seconds) + burst)


## At night the new lamp only glows in its glass: what burns in it is the
## spark, and it comes out.
func _draw_night(scale: float) -> void:
	if lamp != StoryPage.Lamp.LIT:
		return
	Style.draw_glow(self, to_screen(NIGHT_HEAD_FIRE), 34.0 * scale, Style.GOLD, 0.3 * SoulLamp.flicker(seconds))


## The mist drifting over the valley, behind the figures: two copies side
## by side, so it never runs out.
func _draw_fog() -> void:
	var thickness: float = FOG_THICKNESS.get(picture, 0.0)
	if thickness <= 0.0:
		return
	var fog := texture("fog")
	var drift := fog_drift(seconds)
	for copy in 2:
		var box := FOG_BAND
		box.position.x += drift - FOG_BAND.size.x * copy
		draw_texture_rect(fog, _screen_rect(box), false, Color(1, 1, 1, thickness))


func _draw_funeral(scale: float) -> void:
	for index in SMOKE_PUFFS:
		var puff := smoke_puff(index, seconds)
		Style.draw_glow(self, to_screen(puff["at"]), puff["size"] * scale, Color(0.92, 0.93, 0.95), puff["strength"])


func _draw_rain(scale: float) -> void:
	var strength := rain_strength(picture, seconds)
	if strength <= 0.0:
		return
	var streak := Vector2(RAIN_SLANT, 1.0).normalized() * 22.0
	var drops := int(RAIN_DROPS * strength)
	for index in drops:
		var start := to_screen(rain_drop(index, seconds))
		draw_line(start, start + streak * scale, Color(0.85, 0.9, 1.0, 0.42 * strength), maxf(1.5, scale * 1.2))
