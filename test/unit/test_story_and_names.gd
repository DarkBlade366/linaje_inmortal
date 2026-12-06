extends GutTest
## Phase 2: the written opening and the lists of names.


func test_the_real_story_file_is_valid() -> void:
	var story := Story.load_from_file("res://data/story.json")
	assert_eq(story.errors.size(), 0, "errors: %s" % ", ".join(story.errors))
	assert_eq(story.opening.size(), 6)
	assert_eq(story.opening[0].lamp, StoryPage.Lamp.OUT)
	assert_eq(story.opening[0].old_lamp, StoryPage.OldLamp.HIDDEN)
	assert_eq(story.opening[4].old_lamp, StoryPage.OldLamp.LEANING)


func test_the_opening_names_the_player_and_the_family() -> void:
	var story := Story.load_from_file("res://data/story.json")
	var whole := ""
	for page in story.opening:
		whole += page.text_for("Mei", "Zhao")
	assert_string_contains(whole, "la familia Zhao")
	assert_string_contains(whole, "es tuyo, Mei")
	assert_false(whole.contains("{"), "no placeholder is left unwritten")


func test_a_missing_story_file_is_reported() -> void:
	assert_string_contains(Story.load_from_file("res://data/nothing.json").errors[0], "file not found")


func test_a_story_without_opening_is_reported() -> void:
	assert_string_contains(Story.from_dict({}).errors[0], "'opening'")
	assert_string_contains(Story.from_dict({"opening": []}).errors[0], "'opening'")


func test_a_broken_page_is_reported_with_its_place() -> void:
	var real: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/story.json"))
	var story := Story.from_dict({"moments": real["moments"], "opening": [
		{"text": "Bien", "lamp": "out", "old_lamp": "hidden"},
		{"text": "  ", "lamp": "bright", "old_lamp": 3},
		"not a page",
	]})
	assert_eq(story.errors.size(), 4)
	assert_string_contains(story.errors[0], "story.opening[1]: 'text'")
	assert_string_contains(story.errors[1], "story.opening[1]: 'lamp'")
	assert_string_contains(story.errors[2], "story.opening[1]: 'old_lamp'")
	assert_string_contains(story.errors[3], "story.opening[2]: must be an object")


func test_the_real_name_lists_are_valid() -> void:
	var lists := NameLists.load_from_file("res://data/names.json")
	assert_eq(lists.errors.size(), 0, "errors: %s" % ", ".join(lists.errors))
	assert_gt(lists.family.size(), 10)
	assert_gt(lists.given.size(), 10)


func test_the_dice_choose_the_suggestion() -> void:
	var lists := NameLists.from_dict({"family": ["Li", "Zhao", "Chen"], "given_female": ["Mei"], "given_male": ["Wei"]})
	assert_eq(lists.suggest(FixedDice.new([0.0, 0.0])), PackedStringArray(["Mei", "Li"]))
	assert_eq(lists.suggest(FixedDice.new([0.5, 0.999999])), PackedStringArray(["Wei", "Chen"]))


func test_names_that_cannot_be_used_are_reported() -> void:
	var lists := NameLists.from_dict({"family": ["Li", "L1", 7], "given_female": [], "given_male": ["Wei"]})
	assert_eq(lists.errors.size(), 3)
	assert_eq(lists.family, PackedStringArray(["Li"]))


func test_a_missing_names_file_is_reported() -> void:
	assert_string_contains(NameLists.load_from_file("res://data/nothing.json").errors[0], "file not found")
