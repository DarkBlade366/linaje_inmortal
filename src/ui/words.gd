class_name Words
extends RefCounted
## How the game names things in Spanish: roles, talents, traits, lamps.

## The heir of the other family of the valley.
const HEIR := "Shen Tao"
const TALENTS: Array[String] = ["Turbia", "Común", "Clara", "Pura", "Celestial"]
const LAMPS: Array[String] = ["Tenue", "Firme", "Viva"]
# Each role for a woman and for a man, in the order of FamilyMember.Role.
const ROLES: Array[Array] = [
	["Tía abuela", "Tío abuelo"],
	["Tía", "Tío"],
	["Adulta", "Adulto"],
	["Joven", "Joven"],
	["Niña", "Niño"],
]
const ROLE_GROUPS: Array[String] = ["Mayores", "Mayores", "Adultos", "Jóvenes", "Los más pequeños"]
# Each trait for a woman and for a man, in the order of FamilyMember.Trait.
const TRAITS: Array[Array] = [
	["Disciplinada", "Disciplinado"], ["Perezosa", "Perezoso"],
	["Paciente", "Paciente"], ["Temeraria", "Temerario"],
	["Leal", "Leal"], ["Ambiciosa", "Ambicioso"],
	["Serena", "Sereno"], ["Orgullosa", "Orgulloso"],
	["Generosa", "Generoso"], ["Envidiosa", "Envidioso"],
	["Prudente", "Prudente"], ["Rencorosa", "Rencoroso"],
]
# In the order of FamilyMember.Task: the task as a choice, as what someone
# is doing, and what it gives.
const TASKS: Array[String] = [
	"Cultivar", "Cuidar la vena", "Trabajar los campos", "Recolectar en las montañas",
	"Guardar el valle", "Enseñar a los jóvenes", "Cuidar el Salón",
]
const TASKS_DOING: Array[String] = [
	"Cultiva", "Cuida la vena", "Trabaja los campos", "Recolecta en las montañas",
	"Guarda el valle", "Enseña a los jóvenes", "Cuida el Salón",
]
const TASK_MEANINGS: Array[String] = [
	"Avanza a su ritmo completo.",
	"Da piedras espirituales.",
	"Da hierbas.",
	"Da hierbas y a veces una raíz de niebla. Puede lesionarse.",
	"Protege el valle. Puede lesionarse.",
	"Los jóvenes cultivan más rápido.",
	"Sube poco a poco la lealtad de la familia.",
]
const REFUSALS: Array[String] = [
	"",
	"Las tareas todavía no están abiertas.",
	"No hay nadie así.",
	"Todavía no puede trabajar.",
	"No quedan puestos.",
	"Tiene que estar dos etapas por encima del joven más avanzado, y ser adulto o mayor.",
	"No está lesionado.",
	"No hay hierbas suficientes.",
	"No acepta tus órdenes: tu autoridad todavía no le basta.",
	"Ya hay un baño en curso.",
]
# In the order of Flames.Cause: why a flame grew or weakened.
const FLAME_CAUSES: Array[String] = [
	"cultivó un día entero sin otra tarea",
	"subió de etapa",
	"la reconociste ante la familia",
	"te vio subir de etapa",
	"vio una ruptura lograda",
	"un pariente generoso subió de etapa",
	"lleva demasiados días seguidos sin cultivar",
	"se lesionó",
	"otro de su generación subió de etapa",
	"se le mandó a una tarea con riesgo",
	"le dio fuerzas lo que decidiste en un suceso del valle",
	"le pesó lo que decidiste en un suceso del valle",
	"lleva otro día esperando los materiales de su ruptura",
	"su ruptura falló",
	"se levantó de un fracaso y logró su ruptura",
]
# In the order of FamilyRules.Verdict: what the progress report says.
const VERDICTS: Array[String] = [
	"Aún no hay un día entero de cultivo para comparar.",
	"Avanza mucho menos de lo esperado.",
	"Avanza menos de lo esperado.",
	"Avanza lo esperado.",
	"Avanza más de lo esperado.",
	"Avanza mucho más de lo esperado.",
]
# In the order of BreakthroughResult.Refusal.
const BREAKTHROUGH_REFUSALS: Array[String] = [
	"",
	"Todavía no ha completado la última etapa del reino.",
	"No se puede intentar con una lesión: hay que curarla primero.",
	"No hay un reino más allá.",
	"",
	"",
	"No hay piedras suficientes.",
	"No hay raíces de niebla suficientes.",
]
# In the order of Flames.Refusal.
const RECOGNITION_REFUSALS: Array[String] = [
	"",
	"",
	"",
	"Hoy ya reconociste a alguien.",
	"No se reconoce a la misma persona dos días seguidos.",
	"Su llama ya creció hoy todo lo que podía. Prueba otro día.",
]
# In the order of Elders.Standing.
const STANDINGS: Array[String] = [
	"Te obedece.",
	"Te obedece a medias: rinde la mitad, pero acepta cambiar de tarea.",
	"No acepta tus órdenes: rinde la mitad y no cambia de tarea.",
]
# In the order of Elders.Refusal.
const ELDER_REFUSALS: Array[String] = [
	"",
	"",
	"",
	"Ya conversaron hoy.",
	"Conversando ya no queda más que ganar.",
	"",
	"No queda un puesto libre en la vena.",
]
# In the order of BuildingRules.Building.
const BUILDINGS: Array[String] = ["Vena espiritual", "Campos de hierbas", "Sala de meditación", "Salón de las Lámparas"]
const TRAIT_MEANINGS: Array[String] = [
	"La constancia le aviva la llama el doble.",
	"La constancia no le aviva la llama.",
	"Un fracaso no le apaga la llama.",
	"Se lesiona el doble, pero una lesión no le apaga la llama.",
	"Su lealtad nunca cae demasiado.",
	"Subir de etapa le aviva la llama el doble. Como mayor, exige más.",
	"Lo que pasa en el valle le afecta la mitad.",
	"El reconocimiento y la humillación le pesan el doble.",
	"Cuando sube de etapa, anima a los jóvenes.",
	"Le duele que otro de su edad avance y no hacerlo.",
	"Se lesiona la mitad, y no le gusta que le obliguen a arriesgarse.",
	"No olvida una decisión injusta.",
]


static func talent(grade: Character.Talent) -> String:
	return TALENTS[grade]


static func lamp(brightness: FamilyRules.Lamp) -> String:
	return LAMPS[brightness]


static func role(member: FamilyMember) -> String:
	return ROLES[member.role][member.sex]


static func role_group(member_role: FamilyMember.Role) -> String:
	return ROLE_GROUPS[member_role]


static func trait_name(member: FamilyMember, which: FamilyMember.Trait) -> String:
	return TRAITS[which][member.sex]


static func trait_meaning(which: FamilyMember.Trait) -> String:
	return TRAIT_MEANINGS[which]


static func task(which: FamilyMember.Task) -> String:
	return TASKS[which]


static func task_doing(which: FamilyMember.Task) -> String:
	return TASKS_DOING[which]


static func task_meaning(which: FamilyMember.Task) -> String:
	return TASK_MEANINGS[which]


static func refusal(why: TaskRules.Refusal) -> String:
	return REFUSALS[why]


## One line of a relative's history: never the number, only the direction
## and the cause.
static func flame_note(member: FamilyMember, note: FlameNote) -> String:
	var cause := FLAME_CAUSES[note.cause]
	if note.cause == Flames.Cause.RECOGNITION and member.sex == FamilyMember.Sex.MALE:
		cause = "lo reconociste ante la familia"
	return "Su llama %s: %s." % ["creció" if note.rose else "se debilitó", cause]


static func verdict(which: FamilyRules.Verdict) -> String:
	return VERDICTS[which]


static func breakthrough_refusal(why: BreakthroughResult.Refusal) -> String:
	return BREAKTHROUGH_REFUSALS[why]


## A relative as the story names them: "tu tía Ai".
static func kin(member: FamilyMember) -> String:
	if member == null:
		return "uno de tus mayores"
	return "tu %s %s" % [role(member).to_lower(), member.character.name]


## A contest of power, part by part, for the panel that asks before it.
static func contest(chance: DuelChance, rival: String) -> PackedStringArray:
	var lines: PackedStringArray = []
	lines.append("Tu poder: %s%s" % [marks(roundi(chance.own_power)), " (con la lesión ya descontada)" if chance.injured else ""])
	if chance.guards_bonus > 0.0:
		lines.append("Parientes de guardia que te acompañan (%d): + %s" % [chance.guards, Format.percent(chance.guards_bonus)])
	if chance.bath_bonus > 0.0:
		lines.append("Baño medicinal en curso: + %s" % Format.percent(chance.bath_bonus))
	if chance.sponsor_bonus > 0.0:
		lines.append("Alguien de tus mayores te obedece y te acompaña: + %s" % Format.percent(chance.sponsor_bonus))
	lines.append("%s: %s" % [rival, marks(roundi(chance.rival_power))])
	return lines


static func recognition_refusal(why: Flames.Refusal) -> String:
	return RECOGNITION_REFUSALS[why]


static func standing(which: Elders.Standing) -> String:
	return STANDINGS[which]


static func elder_refusal(why: Elders.Refusal) -> String:
	return ELDER_REFUSALS[why]


## The player's authority, part by part, in two lines. Its part from the
## player's stage reads "Cultivo", not "Poder", which is the fist's number.
static func authority(report: AuthorityReport) -> String:
	return "Autoridad: %d de 100\nLegitimidad %d · Cultivo %d · Logros %d · Favores %d · Trato %d" % [
		roundi(report.total()), roundi(report.legitimacy), roundi(report.power),
		roundi(report.achievements), roundi(report.favors), roundi(report.dealing),
	]


## What the player's force is called by its rank. Only the family exists
## yet; the clan, the sect and the rest will each give their own word, so the
## screen that shows the force takes its name from here.
static func force_kind(_state: GameState) -> String:
	return "Familia"


## The force's name as its screen is titled: its kind and the family name.
static func force_title(state: GameState) -> String:
	return ("%s %s" % [force_kind(state), state.family_name]).strip_edges()


## Stands for the fist of Power in words: the panels draw the painted fist
## in its place (ModalPanel).
const FIST := "✊"


## A power in words: the number and the fist, which stands for "marcas".
static func marks(power: int) -> String:
	return "%s %s" % [Format.whole(power), FIST]


static func building(which: BuildingRules.Building) -> String:
	return BUILDINGS[which]


## Where a building stands: its level, or what state it is in.
static func building_status(which: BuildingRules.Building, level: int, highest: int) -> String:
	if which == BuildingRules.Building.HALL:
		return "Reparado" if level >= highest else "En mal estado"
	if level == 0:
		return "Sin construir"
	return "Nivel %d de %d" % [level, highest]


## What paying for the next level of a building is called.
static func building_verb(which: BuildingRules.Building, level: int) -> String:
	if which == BuildingRules.Building.HALL:
		return "Reparar"
	return "Construir" if level == 0 else "Mejorar"


## What the family owns, in one line.
static func years(age: int) -> String:
	return "1 año" if age == 1 else "%d años" % age


## What reaching a stage opens, said honestly when it is only planned.
static func stage_unlocks(stage: StageDef, realm: RealmDef) -> String:
	if realm != null and realm.unlocks_planned:
		return "Más adelante abrirá: %s Todavía no está en el juego." % stage.unlocks
	return "Se abre: %s" % stage.unlocks


## Where a relative stands on the path, in one line.
static func stage_line(member: FamilyMember, table: RealmTable) -> String:
	if not member.cultivates:
		return "Aún no ha empezado a cultivar"
	var character := member.character
	var realm := table.realm(character.realm_order)
	if realm == null:
		return "Etapa %d" % character.stage
	var stage := realm.stage(character.stage)
	if stage == null:
		return "%s · Etapa %d" % [realm.name, character.stage]
	return "%s · Etapa %d: %s" % [realm.name, stage.number, stage.name]


## How the power changed over the last whole day, and why: "Poder 22 → 24:
## subió de etapa y templó el cuerpo". Empty when nothing changed or there is
## nothing to compare yet.
static func power_change(change: Dictionary) -> String:
	if change.is_empty() or int(change.get("from", 0)) == int(change.get("to", 0)):
		return ""
	var reasons := PackedStringArray()
	for why: String in change.get("why", []):
		match why:
			"stage":
				reasons.append("cambió de etapa")
			"body":
				reasons.append("templó el cuerpo")
			"lore":
				reasons.append("aprendió saberes")
			"injury":
				reasons.append("se lesionó")
			"healed":
				reasons.append("se curó")
	var line := "Poder %s → %s" % [Format.whole(int(change["from"])), Format.whole(int(change["to"]))]
	if reasons.is_empty():
		return line
	var said := reasons[0] if reasons.size() == 1 else "%s y %s" % [", ".join(reasons.slice(0, reasons.size() - 1)), reasons[-1]]
	return "%s: %s" % [line, said]

