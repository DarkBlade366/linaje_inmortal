extends GutTest
## The development tool that makes a game a few seconds before a stage
## (tools/dev/stage_game.gd), so a stage can be tried by hand.

const StageGame := preload("res://tools/dev/stage_game.gd")


func test_a_game_is_left_just_before_the_stage_asked() -> void:
	var state: GameState = StageGame.make(5, 7, PlayerProfile.steady())
	assert_not_null(state)
	assert_eq(state.character.realm_order, 1)
	assert_eq(state.character.stage, 4)
	assert_eq(state.progress_peak, 4)
	var cost := RealmTable.load_from_file("res://data/mortal_plane.json").realm(1).stage(4).qi_cost
	assert_lt(state.character.qi, cost, "not there yet")
	assert_gt(state.character.qi, 0.0)
	assert_false(state.character.is_injured())
	assert_true(state.begun)


func test_what_came_before_was_heard_and_read() -> void:
	var state: GameState = StageGame.make(6, 7, PlayerProfile.steady())
	assert_true(state.guide_begun)
	assert_eq(state.lessons_waiting, [] as Array[String], "nothing waits: only what the next stage brings will be told")
	assert_true(state.lessons_seen.has("inicio.valle"), "the opening was heard")
	assert_false(state.lessons_seen.has("abre.banos"), "the baths of stage 6 are still to be told")
	assert_eq(state.guide_peak, 5)
	for notice in state.notices:
		assert_true(notice.read)
	assert_eq(state.story_unread, [] as Array[String])


func test_the_game_counts_time_from_now() -> void:
	var state: GameState = StageGame.make(3, 7, PlayerProfile.steady())
	assert_almost_eq(state.saved_at, Time.get_unix_time_from_system(), 60.0)
	var decoded := SaveCodec.new().decode(SaveCodec.new().encode(state))
	assert_eq(decoded.errors, PackedStringArray(), "the save it writes can be read")
