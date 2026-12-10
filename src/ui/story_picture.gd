class_name StoryPicture
extends Control
## The painted picture of a story page (assets/story/, cut by
## tools/art/cut_story.py), shown through a window that travels slowly over
## it while the page is read, as when a manhwa is read on a phone, and with
## what moves in it drawn on top: the rain and the incense at the funeral,
## the lit lanterns of the hall, the ancient flame and the lamp of the head
## of the family, the qi that lights it, and the account on the Shen scroll.
##
## Everything that moves is a function of the time the page has been shown,
## so it can be tested.

const FOLDER := "res://assets/story/"
## The pictures were painted at this size; every place below is in its
## pixels, whatever the size of the files.
const PAINTING := Vector2(756, 1344)
## How long the view takes to travel from where a page starts to where it
## ends, and how long a new page takes to come out of the dark.
const PAN_SECONDS := 14.0
const FADE_SECONDS := 0.7

## The window of the ancient lamp and the lantern of the head of the family.
## The same boxes are in tools/art/cut_story.py: a test keeps them equal.
const OLD_FLAME_BOX := Rect2(362, 562, 32, 40)
const HEAD_BOX := Rect2(348, 705, 62, 95)
## Where the ancient flame stands on its wick, inside its box, as a share.
const FLAME_FOOT := Vector2(0.5, 0.72)
## How far the ancient flame leans when it leans toward the new lamp.
const LEAN_ANGLE := 0.42
const LEAN_SECONDS := 2.4
const LIGHT_SECONDS := 1.2

## The lanterns that burn in each picture of the hall, where their fire is.
const LIT_LANTERNS: Dictionary[String, Array] = {
	"hall": [Vector2(272, 701), Vector2(483, 702), Vector2(416, 818), Vector2(594, 851), Vector2(81, 906)],
	"hall_heir": [Vector2(272, 700), Vector2(483, 703), Vector2(417, 819), Vector2(592, 851), Vector2(81, 906)],
}
const OLD_FIRE := Vector2(378, 580)
const HEAD_FIRE := Vector2(379, 752)

## The funeral.
const RAIN_DROPS := 110
const RAIN_SECONDS := 0.9
const RAIN_SLANT := 0.18
const INCENSE_TIP := Vector2(390, 621)
const SMOKE_PUFFS := 9
const SMOKE_SECONDS := 6.0
const SMOKE_RISE := 130.0

## The qi that lights the lamp: from the palm down into the flame.
const QI_PATH: Array[Vector2] = [Vector2(382, 352), Vector2(398, 430), Vector2(372, 520), Vector2(386, 640), Vector2(378, 760), Vector2(376, 842)]
const QI_MOTES := 14
const QI_SECONDS := 3.2
const QI_FLAME := Vector2(376, 848)

## The account on the Shen scroll: columns of ink and a red seal.
const SCROLL := Rect2(260, 814, 54, 86)
const SCROLL_COLUMNS := 5
const SEAL_RED := Color("a3241c")
const INK := Color("2b2420")

## How tall the fade into the page below is, in points of the control.
const FADE_EDGE := 90.0

## Motes of light between the ancient flame and the new lamp.
const BOND_MOTES := 8
const BOND_SECONDS := 3.0

var picture := ""
## How the page wants the lamps: the new lamp lit or not, the ancient one.
var lamp: StoryPage.Lamp = StoryPage.Lamp.OUT
var old_lamp: StoryPage.OldLamp = StoryPage.OldLamp.HIDDEN
var pan := Vector2(0.5, 0.5)
var zoom := Vector2(1.0, 1.0)
## Seconds since the page was shown.
var seconds := 0.0

# The lamps change a little at a time, so it is seen happening.
var _lit := 0.0
var _lean := 0.0
var _textures: Dictionary[String, Texture2D] = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


func _process(delta: float) -> void:
	seconds += delta
	_lit = move_toward(_lit, 1.0 if lamp == StoryPage.Lamp.LIT else 0.0, delta / LIGHT_SECONDS)
	_lean = move_toward(_lean, 1.0 if old_lamp == StoryPage.OldLamp.LEANING else 0.0, delta / LEAN_SECONDS)
	queue_redraw()


## Shows a page from its start: the view goes back to where the page begins
## and the picture comes out of the dark. The lamps keep how they were and
## change from there, unless [param settle] says to show them as they end.
func show_page(page: StoryPage, settle: bool = false) -> void:
	picture = page.picture
	lamp = page.lamp
	old_lamp = page.old_lamp
	pan = page.pan
	zoom = page.zoom
	seconds = 0.0
	if settle:
		_lit = 1.0 if lamp == StoryPage.Lamp.LIT else 0.0
		_lean = 1.0 if old_lamp == StoryPage.OldLamp.LEANING else 0.0
	queue_redraw()


func lit() -> float:
	return _lit


func lean() -> float:
	return _lean


## The texture of a piece of the story (a picture or a cut piece).
func texture(piece: String) -> Texture2D:
	if not _textures.has(piece):
		var path := FOLDER + piece + (".png" if piece in ["old_flame", "old_window", "head_lit"] else ".jpg")
		_textures[piece] = load(path)
	return _textures[piece]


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


## A rain drop at a moment: where its streak starts, in the painting. Each
## drop falls through the whole picture and comes back at the top.
static func rain_drop(index: int, time: float) -> Vector2:
	var seed_x := fposmod(sin(index * 12.9898) * 43758.5453, 1.0)
	var seed_t := fposmod(sin(index * 78.233) * 12543.123, 1.0)
	var fall := fposmod(time / RAIN_SECONDS + seed_t, 1.0)
	var y := fall * (PAINTING.y + 80.0) - 60.0
	var x := fposmod(seed_x * (PAINTING.x + 200.0) - 100.0 + y * RAIN_SLANT, PAINTING.x + 200.0) - 100.0
	return Vector2(x, y)


## A puff of incense smoke at a moment: where it is and how strong, 0 to 1.
static func smoke_puff(index: int, time: float) -> Dictionary:
	var age := fposmod(time / SMOKE_SECONDS + float(index) / SMOKE_PUFFS, 1.0)
	var sway := sin(age * TAU * 1.3 + index) * 14.0 * age
	return {
		"at": INCENSE_TIP + Vector2(sway, -age * SMOKE_RISE),
		"strength": sin(age * PI) * 0.55,
		"size": lerpf(5.0, 22.0, age),
	}


## A point along the thread of qi, from the palm (0) to the flame (1).
static func qi_point(share: float) -> Vector2:
	var along := clampf(share, 0.0, 1.0) * (QI_PATH.size() - 1)
	var index := mini(int(along), QI_PATH.size() - 2)
	var part := along - index
	return QI_PATH[index].lerp(QI_PATH[index + 1], part * part * (3.0 - 2.0 * part))


## A mote of qi at a moment: how far down the thread it is, 0 to 1.
static func qi_mote(index: int, time: float) -> float:
	return fposmod(time / QI_SECONDS + float(index) / QI_MOTES, 1.0)


## The strokes of ink on the scroll: short vertical marks in columns, the
## same every time. Each is [from, to] in the painting.
static func scroll_strokes() -> Array[PackedVector2Array]:
	var dice := RandomNumberGenerator.new()
	dice.seed = 6060
	var strokes: Array[PackedVector2Array] = []
	var column_width := SCROLL.size.x / (SCROLL_COLUMNS + 1)
	for column in SCROLL_COLUMNS:
		var x := SCROLL.end.x - column_width * (column + 1)
		var y := SCROLL.position.y + 6.0
		var bottom := SCROLL.end.y - (26.0 if column == SCROLL_COLUMNS - 1 else 8.0)
		while y < bottom:
			var length := dice.randf_range(2.0, 6.0)
			var end := minf(y + length, bottom)
			strokes.append(PackedVector2Array([Vector2(x + dice.randf_range(-1.2, 1.2), y), Vector2(x + dice.randf_range(-1.2, 1.2), end)]))
			y = end + dice.randf_range(1.5, 3.5)
	return strokes


## Where the seal is stamped on the scroll.
static func seal_rect() -> Rect2:
	return Rect2(SCROLL.position + Vector2(6, SCROLL.size.y - 22), Vector2(14, 14))


func _draw() -> void:
	if picture.is_empty() or size.x <= 0.0 or size.y <= 0.0:
		return
	var view := current_view()
	var scale := size.x / view.size.x
	var whole := texture(picture)
	var texels := whole.get_width() / PAINTING.x
	draw_texture_rect_region(whole, Rect2(Vector2.ZERO, size), Rect2(view.position * texels, view.size * texels))
	match picture:
		"funeral":
			_draw_funeral(scale)
		"hall", "hall_heir":
			_draw_hall(scale)
		"qi_lamp":
			_draw_qi(scale)
		"shen_messenger":
			_draw_scroll(scale)
	var edge_top := maxf(size.y - FADE_EDGE, 0.0)
	draw_polygon(
		PackedVector2Array([Vector2(0, edge_top), Vector2(size.x, edge_top), size, Vector2(0, size.y)]),
		PackedColorArray([Color(Style.NIGHT, 0.0), Color(Style.NIGHT, 0.0), Style.NIGHT, Style.NIGHT]))
	var dark := darkness(seconds)
	if dark > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, dark))


func _draw_piece(piece: String, box: Rect2, alpha: float = 1.0) -> void:
	draw_texture_rect(texture(piece), Rect2(to_screen(box.position), box.size * (size.x / current_view().size.x)), false, Color(1, 1, 1, alpha))


func _draw_funeral(scale: float) -> void:
	for index in SMOKE_PUFFS:
		var puff := smoke_puff(index, seconds)
		Style.draw_glow(self, to_screen(puff["at"]), puff["size"] * scale, Color(0.92, 0.93, 0.95), puff["strength"])
	var streak := Vector2(RAIN_SLANT, 1.0).normalized() * 22.0
	for index in RAIN_DROPS:
		var start := to_screen(rain_drop(index, seconds))
		draw_line(start, start + streak * scale, Color(0.85, 0.9, 1.0, 0.42), maxf(1.5, scale * 1.2))


func _draw_hall(scale: float) -> void:
	for index in LIT_LANTERNS[picture].size():
		var fire: Vector2 = LIT_LANTERNS[picture][index]
		var light := SoulLamp.flicker(seconds + index * 1.7)
		Style.draw_glow(self, to_screen(fire), 30.0 * scale, Style.GOLD, 0.5 * light)
	if picture != "hall":
		return
	if _lit > 0.0:
		_draw_piece("head_lit", HEAD_BOX, _lit)
		Style.draw_glow(self, to_screen(HEAD_FIRE), 38.0 * scale, Style.GOLD, 0.6 * _lit * SoulLamp.flicker(seconds + 0.6))
	if old_lamp == StoryPage.OldLamp.HIDDEN:
		return
	_draw_piece("old_window", OLD_FLAME_BOX)
	var foot := OLD_FLAME_BOX.position + OLD_FLAME_BOX.size * FLAME_FOOT
	var breath := 1.0 + 0.04 * sin(seconds * 2.1)
	draw_set_transform(to_screen(foot), _lean * LEAN_ANGLE, Vector2(1.0, breath + 0.12 * _lean))
	var box_size := OLD_FLAME_BOX.size * scale
	var from_foot := -box_size * FLAME_FOOT
	draw_texture_rect(texture("old_flame"), Rect2(from_foot, box_size), false)
	draw_set_transform(Vector2.ZERO)
	Style.draw_glow(self, to_screen(OLD_FIRE), 26.0 * scale, Color(1.0, 0.95, 0.8), 0.45 * SoulLamp.flicker(seconds + 3.1))
	if _lean > 0.0:
		for index in BOND_MOTES:
			var share := fposmod(seconds / BOND_SECONDS + float(index) / BOND_MOTES, 1.0)
			var point := OLD_FIRE.lerp(HEAD_FIRE, share) + Vector2(sin(share * TAU + index) * 10.0, 0.0)
			Style.draw_glow(self, to_screen(point), 7.0 * scale, Style.GOLD, _lean * sin(share * PI))


func _draw_qi(scale: float) -> void:
	Style.draw_glow(self, to_screen(QI_FLAME), 48.0 * scale, Style.GOLD, 0.55 * SoulLamp.flicker(seconds))
	for index in QI_MOTES:
		var share := qi_mote(index, seconds)
		var at := qi_point(share) + Vector2(sin(seconds * 3.0 + index) * 4.0, 0.0)
		Style.draw_glow(self, to_screen(at), 6.0 * scale, Style.GOLD, sin(share * PI) * 0.9)


func _draw_scroll(scale: float) -> void:
	for stroke in scroll_strokes():
		draw_line(to_screen(stroke[0]), to_screen(stroke[1]), Color(INK, 0.75), maxf(1.0, scale * 1.4))
	var seal := seal_rect()
	draw_rect(Rect2(to_screen(seal.position), seal.size * scale), Color(SEAL_RED, 0.85))
	draw_rect(Rect2(to_screen(seal.position + Vector2(2, 2)), (seal.size - Vector2(4, 4)) * scale), Color(1, 0.9, 0.85, 0.5), false, maxf(1.0, scale * 0.8))
