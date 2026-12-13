extends GutTest
## The colour a beard is painted on the face in (the character generator's viewer): the hair's own,
## unless hair and skin are about as light, then pushed off the skin's lightness so the beard reads.

const WARDROBE := preload("res://tools/prototypes/cloth/wardrobe.gd")


func _c(r: int, g: int, b: int) -> Color:
	return Color8(r, g, b)


func _contrast(hair: Color, skin: Color) -> float:
	return absf(WARDROBE.beard_colour(hair, skin).get_luminance() - skin.get_luminance())


func test_a_beard_far_from_the_skin_keeps_the_hair_colour() -> void:
	var black := _c(28, 34, 58); var pale := _c(255, 238, 228)
	assert_eq(WARDROBE.beard_colour(black, pale), black, "dark hair on pale skin")
	var white := _c(206, 206, 212); var dark := _c(114, 78, 54)
	assert_eq(WARDROBE.beard_colour(white, dark), white, "white hair on dark skin")


func test_dark_brown_on_dark_skin_is_darkened_until_it_reads() -> void:
	var brown := _c(58, 34, 22); var dark := _c(114, 78, 54)
	var out := WARDROBE.beard_colour(brown, dark)
	assert_lt(out.get_luminance(), brown.get_luminance(), "darker than the hair")
	assert_almost_eq(_contrast(brown, dark), WARDROBE.BEARD_CONTRAST, 0.02)


func test_white_on_pale_skin_turns_grey_not_lighter() -> void:
	var white := _c(206, 206, 212); var pale := _c(255, 238, 228)
	var out := WARDROBE.beard_colour(white, pale)
	assert_lt(out.get_luminance(), white.get_luminance())
	assert_almost_eq(_contrast(white, pale), WARDROBE.BEARD_CONTRAST, 0.02)


func test_hair_a_little_lighter_than_a_dark_skin_is_lightened() -> void:
	var hair := _c(140, 96, 58); var skin := _c(114, 78, 54)
	assert_gt(WARDROBE.beard_colour(hair, skin).get_luminance(), hair.get_luminance())
	assert_gt(_contrast(hair, skin), WARDROBE.BEARD_CONTRAST - 0.02)


func test_every_palette_pair_reads() -> void:
	var palette: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/prototypes/cloth/palette.json"))
	for h in palette.hair:
		for s in palette.skin:
			var hair := _c(palette.hair[h][0], palette.hair[h][1], palette.hair[h][2])
			var skin := _c(palette.skin[s][0], palette.skin[s][1], palette.skin[s][2])
			assert_gt(_contrast(hair, skin), WARDROBE.BEARD_CONTRAST - 0.02, "%s on %s" % [h, s])
