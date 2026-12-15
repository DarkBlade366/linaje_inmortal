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
		assert_eq(maker.look.colours[maker.worn("hair")], [CharacterMaker._rgb(CharacterMaker.EXTRA_HAIR["negro"])], body)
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
