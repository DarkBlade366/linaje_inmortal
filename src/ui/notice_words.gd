class_name NoticeWords
extends RefCounted
## What a notice says: its line in the list, what it tells in full once
## opened, where its button leads and what that button says. The notices
## keep only what happened; their words live here.

const SECTIONS := {
	Notice.Section.CULTIVATION: "Cultivo",
	Notice.Section.FAMILY: "Familia",
	Notice.Section.EVENTS: "Sucesos",
	Notice.Section.VALLEY: "Valle",
	Notice.Section.STORY: "Historia",
}

## Where the button of a moment of the story leads: the moment told, page by
## page.
const PLACE_STORY := "story"

## The story the moments are read from, for their titles; set by the game's
## screens. Without it a moment is named in general.
static var story: Story

## Each part of the game that opens: its line, what it tells, and the place
## it leads to.
const OPENED := {
	Unlocks.Feature.HALL: ["Se abrió el Salón de las Lámparas", "Desde el Salón ves arder la lámpara de cada pariente.", GameShell.PLACE_HALL],
	Unlocks.Feature.TASKS: ["Ya puedes repartir trabajos", "Tus parientes pueden cuidar la vena, trabajar los campos, ir a las montañas o hacer guardia. Los niños todavía no, y no todos los mayores aceptarán. Se reparten desde Familia.", GameShell.PLACE_FAMILY],
	Unlocks.Feature.BUILDINGS: ["Ya puedes mejorar los edificios", "Toca un edificio en el valle para ver si se puede mejorar.", GameShell.PLACE_MAP],
	Unlocks.Feature.ELDERS: ["Ya puedes tratar con tus mayores", "Ves tu autoridad y lo que exige cada mayor para obedecerte. Se ve en Familia y en la pestaña Trato de su ficha.", GameShell.PLACE_FAMILY],
	Unlocks.Feature.BATHS: ["Ya puedes preparar baños medicinales", "Un baño medicinal ayuda a cultivar más deprisa mientras dura.", GameShell.PLACE_CULTIVATION],
	Unlocks.Feature.PROGRESS_REPORT: ["Ya puedes ver el informe de cada pariente", "En la ficha de cada pariente se ve cómo avanza su cultivo.", GameShell.PLACE_FAMILY],
	Unlocks.Feature.BREAKTHROUGH_PREP: ["Ya puedes preparar la ruptura", "Reúne lo necesario para intentar pasar al siguiente reino.", GameShell.PLACE_CULTIVATION],
	Unlocks.Feature.BREAKTHROUGH: ["Llegaste a la última etapa del reino", "Cuando tu qi llene esta etapa, podrás intentar la ruptura al siguiente reino desde Cultivo.", GameShell.PLACE_CULTIVATION],
	Unlocks.Feature.EVENTS: ["El valle empieza a tener sucesos", "De vez en cuando pasará algo en el valle que tendrás que decidir.", GameShell.PLACE_VALLEY],
}

const GO_WORDS := {
	GameShell.PLACE_CULTIVATION: "Ir a Cultivo",
	GameShell.PLACE_FAMILY: "Ir a Familia",
	GameShell.PLACE_HALL: "Ir al Salón",
	GameShell.PLACE_VALLEY: "Ver los sucesos",
	GameShell.PLACE_STORAGE: "Ir al Almacén",
	GameShell.PLACE_MAP: "Ir al valle",
}


## The notice's line in the list.
static func line(notice: Notice, state: GameState, game: Game = null) -> String:
	var member := state.member(notice.member)
	match notice.kind:
		Notice.STAGE_UP:
			if notice.count > 1:
				return "Subiste %d etapas: ya estás en la etapa %d" % [notice.count, notice.number]
			return "Llegaste a la etapa %d" % notice.number
		Notice.HEALED:
			return "Tus heridas sanaron"
		Notice.OPENED:
			return OPENED[notice.number][0] if OPENED.has(notice.number) else "Se abrió algo nuevo"
		Notice.MEMBER_ROSE:
			if member == null:
				return "%d parientes subieron de etapa" % notice.count
			return "%s llegó a la etapa %d" % [_who(member), notice.number]
		Notice.MEMBER_INJURED:
			if member == null:
				return "%d parientes se hirieron trabajando" % notice.count
			return "%s se hirió trabajando" % _who(member)
		Notice.MEMBERS_HEALED:
			return "Un pariente sanó de sus heridas" if notice.count == 1 else "%d parientes sanaron de sus heridas" % notice.count
		Notice.FLAMES_ROSE:
			return "La llama de un pariente creció" if notice.count == 1 else "La llama de %d parientes creció" % notice.count
		Notice.FLAMES_FELL:
			return "La llama de un pariente se debilitó" if notice.count == 1 else "La llama de %d parientes se debilitó" % notice.count
		Notice.EVENT:
			var index := Notices.event_index(state, notice)
			if index < 0 or game == null:
				return "Un suceso ya decidido" if index < 0 else "Un suceso por decidir"
			return game.event_title(index)
		Notice.ASKS:
			return "%s pide intentar la ruptura" % (_who(member) if member != null else "Un pariente")
		Notice.STORY:
			var moment := story.moment(Notices.moment_of(notice)) if story != null else null
			return moment.title if moment != null else "Un momento de la historia"
	return ""


## What the notice tells once opened. An event tells its whole text while it
## waits.
static func detail(notice: Notice, state: GameState, game: Game = null) -> String:
	match notice.kind:
		Notice.STAGE_UP:
			return "Tu cultivo avanza. Sigue reuniendo qi para la próxima etapa."
		Notice.HEALED:
			return "Tus heridas sanaron: tu cultivo vuelve a su ritmo."
		Notice.OPENED:
			return OPENED[notice.number][1] if OPENED.has(notice.number) else ""
		Notice.MEMBER_ROSE:
			return "Míralo en su ficha." if state.member(notice.member) != null else "Lo verás en la ficha de cada uno."
		Notice.MEMBER_INJURED:
			return "Mientras se cura trabaja y cultiva a la mitad. Míralo en su ficha." if state.member(notice.member) != null else "Mientras se curan trabajan y cultivan a la mitad."
		Notice.MEMBERS_HEALED:
			return "Ya pueden volver a su trabajo."
		Notice.FLAMES_ROSE, Notice.FLAMES_FELL:
			return "La llama de cada pariente se ve en su ficha."
		Notice.EVENT:
			var index := Notices.event_index(state, notice)
			if index < 0:
				return "Ya lo decidiste."
			return game.event_text(index) if game != null else ""
		Notice.ASKS:
			return "Ha llegado a lo más alto de su reino y quiere intentar pasar al siguiente. Míralo en su ficha."
		Notice.STORY:
			return "Algo ha pasado en la historia de tu familia." if notice.pending else "Ya lo leíste. Puedes leerlo otra vez."
	return ""


## Where the notice's button leads: a place, or "member" for the relative's
## sheet. "" when it has no button (an event decided right there).
static func place(notice: Notice, state: GameState) -> String:
	match notice.kind:
		Notice.STAGE_UP, Notice.HEALED:
			return GameShell.PLACE_CULTIVATION
		Notice.OPENED:
			return OPENED[notice.number][2] if OPENED.has(notice.number) else ""
		Notice.MEMBER_ROSE, Notice.MEMBER_INJURED, Notice.ASKS:
			return "member" if state.member(notice.member) != null else GameShell.PLACE_FAMILY
		Notice.MEMBERS_HEALED, Notice.FLAMES_ROSE, Notice.FLAMES_FELL:
			return GameShell.PLACE_FAMILY
		Notice.STORY:
			return PLACE_STORY
	return ""


## What the notice's button says.
static func go_words(notice: Notice, state: GameState) -> String:
	var where := place(notice, state)
	if where == "member":
		return "Ver su ficha"
	if where == PLACE_STORY:
		return "Leer"
	return GO_WORDS.get(where, "")


## How long ago, in few words.
static func ago(at: float, now: float) -> String:
	var seconds := maxf(now - at, 0.0)
	if seconds < 60.0:
		return "hace un momento"
	if seconds < 3600.0:
		return "hace %d min" % int(seconds / 60.0)
	if seconds < 86400.0:
		return "hace %d h" % int(seconds / 3600.0)
	var days := int(seconds / 86400.0)
	return "hace 1 día" if days == 1 else "hace %d días" % days


# A relative by their name alone: the notices say nothing of gender.
static func _who(member: FamilyMember) -> String:
	return member.character.name

