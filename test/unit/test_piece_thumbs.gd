extends GutTest
## The pictures of the look-maker's choices (PieceThumbs), and the neutral
## figure they show (CharacterMaker.sample_look). The generator's pack is not
## in the repository: without it these tests are pending.

const CACHE := "user://test_piece_thumbs/"

var maker: CharacterMaker
var thumbs: PieceThumbs
var drawn: Array = []


func before_each() -> void:
	if DirAccess.dir_exists_absolute(CACHE):
		TestFolders.clear(CACHE)
	maker = CharacterMaker.new(CharacterMaker.pack_dir(), CharacterDraw.load_curation(), CharacterDraw.load_palette(), 3)
	thumbs = PieceThumbs.new(maker, null)
	thumbs.cache_dir = CACHE
	drawn = []
	thumbs.renderer = func(look: Dictionary, frame: String) -> Image:
		drawn.append([look, frame])
		return Image.create(4, 5, false, Image.FORMAT_RGBA8)
	add_child(thumbs)


func after_each() -> void:
	thumbs.free()


func after_all() -> void:
	if DirAccess.dir_exists_absolute(CACHE):
		TestFolders.clear(CACHE)
	DirAccess.remove_absolute(CACHE)


func _ready_pack() -> bool:
	if CharacterMaker.pack_dir() == "":
		pending("the generator's package is not on this machine")
		return false
	maker.draw_new("mujer")
	return true


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


# --- the neutral figure ------------------------------------------------------------

func test_a_sample_wears_the_choice_in_neutral_colours() -> void:
	if not _ready_pack():
		return
	var hair: String = maker.offered("hair")[2]
	var look := maker.sample_look("mujer", "hair", hair)
	assert_eq(look.pieces[0], hair)
	assert_eq(look.colours[hair], [CharacterMaker.NEUTRAL_HAIR])
	for p: String in look.pieces.slice(1):
		for c: Array in look.colours[p]:
			assert_eq(c, CharacterMaker.NEUTRAL_CLOTH, "%s in neutral cloth" % p)
	assert_eq(look.age, 0)
	assert_eq(look.expression, "Fcl_ALL_Neutral")


func test_a_sample_does_not_change_the_look_made() -> void:
	if not _ready_pack():
		return
	var before := maker.look.duplicate(true)
	maker.sample_look("hombre", "clothes", maker.offered("clothes")[0])
	assert_eq(maker.look, before)


func test_a_bottom_is_shown_under_a_top_and_a_shoe_on_the_feet() -> void:
	if not _ready_pack():
		return
	var cur := maker.cur
	var bottom: String = maker._of("bottom")[0]
	var look := maker.sample_look("mujer", "bottom", bottom)
	assert_true(look.pieces.has(bottom))
	var tops: Array = look.pieces.filter(func(p: String) -> bool: return cur.pieces[p].slot == "top")
	assert_eq(tops.size(), 1, "under a top")
	var shoe: String = maker.offered("shoes")[1]
	assert_true(maker.sample_look("mujer", "shoes", shoe).pieces.has(shoe))
	assert_eq(maker.frame_of("shoes", shoe), "feet")
	assert_eq(maker.frame_of("bottom", bottom), "legs")


func test_a_sample_of_the_other_body_is_of_that_body() -> void:
	if not _ready_pack():
		return
	var look := maker.sample_look("hombre", "body", "hombre")
	assert_eq(look.body, "hombre")
	assert_eq(look.sex, "m")
	for p: String in look.pieces:
		assert_true(maker.cur.pieces[p].sex in ["m", "both"], p)


func test_face_choices_show_on_the_head() -> void:
	if not _ready_pack():
		return
	assert_eq(maker.sample_look("mujer", "expression", "Fcl_ALL_Fun").expression, "Fcl_ALL_Fun")
	assert_eq(maker.sample_look("hombre", "beard", "shadow").beard, "shadow")
	assert_false(maker.sample_look("hombre", "beard", "").has("beard"))
	for row: String in ["expression", "beard", "hair"]:
		assert_eq(maker.frame_of(row, "x"), "head")
	assert_eq(maker.frame_of("clothes", "x"), "whole")
	assert_eq(maker.frame_of("body", "mujer"), "whole")


func test_an_ornament_is_shown_where_it_is_worn() -> void:
	if not _ready_pack():
		return
	assert_eq(maker.frame_of("accessory", "a__buyao"), "head")
	assert_eq(maker.frame_of("accessory", "a__jade_pendant"), "whole")
	var look := maker.sample_look("mujer", "accessory", "a__jade_pendant")
	assert_true(look.pieces.has("a__jade_pendant"))


# --- the pictures ------------------------------------------------------------------

func test_a_picture_is_made_once_then_kept_on_disk() -> void:
	if not _ready_pack():
		return
	var hair: String = maker.offered("hair")[0]
	assert_null(thumbs.texture("mujer", "hair", hair), "not made yet")
	watch_signals(thumbs)
	await _frames(3)
	assert_signal_emitted(thumbs, "made")
	assert_eq(drawn.size(), 1)
	assert_eq(drawn[0][1], "head")
	assert_not_null(thumbs.texture("mujer", "hair", hair), "kept")
	var key := thumbs.key_of("mujer", "hair", hair)
	assert_true(FileAccess.file_exists(CACHE.path_join(key + ".png")), "on disk")
	var again := PieceThumbs.new(maker, null)
	again.cache_dir = CACHE
	add_child(again)
	assert_not_null(again.texture("mujer", "hair", hair), "read from disk at once")
	assert_eq(again.made_count, 0, "nothing made again")
	again.free()


func test_a_piece_changed_in_the_pack_gets_a_new_picture() -> void:
	if not _ready_pack():
		return
	var hair: String = maker.offered("hair")[0]
	var glb := maker.lib.path_join("mujer").path_join(hair + ".glb")
	assert_string_ends_with(thumbs.key_of("mujer", "hair", hair), "_%d" % FileAccess.get_modified_time(glb),
		"the file's time is in its name")
	assert_string_ends_with(thumbs.key_of("mujer", "accessory", ""), "none_0")


func test_one_at_a_time_and_the_newest_asked_first() -> void:
	if not _ready_pack():
		return
	var hairs := maker.offered("hair")
	for h in hairs.slice(0, 3):
		thumbs.texture("mujer", "hair", h)
	assert_eq(thumbs.waiting(), 3)
	await _frames(1)
	assert_eq(drawn.size(), 1, "one a frame")
	assert_eq(drawn[0][0].pieces[0], hairs[2], "the last asked first")
	await _frames(3)
	assert_eq(thumbs.waiting(), 0)


func test_without_a_renderer_headless_nothing_is_made() -> void:
	if not _ready_pack():
		return
	thumbs.renderer = Callable()
	thumbs.texture("mujer", "hair", maker.offered("hair")[0])
	await _frames(3)
	assert_eq(thumbs.made_count, 0)
	assert_eq(thumbs.waiting(), 1, "waits for a screen")
