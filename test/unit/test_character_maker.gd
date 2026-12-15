extends GutTest
## The player's own look, made by hand (CharacterMaker). The generator's pack
## is not in the repository: without it these tests are pending.

var maker: CharacterMaker
var cur: Dictionary
var pal: Dictionary


func before_each() -> void:
	cur = CharacterDraw.load_curation()
	pal = CharacterDraw.load_palette()
	maker = CharacterMaker.new(CharacterMaker.pack_dir(), cur, pal, 7)


func _ready_pack() -> bool:
	if CharacterMaker.pack_dir() == "":
		pending("the generator's package is not on this machine")
		return false
	return true


func _make(body: String) -> void:
	assert_true(maker.draw_new(body), "drawn")


# --- drawing -------------------------------------------------------------------

func test_a_drawn_look_is_young_of_the_body_asked() -> void:
	if not _ready_pack():
		return
	for body: String in CharacterMaker.BODIES:
		_make(body)
		assert_eq(maker.look.body, body)
		assert_eq(int(maker.look.age), 0, "the player is young")
		assert_ne(maker.worn("hair"), "")
		assert_ne(maker.worn("clothes"), "")
		assert_ne(maker.worn("shoes"), "")


func test_a_child_or_an_unknown_body_is_refused() -> void:
	if not _ready_pack():
		return
	_make("mujer")
	var before := maker.look.duplicate(true)
	assert_false(maker.draw_new("nino"), "no child protagonist")
	assert_false(maker.draw_new("dragon"))
	assert_eq(maker.look, before, "the look is kept")


func test_every_colour_worn_is_named() -> void:
	if not _ready_pack():
		return
	for i in 20:
		maker.draw_new()
		for paint: String in CharacterMaker.PAINTS:
			if maker.can_paint(paint):
				assert_true(maker.colours(paint).has(maker.colour_of(paint)), "%s named (%s)" % [paint, maker.colour_of(paint)])


func test_another_body_is_a_whole_new_look() -> void:
	if not _ready_pack():
		return
	_make("hombre")
	assert_true(maker.set_body("mujer"))
	assert_eq(maker.look.body, "mujer")
	assert_eq(maker.look.sex, "f")
	for p: String in maker.look.pieces:
		assert_true(cur.pieces[p].sex in ["f", "both"], "%s is a woman's" % p)


# --- pieces --------------------------------------------------------------------

func test_the_pieces_offered_are_read_from_the_pack_for_the_body() -> void:
	if not _ready_pack():
		return
	for body: String in CharacterMaker.BODIES:
		_make(body)
		var sex: String = CharacterDraw.BODIES[body]
		for slot: String in ["hair", "clothes", "shoes"]:
			var offered := maker.offered(slot)
			assert_gt(offered.size(), 1, "%s has choices of %s" % [body, slot])
			for p in offered:
				assert_true(cur.pieces[p].sex in [sex, "both"], p)
				assert_true(FileAccess.file_exists(CharacterMaker.pack_dir().path_join(body).path_join(p + ".glb")), p)


func test_a_new_piece_in_the_curation_is_offered_without_a_list() -> void:
	if not _ready_pack():
		return
	_make("mujer")
	var hair := maker.offered("hair")[0]
	var count := maker.offered("hair").size()
	# the same model under another curated name: the maker offers it as soon as
	# the curation has it and the pack its file
	var copy := cur.duplicate(true)
	copy.pieces.erase(hair)
	var fewer := CharacterMaker.new(CharacterMaker.pack_dir(), copy, pal, 7)
	assert_true(fewer.take(maker.look))
	assert_eq(fewer.offered("hair").size(), count - 1, "one curated piece fewer, one choice fewer")


func test_wearing_a_hairstyle_keeps_the_hair_colour() -> void:
	if not _ready_pack():
		return
	_make("mujer")
	assert_true(maker.paint("hair", "caoba"))
	var other: String = maker.offered("hair").filter(func(h: String) -> bool: return h != maker.worn("hair"))[0]
	assert_true(maker.wear("hair", other))
	assert_eq(maker.worn("hair"), other)
	assert_eq(maker.look.pieces[0], other, "the hair is the first piece, as the generator keeps it")
	assert_eq(maker.colour_of("hair"), "caoba")
	assert_eq(maker.look.colours[other][0], CharacterMaker._rgb(pal.hair["caoba"]))


func test_a_robe_takes_the_bottom_off_and_a_top_brings_one() -> void:
	if not _ready_pack():
		return
	_make("hombre")
	var robes: Array = maker.offered("clothes").filter(func(p: String) -> bool: return cur.pieces[p].slot == "robe")
	var tops: Array = maker.offered("clothes").filter(func(p: String) -> bool: return cur.pieces[p].slot == "top")
	assert_true(maker.wear("clothes", tops[0]))
	assert_ne(maker.worn("bottom"), "", "a top brings a bottom")
	assert_gt(maker.offered("bottom").size(), 0)
	assert_eq(maker.look["class"], cur.pieces[tops[0]]["class"], "the clothes give the class")
	assert_true(maker.wear("clothes", robes[0]))
	assert_eq(maker.worn("bottom"), "", "a robe takes it off")
	assert_eq(maker.offered("bottom").size(), 0, "nothing to choose under a robe")
	assert_false(maker.wear("bottom", tops[0]), "no bottom under a robe")
	assert_eq(maker.look.pieces.size(), maker.look.colours.size(), "a colour for each piece, no more")


func test_the_clothes_colour_is_kept_on_other_clothes() -> void:
	if not _ready_pack():
		return
	_make("mujer")
	var dyed: Array = maker.offered("clothes").filter(func(p: String) -> bool:
		return CharacterDraw.dyed(CharacterMaker.pack_dir(), "mujer", p))
	assert_true(maker.wear("clothes", dyed[0]))
	assert_true(maker.paint("clothes", "jade"))
	assert_true(maker.wear("clothes", dyed[1]))
	assert_eq(maker.colour_of("clothes"), "jade")
	assert_eq(maker.look.colours[dyed[1]][0], CharacterMaker._rgb(pal.cloth.common["jade"]))


func test_the_same_piece_and_colour_always_look_the_same() -> void:
	if not _ready_pack():
		return
	_make("hombre")
	maker.paint("clothes", "carmesí")
	var first: Array = maker.look.colours[maker.worn("clothes")].duplicate(true)
	maker.paint("clothes", "jade")
	maker.paint("clothes", "carmesí")
	assert_eq(maker.look.colours[maker.worn("clothes")], first, "the other zones do not change at random")


func test_an_accessory_may_be_none_and_only_one_that_fits_is_offered() -> void:
	if not _ready_pack():
		return
	for i in 20:
		maker.draw_new()
		var offered := maker.offered("accessory")
		assert_eq(offered[0], "", "none comes first")
		var hair: Dictionary = cur.pieces[maker.worn("hair")]
		for a in offered.slice(1):
			var m: Dictionary = cur.pieces[a]
			assert_true(CharacterDraw.accessory_fits(m, maker.look["class"], hair, [cur.pieces[maker.worn("clothes")]]), a)
			if hair.get("ornamented", false):
				assert_ne(m.get("place", "head"), "head", "an ornamented hairstyle takes nothing more on the head")
	_make("hombre")
	var some := maker.offered("accessory")
	if some.size() > 1:
		assert_true(maker.wear("accessory", some[1]))
		assert_eq(maker.worn("accessory"), some[1])
	assert_true(maker.wear("accessory", ""))
	assert_eq(maker.worn("accessory"), "")
	assert_eq(maker.piece_name(""), "Ninguno")


func test_an_accessory_that_no_longer_fits_is_taken_off() -> void:
	if not _ready_pack():
		return
	_make("mujer")
	var plain: Array = maker.offered("hair").filter(func(h: String) -> bool: return not cur.pieces[h].get("ornamented", false))
	var ornamented: Array = maker.offered("hair").filter(func(h: String) -> bool: return cur.pieces[h].get("ornamented", false))
	assert_true(maker.wear("hair", plain[0]))
	var head: Array = maker.offered("accessory").filter(func(a: String) -> bool: return a != "" and cur.pieces[a].get("place", "head") == "head")
	if head.is_empty():
		pending("no head ornament fits these clothes")
		return
	assert_true(maker.wear("accessory", head[0]))
	assert_true(maker.wear("hair", ornamented[0]))
	assert_eq(maker.worn("accessory"), "", "the hairstyle's own ornaments take the head")


func test_a_piece_not_offered_is_refused() -> void:
	if not _ready_pack():
		return
	_make("hombre")
	var before := maker.look.duplicate(true)
	var womans: String = cur.pieces.keys().filter(func(p: String) -> bool: return cur.pieces[p].sex == "f" and cur.pieces[p].slot == "hair")[0]
	assert_false(maker.wear("hair", womans), "a woman's hairstyle on a man")
	assert_false(maker.wear("hair", "nothing_at_all"))
	assert_false(maker.wear("shoes", ""), "only the accessory may be none")
	assert_eq(maker.look, before)


# --- colours and face ----------------------------------------------------------

func test_the_skin_and_eyes_are_painted_by_name() -> void:
	if not _ready_pack():
		return
	_make("mujer")
	assert_true(maker.paint("skin", "canela"))
	assert_true(maker.paint("eyes", "verde jade"))
	assert_eq(maker.look.skin, CharacterMaker._rgb(pal.skin["canela"]))
	assert_eq(maker.look.eyes, CharacterMaker._rgb(pal.eyes["verde jade"]))
	assert_eq(maker.colour_of("skin"), "canela")
	assert_false(maker.paint("skin", "jade"), "not a skin")


func test_the_young_have_no_grey_hair_to_choose() -> void:
	if not _ready_pack():
		return
	_make("hombre")
	assert_false(maker.colours("hair").has("canoso"))
	assert_true(maker.colours("hair").has("plateado"), "silver stays, a cultivator's colour")


func test_a_true_black_hair_comes_first_and_paints_the_hair() -> void:
	if not _ready_pack():
		return
	for body in ["hombre", "mujer"]:
		_make(body)
		assert_eq(String(maker.colours("hair").keys()[0]), "negro", body)
		assert_true(maker.paint("hair", "negro"), body)
		assert_eq(maker.colour_of("hair"), "negro", body)
		assert_eq(maker.look.colours[maker.worn("hair")], [CharacterMaker._rgb(pal.hair["negro"])], body)
	assert_true(maker.colours("hair").has("negro azulado"), "the palette's own stay")


func test_a_mans_shoes_are_sober_leathers() -> void:
	if not _ready_pack():
		return
	_make("hombre")
	assert_eq(maker.colours("shoes").keys(), (pal.shoes_m as Dictionary).keys())
	_make("mujer")
	assert_gt(maker.colours("shoes").size(), pal.shoes_m.size(), "a woman's take any cloth colour")


func test_a_piece_the_game_does_not_dye_has_no_colour_to_choose() -> void:
	if not _ready_pack():
		return
	_make("hombre")
	var hat := "a__bamboo_hat"
	if not maker.offered("accessory").has(hat):
		pending("the bamboo hat does not fit this look")
		return
	assert_true(maker.wear("accessory", hat))
	assert_false(maker.can_paint("accessory"))
	assert_eq(maker.colour_of("accessory"), "")
	assert_false(maker.paint("accessory", "jade"))


func test_beards_are_a_young_mans_only() -> void:
	if not _ready_pack():
		return
	_make("hombre")
	assert_eq(maker.beards(), ["", "shadow"] as Array[String])
	assert_true(maker.set_beard("shadow"))
	assert_eq(maker.look.beard, "shadow")
	assert_true(maker.set_beard(""))
	assert_false(maker.look.has("beard"))
	assert_false(maker.set_beard("full"), "a full beard is not a young man's")
	_make("mujer")
	assert_eq(maker.beards().size(), 0)
	assert_false(maker.set_beard("shadow"))


func test_the_expressions_are_the_bodys_everyday_ones() -> void:
	if not _ready_pack():
		return
	_make("mujer")
	assert_false(maker.expressions().has("Fcl_ALL_Sorrow"), "sorrow opens a woman's mouth")
	assert_true(maker.set_expression("Fcl_ALL_Fun"))
	assert_eq(maker.look.expression, "Fcl_ALL_Fun")
	assert_false(maker.set_expression("Fcl_ALL_Sorrow"))
	_make("hombre")
	assert_true(maker.expressions().has("Fcl_ALL_Sorrow"))


func test_a_made_look_dresses_like_anyone_else() -> void:
	if not _ready_pack():
		return
	_make("mujer")
	maker.paint("hair", "rubio")
	maker.wear("accessory", "")
	var dresser := CharacterDresser.new(CharacterMaker.pack_dir())
	var body := dresser.dress(maker.look)
	assert_not_null(body)
	assert_eq((body.get_meta("missing") as Array).size(), 0, "every piece is in the pack")
	body.free()


func test_a_game_look_is_taken_to_change() -> void:
	if not _ready_pack():
		return
	_make("hombre")
	var made := maker.look.duplicate(true)
	var other := CharacterMaker.new(CharacterMaker.pack_dir(), cur, pal, 99)
	assert_true(other.take(made))
	assert_eq(other.look, made)
	other.paint("skin", "morena")
	assert_ne(made.skin, other.look.skin, "a copy: the game's is not changed until kept")
	assert_false(other.take({}), "nothing to take")
	assert_false(other.take({"body": "nino"}), "no child")


# --- colours by zone, and any colour ------------------------------------------

## A dyed robe of the body with the most zones.
func _robe_of_most_zones(body: String) -> String:
	var best := ""
	for p: String in maker.offered("clothes"):
		if not CharacterDraw.dyed(CharacterMaker.pack_dir(), body, p):
			continue
		if best == "" or CharacterDraw.zones_of(CharacterMaker.pack_dir(), body, p).size() > CharacterDraw.zones_of(CharacterMaker.pack_dir(), body, best).size():
			best = p
	return best


func test_a_dyed_piece_has_up_to_three_colours_and_the_rest_one() -> void:
	if not _ready_pack():
		return
	_make("mujer")
	var robe := _robe_of_most_zones("mujer")
	assert_true(maker.wear("clothes", robe))
	var zones := CharacterDraw.zones_of(CharacterMaker.pack_dir(), "mujer", robe).size()
	assert_eq(maker.zone_count("clothes"), clampi(zones, 1, CharacterMaker.ZONES))
	assert_gt(maker.zone_count("clothes"), 1, "some robe has more than one colour")
	for paint in ["skin", "eyes", "hair"]:
		assert_eq(maker.zone_count(paint), 1, paint)
	assert_eq(maker.zone_count("accessory") if maker.worn("accessory") == "" else 0, 0, "nothing worn, nothing to paint")


func test_a_zone_chosen_stays_when_the_main_colour_changes() -> void:
	if not _ready_pack():
		return
	_make("mujer")
	assert_true(maker.wear("clothes", _robe_of_most_zones("mujer")))
	assert_eq(maker.zone_name("clothes", 1), "", "goes with the main colour by itself")
	assert_true(maker.paint_zone("clothes", 1, "jade"))
	var jade := CharacterMaker._rgb(pal.cloth.common["jade"])
	assert_eq(maker.zone_rgb("clothes", 1), jade)
	assert_eq(maker.zone_name("clothes", 1), "jade")
	var third_before := maker.zone_rgb("clothes", 2)
	assert_true(maker.paint("clothes", "escarlata") or maker.paint("clothes", String(maker.colours("clothes").keys()[3])))
	assert_eq(maker.zone_rgb("clothes", 1), jade, "kept")
	if maker.zone_count("clothes") > 2:
		assert_ne(maker.zone_rgb("clothes", 2), [], "the third still has one")
		assert_eq(maker.zone_name("clothes", 2), "", "not chosen: still going with the main one")
	assert_true(third_before.size() == 3 or maker.zone_count("clothes") < 3)


func test_any_colour_can_be_chosen_and_stays_on_other_clothes() -> void:
	if not _ready_pack():
		return
	_make("hombre")
	var dyed: Array = maker.offered("clothes").filter(func(p: String) -> bool:
		return CharacterDraw.dyed(CharacterMaker.pack_dir(), "hombre", p))
	assert_true(maker.wear("clothes", dyed[0]))
	var mine := Color8(12, 200, 90)
	assert_true(maker.paint_free("clothes", 0, mine))
	assert_eq(maker.colour_of("clothes"), CharacterMaker.OWN)
	assert_eq(maker.zone_rgb("clothes", 0), [12, 200, 90])
	assert_true(maker.wear("clothes", dyed[1]))
	assert_eq(maker.zone_rgb("clothes", 0), [12, 200, 90], "the same colour on the other robe")
	assert_eq(maker.colour_of("clothes"), CharacterMaker.OWN)
	assert_true(maker.paint("clothes", "jade"))
	assert_eq(maker.colour_of("clothes"), "jade", "a colour offered replaces it")


func test_the_hair_and_eyes_take_any_colour_but_not_the_skin() -> void:
	if not _ready_pack():
		return
	_make("hombre")
	assert_true(maker.paint_free("hair", 0, Color8(200, 20, 180)))
	assert_eq(maker.zone_rgb("hair", 0), [200, 20, 180])
	assert_eq(maker.colour_of("hair"), CharacterMaker.OWN)
	var other_hair: String = maker.offered("hair").filter(func(h: String) -> bool: return h != maker.worn("hair"))[0]
	assert_true(maker.wear("hair", other_hair))
	assert_eq(maker.zone_rgb("hair", 0), [200, 20, 180], "kept on another hairstyle")
	assert_true(maker.paint_free("eyes", 0, Color8(250, 0, 0)))
	assert_eq(maker.look.eyes, [250, 0, 0])
	assert_false(maker.can_paint_free("skin"))
	var skin: Array = maker.look.skin.duplicate()
	assert_false(maker.paint_free("skin", 0, Color.GREEN))
	assert_eq(maker.look.skin, skin, "no green skin")


func test_a_zone_out_of_range_or_a_colour_not_offered_is_refused() -> void:
	if not _ready_pack():
		return
	_make("mujer")
	assert_false(maker.paint_zone("clothes", 5, "jade"))
	assert_false(maker.paint_zone("clothes", -1, "jade"))
	assert_false(maker.paint_free("hair", 1, Color.RED), "hair has one colour")
	assert_false(maker.paint_zone("clothes", 1, "no existe"))
	assert_eq(maker.zone_rgb("clothes", 9), [])


func test_the_colours_chosen_come_back_with_a_saved_look() -> void:
	if not _ready_pack():
		return
	_make("mujer")
	assert_true(maker.wear("clothes", _robe_of_most_zones("mujer")))
	assert_true(maker.paint_free("clothes", 0, Color8(10, 20, 30)))
	assert_true(maker.paint_zone("clothes", 1, "jade"))
	var saved: Dictionary = JSON.parse_string(JSON.stringify(maker.look))
	var again := CharacterMaker.new(CharacterMaker.pack_dir(), cur, pal, 1)
	assert_true(again.take(saved))
	assert_eq(again.colour_of("clothes"), CharacterMaker.OWN)
	assert_eq(again.zone_name("clothes", 1), "jade")
	var other: String = again.offered("clothes").filter(func(p: String) -> bool:
		return p != again.worn("clothes") and CharacterDraw.dyed(CharacterMaker.pack_dir(), "mujer", p))[0]
	assert_true(again.wear("clothes", other))
	assert_eq(again.zone_rgb("clothes", 0), [10, 20, 30], "the own colour survives the save")


func test_no_ornament_takes_off_every_ornament_drawn() -> void:
	if not _ready_pack():
		return
	# the generator sometimes draws two ornaments (seed 11: a pendant and a buyao)
	var two := 0
	for seed in 40:
		var m := CharacterMaker.new(CharacterMaker.pack_dir(), cur, pal, seed)
		assert_true(m.draw_new("mujer" if seed % 2 else "hombre"))
		var worn_two: bool = m._of_worn("accessory").size() > 1
		if worn_two:
			two += 1
		assert_true(m.wear("accessory", ""))
		assert_eq(m.worn("accessory"), "", "seed %d: nothing left" % seed)
		assert_eq(m._of_worn("accessory").size(), 0)
	assert_gt(two, 0, "some look had two, so this was really tried")
