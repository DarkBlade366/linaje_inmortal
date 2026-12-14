class_name BuildingInfo
extends RefCounted
## What is said about a building of the valley, wherever it is shown (the
## valley's list, the card on the map): where it stands, what it gives, what
## raising it costs and, when it cannot be raised, why; and, for the card's
## page of improving, what the next level brings and what it needs.

const Building := BuildingRules.Building


static func status(game: Game, which: Building) -> String:
	return Words.building_status(which, game.building_level(which), game.building_max_level(which))


static func gives(game: Game, which: Building) -> String:
	var level := game.building_level(which)
	match which:
		Building.VEIN:
			return "Puestos para cuidar la vena: %d. Cada nivel da uno más." % game.task_slots(FamilyMember.Task.VEIN)
		Building.FIELDS:
			var dry := " Sin el arroyo dan la mitad." if game.fields_share() < 1.0 else ""
			return "Puestos para trabajar los campos: %d. Cada nivel da uno más.%s" % [game.task_slots(FamilyMember.Task.FIELDS), dry]
		Building.MEDITATION:
			if level == 0:
				return "Construida, todos reúnen qi un %s más rápido." % Format.percent(game.meditation_bonus(1))
			var now := "Todos reúnen qi un %s más rápido." % Format.percent(game.meditation_bonus(level))
			if level >= game.building_max_level(which):
				return now
			return "%s Con el siguiente nivel, un %s." % [now, Format.percent(game.meditation_bonus(level + 1))]
	if level == 0:
		return "El humo y el polvo no dejan ver cómo arden las lámparas. Reparado, se distingue la de cada uno."
	return "Se distingue cómo arde la lámpara de cada uno."


## Whether it has a next level at all.
static func finished(game: Game, which: Building) -> bool:
	return game.building_level(which) >= game.building_max_level(which)


## The words of the button that pays for the next level.
static func improve_text(game: Game, which: Building) -> String:
	return "%s por %s piedras" % [Words.building_verb(which, game.building_level(which)), Format.whole(game.building_cost(which))]


## Why the next level cannot be paid for now, or "" when it can.
static func refusal_text(game: Game, rules: GameRules, which: Building) -> String:
	match game.improve_refusal(which):
		BuildingRules.Refusal.CLOSED:
			return "Los edificios se podrán mejorar en la etapa %d." % rules.unlock_progress[Unlocks.Feature.BUILDINGS]
		BuildingRules.Refusal.FINISHED:
			return "Ya está en su nivel más alto."
		BuildingRules.Refusal.NOT_ENOUGH_STONES:
			return "Faltan piedras: tienes %s de %s." % [Format.whole(game.state.stones), Format.whole(game.building_cost(which))]
	return ""


## Whether the card offers to improve it: improving buildings is open and
## it has a next level. Before that, the card says nothing of it.
static func can_offer(game: Game, which: Building) -> bool:
	var refusal := game.improve_refusal(which)
	return refusal != BuildingRules.Refusal.CLOSED and refusal != BuildingRules.Refusal.FINISHED
