extends GutTest
## Step 0 smoke test: the project is configured the way the design asks for.


func test_project_has_a_name() -> void:
	assert_eq(ProjectSettings.get_setting("application/config/name"), "Linaje Inmortal")


func test_viewport_is_portrait() -> void:
	var width: int = ProjectSettings.get_setting("display/window/size/viewport_width")
	var height: int = ProjectSettings.get_setting("display/window/size/viewport_height")
	assert_gt(height, width, "the game is designed for one-handed portrait play")
