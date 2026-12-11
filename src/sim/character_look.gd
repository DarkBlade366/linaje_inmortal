class_name CharacterLook
extends RefCounted
## What one person looks like: the pieces they wear and their colours.
## The same look is drawn as a 2D portrait and as a 3D figure: every 2D piece
## names its 3D pair in data/character_pieces.json.
## Provisional: only the young man's body has its pieces.

const PIECES_PATH := "res://data/character_pieces.json"
const ZONES: Array[String] = ["main", "trim", "under", "belt", "shoes"]

var body := "young_man"
var dress_class := "common"
var hair := ""
var face := ""
var top := ""
var bottom := ""
var robe := ""
var shoes := ""
## Three tones (shadow, middle, light) for the hair and for each cloth zone.
var colors := {}
## The skin of the painted portrait; skin tones come with the other bodies.
var skin := Color8(238, 210, 188)

static var _catalog := {}


static func catalog() -> Dictionary:
	if _catalog.is_empty():
		var text := FileAccess.get_file_as_string(PIECES_PATH)
		_catalog = JSON.parse_string(text)
	return _catalog


## The three tones of a cloth from its middle one.
static func ramp_from_mid(mid: Color) -> Array[Color]:
	var shadow := Color(mid.r * 0.28, mid.g * 0.28, mid.b * 0.28)
	var light := mid.lerp(Color.WHITE, 0.55)
	return [shadow, mid, light]


static func _rgb(values: Array) -> Color:
	return Color8(int(values[0]), int(values[1]), int(values[2]))


## A look drawn at random from a seed, following the dress rules: what is
## worn suits the person's class, and the bottom suits the top.
static func draw(body_kind: String, seed_value: int) -> CharacterLook:
	var cat := catalog()
	var pieces: Dictionary = cat["bodies"][body_kind]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var look := CharacterLook.new()
	look.body = body_kind
	look.dress_class = _weighted(rng, cat["class_weights"])
	var near: Array = cat["near"][look.dress_class]
	look.hair = _pick(rng, pieces["hair"].keys())
	look.face = _pick(rng, pieces["face"])
	var robes := _of_class(pieces["robe"], [look.dress_class])
	if not robes.is_empty() and rng.randf() < float(cat["robe_chance"]):
		look.robe = _pick(rng, robes)
	else:
		var tops := _of_class(pieces["top"], [look.dress_class])
		var others := _of_class(pieces["top"], near)
		look.top = _pick(rng, tops if tops.size() > 0 and rng.randf() < 0.6 else others)
		var top_class: String = pieces["top"][look.top]["class"]
		var bottoms: Array = []
		for id: String in pieces["bottom"]:
			var c: String = pieces["bottom"][id]["class"]
			if c in near and c in cat["near"][top_class]:
				bottoms.append(id)
		look.bottom = _pick(rng, bottoms)
	var shoes_ok: Array = []
	for id: String in pieces["shoes"]:
		if look.dress_class in pieces["shoes"][id]["classes"]:
			shoes_ok.append(id)
	look.shoes = _pick(rng, shoes_ok)
	var hair_tones: Array = cat["hair_colors"][rng.randi_range(0, cat["hair_colors"].size() - 1)]
	look.colors["hair"] = [_jitter(rng, _rgb(hair_tones[0])), _jitter(rng, _rgb(hair_tones[1])), _jitter(rng, _rgb(hair_tones[2]))]
	var palette: Array = cat["cloth_colors"][look.dress_class].duplicate()
	for zone in ZONES:
		if palette.is_empty():
			palette = cat["cloth_colors"][look.dress_class].duplicate()
		var mid := _jitter(rng, _rgb(palette.pop_at(rng.randi_range(0, palette.size() - 1))))
		look.colors[zone] = ramp_from_mid(mid)
	return look


## The 2D layers of the portrait, from the bottom up.
func layers_2d() -> Array[String]:
	var out: Array[String] = ["shoes_" + shoes]
	if robe != "":
		out.append("robe_" + robe)
	else:
		out.append("bottom_" + bottom)
		out.append("top_" + top)
	out.append("face_" + face)
	out.append("hair_" + hair)
	return out


## The 3D pieces of the figure, each the pair of a 2D piece.
func pieces_3d() -> Array[String]:
	var pieces: Dictionary = catalog()["bodies"][body]
	var out: Array[String] = [pieces["hair"][hair], pieces["shoes"][shoes]["3d"]]
	if robe != "":
		out.append(pieces["robe"][robe]["3d"])
	else:
		out.append(pieces["top"][top]["3d"])
		out.append(pieces["bottom"][bottom]["3d"])
	return out


## The colour zone each 2D layer is painted with.
func zone_of_layer(layer: String) -> String:
	if layer.begins_with("hair_"):
		return "hair"
	if layer.begins_with("shoes_"):
		return "shoes"
	if layer.begins_with("bottom_"):
		return "under"
	return "main"


## Two people with the same key look exactly alike.
func key() -> String:
	return "|".join([body, hair, face, top, bottom, robe, shoes,
		(colors["hair"][1] as Color).to_html(), (colors["main"][1] as Color).to_html()])


static func _of_class(group: Dictionary, classes: Array) -> Array:
	var out: Array = []
	for id: String in group:
		if group[id]["class"] in classes:
			out.append(id)
	return out


static func _pick(rng: RandomNumberGenerator, options: Array) -> String:
	return options[rng.randi_range(0, options.size() - 1)]


static func _weighted(rng: RandomNumberGenerator, weights: Dictionary) -> String:
	var total := 0.0
	for k: String in weights:
		total += float(weights[k])
	var roll := rng.randf() * total
	for k: String in weights:
		roll -= float(weights[k])
		if roll <= 0.0:
			return k
	return weights.keys()[-1]


static func _jitter(rng: RandomNumberGenerator, c: Color) -> Color:
	var n := 10.0 / 255.0
	return Color(clampf(c.r + rng.randf_range(-n, n), 0, 1), clampf(c.g + rng.randf_range(-n, n), 0, 1),
		clampf(c.b + rng.randf_range(-n, n), 0, 1))
