extends GutTest
## What a person is, in a row of painted medallions: root, loyalty,
## foundation and lamp, each with a short value; touching one says what it
## means.


func _medals() -> PersonMedals:
	var m := PersonMedals.new()
	add_child_autofree(m)
	return m


func _member(cultivates := true) -> FamilyMember:
	var member := FamilyMember.new()
	member.cultivates = cultivates
	member.loyalty = 63.6
	member.character.talent = Character.Talent.CLEAR
	member.talent_known = true
	return member


func test_each_medallion_has_its_picture_and_its_name() -> void:
	var m := _medals()
	for key in PersonMedals.KEYS:
		var medal := m.medal(key)
		assert_not_null(medal, key)
		assert_eq(medal.picture.texture, GameIcons.texture(key))
		assert_eq(medal.name_label.text, PersonMedals.NAMES[key])


func test_a_relative_shows_root_loyalty_foundation_and_lamp() -> void:
	var m := _medals()
	var member := _member()
	m.show_member(member, "Viva")
	assert_eq(m.value_of(PersonMedals.ROOT), "Clara")
	assert_eq(m.value_of(PersonMedals.LOYALTY), "64", "rounded")
	assert_eq(m.value_of(PersonMedals.FOUNDATION), str(roundi(member.character.foundation())))
	assert_eq(m.value_of(PersonMedals.LAMP), "Viva")
	assert_gt(m.medal(PersonMedals.ROOT).halo.a, 0.0, "a known root glows in its colour")


func test_what_is_not_known_shows_as_a_question() -> void:
	var m := _medals()
	var member := _member()
	member.talent_known = false
	m.show_member(member, "")
	assert_eq(m.value_of(PersonMedals.ROOT), PersonMedals.UNKNOWN)
	assert_eq(m.medal(PersonMedals.ROOT).halo.a, 0.0, "no colour gives it away")
	assert_eq(m.value_of(PersonMedals.LAMP), PersonMedals.UNKNOWN, "a Hall too broken to tell")


func test_who_does_not_cultivate_has_no_foundation() -> void:
	var m := _medals()
	m.show_member(_member(false), "Tenue")
	assert_false(m.medal(PersonMedals.FOUNDATION).visible)
	assert_eq(m.value_of(PersonMedals.FOUNDATION), "")
	m.show_member(_member(true), "Tenue")
	assert_true(m.medal(PersonMedals.FOUNDATION).visible, "shown again for who does")


func test_the_player_shows_root_and_foundation_only() -> void:
	var m := _medals()
	var player := Character.new()
	player.talent = Character.Talent.PURE
	m.show_player(player)
	assert_eq(m.value_of(PersonMedals.ROOT), "Pura")
	assert_true(m.medal(PersonMedals.FOUNDATION).visible)
	assert_false(m.medal(PersonMedals.LOYALTY).visible)
	assert_false(m.medal(PersonMedals.LAMP).visible)


func test_touching_one_says_what_it_means() -> void:
	var m := _medals()
	watch_signals(m)
	m.medal(PersonMedals.LOYALTY).pressed.emit()
	assert_signal_emitted_with_parameters(m, "explained", [PersonMedals.MEANINGS[PersonMedals.LOYALTY]])
	for key in PersonMedals.KEYS:
		assert_false(String(PersonMedals.MEANINGS[key]).is_empty(), key)
