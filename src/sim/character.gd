class_name Character
extends RefCounted
## A cultivator: the player or any member of the force. Same rules for all.

## Spiritual root grade. Fixed at birth, can rarely improve.
enum Talent { TURBID, COMMON, CLEAR, PURE, CELESTIAL }

## Keys used in data files, in the order of [enum Talent].
const TALENT_KEYS: Array[String] = ["turbid", "common", "clear", "pure", "celestial"]
## The flame never slows cultivation below this.
const MIN_FLAME := 0.5

var name: String = ""
var realm_order: int = 1
var stage: int = 1
## Qi gathered towards completing the current stage.
var qi: float = 0.0
var talent: Talent = Talent.COMMON
## Drive to keep going. Multiplies cultivation speed and has no upper limit.
var flame: float = 1.0
