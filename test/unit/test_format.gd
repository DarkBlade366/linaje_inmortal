extends GutTest


func test_whole_numbers_get_a_dot_every_three_digits() -> void:
	var expected := {0.0: "0", 7.0: "7", 999.0: "999", 1000.0: "1.000", 2600.0: "2.600", 1234567.0: "1.234.567"}
	for value: float in expected:
		assert_eq(Format.whole(value), expected[value])


func test_whole_numbers_are_rounded() -> void:
	assert_eq(Format.whole(99.6), "100")
	assert_eq(Format.whole(1999.5), "2.000")
	assert_eq(Format.whole(0.4), "0")


func test_negative_whole_numbers_keep_their_sign() -> void:
	assert_eq(Format.whole(-1500.0), "-1.500")


func test_percent() -> void:
	assert_eq(Format.percent(0.5125), "51 %")
	assert_eq(Format.percent(0.95), "95 %")
	assert_eq(Format.percent(0.0), "0 %")
	assert_eq(Format.percent(1.0), "100 %")


func test_decimal_uses_a_comma() -> void:
	assert_eq(Format.decimal(1.0), "1,00")
	assert_eq(Format.decimal(1.02), "1,02")
	assert_eq(Format.decimal(12.345), "12,35")


func test_duration_shows_its_two_largest_units() -> void:
	var expected := {
		0.0: "0 s", 45.0: "45 s", 60.0: "1 min", 150.0: "2 min",
		3600.0: "1 h", 19200.0: "5 h 20 min", 86400.0: "1 d", 183600.0: "2 d 3 h",
	}
	for seconds: float in expected:
		assert_eq(Format.duration(seconds), expected[seconds], "%s seconds" % seconds)


func test_negative_duration_is_shown_as_nothing_left() -> void:
	assert_eq(Format.duration(-30.0), "0 s")
