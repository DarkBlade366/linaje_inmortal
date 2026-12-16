class_name PowerRows
extends RefCounted
## The sheet of power of the player or a relative: how their power is made,
## line by line (docs 003-Mecanicas, 012-sistema-de-poder-completo, 7.2).
## Each line says how to raise it; a line shows up once what it counts is
## open (the lores with the tasks, the body with the baths, who someone is
## worth with the elders).

## Names of the body's grades by realm, and of the levels of a lore.
const BODY_TIERS: Array[String] = ["Cuero", "Hierro", "Bronce", "Plata", "Oro"]
const ROMAN: Array[String] = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX"]
const LORE_NAMES: Dictionary[String, String] = {"herbs": "Hierbas", "beasts": "Montes y bestias", "veins": "Vetas y piedras"}
const LORE_LEVELS: Array[String] = ["Sin saber", "Nociones", "Conocedor", "Entendido", "Erudito", "Sabio"]


## The name of a grade of body: "Cuero IV". "Sin templar" for none.
static func body_name(grade: int, realm_order: int) -> String:
	if grade < 1:
		return "Sin templar"
	var tier := BODY_TIERS[clampi(realm_order - 1, 0, BODY_TIERS.size() - 1)]
	return "%s %s" % [tier, ROMAN[clampi(grade - 1, 0, ROMAN.size() - 1)]]


static func lore_level_name(level: int) -> String:
	return LORE_LEVELS[clampi(level, 0, LORE_LEVELS.size() - 1)]


## Opens [param sheet] with the power of [param member_id] ([constant
## Game.PLAYER] for the player).
static func open(sheet: InfoSheet, game: Game, table: RealmTable, member_id: int) -> void:
	var report := game.power_report(member_id)
	var data := rows(game, table, member_id, report)
	sheet.open("Poder", data, {"name": "Poder", "value": Format.whole(report.power)}, _whose(game, member_id))


## The lines of the sheet, each {"icon", "name", "value", "note"}.
static func rows(game: Game, table: RealmTable, member_id: int, report: PowerReport) -> Array:
	var out: Array = []
	var realm := table.realm(report.realm_order)
	var realm_name := realm.name if realm != null else "Reino %d" % report.realm_order
	out.append({"icon": "realm_body", "name": "Base: %s, etapa %d" % [realm_name, report.stage],
		"value": Format.whole(report.base), "note": "Sube con cada etapa y con cada reino"})
	var body_open := game.is_open(Unlocks.Feature.BATHS) or report.body_grade > 0
	var lore_open := member_id != Game.PLAYER and (game.is_open(Unlocks.Feature.TASKS) or report.lore_total > 0)
	if body_open:
		out.append({"icon": "bath", "name": "Cuerpo: %s" % body_name(report.body_grade, report.body_realm),
			"value": "+ %s" % Format.percent(report.body_share), "note": _body_note(report)})
	if lore_open:
		out.append({"icon": "insight", "name": "Saberes: %d niveles" % report.lore_total,
			"value": "+ %s" % Format.percent(report.lore_share), "note": _lore_note(report)})
	if body_open or lore_open:
		out.append({"icon": "ranking", "name": "Techo del reino", "value": "+ %s" % Format.percent(report.ceiling),
			"note": "Alcanzado: lo que suba de más no cuenta" if report.at_ceiling else "Lo más que suman los bonos en este reino"})
	if report.injured:
		out.append({"icon": "injury", "name": "Con lesión", "value": "× %s" % Format.decimal(report.state_multiplier), "note": "Hasta que se cure"})
	if game.is_open(Unlocks.Feature.ELDERS):
		out.append({"icon": "path", "name": "Equivale a", "value": _worth(table, report.worth_progress), "note": "La etapa cuyo poder sin bonos alcanza"})
	return out


static func _whose(game: Game, member_id: int) -> String:
	if member_id == Game.PLAYER:
		return game.state.player_full_name()
	var member := game.state.member(member_id)
	return "%s %s" % [game.state.family_name, member.character.name] if member != null else ""


static func _body_note(report: PowerReport) -> String:
	if report.body_faded:
		return "Vale la mitad: es del reino anterior. Templa el de este reino con baños y horas en las montañas"
	if report.body_next_points <= 0.0:
		return "Al máximo de este reino"
	var left := ceili(report.body_next_points - report.body_points - 0.000001)
	return "Baños y horas en las montañas. %s %d %s para %s" % ["Falta" if left == 1 else "Faltan", left, "punto" if left == 1 else "puntos", body_name(report.body_grade + 1, report.body_realm)]


static func _lore_note(report: PowerReport) -> String:
	var parts := PackedStringArray()
	for kind in LORE_NAMES:
		parts.append("%s: %s" % [LORE_NAMES[kind], lore_level_name(report.lore_levels.get(kind, 0))])
	return "%s. Se aprenden trabajando" % ", ".join(parts)


static func _worth(table: RealmTable, progress: int) -> String:
	var realm_order := (progress - 1) / RealmDef.STAGES_PER_REALM + 1
	var stage := (progress - 1) % RealmDef.STAGES_PER_REALM + 1
	var realm := table.realm(realm_order)
	if realm_order == 1 or realm == null:
		return "Etapa %d" % stage
	return "%s, etapa %d" % [realm.name, stage]
