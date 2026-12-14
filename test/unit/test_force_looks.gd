extends GutTest
## The force's looks: drawn once for each person's sex and age, kept, never
## two alike. The generator's package is not in the repository: without it
## the tests that draw stay pending.

const PACK := "res://art_bases/generador/paquete_nuevo"

var pack: String
var cur: Dictionary
var pal: Dictionary


func before_all() -> void:
	pack = ProjectSettings.globalize_path(PACK)
	cur = CharacterDraw.load_curation()
	pal = CharacterDraw.load_palette()


func _member(id: int, male: bool, age: int) -> FamilyMember:
	var m := FamilyMember.new()
	m.id = id
	m.sex = FamilyMember.Sex.MALE if male else FamilyMember.Sex.FEMALE
	m.age = age
	return m


func _state() -> GameState:
	var s := GameState.new()
	s.family_name = "Lin"
	s.family.append(_member(1, true, 78))
	s.family.append(_member(2, false, 52))
	s.family.append(_member(3, true, 31))
	s.family.append(_member(4, false, 16))
	s.family.append(_member(5, true, 6))
	s.family.append(_member(6, false, 6))
	return s


func test_bodies_and_ages_follow_sex_and_years() -> void:
	assert_eq(ForceLooks.body_for(true, 6), "nino")
	assert_eq(ForceLooks.body_for(false, 12), "nina")
	assert_eq(ForceLooks.body_for(false, 13), "mujer")
	assert_eq(ForceLooks.body_for(true, 80), "hombre")
	assert_eq(ForceLooks.age_class(16), 0)
	assert_eq(ForceLooks.age_class(29), 0)
	assert_eq(ForceLooks.age_class(30), 1)
	assert_eq(ForceLooks.age_class(54), 1)
	assert_eq(ForceLooks.age_class(55), 2)


func test_everyone_gets_a_look_for_their_body_and_age() -> void:
	if not DirAccess.dir_exists_absolute(pack):
		pending("the generator's package is not on this machine")
		return
	var s := _state()
	assert_eq(ForceLooks.fill(s, pack, cur, pal), 7, "the player and six relatives")
	assert_true(s.character.look.body in ["hombre", "mujer"])
	var want := [["hombre", 2], ["mujer", 1], ["hombre", 1], ["mujer", 0], ["nino", 0], ["nina", 0]]
	for i in s.family.size():
		var look: Dictionary = s.family[i].character.look
		assert_eq(look.body, want[i][0], "relative %d" % (i + 1))
		assert_eq(int(look.age), want[i][1], "relative %d" % (i + 1))
		assert_false(look.has("error"))


func test_a_look_is_kept_and_only_the_missing_are_drawn() -> void:
	if not DirAccess.dir_exists_absolute(pack):
		pending("the generator's package is not on this machine")
		return
	var s := _state()
	ForceLooks.fill(s, pack, cur, pal)
	var before := s.family[2].character.look.duplicate(true)
	s.family[4].character.look = {}
	assert_eq(ForceLooks.fill(s, pack, cur, pal), 1)
	assert_eq(s.family[2].character.look, before, "kept as it was")
	assert_false(s.family[4].character.look.is_empty())
	assert_eq(ForceLooks.fill(s, pack, cur, pal), 0, "nothing left to draw")


func test_no_two_look_alike_and_the_same_family_draws_the_same() -> void:
	if not DirAccess.dir_exists_absolute(pack):
		pending("the generator's package is not on this machine")
		return
	var a := _state()
	var b := _state()
	ForceLooks.fill(a, pack, cur, pal)
	ForceLooks.fill(b, pack, cur, pal)
	var keys := {}
	keys[CharacterDraw.look(a.character.look)] = true
	for m in a.family:
		keys[CharacterDraw.look(m.character.look)] = true
	assert_eq(keys.size(), 7, "seven different looks")
	for i in a.family.size():
		assert_eq(a.family[i].character.look, b.family[i].character.look, "seeded by family and person")
