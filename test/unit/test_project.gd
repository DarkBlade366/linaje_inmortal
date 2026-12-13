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
