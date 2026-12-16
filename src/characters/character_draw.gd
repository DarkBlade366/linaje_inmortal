class_name CharacterDraw
extends RefCounted
## Draws random characters from the curated pieces (curation.json) and the
## palette (palette.json). A port of tools/prototypes/cloth/generate.py, which
## stays the source of truth for the rules; the random stream is Godot's
## (a RandomNumberGenerator passed in), not Python's, so the same seed does not
## give the same people as the script.
##
## Every character gets a body (man, woman, boy, girl), a hairstyle of its sex,
## either a robe or a top with a bottom of a nearby class, shoes of its sex,
## maybe an accessory, colours for its hair, skin, eyes and every colour zone of
## its clothes, an everyday expression (never one with the mouth open), and an
## age: grown-ups and the old get wrinkles, more grey hair, soberer hairstyles
## and, the men, beards (painted on the face or 3D).
##
## The library is a packed one (art_bases/generador/...): `<lib>/<body>/<piece>.glb`
## with its card `<piece>.json`, whose "paints" give the colour zones of each
## material (there is no dye/ folder as in the harvest the script reads).
##
## Where the script passes None, this takes -1 (age), "" (body) or [] (chances).
## Where the script raises ValueError, draw() returns {"error": message}.

## The generator keeps them in tools/prototypes/cloth/ (not exported); the
## game ships the copies next to the pack (tools/art/sync_people_art.sh).
const CURATION_PATH := "res://tools/prototypes/cloth/curation.json"
const PALETTE_PATH := "res://tools/prototypes/cloth/palette.json"
const CURATION_SHIPPED := "res://assets/people/curation.json"
const PALETTE_SHIPPED := "res://assets/people/palette.json"

const BODIES := {"hombre": "m", "mujer": "f", "nino": "m", "nina": "f"}
const CHILDREN := ["nino", "nina"]
## How often each body is drawn when the caller does not say (the author's
## choice). Each group drawn together (a village, a fair) takes its own share in
## these ranges, the women the rest (35 to 51 %): drawn per character, a range
## would only ever give its middle. With the four alike, half were children; in
## the game a family's children are set by the family, passing the body.
const BODY_RANGE := {"hombre": [0.45, 0.57], "nino": [0.02, 0.04], "nina": [0.02, 0.04]}
const CLASSES := ["rags", "work", "common", "martial", "fine"]
const NEAR := {
	"rags": ["rags", "work"],
	"work": ["rags", "work", "common"],
	"common": ["work", "common", "martial", "fine"],
	"martial": ["common", "martial"],
	"fine": ["common", "fine"],
}
const ACCESSORY_CHANCE := 0.25
## A share of everyone's hair is drawn off its colour a little, so two
## black-haired people are not the same black.
const DRIFT := 18
## A second or third zone bigger than this is a pattern (flowers, ink, an
## overcoat's lapels), not a trim: it is painted in a second colour of the
## cloth's group (accents_for).
const TRIM_SHARE := 0.2
## A trim at least this far from the cloth it edges (CIELAB distance): a gold
## trim on a gold robe, a white one on a white robe, did not show.
const TRIM_APART := 25.0

## How old someone looks, as the game will set it from the time spent without
## reaching a new realm: 0 young, 1 grown (the first wrinkles), 2 old (deep
## wrinkles, grey hair, long beards). Among the grown-ups of a group, the grown
## and the old within these ranges, the young the rest.
const AGE_RANGE := {1: [0.20, 0.30], 2: [0.10, 0.20]}
const REST := "mujer"
## A character drawn alone, outside any group, takes the middle of every range
## (the women and the young the rest).
const BODY_CHANCE := {"hombre": 0.51, "nino": 0.03, "nina": 0.03, "mujer": 0.43}
const AGE_CHANCE := [0.60, 0.25, 0.15]

## The beards of a man of each age, with their chances: none (""), painted on
## the face (shadow, short, full), or a 3D one hanging from the chin
## (curation.json, slot beard).
const BEARDS := {
	0: {"": 0.85, "shadow": 0.15},
	1: {"": 0.45, "shadow": 0.15, "short": 0.15, "full": 0.10, "a__beard_bushy": 0.08,
		"a__beard_moustache_goatee": 0.07},
	2: {"": 0.20, "short": 0.12, "full": 0.18, "a__beard_immortal": 0.22, "a__beard_bushy": 0.14,
		"a__beard_moustache_goatee": 0.14},
}
## Grey hair: how likely at each age, and its shades at each age (the grown only
## begin to grey). Raised so age shows in the old women, whose faces their hair
## often frames.
const GREY_CHANCE := [0.0, 0.35, 0.9]
const GREYS := {1: ["canoso"], 2: ["canoso", "plateado", "blanco"]}
## Sober hairstyles ('sober' in curation.json: tied back, or plain and neat) for
## the old: from this age on only those are drawn, when the body has any (the
## men's hairs, all short, carry no mark and stay as they are); at the ages in
## SOBER_WEIGHT they weigh that much against one for any other hairstyle.
const SOBER_FROM := 2
const SOBER_WEIGHT := {1: 2.0}

## Parsed piece cards by path (null when the card is missing).
static var _cards: Dictionary = {}


## The curation, from [param path] or, by default, from the generator's file
## when it is here, else from the copy shipped with the game.
static func load_curation(path: String = "") -> Dictionary:
	return _load_json(path if not path.is_empty() else _first_there(CURATION_PATH, CURATION_SHIPPED))


## The palette, found as the curation is.
static func load_palette(path: String = "") -> Dictionary:
	return _load_json(path if not path.is_empty() else _first_there(PALETTE_PATH, PALETTE_SHIPPED))


static func _first_there(source: String, shipped: String) -> String:
	return source if FileAccess.file_exists(source) else shipped


static func _load_json(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("CharacterDraw: cannot read %s" % path)
		return {}
	var data: Variant = JSON.parse_string(text)
	if data is Dictionary:
		return data
	push_error("CharacterDraw: %s is not a JSON object" % path)
	return {}


## A piece's card in the packed library, or null when it has none.
static func _card(lib: String, body: String, piece: String) -> Variant:
	var path := lib.path_join(body).path_join(piece + ".json")
	if not _cards.has(path):
		var card: Variant = null
		if FileAccess.file_exists(path):
			var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			if data is Dictionary:
				card = data
		_cards[path] = card
	return _cards[path]


## The paints of a piece the game dyes (those without "keep").
static func _dyed_paints(card: Dictionary) -> Array:
	var out: Array = []
	var paints: Dictionary = card.get("paints", {})
	for v: Dictionary in paints.values():
		if not v.get("keep", false):
			out.append(v)
	return out


## The colour zones of a piece's main texture: the share of the cloth each
## covers, biggest first; a trim texture's zone (a belt made as its own
## material) is one more, of share 0.
static func zones_of(lib: String, body: String, piece: String) -> Array:
	var card: Variant = _card(lib, body, piece)
	if card == null:
		return [1.0]
	var imgs := _dyed_paints(card)
	if imgs.is_empty():
		return [1.0]
	# the main texture is the one of most zones that is not a trim, or of all
	# if every one is
	var mains := imgs.filter(func(v: Dictionary) -> bool: return not _is_trim(v))
	if mains.is_empty():
		mains = imgs
	var main: Dictionary = mains[0]
	for v: Dictionary in mains:
		if (v.get("zones", []) as Array).size() > (main.get("zones", []) as Array).size():
			main = v
	var shares: Array = []
	for z: Dictionary in main.get("zones", []):
		shares.append(float(z["share"]))
	if shares.is_empty():
		shares = [1.0]
	# a texture that is all trim paints in the zone it names: just past the
	# main texture's zones it adds one, a trim of no share of the cloth
	var trims := {}
	for v: Dictionary in imgs:
		if _is_trim(v):
			trims[int(v["trim"])] = true
	for t: int in trims:
		if t == shares.size():
			shares.append(0.0)
	return shares


# Whether a paint is a trim's (it names its zone; false or 0 is none, as in
# generate.py's v.get('trim')).
static func _is_trim(v: Dictionary) -> bool:
	var t: Variant = v.get("trim", null)
	return (t is int or t is float) and int(t) != 0


## Whether the piece has a texture the game dyes: the bamboo hat, the crown and
## the hairpin keep their own colours, and a colour drawn for them would show
## nowhere. A piece with no card is dyed whole, as zones_of says.
static func dyed(lib: String, body: String, piece: String) -> bool:
	var card: Variant = _card(lib, body, piece)
	if card == null:
		return true
	return not _dyed_paints(card).is_empty()


## CIELAB of an sRGB colour (D65), to tell how far apart two colours look.
static func lab(rgb: Array) -> Vector3:
	var l := []
	for c: Variant in rgb:
		var u := float(c) / 255.0
		l.append(u / 12.92 if u <= 0.04045 else pow((u + 0.055) / 1.055, 2.4))
	var r: float = l[0]
	var g: float = l[1]
	var b: float = l[2]
	var x := (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.9505
	var y := 0.2126 * r + 0.7152 * g + 0.0722 * b
	var z := (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.089
	return Vector3(116.0 * _f(y) - 16.0, 500.0 * (_f(x) - _f(y)), 200.0 * (_f(y) - _f(z)))


static func _f(t: float) -> float:
	return pow(t, 1.0 / 3.0) if t > 0.008856 else 7.787 * t + 16.0 / 116.0


## How far apart two colours look (CIELAB distance; about 2 is the least an eye
## tells).
static func apart(a: Array, b: Array) -> float:
	return lab(a).distance_to(lab(b))


## The palette group a piece's main colour is drawn from: men's and boys' shoes
## from shoes_m (sober leathers and dark cloths: a pale or pink one read as a
## woman's), any other piece from its class's cloth (or the clothes' class).
static func cloth_group(pal: Dictionary, m: Dictionary, cls: String, sex: String) -> Dictionary:
	if m["slot"] == "shoes" and sex == "m":
		return pal["shoes_m"]
	var k: String = m.get("class", cls)
	var cloth: Dictionary = pal["cloth"]
	return cloth[k if cloth.has(k) else cls]


## The second colours of a big pattern zone (flowers, an overcoat's lapels): the
## colours of the main colour's own group that stand apart from it, in the
## palette's order. A shade of the main colour read as dirt on printed cloths.
static func accents_for(group: Dictionary, main: Array) -> Array:
	var out: Array = []
	for c: Array in group.values():
		if apart(c, main) >= TRIM_APART:
			out.append(_rgb(c))
	return out


## The colour of zone i (1 or 2 after the main) with this share: a big zone takes
## an accent (a shade of the main if its group has no colour apart), a small one
## a trim.
static func zone_colour(pal: Dictionary, group: Dictionary, main: Array, i: int, share: float,
		rng: RandomNumberGenerator) -> Array:
	if share > TRIM_SHARE:
		var accents := accents_for(group, main)
		if not accents.is_empty():
			return (_choice(rng, accents) as Array).duplicate()
		return shade(main, 0.55 if i == 1 else 1.35)
	return (_choice(rng, trims_for(pal, main)) as Array).duplicate()


## The trims that show on a cloth of this colour, in the palette's order; should
## none, the one that shows most (a palette changed by hand never leaves a trim
## zone without a colour).
static func trims_for(pal: Dictionary, main: Array) -> Array:
	var trims: Dictionary = pal["trim"]
	var shows: Array = []
	for t: Array in trims.values():
		if apart(t, main) >= TRIM_APART:
			shows.append(_rgb(t))
	if not shows.is_empty():
		return shows
	var best: Array = []
	var best_d := -1.0
	for t: Array in trims.values():
		var d := apart(t, main)
		if d > best_d:
			best_d = d
			best = t
	return [_rgb(best)]


static func shade(rgb: Array, k: float) -> Array:
	var out: Array = []
	for c: Variant in rgb:
		out.append(clampi(int(float(c) * k), 0, 255))
	return out


## The hair a little lighter or darker: the same step on every channel, so its
## hue stays. A step drawn per channel turned white hair lilac and grey hair pink
## or green.
static func drift(rgb: Array, rng: RandomNumberGenerator) -> Array:
	var k := rng.randi_range(-DRIFT, DRIFT)
	var out: Array = []
	for c: Variant in rgb:
		out.append(clampi(int(c) + k, 0, 255))
	return out


## A colour as an array of ints (JSON gives floats).
static func _rgb(v: Array) -> Array:
	var out: Array = []
	for c: Variant in v:
		out.append(int(c))
	return out


static func _sorted_keys(d: Dictionary) -> Array:
	var keys := d.keys()
	keys.sort()
	return keys


## A key of d drawn evenly, and its value.
static func _pick(rng: RandomNumberGenerator, d: Dictionary) -> Array:
	var k: Variant = _choice(rng, _sorted_keys(d))
	return [k, d[k]]


static func middle(r: Array) -> float:
	return (float(r[0]) + float(r[1])) / 2.0


## The shares with the one left out of the ranges taking what remains.
static func rest_of(shares: Dictionary, rest: Variant) -> Dictionary:
	var out := shares.duplicate()
	var total := 0.0
	for v: float in shares.values():
		total += v
	out[rest] = 1.0 - total
	return out


## The shares of one group: each body and age in its range, drawn evenly; the
## women and the young take the rest. Returns [body chances, age chances], to
## pass to draw().
static func group_chances(rng: RandomNumberGenerator) -> Array:
	var b := {}
	for k: String in _sorted_keys(BODY_RANGE):
		b[k] = rng.randf_range(BODY_RANGE[k][0], BODY_RANGE[k][1])
	var bodies := rest_of(b, REST)
	var a := {}
	for k: int in _sorted_keys(AGE_RANGE):
		a[k] = rng.randf_range(AGE_RANGE[k][0], AGE_RANGE[k][1])
	var ages := rest_of(a, 0)
	return [bodies, [ages[0], ages[1], ages[2]]]


## The hairstyles someone of this age may draw among names (the body's hairs,
## their curation entries in pieces), as [name, weight] pairs: never a girlish
## one (young_only) past youth; at SOBER_FROM or older only the sober ones, if
## there are any; at an age in SOBER_WEIGHT the sober ones weigh more.
static func hair_choices(pieces: Dictionary, names: Array, age: int) -> Array:
	var hairs: Array = []
	for n: String in names:
		if not (age > 0 and pieces[n].get("young_only", false)):
			hairs.append(n)
	var sober: Array = []
	for n: String in hairs:
		if pieces[n].get("sober", false):
			sober.append(n)
	var out: Array = []
	if age >= SOBER_FROM and not sober.is_empty():
		for n: String in sober:
			out.append([n, 1.0])
		return out
	var w: float = SOBER_WEIGHT.get(age, 1.0)
	for n: String in hairs:
		out.append([n, w if pieces[n].get("sober", false) else 1.0])
	return out


## Whether an accessory (its curation entry m) may be worn with this hair and
## these clothes (the entries of the robe or top worn), whatever its place: not
## one of a class far from the clothes' (a martial ornament on a fine robe); not
## arm wraps under long sleeves, where they would not show (clothes are
## long-sleeved unless curation says 'sleeves': 'short' or 'none'); not an
## ornament made to sit on a bun ('needs': 'bun') on a hairstyle with none;
## not a hat ('hat') on a hairstyle it does not go over ('no_hat').
static func accessory_fits(m: Dictionary, cls: String, hair: Dictionary, clothes: Array) -> bool:
	if m.has("class") and not (NEAR[cls] as Array).has(m["class"]):
		return false
	if m.get("place", "") == "arms":
		for c: Dictionary in clothes:
			if c.get("sleeves", "long") == "long":
				return false
	if m.get("needs", "") == "bun" and not hair.get("bun", false):
		return false
	if m.get("hat", false) and hair.get("no_hat", false):
		return false
	return true


## How often an accessory (its curation entry m) is put on when it fits and
## its place is free: its own 'chance', or ACCESSORY_CHANCE. -1 when its
## chance is not a number over 0 and at most 1 (generate.py raises there).
static func accessory_chance(m: Dictionary) -> float:
	var c: Variant = m.get("chance", ACCESSORY_CHANCE)
	if not (c is int or c is float) or float(c) <= 0.0 or float(c) > 1.0:
		return -1.0
	return float(c)


## Refuses a body or an age draw() cannot give, before anything is drawn: "" when
## fine, else why. body "" and age -1 mean not given.
static func check_body_age(body: String = "", age: int = -1) -> String:
	if body != "" and not BODIES.has(body):
		return "body %s: one of %s" % [body, ", ".join(PackedStringArray(_sorted_keys(BODIES)))]
	if age != -1 and (age < 0 or age >= AGE_CHANCE.size()):
		return "age %d: 0 young, 1 grown or 2 old" % age
	if CHILDREN.has(body) and age not in [-1, 0]:
		return "a child (%s) is only young: age %d" % [body, age]
	return ""


## The everyday expressions this body is drawn with and their weights: those of
## the curation, less the ones kept off it because they open its mouth there
## (curation expressions.not_on). Empty when none is left (draw() then refuses).
static func everyday_expressions(cur: Dictionary, body: String) -> Dictionary:
	var exprs: Dictionary = cur["expressions"]
	var off: Dictionary = exprs.get("not_on", {})
	var ex := {}
	var everyday: Dictionary = exprs["everyday"]
	for k: String in everyday:
		var w := float(everyday[k])
		if not (off.get(k, []) as Array).has(body) and w > 0.0:
			ex[k] = w
	return ex


## One character. body and age, when given, are kept; otherwise drawn with the
## group's chances (group_chances()) or, alone, with BODY_CHANCE and AGE_CHANCE
## (an age given alone is for the grown-ups: only they are drawn then).
## Returns {"error": why} when it cannot draw one.
static func draw(lib: String, cur: Dictionary, pal: Dictionary, rng: RandomNumberGenerator,
		age: int = -1, body: String = "", chances: Array = []) -> Dictionary:
	var why := check_body_age(body, age)
	if why != "":
		return {"error": why}
	var body_chance: Dictionary = chances[0] if not chances.is_empty() else BODY_CHANCE
	var age_chance: Array = chances[1] if not chances.is_empty() else AGE_CHANCE
	if body == "":
		var bodies: Array = []
		for b: String in _sorted_keys(body_chance):
			if age in [-1, 0] or not CHILDREN.has(b):
				bodies.append(b)
		body = _choices(rng, bodies, bodies.map(func(b: String) -> float: return body_chance[b]))
	var sex: String = BODIES[body]
	var child := CHILDREN.has(body)
	if child:
		age = 0
	elif age == -1:
		age = _choices(rng, [0, 1, 2], age_chance)
	var ex := everyday_expressions(cur, body)
	if ex.is_empty():
		return {"error": "no everyday expression left for body %s" % body}

	var pieces := {}
	var all: Dictionary = cur["pieces"]
	for n: String in all:
		var m: Dictionary = all[n]
		if (m["sex"] == sex or m["sex"] == "both") and m.get("generate", true) \
				and FileAccess.file_exists(lib.path_join(body).path_join(n + ".glb")) \
				and not (m.get("not_on", []) as Array).has(body):
			pieces[n] = m
	var by := func(slot: String, cls: Array) -> Array:
		var out: Array = []
		for n: String in pieces:
			var m: Dictionary = pieces[n]
			if m["slot"] == slot and (cls.is_empty() or cls.has(m.get("class", ""))):
				out.append(n)
		out.sort()
		return out

	var hairs := hair_choices(pieces, by.call("hair", []), age)
	var robes: Array = by.call("robe", [])
	var tops: Array = by.call("top", [])
	var shoes: Array = by.call("shoes", [])
	if hairs.is_empty() or (robes.is_empty() and tops.is_empty()) or shoes.is_empty():
		return {"error": "body %s has no hair, clothes or shoes in %s" % [body, lib]}
	var names: Array = hairs.map(func(h: Array) -> String: return h[0])
	var weights: Array = hairs.map(func(h: Array) -> float: return h[1])
	var worn: Array[String] = []
	if weights.all(func(w: float) -> bool: return w == weights[0]):
		worn.append(_choice(rng, names))
	else:
		worn.append(_choices(rng, names, weights))
	var top: String
	var cls: String
	if not tops.is_empty() and (robes.is_empty() or rng.randf() < 0.3):
		top = _choice(rng, tops)
		cls = pieces[top]["class"]
		var bottoms: Array = by.call("bottom", NEAR[cls])
		if bottoms.is_empty():
			bottoms = by.call("bottom", [])
		if bottoms.is_empty():
			return {"error": "body %s has a top but no bottom in %s" % [body, lib]}
		worn.append(top)
		worn.append(_choice(rng, bottoms))
	else:
		top = _choice(rng, robes)
		cls = pieces[top]["class"]
		worn.append(top)
	worn.append(_choice(rng, shoes))
	# accessories: at most one in each place (head, face, waist, arms), each only
	# where it fits (accessory_fits); a hairstyle with its own ornaments takes no
	# more on the head
	var taken := {}
	if all[worn[0]].get("ornamented", false):
		taken["head"] = true
	var clothes: Array = []
	for p in worn.slice(1):
		if pieces[p]["slot"] in ["robe", "top"]:
			clothes.append(pieces[p])
	var accessories: Array = by.call("accessory", [])
	for a: String in _sample(rng, accessories):
		var m: Dictionary = pieces[a]
		var place: String = m.get("place", "head")
		if taken.has(place) or not accessory_fits(m, cls, pieces[worn[0]], clothes):
			continue
		var chance := accessory_chance(m)
		if chance < 0.0:
			return {"error": "an accessory chance is a number over 0 and at most 1: %s (%s)" % [m.get("chance"), a]}
		if rng.randf() < chance:
			worn.append(a)
			taken[place] = true

	var hair_name: String
	var hair_rgb: Array
	var pal_hair: Dictionary = pal["hair"]
	if rng.randf() < GREY_CHANCE[age]:
		hair_name = _choice(rng, GREYS[age])
		hair_rgb = _rgb(pal_hair[hair_name])
	else:
		# greying is only by the chance above; silver and white stay for the
		# young too, as the striking colours of cultivators they are, but nobody
		# young is drawn greying
		var not_grey := pal_hair.duplicate()
		not_grey.erase("canoso")
		var hp := _pick(rng, not_grey)
		hair_name = hp[0]
		hair_rgb = _rgb(hp[1])
	var beard_paint := ""
	if sex == "m" and not child:
		var beard: String = _weighted(rng, BEARDS[age])
		if beard.begins_with("a__"):
			if pieces.has(beard):
				worn.append(beard)
			# the beard painted under it stays even if this body has no 3D one
			# (none for a beard not curated)
			beard_paint = all.get(beard, {}).get("paint", "")
		else:
			beard_paint = beard
	var sp := _pick(rng, pal["skin"])
	var ep := _pick(rng, pal["eyes"])
	var colours := {worn[0]: [drift(hair_rgb, rng)]}
	for p in worn.slice(1):
		if pieces[p]["slot"] == "beard":
			# the very colour of the hair: drifted apart, hair, 3D beard and
			# painted beard were three shades
			colours[p] = [(colours[worn[0]][0] as Array).duplicate()]
			continue
		if not dyed(lib, body, p):
			colours[p] = []
			continue
		var group := cloth_group(pal, pieces[p], cls, sex)
		var main := _rgb(_pick(rng, group)[1])
		var shares := zones_of(lib, body, p)
		var cs: Array = [main]
		for i in range(1, mini(shares.size(), 3)):
			cs.append(zone_colour(pal, group, main, i, shares[i], rng))
		colours[p] = cs
	var ex_keys := _sorted_keys(ex)
	var expr: String = _choices(rng, ex_keys, ex_keys.map(func(k: String) -> float: return ex[k]))
	var out := {
		"body": body, "sex": sex, "class": cls, "age": age, "pieces": Array(worn), "colours": colours,
		"skin": _rgb(sp[1]), "eyes": _rgb(ep[1]), "expression": expr,
		"names": {"hair": hair_name, "skin": sp[0], "eyes": ep[0]},
	}
	if beard_paint != "":
		out["beard"] = beard_paint
	return out


## What makes two characters look the same: the same body, age, beard, pieces
## (in any order: the accessories are drawn in a random one), colours, skin,
## eyes and expression.
static func look(c: Dictionary) -> String:
	var pieces: Array = (c["pieces"] as Array).duplicate()
	pieces.sort()
	return JSON.stringify([c["body"], c["age"], c.get("beard"), pieces, c["colours"], c["skin"], c["eyes"],
		c["expression"]], "", true)


# Python's random.Random helpers, on Godot's generator.

## rng.choice: one item drawn evenly.
static func _choice(rng: RandomNumberGenerator, items: Array) -> Variant:
	return items[rng.randi_range(0, items.size() - 1)]


## rng.choices(items, weights)[0]: one item, as likely as its weight.
static func _choices(rng: RandomNumberGenerator, items: Array, weights: Array) -> Variant:
	var total := 0.0
	for w: Variant in weights:
		total += float(w)
	var x := rng.randf() * total
	var acc := 0.0
	for i in items.size():
		acc += float(weights[i])
		if x < acc:
			return items[i]
	return items[items.size() - 1]


## rng.sample(items, len(items)): all the items in a random order.
static func _sample(rng: RandomNumberGenerator, items: Array) -> Array:
	var out := items.duplicate()
	for i in range(out.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: Variant = out[i]
		out[i] = out[j]
		out[j] = t
	return out


## A key of d drawn with its value as weight (in d's own order).
static func _weighted(rng: RandomNumberGenerator, d: Dictionary) -> Variant:
	return _choices(rng, d.keys(), d.values())
