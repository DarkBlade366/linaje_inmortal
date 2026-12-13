extends GutTest
## Step 0 smoke test: the project is configured the way the design asks for.


func test_project_has_a_name() -> void:
	assert_eq(ProjectSettings.get_setting("application/config/name"), "Linaje Inmortal")


func test_viewport_is_portrait() -> void:
	var width: int = ProjectSettings.get_setting("display/window/size/viewport_width")
	var height: int = ProjectSettings.get_setting("display/window/size/viewport_height")
	assert_gt(height, width, "the game is designed for one-handed portrait play")


func test_the_app_icon_is_the_lit_lantern_square_and_large() -> void:
	var path: String = ProjectSettings.get_setting("application/config/icon", "")
	assert_eq(path, "res://assets/app_icon/icon.png")
	var icon := load(path) as Texture2D
	assert_not_null(icon, "the icon file must load")
	assert_eq(icon.get_width(), icon.get_height(), "an app icon is square")
	assert_gte(icon.get_width(), 512, "stores ask for at least 512 pixels")


func test_the_lantern_stays_inside_the_circle_android_keeps() -> void:
	var fore := (load("res://assets/app_icon/foreground.png") as Texture2D).get_image()
	var size := fore.get_width()
	var centre := Vector2(size, size) / 2.0
	# Android keeps a circle of about two thirds of an adaptive icon.
	var keep := size * 0.66 / 2.0
	var outside := 0
	for y in range(0, size, 4):
		for x in range(0, size, 4):
			if fore.get_pixel(x, y).a > 0.5 and Vector2(x, y).distance_to(centre) > keep:
				outside += 1
	assert_eq(outside, 0, "no part of the lantern is cut off by the round mask")
	assert_gt(fore.get_pixel(size / 2, size / 2).a, 0.9, "the lantern fills the middle")
	assert_lt(fore.get_pixel(4, 4).a, 0.1, "the corners are clear")



func test_the_icon_lantern_is_the_official_one_and_whole() -> void:
	# Every solid pixel of the game's own lit lantern is solid in the icon too:
	# no bronze faded into the night, no piece of roof or foot lost.
	var fore := (load("res://assets/app_icon/foreground.png") as Texture2D).get_image()
	var lamp := (load("res://assets/lamp/lamp_lit.png") as Texture2D).get_image()
	var used := lamp.get_used_rect()
	var opaque := Rect2i()
	for y in fore.get_height():
		for x in fore.get_width():
			if fore.get_pixel(x, y).a > 0.95:
				opaque = Rect2i(x, y, 1, 1) if opaque.size == Vector2i.ZERO else opaque.expand(Vector2i(x, y))
	opaque.size += Vector2i.ONE
	var scale := float(opaque.size.y) / used.size.y
	assert_almost_eq(float(opaque.size.x) / used.size.x, scale, 0.03, "same shape as the official lantern")
	var faded := 0
	var solid := 0
	for y in range(used.position.y, used.end.y, 3):
		for x in range(used.position.x, used.end.x, 3):
			# Inner pixels only: the very edge moves a pixel when scaled.
			if lamp.get_pixel(x, y).a < 0.99 or not _solid_around(lamp, x, y, 4):
				continue
			solid += 1
			var at := opaque.position + Vector2i(roundi((x - used.position.x) * scale), roundi((y - used.position.y) * scale))
			if fore.get_pixelv(at.clamp(opaque.position, opaque.end - Vector2i.ONE)).a < 0.9:
				faded += 1
	assert_gt(solid, 1000)
	assert_lt(float(faded) / solid, 0.002, "the lantern is whole, nothing see-through")


func _solid_around(image: Image, x: int, y: int, reach: int) -> bool:
	for d: Vector2i in [Vector2i(reach, 0), Vector2i(-reach, 0), Vector2i(0, reach), Vector2i(0, -reach)]:
		var p := Vector2i(x, y) + d
		if p.x < 0 or p.y < 0 or p.x >= image.get_width() or p.y >= image.get_height():
			return false
		if image.get_pixelv(p).a < 0.99:
			return false
	return true
