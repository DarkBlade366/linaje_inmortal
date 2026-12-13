extends GutTest
## How much darker the viewer of the character generator draws the wrinkle layer on each skin
## (wardrobe.gd, wrinkle_darker): nothing more on fair skins, more the darker the skin, so age reads on
## every skin of the palette.

const WARDROBE := preload("res://tools/prototypes/cloth/wardrobe.gd")


func _palette_skins() -> Dictionary:
	var palette: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/prototypes/cloth/palette.json"))
	var out := {}
	for s in palette.skin:
		out[s] = Color8(palette.skin[s][0], palette.skin[s][1], palette.skin[s][2])
	return out


func test_fair_skins_are_left_as_they_were() -> void:
	var skins := _palette_skins()
	for s in ["porcelana", "clara", "melocotón"]:
		assert_eq(WARDROBE.wrinkle_darker(skins[s]), 0.0, s)
	assert_eq(WARDROBE.wrinkle_darker(Color(1, 1, 1)), 0.0, "white")


func test_the_darkest_skin_takes_the_most() -> void:
	var skins := _palette_skins()
	assert_almost_eq(WARDROBE.wrinkle_darker(skins["oscura"]), WARDROBE.WRINKLE_DARKER, 0.01)
	# never past it, even on a skin darker than any in the palette
	assert_eq(WARDROBE.wrinkle_darker(Color(0, 0, 0)), WARDROBE.WRINKLE_DARKER)


func test_darker_skin_never_less() -> void:
	# along the palette from the fairest to the darkest skin the darkening only grows, and the middle
	# skins take some of it
	var skins := _palette_skins()
	var order := ["porcelana", "clara", "melocotón", "trigueña", "canela", "morena", "oscura"]
	var last := -1.0
	for s in order:
		var k: float = WARDROBE.wrinkle_darker(skins[s])
		assert_true(k >= last, "%s: %f after %f" % [s, k, last])
		last = k
	assert_between(WARDROBE.wrinkle_darker(skins["canela"]), 0.01, WARDROBE.WRINKLE_DARKER - 0.01)
	assert_between(WARDROBE.wrinkle_darker(skins["morena"]), 0.01, WARDROBE.WRINKLE_DARKER - 0.01)


func test_the_wrinkles_stay_a_shade_of_the_skin() -> void:
	# darkened, the colour keeps its hue: each channel scaled alike
	var skins := _palette_skins()
	var c: Color = skins["oscura"].darkened(WARDROBE.wrinkle_darker(skins["oscura"]))
	assert_almost_eq(c.r / skins["oscura"].r, c.b / skins["oscura"].b, 0.001)
	assert_lt(c.get_luminance(), skins["oscura"].get_luminance())
