extends GutTest
## The random characters: drawn only from pieces each body has and the curation
## allows, dressed by the rules of generate.py, refusing what cannot be drawn.
##
## The packed library lives under art_bases/, which is not in git: on a checkout
## without it the tests that need it are left pending (and say so).

const D := preload("res://src/characters/character_draw.gd")
const LIB := "res://art_bases/generador/paquete_nuevo"
## Pieces taken out of the generator: they must never come back.
const REMOVED := ["h170849__N00_003_01_Shoes_01", "h154076__F00_008_01_Tops_01", "a__face_veil"]

var lib: String
var cur: Dictionary
var pal: Dictionary


func before_all() -> void:
	lib = ProjectSettings.globalize_path(LIB)
	cur = D.load_curation()
	pal = D.load_palette()


func _no_lib() -> bool:
	if DirAccess.dir_exists_absolute(lib):
		return false
	pending("packed library %s missing (art_bases is not in git)" % lib)
	return true


func _rng(seed_: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	return r


func _slot(p: String) -> String:
	return cur["pieces"][p]["slot"]


## Every rule a drawn character keeps, whatever its body and age.
func _check(c: Dictionary, want_body: String, want_age: int, curation: Dictionary = cur) -> void:
	assert_false(c.has("error"), str(c.get("error", "")))
	if c.has("error"):
		return
	var body: String = c["body"]
	var tag := "%s age %d %s" % [body, c["age"], c["pieces"]]
	if want_body != "":
		assert_eq(body, want_body, tag)
	if want_age != -1:
		assert_eq(c["age"], want_age, tag)
	if D.CHILDREN.has(body):
		assert_eq(c["age"], 0, "a child is young: " + tag)
	assert_eq(c["sex"], D.BODIES[body], tag)
	var pieces: Array = c["pieces"]
	var counts := {}
	var places := {}
	for p: String in pieces:
		assert_false(REMOVED.has(p), "removed piece drawn: " + tag)
		assert_true(curation["pieces"].has(p), "%s not curated" % p)
		var m: Dictionary = curation["pieces"][p]
		assert_true(FileAccess.file_exists(lib.path_join(body).path_join(p + ".glb")), "%s not in %s" % [p, body])
		assert_true(m.get("generate", true), "%s has generate false" % p)
		assert_false((m.get("not_on", []) as Array).has(body), "%s is not_on %s" % [p, body])
		assert_true(m["sex"] == c["sex"] or m["sex"] == "both", "%s of the wrong sex: %s" % [p, tag])
		counts[m["slot"]] = counts.get(m["slot"], 0) + 1
		if m["slot"] == "accessory":
			var place: String = m.get("place", "head")
			assert_false(places.has(place), "two accessories on the %s: %s" % [place, tag])
			places[place] = true
	assert_eq(_slot(pieces[0]), "hair", "hair first: " + tag)
	assert_eq(counts.get("hair", 0), 1, tag)
	var robe: int = counts.get("robe", 0)
	var top: int = counts.get("top", 0)
	var bottom: int = counts.get("bottom", 0)
	assert_true((robe == 1 and top == 0 and bottom == 0) or (robe == 0 and top == 1 and bottom == 1),
		"robe xor top and bottom: " + tag)
	assert_eq(counts.get("shoes", 0), 1, "one pair of shoes: " + tag)
	assert_true(counts.get("beard", 0) <= 1, tag)
	if c["sex"] == "f" or D.CHILDREN.has(body):
		assert_false(c.has("beard"), "no beard on a woman or a child: " + tag)
		assert_eq(counts.get("beard", 0), 0, tag)
	# every piece has its colours; a 3D beard the very colour of the hair
	var colours: Dictionary = c["colours"]
	assert_eq(colours.size(), pieces.size(), tag)
	for p: String in pieces:
		assert_true(colours.has(p), "%s has no colours" % p)
		if _slot(p) == "beard":
			assert_eq(colours[p], [colours[pieces[0]][0]], "beard the colour of the hair: " + tag)
		for rgb: Array in colours[p]:
			assert_eq(rgb.size(), 3, tag)
			for v: Variant in rgb:
				assert_typeof(v, TYPE_INT, tag)
				assert_between(int(v), 0, 255, tag)
	assert_true(cur["expressions"]["everyday"].has(c["expression"]), tag)
	var off: Array = cur["expressions"].get("not_on", {}).get(c["expression"], [])
	assert_false(off.has(body), "expression kept off %s: %s" % [body, tag])


func test_every_body_and_age_draws_by_the_rules() -> void:
	if _no_lib():
		return
	var rng := _rng(7)
	for body: String in D.BODIES:
		var ages := [0] if D.CHILDREN.has(body) else [0, 1, 2]
		for age: int in ages:
			for i in 25:
				_check(D.draw(lib, cur, pal, rng, age, body), body, age)
		# the age drawn too, and a body drawn for a given age
		for i in 10:
			_check(D.draw(lib, cur, pal, rng, -1, body), body, -1)
	for age: int in [0, 1, 2]:
		for i in 10:
			var c := D.draw(lib, cur, pal, rng, age)
			_check(c, "", age)
			if age > 0:
				assert_false(D.CHILDREN.has(c["body"]), "a grown age draws no child")


func test_a_piece_with_generate_false_or_not_on_is_never_drawn() -> void:
	if _no_lib():
		return
	var cur2: Dictionary = cur.duplicate(true)
	# take off one hair and one pair of shoes of each sex
	var off: Array = []
	for sex: String in ["m", "f"]:
		for slot: String in ["hair", "shoes"]:
			for n: String in cur2["pieces"]:
				var m: Dictionary = cur2["pieces"][n]
				if m["slot"] == slot and m["sex"] == sex and not off.has(n):
					m["generate"] = false
					off.append(n)
					break
	assert_eq(off.size(), 4)
	var not_on := "a__hair_low_bun"
	assert_true((cur["pieces"][not_on]["not_on"] as Array).has("nina"))
	var rng := _rng(11)
	for body: String in D.BODIES:
		for i in 60:
			var c := D.draw(lib, cur2, pal, rng, -1, body)
			_check(c, body, -1, cur2)
			for p: String in c["pieces"]:
				assert_false(off.has(p), "%s drawn with generate false" % p)
			if body == "nina":
				assert_false((c["pieces"] as Array).has(not_on), "%s drawn on nina" % not_on)
				assert_false((c["pieces"] as Array).has("h154076__hair"), "h154076__hair drawn on nina")


func test_refusals() -> void:
	assert_eq(D.check_body_age(), "")
	assert_eq(D.check_body_age("hombre", 2), "")
	assert_eq(D.check_body_age("nina", 0), "")
	assert_eq(D.check_body_age("nino"), "")
	assert_string_contains(D.check_body_age("anciano"), "body anciano")
	assert_string_contains(D.check_body_age("", 3), "age 3")
	assert_string_contains(D.check_body_age("", -2), "age -2")
	assert_string_contains(D.check_body_age("nino", 1), "a child (nino) is only young")
	assert_string_contains(D.check_body_age("nina", 2), "a child (nina) is only young")
	# draw() refuses them before drawing anything
	var rng := _rng(3)
	var state := rng.state
	for bad: Array in [["anciano", -1], ["", 3], ["hombre", -2], ["nina", 1]]:
		var c := D.draw(lib, cur, pal, rng, bad[1], bad[0])
		assert_eq(c.keys(), ["error"], str(bad))
		assert_eq(c["error"], D.check_body_age(bad[0], bad[1]), str(bad))
	assert_eq(rng.state, state, "nothing drawn for a refusal")


func test_everyday_expressions_drop_the_ones_kept_off_a_body() -> void:
	var off: Dictionary = cur["expressions"].get("not_on", {})
	assert_false(off.is_empty(), "the curation keeps some expression off some body")
	for body: String in D.BODIES:
		var ex := D.everyday_expressions(cur, body)
		assert_false(ex.is_empty(), body)
		for k: String in cur["expressions"]["everyday"]:
			var kept_off := (off.get(k, []) as Array).has(body)
			assert_eq(ex.has(k), not kept_off and float(cur["expressions"]["everyday"][k]) > 0.0,
				"%s on %s" % [k, body])
	assert_false(D.everyday_expressions(cur, "mujer").has("Fcl_ALL_Sorrow"))
	assert_false(D.everyday_expressions(cur, "nina").has("Fcl_ALL_Sorrow"))
	assert_true(D.everyday_expressions(cur, "hombre").has("Fcl_ALL_Sorrow"))
	# none left: empty, and draw() refuses
	var cur2: Dictionary = cur.duplicate(true)
	var none_on: Dictionary = {}
	for k: String in cur2["expressions"]["everyday"]:
		none_on[k] = ["mujer"]
	cur2["expressions"]["not_on"] = none_on
	assert_true(D.everyday_expressions(cur2, "mujer").is_empty())
	assert_false(D.everyday_expressions(cur2, "hombre").is_empty())
	if _no_lib():
		return
	var c := D.draw(lib, cur2, pal, _rng(1), -1, "mujer")
	assert_eq(c, {"error": "no everyday expression left for body mujer"})
	_check(D.draw(lib, cur2, pal, _rng(1), -1, "hombre"), "hombre", -1)


func test_group_chances_stay_in_their_ranges() -> void:
	var rng := _rng(5)
	for i in 50:
		var ch := D.group_chances(rng)
		var bodies: Dictionary = ch[0]
		var ages: Array = ch[1]
		assert_eq(bodies.size(), 4)
		var total := 0.0
		for b: String in bodies:
			total += bodies[b]
			if D.BODY_RANGE.has(b):
				assert_between(bodies[b], D.BODY_RANGE[b][0], D.BODY_RANGE[b][1], b)
		assert_almost_eq(total, 1.0, 1e-9)
		assert_between(bodies["mujer"], 0.35, 0.51, "the women take the rest")
		assert_eq(ages.size(), 3)
		assert_almost_eq(ages[0] + ages[1] + ages[2], 1.0, 1e-9)
		for a: int in [1, 2]:
			assert_between(ages[a], D.AGE_RANGE[a][0], D.AGE_RANGE[a][1], str(a))
	# alone, the middle of every range
	for b: String in D.BODY_RANGE:
		assert_almost_eq(D.BODY_CHANCE[b], D.middle(D.BODY_RANGE[b]), 1e-9, b)
	assert_almost_eq(D.BODY_CHANCE["mujer"], 1.0 - D.middle(D.BODY_RANGE["hombre"]) \
		- D.middle(D.BODY_RANGE["nino"]) - D.middle(D.BODY_RANGE["nina"]), 1e-9)
	for a: int in [1, 2]:
		assert_almost_eq(D.AGE_CHANCE[a], D.middle(D.AGE_RANGE[a]), 1e-9)
	assert_almost_eq(D.AGE_CHANCE[0] + D.AGE_CHANCE[1] + D.AGE_CHANCE[2], 1.0, 1e-9)


func test_many_draws_follow_the_chances() -> void:
	if _no_lib():
		return
	var rng := _rng(2026)
	var n := 400
	var bodies := {}
	var old := 0
	var old_grey := 0
	for i in n:
		var c := D.draw(lib, cur, pal, rng)
		_check(c, "", -1)
		bodies[c["body"]] = bodies.get(c["body"], 0) + 1
		var hair: String = c["names"]["hair"]
		if c["age"] == 0:
			assert_ne(hair, "canoso", "nobody young is greying")
		if c["age"] == 2:
			old += 1
			if (D.GREYS[2] as Array).has(hair):
				old_grey += 1
	gut.p("bodies %s; old %d, grey %d" % [bodies, old, old_grey])
	assert_between(bodies.get("hombre", 0) / float(n), 0.40, 0.62)
	assert_between(bodies.get("mujer", 0) / float(n), 0.32, 0.54)
	assert_between(bodies.get("nino", 0) / float(n), 0.0, 0.08)
	assert_between(bodies.get("nina", 0) / float(n), 0.0, 0.08)
	assert_gt(old, 20, "some old people")
	assert_gt(old_grey / float(old), 0.75, "the old mostly grey")


func test_trims_and_accents_stand_apart_from_the_cloth() -> void:
	if _no_lib():
		return
	var rng := _rng(99)
	var zoned := 0
	for i in 300:
		var c := D.draw(lib, cur, pal, rng)
		var body: String = c["body"]
		for p: String in c["pieces"]:
			var cs: Array = c["colours"][p]
			if _slot(p) in ["hair", "beard"]:
				continue
			if not D.dyed(lib, body, p):
				assert_eq(cs, [], "%s keeps its colours" % p)
				continue
			var shares := D.zones_of(lib, body, p)
			assert_eq(cs.size(), mini(shares.size(), 3), p)
			var main: Array = cs[0]
			var group := D.cloth_group(pal, cur["pieces"][p], c["class"], c["sex"])
			assert_true(group.values().map(func(v: Array) -> Array: return D._rgb(v)).has(main),
				"%s main from its group" % p)
			for z in range(1, cs.size()):
				zoned += 1
				var col: Array = cs[z]
				if shares[z] > D.TRIM_SHARE:
					if D.accents_for(group, main).is_empty():
						assert_eq(col, D.shade(main, 0.55 if z == 1 else 1.35), p)
					else:
						assert_true(D.apart(col, main) >= D.TRIM_APART, "%s accent too close" % p)
				else:
					var any_apart := false
					for t: Array in pal["trim"].values():
						any_apart = any_apart or D.apart(t, main) >= D.TRIM_APART
					assert_true(pal["trim"].values().map(func(v: Array) -> Array: return D._rgb(v)).has(col),
						"%s trim from the palette" % p)
					if any_apart:
						assert_true(D.apart(col, main) >= D.TRIM_APART, "%s trim too close" % p)
	gut.p("%d zones checked" % zoned)
	assert_gt(zoned, 0, "some piece has more than one zone")


func test_apart_and_trims_for() -> void:
	assert_almost_eq(D.apart([10, 20, 30], [10, 20, 30]), 0.0, 1e-9)
	assert_gt(D.apart([0, 0, 0], [255, 255, 255]), 99.0)
	var gold: Array = D._rgb(pal["trim"]["dorado"])
	assert_false(D.trims_for(pal, gold).has(gold), "no gold trim on gold")
	# a palette whose trims all sit on the cloth still gives the one that shows most
	var pal2 := {"trim": {"a": [100, 100, 100], "b": [110, 100, 100]}}
	assert_eq(D.trims_for(pal2, [104, 100, 100]), [[110, 100, 100]])


func test_look_and_determinism() -> void:
	if _no_lib():
		return
	var a := D.draw(lib, cur, pal, _rng(42))
	var b := D.draw(lib, cur, pal, _rng(42))
	assert_eq(JSON.stringify(a), JSON.stringify(b), "same seed, same character")
	assert_eq(D.look(a), D.look(b))
	# the accessories' order does not matter
	var c: Dictionary = a.duplicate(true)
	(c["pieces"] as Array).reverse()
	assert_eq(D.look(a), D.look(c))
	# a different colour, expression or body does
	var d: Dictionary = a.duplicate(true)
	d["skin"] = [0, 0, 0] if a["skin"] != [0, 0, 0] else [1, 1, 1]
	assert_ne(D.look(a), D.look(d))
	var e: Dictionary = a.duplicate(true)
	e["expression"] = "other"
	assert_ne(D.look(a), D.look(e))
	# a group of draws: almost all look different
	var rng := _rng(8)
	var seen := {}
	for i in 100:
		seen[D.look(D.draw(lib, cur, pal, rng))] = true
	assert_gt(seen.size(), 95)
	# group chances from the same seed give the same group
	assert_eq(D.group_chances(_rng(3)), D.group_chances(_rng(3)))


func test_removed_pieces_are_gone() -> void:
	for p: String in REMOVED:
		assert_false(cur["pieces"].has(p), "%s back in the curation" % p)
	if _no_lib():
		return
	for body: String in D.BODIES:
		for p: String in REMOVED:
			assert_false(FileAccess.file_exists(lib.path_join(body).path_join(p + ".glb")), "%s in %s" % [p, body])


func test_zones_and_dyed_from_the_cards() -> void:
	if _no_lib():
		return
	# the bamboo hat keeps its own colours (no paints), a missing card is dyed whole
	assert_eq(D.zones_of(lib, "hombre", "no_such_piece"), [1.0])
	assert_true(D.dyed(lib, "hombre", "no_such_piece"))
	var hat := lib.path_join("hombre/a__bamboo_hat.json")
	if FileAccess.file_exists(hat):
		assert_false(D.dyed(lib, "hombre", "a__bamboo_hat"))
		assert_eq(D.zones_of(lib, "hombre", "a__bamboo_hat"), [1.0])
	# every curated piece's shares cover the cloth once. They stay in the card's
	# order, not sorted: zone i is channel i of the dye map, and dye_zones.py
	# orders them by share on a sample, so a near tie can come out the other way
	# round on the whole texture (h851100 and h815569's tops: 0.485, 0.515)
	for body: String in D.BODIES:
		for p: String in cur["pieces"]:
			if not FileAccess.file_exists(lib.path_join(body).path_join(p + ".glb")):
				continue
			var s := D.zones_of(lib, body, p)
			assert_false(s.is_empty(), p)
			var total := 0.0
			for v: float in s:
				assert_between(v, 0.0, 1.0, p)
				total += v
			assert_almost_eq(total, 1.0, 0.02, "%s shares %s" % [p, s])
	var top := "h851100__N00_007_01_Tops_01"
	if FileAccess.file_exists(lib.path_join("hombre/%s.json" % top)):
		assert_eq(D.zones_of(lib, "hombre", top), [0.485, 0.515], "the card's order, its main texture")


func test_a_trim_texture_adds_a_zone_of_no_share() -> void:
	if _no_lib():
		return
	# h299121's top has its belt as a material of its own, a trim painted in
	# the zone after the cloth's one
	for body: String in ["mujer", "nina"]:
		if FileAccess.file_exists(lib.path_join("%s/h299121__N00_007_01_Tops_01.json" % body)):
			assert_eq(D.zones_of(lib, body, "h299121__N00_007_01_Tops_01"), [1.0, 0.0], body)


func test_an_accessory_may_say_its_own_chance() -> void:
	assert_eq(D.accessory_chance({}), D.ACCESSORY_CHANCE, "none said: a quarter")
	assert_eq(D.accessory_chance({"chance": 0.075}), 0.075)
	assert_eq(D.accessory_chance({"chance": 1}), 1.0, "at most 1, an int too")
	for bad: Variant in [0, 0.0, -0.2, 1.5, "0.5", true, null]:
		assert_eq(D.accessory_chance({"chance": bad}), -1.0, "refused: %s" % [bad])


func test_a_bad_chance_in_curation_refuses_the_draw() -> void:
	if _no_lib():
		return
	var bad := cur.duplicate(true)
	for n: String in bad["pieces"]:
		if bad["pieces"][n].get("slot", "") == "accessory":
			bad["pieces"][n]["chance"] = 2.0
	var refused := 0
	for i in 40:
		var rng := RandomNumberGenerator.new()
		rng.seed = i
		var person := D.draw(lib, bad, pal, rng)
		if person.has("error"):
			assert_true(String(person.error).contains("chance"), person.error)
			refused += 1
	assert_gt(refused, 0, "a draw that reaches an accessory is refused")


func test_a_hat_is_never_put_on_hair_it_does_not_go_over() -> void:
	var hat := {"slot": "accessory", "hat": true}
	assert_false(D.accessory_fits(hat, "common", {"no_hat": true}, []))
	assert_true(D.accessory_fits(hat, "common", {}, []))
	assert_true(D.accessory_fits({"slot": "accessory"}, "common", {"no_hat": true}, []), "only hats care")
