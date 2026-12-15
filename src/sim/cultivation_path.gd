class_name CultivationPath
extends RefCounted
## The path of cultivation as the family knows it: the realms it has heard of,
## and everyone of the force who walks it (the player and the relatives who
## cultivate), ranked by power.
##
## A realm is known when someone of the force stands in it or has left it
## behind: higher realms stay hidden until the story tells of them.

const PLAYER := Game.PLAYER


## One person on the path.
class Walker:
	extends RefCounted
	var id: int
	var name: String
	var realm: int
	var stage: int
	var power: int
	var player: bool


## The realms the force knows, from the first.
static func known_realms(game: Game, table: RealmTable) -> Array[RealmDef]:
	var highest := 1
	for walker in walkers(game):
		highest = maxi(highest, walker.realm)
	var out: Array[RealmDef] = []
	for realm in table.realms:
		if realm.order <= highest:
			out.append(realm)
	return out


## Everyone on the path, the strongest first; on equal power the higher stage,
## then the player, then by name.
static func walkers(game: Game) -> Array[Walker]:
	var out: Array[Walker] = [_walker(PLAYER, game.state.player_full_name(), game.state.character, game.power_of(PLAYER), true)]
	for member in game.state.family:
		if member.cultivates:
			out.append(_walker(member.id, "%s %s" % [game.state.family_name, member.character.name], member.character, game.power_of(member.id), false))
	out.sort_custom(_stronger)
	return out


## Those of the list in that stage of that realm, keeping their order.
static func at_stage(list: Array[Walker], realm: int, stage: int) -> Array[Walker]:
	return list.filter(func(w: Walker) -> bool: return w.realm == realm and w.stage == stage)


## Those of the list in that realm, keeping their order.
static func in_realm(list: Array[Walker], realm: int) -> Array[Walker]:
	return list.filter(func(w: Walker) -> bool: return w.realm == realm)


## The place in the list of the one with that id (1 the strongest), 0 if absent.
static func place_of(list: Array[Walker], id: int) -> int:
	for i in list.size():
		if list[i].id == id:
			return i + 1
	return 0


static func _walker(id: int, name: String, character: Character, power: int, player: bool) -> Walker:
	var w := Walker.new()
	w.id = id
	w.name = name
	w.realm = character.realm_order
	w.stage = character.stage
	w.power = power
	w.player = player
	return w


static func _stronger(a: Walker, b: Walker) -> bool:
	if a.power != b.power:
		return a.power > b.power
	if a.realm != b.realm:
		return a.realm > b.realm
	if a.stage != b.stage:
		return a.stage > b.stage
	if a.player != b.player:
		return a.player
	return a.name < b.name
