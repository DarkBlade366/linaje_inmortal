class_name CharacterMaker
extends RefCounted
## The player's own look, made by hand at the start of a game: a young man or
## woman of the character generator (CharacterDraw), whose hair, clothes,
## shoes, ornament, colours, beard and expression the player chooses one by
## one. Every piece offered is read from the pack and its curation, with no
## list of names here, so a piece added to the pack shows by itself.
##
## The look kept is the same dictionary CharacterDraw.draw() gives, so the map
## dresses the player as it dresses everyone. The colour names chosen are kept
## in look.names too.

## Where the generator's pack is: its source, kept out of git, where the
## generator writes it, and the copy that ships in the game
## (tools/art/sync_people_art.sh). The source is preferred when it is here.
const PACK := "res://art_bases/generador/paquete_nuevo"
const PACK_SHIPPED := "res://assets/people"
## The bodies a player may take: grown-ups, young.
const BODIES := ["hombre", "mujer"]
const BODY_NAMES := {"hombre": "Hombre", "mujer": "Mujer"}
## The player is young: the generator's age 0.
const AGE := 0
## The slots the player picks a piece for. clothes is a robe or a top; a top
## takes a bottom too. Only the accessory may be none.
const SLOTS := ["hair", "clothes", "bottom", "shoes", "accessory"]
## What a colour is chosen for: the skin, the eyes, and each worn slot.
const PAINTS := ["skin", "eyes", "hair", "clothes", "bottom", "shoes", "accessory"]
## The everyday expressions, as the player reads them.
const EXPRESSION_NAMES := {
	"Fcl_ALL_Neutral": "Sereno", "Fcl_ALL_Fun": "Alegre", "Fcl_EYE_Joy": "Sonriente",
	"Fcl_ALL_Angry": "Serio", "Fcl_ALL_Sorrow": "Triste",
}
## The beards a young man may have (painted on the face), as the player reads them.
const BEARD_NAMES := {"": "Sin barba", "shadow": "Sombra de barba"}
## The name of no accessory.
const NO_ACCESSORY := "Ninguno"

var lib: String
var cur: Dictionary
var pal: Dictionary
## The look as it is now; empty until made.
var look: Dictionary = {}

var _rng := RandomNumberGenerator.new()


## The name of a colour chosen freely, not one offered.
const OWN := "propio"
## The most colours a piece is painted in: its main cloth, a second, details.
const ZONES := 3

## The pack's folder (a res:// path, read the same on a computer and on a
## phone), or "" when neither the source nor the shipped copy is here.
static func pack_dir() -> String:
	for path: String in [PACK, PACK_SHIPPED]:
		if DirAccess.dir_exists_absolute(path.path_join("hombre")):
			return path
	return ""


func _init(lib_dir: String, curation: Dictionary, palette: Dictionary, seed: int = 0) -> void:
	lib = lib_dir
	cur = curation
	pal = palette
	_rng.seed = seed


## A new look drawn at random: of this body, or of either when "". True when
## it could be drawn.
func draw_new(body: String = "") -> bool:
	if body == "":
		body = BODIES[_rng.randi_range(0, BODIES.size() - 1)]
	if not BODIES.has(body):
		return false
	var drawn := CharacterDraw.draw(lib, cur, pal, _rng, AGE, body)
	if drawn.has("error"):
		push_error("making a look for %s: %s" % [body, drawn.error])
		return false
	look = drawn
	_name_colours()
	return true


## Takes a look already made (a game's), to change it.
func take(made: Dictionary) -> bool:
	if made.is_empty() or not BODIES.has(String(made.get("body", ""))):
		return false
	look = made.duplicate(true)
	if not look.has("names"):
		look["names"] = {}
	_name_colours()
	return true


func body() -> String:
	return String(look.get("body", ""))


## Another body takes a whole new look: hair, clothes and shoes are not the same.
func set_body(new_body: String) -> bool:
	if new_body == body():
		return true
	return draw_new(new_body)


# --- pieces ------------------------------------------------------------------

## The pieces this body can wear in a slot, in a steady order. For clothes,
## the robes first, then the tops; for an accessory, only those that go with
## the hair and clothes worn (a hairstyle with its own ornaments takes no more
## on the head), "" (none) first.
func offered(slot: String) -> Array[String]:
	var out: Array[String] = []
	match slot:
		"hair":
			var hairs := CharacterDraw.hair_choices(_pieces(), _of("hair"), AGE)
			for h: Array in hairs:
				out.append(String(h[0]))
		"clothes":
			out.append_array(_of("robe"))
			out.append_array(_of("top"))
		"bottom":
			if _top_worn():
				out.append_array(_of("bottom"))
		"shoes":
			out.append_array(_of("shoes"))
		"accessory":
			out.append("")
			for a in _of("accessory"):
				if _accessory_fits(a):
					out.append(a)
	return out


## The piece worn in a slot, or "" for none.
func worn(slot: String) -> String:
	for p: String in look.get("pieces", []):
		if _slot_of(p) == slot or (slot == "clothes" and _slot_of(p) in ["robe", "top"]):
			return p
	return ""


## Puts a piece on in its slot, its colour kept when it can be. A top brings
## a bottom with it (the one worn, else the nearest to its class); a robe
## takes the bottom off. Accessories that no longer go are taken off. True
## when the piece is one offered.
func wear(slot: String, piece: String) -> bool:
	if not offered(slot).has(piece):
		return false
	if piece == worn(slot):
		return true
	var colour_name := colour_of(slot)
	var pieces: Array = look["pieces"]
	var colours: Dictionary = look["colours"]
	# the generator may draw two ornaments; the player's list holds one, so
	# whatever is chosen takes every ornament off first
	for old: String in (_of_worn("accessory") if slot == "accessory" else [worn(slot)]):
		if old != "":
			pieces.erase(old)
			colours.erase(old)
	if piece == "":
		return true
	match slot:
		"hair":
			pieces.insert(0, piece)
			colours[piece] = [_main_rgb("hair", colour_name, [40, 30, 25])]
			for b in pieces.filter(func(p: String) -> bool: return _slot_of(p) == "beard"):
				colours[b] = (colours[piece][0] as Array).duplicate()
		"clothes":
			pieces.insert(1, piece)
			look["class"] = String(_pieces()[piece].get("class", look.get("class", "common")))
			if _slot_of(piece) == "robe":
				var bottom := worn("bottom")
				if bottom != "":
					pieces.erase(bottom)
					colours.erase(bottom)
			elif worn("bottom") == "":
				_add_bottom()
		_:
			pieces.append(piece)
	_paint_piece(slot, piece, colour_name)
	_drop_misfits()
	return true


## The name a piece is shown by: its name in the curation.
func piece_name(piece: String) -> String:
	if piece == "":
		return NO_ACCESSORY
	return String(_pieces().get(piece, {}).get("name", piece))


# --- colours -----------------------------------------------------------------

## The colours offered for a paint: name -> [r, g, b], in the palette's order.
## Hair has no greying (the player is young); clothes and ornaments take any
## cloth colour; a man's shoes, the sober leathers of men's shoes.
func colours(paint: String) -> Dictionary:
	return _choices(paint)


## The name of the colour a paint has now, or "" when it has none (no piece
## worn there, or a piece the game does not dye).
func colour_of(paint: String) -> String:
	var names: Dictionary = look.get("names", {})
	if paint in ["skin", "eyes"]:
		return String(names.get(paint, ""))
	var piece := worn(paint)
	if piece == "" or not CharacterDraw.dyed(lib, body(), piece):
		return ""
	return String(names.get(paint, ""))


## Whether a paint can be coloured now: always the skin and eyes; a slot,
## when what it wears is dyed.
func can_paint(paint: String) -> bool:
	if paint in ["skin", "eyes"]:
		return true
	var piece := worn(paint)
	return piece != "" and CharacterDraw.dyed(lib, body(), piece)


## Paints with one of colours(paint). True when it was one of them.
func paint(paint: String, name: String) -> bool:
	if not _choices(paint).has(name) or not can_paint(paint):
		return false
	var rgb := _rgb(_choices(paint)[name])
	match paint:
		"skin", "eyes":
			look[paint] = rgb
			look["names"][paint] = name
		"hair":
			_paint_hair(rgb, name)
		_:
			_paint_piece(paint, worn(paint), name)
	_hand(paint).erase("0")
	return true


## How many colours a paint has: the skin, eyes and hair one; a dyed piece
## up to three (its main cloth, a second and the details), 0 when it has none.
func zone_count(paint: String) -> int:
	if not can_paint(paint):
		return 0
	if paint in ["skin", "eyes", "hair"]:
		return 1
	return clampi(CharacterDraw.zones_of(lib, body(), worn(paint)).size(), 1, ZONES)


## The colour a paint has in one of its zones, [r, g, b] (empty when none).
func zone_rgb(paint: String, zone: int) -> Array:
	if zone < 0 or zone >= zone_count(paint):
		return []
	match paint:
		"skin", "eyes":
			return _rgb(look[paint])
	var cs: Array = (look["colours"] as Dictionary).get(worn(paint), [])
	return _rgb(cs[zone]) if zone < cs.size() else []


## The name of a zone's colour: the main one's as colour_of; another zone's,
## the colour chosen for it, or "" when it goes with the main one by itself.
## OWN for a colour chosen freely.
func zone_name(paint: String, zone: int) -> String:
	if zone == 0:
		return colour_of(paint)
	if zone >= zone_count(paint):
		return ""
	return String(_hand_names(paint).get(str(zone), ""))


## Whether a paint can take any colour, not only those offered: all but the
## skin, so no one turns green by a slip.
func can_paint_free(paint: String) -> bool:
	return paint != "skin" and can_paint(paint)


## Paints one zone with one of colours(paint): the main zone as paint();
## another stays that colour when the main one changes. True when it could.
func paint_zone(paint: String, zone: int, name: String) -> bool:
	if zone == 0:
		return paint(paint, name)
	if zone < 0 or zone >= zone_count(paint) or not _choices(paint).has(name):
		return false
	return _set_zone(paint, zone, _rgb(_choices(paint)[name]), name)


## Paints one zone with any colour, named OWN. The main zone of a piece takes
## the other zones that were not chosen by hand along with it.
func paint_free(paint: String, zone: int, colour: Color) -> bool:
	if not can_paint_free(paint) or zone < 0 or zone >= zone_count(paint):
		return false
	var rgb: Array = [colour.r8, colour.g8, colour.b8]
	if zone > 0:
		return _set_zone(paint, zone, rgb, OWN)
	_hand(paint)["0"] = rgb
	match paint:
		"eyes":
			look["eyes"] = rgb
			look["names"]["eyes"] = OWN
		"hair":
			_paint_hair(rgb, OWN)
		_:
			_paint_piece(paint, worn(paint), OWN)
	return true


func _set_zone(paint: String, zone: int, rgb: Array, name: String) -> bool:
	var cs: Array = (look["colours"] as Dictionary).get(worn(paint), [])
	if zone >= cs.size():
		return false
	cs[zone] = rgb.duplicate()
	_hand(paint)[str(zone)] = rgb.duplicate()
	_hand_names(paint)[str(zone)] = name
	return true


## The colours chosen by hand for a paint, by zone ("0", "1", "2"): kept in the
## look, so they stay when a piece is changed or the game is loaded.
func _hand(paint: String) -> Dictionary:
	return _kept("hand", paint)


func _hand_names(paint: String) -> Dictionary:
	return _kept("hand_names", paint)


func _kept(key: String, paint: String) -> Dictionary:
	if not look.has(key):
		look[key] = {}
	var all: Dictionary = look[key]
	if not all.has(paint):
		all[paint] = {}
	return all[paint]


## A main colour by its name: one offered, else (OWN) the one chosen freely,
## else fallback.
func _main_rgb(paint: String, colour_name: String, fallback: Array) -> Array:
	if colour_name == OWN and _hand(paint).has("0"):
		return _rgb(_hand(paint)["0"])
	return _rgb(_choices(paint).get(colour_name, fallback))


func _paint_hair(rgb: Array, name: String) -> void:
	var colours: Dictionary = look["colours"]
	colours[worn("hair")] = [rgb]
	for b: String in look["pieces"]:
		if _slot_of(b) == "beard":
			colours[b] = [rgb.duplicate()]
	look["names"]["hair"] = name


# --- face --------------------------------------------------------------------

## The expressions this body can have, in a steady order.
func expressions() -> Array[String]:
	var out: Array[String] = []
	var ex := CharacterDraw.everyday_expressions(cur, body())
	for k: String in EXPRESSION_NAMES:
		if ex.has(k):
			out.append(k)
	return out


func set_expression(expression: String) -> bool:
	if not expressions().has(expression):
		return false
	look["expression"] = expression
	return true


## The beards this body can have: a young man's, none for a woman.
func beards() -> Array[String]:
	var out: Array[String] = []
	if body() == "hombre":
		for b: String in CharacterDraw.BEARDS[AGE]:
			out.append(b)
	return out


func beard() -> String:
	return String(look.get("beard", ""))


func set_beard(new_beard: String) -> bool:
	if not beards().has(new_beard):
		return false
	if new_beard == "":
		look.erase("beard")
	else:
		look["beard"] = new_beard
	return true


# --- pictures of the choices -------------------------------------------------

## The neutral colours a choice's picture is shown in: the cloth a light
## stone grey, the hair a dark grey, so every picture compares alike and the
## colour is chosen apart.
const NEUTRAL_CLOTH := [196, 192, 182]
const NEUTRAL_HAIR := [74, 70, 66]
const NEUTRAL_SKIN := "clara"
const NEUTRAL_EYES := "castaño"
## Where a choice's picture looks: the head, the whole figure, the legs or the
## feet.
const FRAMES := {
	"body": "whole", "expression": "head", "beard": "head", "hair": "head", "clothes": "whole",
	"bottom": "legs", "shoes": "feet",
}


## What a choice's picture shows: a young figure of this body in neutral
## colours wearing the choice (row: body, expression, beard, or a slot) and,
## round it, the first plain hair, robe and shoes of the body, so the choice
## is seen on someone. A bottom is shown under the first top; an ornament,
## on the first hair and robe it goes with.
func sample_look(body_name: String, row: String, value: String) -> Dictionary:
	var keep := look
	look = {"body": body_name, "sex": CharacterDraw.BODIES.get(body_name, "m"), "age": AGE, "class": "common",
		"pieces": [], "colours": {}, "expression": "Fcl_ALL_Neutral", "names": {},
		"skin": _rgb(pal["skin"][NEUTRAL_SKIN]), "eyes": _rgb(pal["eyes"][NEUTRAL_EYES])}
	var hairs := offered("hair").filter(func(h: String) -> bool: return not _pieces()[h].get("ornamented", false))
	if hairs.is_empty():
		hairs = offered("hair")
	var hair: String = value if row == "hair" else (hairs[0] if not hairs.is_empty() else "")
	var robes := _of("robe")
	var tops := _of("top")
	var clothes := value if row == "clothes" else ""
	if clothes == "":
		clothes = tops[0] if row == "bottom" and not tops.is_empty() else (robes[0] if not robes.is_empty() else "")
	var pieces: Array = []
	for p: String in [hair, clothes]:
		if p != "":
			pieces.append(p)
	look["pieces"] = pieces
	if clothes != "":
		look["class"] = String(_pieces()[clothes].get("class", "common"))
	if _slot_of(clothes) == "top":
		var bottom := value if row == "bottom" else ""
		if bottom == "":
			var bottoms := _of("bottom")
			bottom = bottoms[0] if not bottoms.is_empty() else ""
		if bottom != "":
			pieces.append(bottom)
	var shoes := _of("shoes")
	var shoe := value if row == "shoes" else (shoes[0] if not shoes.is_empty() else "")
	if shoe != "":
		pieces.append(shoe)
	if row == "accessory" and value != "":
		pieces.append(value)
	match row:
		"expression":
			look["expression"] = value
		"beard":
			if value != "":
				look["beard"] = value
	for p: String in pieces:
		if _slot_of(p) == "hair":
			look["colours"][p] = [NEUTRAL_HAIR.duplicate()]
		elif not CharacterDraw.dyed(lib, body_name, p):
			look["colours"][p] = []
		else:
			var cs: Array = []
			for i in mini(CharacterDraw.zones_of(lib, body_name, p).size(), 3):
				cs.append(NEUTRAL_CLOTH.duplicate())
			look["colours"][p] = cs
	var out := look
	look = keep
	return out


## Where a choice's picture looks (see FRAMES): an ornament where it is worn,
## the head or the whole figure.
func frame_of(row: String, value: String) -> String:
	if row == "accessory":
		if value == "" or String(_pieces().get(value, {}).get("place", "head")) != "head":
			return "whole"
		return "head"
	return String(FRAMES.get(row, "whole"))


# --- inside ------------------------------------------------------------------

func _pieces() -> Dictionary:
	return cur["pieces"]


func _slot_of(piece: String) -> String:
	return String(_pieces().get(piece, {}).get("slot", ""))


## The pieces of a curated slot this body can wear, sorted (as the generator
## offers them).
func _of_worn(slot: String) -> Array:
	return (look["pieces"] as Array).filter(func(p: String) -> bool: return _slot_of(p) == slot)


func _of(slot: String) -> Array[String]:
	var out: Array[String] = []
	var b := body()
	var sex: String = CharacterDraw.BODIES.get(b, "")
	for n: String in _pieces():
		var m: Dictionary = _pieces()[n]
		if m["slot"] == slot and (m["sex"] == sex or m["sex"] == "both") and m.get("generate", true) \
				and FileAccess.file_exists(lib.path_join(b).path_join(n + ".glb")) \
				and not (m.get("not_on", []) as Array).has(b):
			out.append(n)
	out.sort()
	return out


func _top_worn() -> bool:
	return _slot_of(worn("clothes")) == "top"


func _accessory_fits(a: String) -> bool:
	var m: Dictionary = _pieces()[a]
	var hair: Dictionary = _pieces().get(worn("hair"), {})
	if m.get("place", "head") == "head" and hair.get("ornamented", false):
		return false
	var clothes: Array = []
	var c := worn("clothes")
	if c != "":
		clothes.append(_pieces()[c])
	return CharacterDraw.accessory_fits(m, String(look.get("class", "common")), hair, clothes)


func _drop_misfits() -> void:
	var a := worn("accessory")
	if a != "" and not _accessory_fits(a):
		(look["pieces"] as Array).erase(a)
		(look["colours"] as Dictionary).erase(a)


## A bottom for the top just put on: the nearest to its class, of a colour
## that stands apart from the top's.
func _add_bottom() -> void:
	var cls := String(look.get("class", "common"))
	var bottoms := _of("bottom").filter(func(b: String) -> bool:
		return (CharacterDraw.NEAR[cls] as Array).has(_pieces()[b].get("class", "")))
	if bottoms.is_empty():
		bottoms = _of("bottom")
	if bottoms.is_empty():
		return
	var bottom: String = bottoms[0]
	(look["pieces"] as Array).insert(2, bottom)
	var top_colours: Array = (look["colours"] as Dictionary).get(worn("clothes"), [])
	var top_rgb: Array = top_colours[0] if not top_colours.is_empty() else [0, 0, 0]
	var name := ""
	for n: String in _choices("bottom"):
		name = n
		if CharacterDraw.apart(_choices("bottom")[n], top_rgb) >= CharacterDraw.TRIM_APART:
			break
	_paint_piece("bottom", bottom, name)


## Colours a piece: the main colour named (or, should it have none or not be
## one offered, the first of its group), and its other zones worked out from
## it, the same for the same piece and colour.
func _paint_piece(slot: String, piece: String, colour_name: String) -> void:
	var colours: Dictionary = look["colours"]
	if not CharacterDraw.dyed(lib, body(), piece):
		colours[piece] = []
		(look["names"] as Dictionary).erase(slot)
		return
	if slot == "hair":
		look["names"]["hair"] = colour_name
		return
	var offered_colours := _choices(slot)
	var m: Dictionary = _pieces()[piece]
	var group := CharacterDraw.cloth_group(pal, m, String(look.get("class", "common")), String(look["sex"]))
	var main: Array
	if colour_name == OWN and _hand(slot).has("0"):
		main = _rgb(_hand(slot)["0"])
	else:
		if not offered_colours.has(colour_name):
			colour_name = String(group.keys()[0])
		main = _rgb(offered_colours[colour_name])
	var shares := CharacterDraw.zones_of(lib, body(), piece)
	var zone_rng := RandomNumberGenerator.new()
	zone_rng.seed = hash([piece, main])
	var cs: Array = [main]
	var hand := _hand(slot)
	for i in range(1, mini(shares.size(), ZONES)):
		if hand.has(str(i)):
			cs.append(_rgb(hand[str(i)]))
		else:
			cs.append(CharacterDraw.zone_colour(pal, group, main, i, shares[i], zone_rng))
	colours[piece] = cs
	look["names"][slot] = colour_name


func _choices(paint: String) -> Dictionary:
	match paint:
		"skin", "eyes":
			return pal[paint]
		"hair":
			var hair: Dictionary = (pal["hair"] as Dictionary).duplicate()
			for grey: String in CharacterDraw.GREYS[1]:
				hair.erase(grey)
			return hair
		"shoes":
			if String(look.get("sex", "")) == "m":
				return pal["shoes_m"]
	var all := {}
	var cloth: Dictionary = pal["cloth"]
	for cls: String in CharacterDraw.CLASSES:
		var group: Dictionary = cloth.get(cls, {})
		for n: String in group:
			if not all.has(n):
				all[n] = group[n]
	return all


## Names the colours of a look drawn by the generator: its skin, eyes and
## hair carry their names; each dyed piece's main colour is found among the
## ones offered.
func _name_colours() -> void:
	var names: Dictionary = look.get("names", {})
	look["names"] = names
	for slot in ["clothes", "bottom", "shoes", "accessory"]:
		var piece := worn(slot)
		if piece == "" or names.has(slot):
			continue
		var cs: Array = (look["colours"] as Dictionary).get(piece, [])
		if cs.is_empty():
			continue
		for n: String in _choices(slot):
			if _rgb(_choices(slot)[n]) == _rgb(cs[0]):
				names[slot] = n
				break
	# the hair is drawn a shade off its palette colour: it is named, and
	# chosen again it takes the palette's own
	var hair_name := String(names.get("hair", ""))
	if hair_name != OWN and not _choices("hair").has(hair_name):
		names["hair"] = String(_choices("hair").keys()[0])


static func _rgb(v: Array) -> Array:
	var out: Array = []
	for c: Variant in v:
		out.append(int(c))
	return out
