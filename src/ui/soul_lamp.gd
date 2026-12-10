class_name SoulLamp
extends Control
## The official lamp of the game: a bronze lantern painted with AI (see docs
## 006-Arte-y-Sonido/003-arte-con-ia), cut by tools/art/cut_lamp.py. The unlit
## lantern is always drawn; the lit one is laid over it as strongly as the
## lamp burns, so lighting it is a fade with nothing moving. While it burns,
## a soft glow breathes behind it and the fire flickers a little.
##
## The lamp keeps its shape: it fits inside the control, centred, as tall as
## it can be.

const FOLDER := "res://assets/lamp/"
## Where the fire sits in the picture, as a share of its width and height.
const FIRE_AT := Vector2(0.5, 0.56)
## The glow behind the fire, as a share of the picture's height.
const GLOW_SIZE := 0.62
const GLOW_STRENGTH := 0.55
## How far the fire's light wanders, up and down from its plain brightness.
const FLICKER_LOW := 0.9
const FLICKER_HIGH := 1.06

## How much the lamp burns: 0 is out, 1 is fully lit.
var burning := 1.0:
	set(value):
		burning = clampf(value, 0.0, 1.0)
		queue_redraw()
## Seconds the fire has been flickering; it only runs while the lamp burns.
var seconds := 0.0

static var _unlit: Texture2D
static var _lit: Texture2D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if burning > 0.0:
		seconds += delta
		queue_redraw()


## The unlit and lit pictures, loaded once for every lamp.
static func unlit_picture() -> Texture2D:
	if _unlit == null:
		_unlit = load(FOLDER + "lamp_unlit.png")
	return _unlit


static func lit_picture() -> Texture2D:
	if _lit == null:
		_lit = load(FOLDER + "lamp_lit.png")
	return _lit


## How bright the fire is at a moment: between FLICKER_LOW and FLICKER_HIGH,
## made of slow waves that never line up, so it does not look like a beat.
static func flicker(time: float) -> float:
	var wave := 0.5 * sin(time * 7.3) + 0.3 * sin(time * 12.1 + 1.7) + 0.2 * sin(time * 3.1 + 0.4)
	return lerpf(FLICKER_LOW, FLICKER_HIGH, 0.5 + 0.5 * wave)


## Where the picture is drawn inside the control: as tall as fits, centred.
func picture_area() -> Rect2:
	var picture := unlit_picture().get_size()
	var scale := minf(size.x / picture.x, size.y / picture.y)
	var drawn := picture * scale
	return Rect2((size - drawn) / 2.0, drawn)


func _draw() -> void:
	var area := picture_area()
	if area.size.x <= 0.0 or area.size.y <= 0.0:
		return
	var light := flicker(seconds)
	if burning > 0.0:
		var fire := area.position + area.size * FIRE_AT
		Style.draw_glow(self, fire, area.size.y * GLOW_SIZE * (0.7 + 0.3 * burning), Style.GOLD, GLOW_STRENGTH * burning * light)
	draw_texture_rect(unlit_picture(), area, false)
	if burning > 0.0:
		draw_texture_rect(lit_picture(), area, false, Color(light, light, light, burning))
