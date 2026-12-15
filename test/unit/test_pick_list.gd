extends GutTest
## The pill that drops a list of choices: the family's groups, the ranking's
## realms.

var pick: PickList
var heard: Array[String] = []


func _choices(elders := 3) -> Array:
	return [
		{"key": "all", "words": "Todos", "icon": "family", "count": 7},
		{"key": "elders", "words": "Mayores", "icon": "elders", "count": elders},
		{"key": "none", "words": "Sin dibujo", "icon": "", "count": -1},
	]


func before_each() -> void:
	heard.clear()
	pick = PickList.new()
	pick.size = Vector2(300, 52)
	add_child_autofree(pick)
	pick.picked.connect(func(key: String) -> void: heard.append(key))
	pick.set_choices(_choices(), "all")


func test_the_pill_says_what_is_chosen_and_how_many() -> void:
	assert_eq(pick.text, "Todos · 7  ▾")
	assert_not_null(pick.icon, "with its picture")


func test_a_choice_without_a_count_or_a_picture() -> void:
	pick.set_choices(_choices(), "none")
	assert_eq(pick.text, "Sin dibujo  ▾")
	assert_null(pick.icon)


func test_touching_opens_the_list_with_every_choice() -> void:
	assert_false(pick.is_open())
	pick.pressed.emit()
	assert_true(pick.is_open())
	assert_eq(pick.row_words("elders"), "Mayores 3")
	assert_eq(pick.row_words("none"), "Sin dibujo")
	assert_not_null(pick.row("all"))


func test_choosing_a_row_chooses_it_and_folds_the_list() -> void:
	pick.open()
	pick.row("elders").pressed.emit()
	assert_eq(pick.chosen, "elders")
	assert_eq(heard, ["elders"] as Array[String])
	assert_false(pick.is_open())
	assert_eq(pick.text, "Mayores · 3  ▾")


func test_choosing_the_same_again_only_folds() -> void:
	pick.open()
	pick.row("all").pressed.emit()
	assert_true(heard.is_empty(), "nothing changed, nothing is told")
	assert_false(pick.is_open())


func test_an_unknown_key_is_ignored() -> void:
	pick.choose("nobody")
	assert_eq(pick.chosen, "all")
	assert_true(heard.is_empty())


func test_the_same_choices_again_keep_the_same_rows() -> void:
	var row := pick.row("elders")
	pick.set_choices(_choices(), "all")
	assert_same(pick.row("elders"), row, "refreshing every frame must not rebuild the rows")


func test_new_counts_show_without_rebuilding() -> void:
	var row := pick.row("elders")
	pick.set_choices(_choices(5), "elders")
	assert_same(pick.row("elders"), row)
	assert_eq(pick.row_words("elders"), "Mayores 5")
	assert_eq(pick.text, "Mayores · 5  ▾")


func test_other_choices_rebuild_the_rows() -> void:
	pick.set_choices([{"key": "realm1", "words": "Temple del Cuerpo", "icon": "realm_body", "count": 2}], "realm1")
	assert_null(pick.row("elders"))
	assert_eq(pick.row_words("realm1"), "Temple del Cuerpo 2")
