class_name StoryPage
extends RefCounted
## One page of story text, and how the lamps look while it is read.

enum Lamp { OUT, LIT }
enum OldLamp { HIDDEN, STILL, LEANING }

const LAMP_KEYS: Array[String] = ["out", "lit"]
const OLD_LAMP_KEYS: Array[String] = ["hidden", "still", "leaning"]

var text: String = ""
var lamp: Lamp = Lamp.OUT
var old_lamp: OldLamp = OldLamp.HIDDEN


## The text with the player's names written in.
func text_for(given_name: String, family_name: String) -> String:
	return text.replace("{nombre}", given_name).replace("{apellido}", family_name)
