class_name ForceLooks
extends RefCounted
## How the members of the force look: each one's look drawn once with the
## character generator, for their sex and age, and kept in the game (in
## their Character), so they look the same every time.

## Under this age a person has a child's body.
const CHILD_UNDER := 13
## From these ages a grown-up looks grown (wrinkles begin), then old.
const GROWN_FROM := 30
const OLD_FROM := 55
## The player's id among the members (members count from 1).
const PLAYER := 0


## The generator's body for someone of this sex and age.
static func body_for(male: bool, age_years: int) -> String:
	if age_years < CHILD_UNDER:
		return "nino" if male else "nina"
	return "hombre" if male else "mujer"


## The generator's age (0 young, 1 grown, 2 old) for an age in years.
static func age_class(age_years: int) -> int:
	if age_years < GROWN_FROM:
		return 0
	return 1 if age_years < OLD_FROM else 2


## Draws a look for everyone in the force who has none yet: the player and
## each relative. Returns how many were drawn. Each one's draw is seeded by
## the family and the person, and no two people look the same.
static func fill(state: GameState, pack: String, cur: Dictionary, pal: Dictionary) -> int:
	var seen := {}
	for c in _characters(state):
		if not c.look.is_empty():
			seen[CharacterDraw.look(c.look)] = true
	var drawn := 0
	if state.character.look.is_empty():
		var rng := _rng(state, PLAYER)
		# Until the player makes their own (the creator), a grown-up of
		# either sex, young.
		var body := "hombre" if rng.randf() < 0.5 else "mujer"
		state.character.look = _unique(pack, cur, pal, rng, body, 0, seen)
		drawn += 1
	for member in state.family:
		if not member.character.look.is_empty():
			continue
		var rng := _rng(state, member.id)
		var body := body_for(member.sex == FamilyMember.Sex.MALE, member.age)
		var age := 0 if body in ["nino", "nina"] else age_class(member.age)
		member.character.look = _unique(pack, cur, pal, rng, body, age, seen)
		drawn += 1
	return drawn


static func _characters(state: GameState) -> Array[Character]:
	var out: Array[Character] = [state.character]
	for member in state.family:
		out.append(member.character)
	return out


static func _rng(state: GameState, id: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([state.family_name, id, "look"])
	return rng


static func _unique(pack: String, cur: Dictionary, pal: Dictionary, rng: RandomNumberGenerator, body: String, age: int, seen: Dictionary) -> Dictionary:
	var person := {}
	for i in 50:
		person = CharacterDraw.draw(pack, cur, pal, rng, age, body)
		if person.has("error"):
			push_error("drawing a look for %s: %s" % [body, person.error])
			return {}
		var key := CharacterDraw.look(person)
		if not seen.has(key):
			seen[key] = true
			return person
	return person
