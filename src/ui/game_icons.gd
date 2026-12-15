class_name GameIcons
extends RefCounted
## The painted icons of the game, cut from one AI sheet by
## tools/art/cut_icons.py: the places of the bar and the resources.
##
## An icon can be shown faded: less colour and less light, so the place on
## screen stands out and the closed ones look asleep. The fade is a shader on
## the icon alone, so marks drawn over it keep their colour.

const FOLDER := "res://assets/icons/"
const NAMES: Array[String] = [
	"valley", "cultivation", "family", "hall", "storage",
	"stones", "herbs", "roots", "pills",
	# The lineage's flame, on the round button of the places (painted by
	# Gemini, cut from its white by hand: art_bases/icons/flame_source.jpeg).
	"flame",
	# Power, a fist in a soft golden glow, in place of the word "marcas"
	# (painted by Gemini; cut by tools/art/cut_power_icon.py).
	"power",
	# The sheets of the force's screens (painted by Gemini, cut by
	# tools/art/cut_icons.py): the tasks and what happens to a relative...
	"task_vein", "task_fields", "task_mountains", "task_guard", "task_teach", "task_hall",
	"injury", "bottleneck", "insight",
	# ...what a person is...
	"root", "loyalty", "foundation", "character", "lamp", "history",
	"authority", "report", "tide",
	# ...what can be done for them...
	"heal", "bath", "salute", "talk", "pact", "breakthrough",
	"speed", "impulse", "favour",
	# ...the groups of the force, now and when it grows...
	"elders", "adults", "youths", "little", "branches", "pupils",
	"servants", "villagers", "disciples",
	# ...and the traits of character, in the order of FamilyMember.Trait.
	"trait_disciplined", "trait_lazy", "trait_patient", "trait_reckless",
	"trait_loyal", "trait_ambitious", "trait_serene", "trait_proud",
	"trait_generous", "trait_envious", "trait_prudent", "trait_resentful",
	# The path of cultivation: the path, the ranking, the search, the emblem
	# of each realm (and of one not reached yet); the seals of a way of
	# dealing with an elder, done or missing, and the bond of their talks.
	"path", "ranking", "search", "realm_body", "realm_qi", "realm_unknown",
	"seal_done", "seal_missing", "bond",
	# The valley's events, one each, by their kind in data/events.json...
	"event_overwork", "event_herb_dispute", "event_beast", "event_merchant",
	"event_birthday", "event_shen_offer", "event_vein_crack", "event_thief",
	"event_spar", "event_blight", "event_wanderer", "event_villager",
	"event_stagnant_cave", "event_old_herb", "event_awakening", "event_master",
	"event_collapse",
	# ...the Shen, their stream and the duel, the debt and how it is dealt
	# with, two buildings, and the Hall's lamps by how they burn, or hidden in
	# smoke.
	"shen", "stream", "duel", "debt", "pay", "dig", "face_shen",
	"meditation", "vein", "lamp_dim", "lamp_bright", "smoke",
]
const FADE_SHADER := """
shader_type canvas_item;
uniform float grey : hint_range(0.0, 1.0) = 0.0;
uniform float light : hint_range(0.0, 2.0) = 1.0;
void fragment() {
	// COLOR already holds the texture times the modulate.
	float l = dot(COLOR.rgb, vec3(0.299, 0.587, 0.114));
	COLOR.rgb = mix(COLOR.rgb, vec3(l), grey) * light;
}
"""

static var _shader: Shader


static func has(icon: String) -> bool:
	return icon in NAMES


static func texture(icon: String) -> Texture2D:
	if not has(icon):
		return null
	return load(FOLDER + icon + ".png")


## A picture of [param icon] that keeps its shape in whatever box it gets,
## with its own fade.
static func view(icon: String) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = texture(icon)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _shader == null:
		_shader = Shader.new()
		_shader.code = FADE_SHADER
	var material := ShaderMaterial.new()
	material.shader = _shader
	picture.material = material
	return picture


static func fade(picture: TextureRect, grey: float, light: float) -> void:
	var material := picture.material as ShaderMaterial
	material.set_shader_parameter("grey", grey)
	material.set_shader_parameter("light", light)


static func grey_of(picture: TextureRect) -> float:
	return (picture.material as ShaderMaterial).get_shader_parameter("grey")


static func light_of(picture: TextureRect) -> float:
	return (picture.material as ShaderMaterial).get_shader_parameter("light")
