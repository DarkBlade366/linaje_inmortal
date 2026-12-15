class_name StoryPage
extends RefCounted
## One page of story text, the picture shown above it, how the eye travels
## over that picture, and how the lamps look while it is read.

enum Lamp { OUT, LIT }
enum OldLamp { HIDDEN, STILL, LEANING }

const LAMP_KEYS: Array[String] = ["out", "lit"]
const OLD_LAMP_KEYS: Array[String] = ["hidden", "still", "leaning"]
## The painted scenes of the story, made of layers (assets/story/layers/).
const PICTURE_KEYS: Array[String] = ["funeral", "hall_heir", "hall", "qi_lamp", "old_lamp", "night", "shen_messenger"]
## How far the view may zoom in.
const ZOOM_MAX := 3.0

var text: String = ""
var lamp: Lamp = Lamp.OUT
var old_lamp: OldLamp = OldLamp.HIDDEN
var picture: String = ""
## Where the view starts and ends while the page is read: 0 is the top of
## the picture, 1 its bottom.
var pan := Vector2(0.5, 0.5)
## How close the view starts and ends: 1 shows the whole width.
var zoom := Vector2(1.0, 1.0)
## What the guide spark says over the picture, line after line.
var spark: Array[String] = []


## The text with the player's names written in.
func text_for(given_name: String, family_name: String) -> String:
	return text.replace("{nombre}", given_name).replace("{apellido}", family_name)
