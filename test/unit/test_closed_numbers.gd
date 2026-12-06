extends GutTest


func test_rounds_to_two_significant_figures() -> void:
	assert_eq(ClosedNumbers.round_closed(2563.0), 2600)
	assert_eq(ClosedNumbers.round_closed(1139.0), 1100)
	assert_eq(ClosedNumbers.round_closed(225.0), 230)
	assert_eq(ClosedNumbers.round_closed(12449.0), 12000)
	assert_eq(ClosedNumbers.round_closed(987654.0), 990000)


func test_keeps_numbers_that_are_already_closed() -> void:
	for value in [1, 7, 10, 87, 100, 150, 2500, 12000]:
		assert_eq(ClosedNumbers.round_closed(float(value)), value, "value %d" % value)


func test_small_numbers_round_to_the_nearest_whole() -> void:
	assert_eq(ClosedNumbers.round_closed(7.4), 7)
	assert_eq(ClosedNumbers.round_closed(7.5), 8)
	assert_eq(ClosedNumbers.round_closed(0.4), 0)


func test_rounding_can_carry_into_a_new_digit() -> void:
	assert_eq(ClosedNumbers.round_closed(996.0), 1000)
	assert_eq(ClosedNumbers.round_closed(99.6), 100)


func test_zero_and_negatives_give_zero() -> void:
	assert_eq(ClosedNumbers.round_closed(0.0), 0)
	assert_eq(ClosedNumbers.round_closed(-250.0), 0)


func test_is_closed() -> void:
	assert_true(ClosedNumbers.is_closed(100))
	assert_true(ClosedNumbers.is_closed(1700))
	assert_true(ClosedNumbers.is_closed(99))
	assert_false(ClosedNumbers.is_closed(2563))
	assert_false(ClosedNumbers.is_closed(101))
	assert_false(ClosedNumbers.is_closed(0))
	assert_false(ClosedNumbers.is_closed(-100))
