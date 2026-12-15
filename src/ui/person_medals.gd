class_name PersonMedals
extends HBoxContainer
## What a person is, in a row of painted medallions instead of a paragraph:
## their spiritual root, their loyalty, their foundation and how their lamp
## burns in the Hall. Each is a disc with its picture, a short value under
## it and its name; touching one says what it means. The same row is on a
## relative's sheet and on their card over the valley's map.
##
## What is not known shows as "?": a root not revealed yet, a lamp in a Hall
## too broken to tell. Who does not cultivate has no foundation to show.

## A medallion was touched: what it means, in one line.
signal explained(words: String)

const ROOT := "root"
const LOYALTY := "loyalty"
const FOUNDATION := "foundation"
const LAMP := "lamp"
const KEYS: Array[String] = [ROOT, LOYALTY, FOUNDATION, LAMP]
const NAMES := {ROOT: "Raíz", LOYALTY: "Lealtad", FOUNDATION: "Fundamento", LAMP: "Lámpara"}
const MEANINGS := {
	ROOT: "Raíz espiritual: cuánto qi aprovecha su cuerpo al cultivar.",
	LOYALTY: "Lealtad: cuánto le importan la familia y tu palabra.",
	FOUNDATION: "Fundamento: lo sólido de su cultivo en este reino. Ayuda en la ruptura.",
	LAMP: "Lámpara: cómo arde su llama en el Salón. Con ella avanza más o menos.",
}
const UNKNOWN := "?"
## How wide a medallion's disc is.
const DISC := 68.0
## The colour of each root's light, from the muddiest to the heavenly.
const ROOT_LIGHT: Array[Color] = [
	Color("8a7a66"), Color("cfc3a6"), Color("9fd8ff"), Color("b8ffe0"), Color("ffe08a"),
]

var _medals: Dictionary[String, Medal] = {}


## One medallion: a disc with its picture, the value and the name under it.
class Medal extends Button:
	var key := ""
	var value_label: Label
	var name_label: Label
	var picture: TextureRect
	## The colour of the soft light behind the picture; clear for none.
	var halo := Color(0, 0, 0, 0)

	func _init(which: String) -> void:
		key = which
		name = "Medal_" + which
		text = ""
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(DISC + 24, DISC + 58)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		WindowFrame.plain(self)
		picture = GameIcons.view(which)
		add_child(picture)
		value_label = _words(Style.SIZE_SMALL, Style.CREAM)
		value_label.add_theme_font_override("font", Style.bold())
		name_label = _words(Style.SIZE_TINY, Color(Style.CREAM, 0.6))
		name_label.text = NAMES[which]
		WordAnswer.attach(self)
		resized.connect(_lay_out)

	func _words(font_size: int, colour: Color) -> Label:
		var label := Label.new()
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", font_size)
		label.add_theme_color_override("font_color", colour)
		label.add_theme_color_override("font_outline_color", Style.WOOD_DARK)
		label.add_theme_constant_override("outline_size", 4)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(label)
		return label

	func middle() -> Vector2:
		return Vector2(size.x / 2.0, DISC / 2.0 + 2.0)

	func _lay_out() -> void:
		var side := DISC * 0.7
		picture.size = Vector2(side, side)
		picture.position = middle() - picture.size / 2.0
		value_label.position = Vector2(0, DISC + 6)
		value_label.size = Vector2(size.x, Style.SIZE_SMALL + 6)
		name_label.position = Vector2(0, DISC + 8 + Style.SIZE_SMALL + 4)
		name_label.size = Vector2(size.x, Style.SIZE_TINY + 6)
		queue_redraw()

	func _draw() -> void:
		var at := middle()
		NavBar.draw_disc(self, at, DISC / 2.0, false)
		if halo.a > 0.0:
			Style.draw_glow(self, at, DISC * 0.5, halo, 0.9)


func _init() -> void:
	add_theme_constant_override("separation", 4)
	alignment = BoxContainer.ALIGNMENT_CENTER
	for key in KEYS:
		var medal := Medal.new(key)
		medal.pressed.connect(func() -> void: explained.emit(MEANINGS[key]))
		add_child(medal)
		_medals[key] = medal


func medal(key: String) -> Medal:
	return _medals.get(key)


## The value a medallion shows, or "" when it is hidden.
func value_of(key: String) -> String:
	var shown := medal(key)
	return shown.value_label.text if shown != null and shown.visible else ""


## Shows what is known of that relative. [param lamp] is the word of how
## their lamp burns, or "" when the Hall cannot tell.
func show_member(member: FamilyMember, lamp: String) -> void:
	var character := member.character
	_put(ROOT, Words.talent(character.talent) if member.talent_known else UNKNOWN)
	_medals[ROOT].halo = Color(ROOT_LIGHT[character.talent], 0.55) if member.talent_known else Color(0, 0, 0, 0)
	_put(LOYALTY, str(roundi(member.loyalty)))
	_put(FOUNDATION, str(roundi(character.foundation())))
	_medals[FOUNDATION].visible = member.cultivates
	_put(LAMP, lamp if not lamp.is_empty() else UNKNOWN)
	for key in KEYS:
		_medals[key].queue_redraw()


## Shows the player: their root is always known; loyalty and the lamp are
## the family's, not theirs, and are left out.
func show_player(character: Character) -> void:
	_put(ROOT, Words.talent(character.talent))
	_medals[ROOT].halo = Color(ROOT_LIGHT[character.talent], 0.55)
	_medals[LOYALTY].visible = false
	_medals[LAMP].visible = false
	_medals[FOUNDATION].visible = true
	_put(FOUNDATION, str(roundi(character.foundation())))


func _put(key: String, value: String) -> void:
	_medals[key].visible = true
	if _medals[key].value_label.text != value:
		_medals[key].value_label.text = value
