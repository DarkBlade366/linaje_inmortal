class_name CultivationScreen
extends Control
## Where the player cultivates. It shows what [Game] says and forwards what
## the player does; it holds no rules of its own.
##
## Inside the game it is given everything through [method embed]. Opened on
## its own, as the tests do, it makes its own game.

# How the streak of the stage reads in the speed breakdown.
# What the speed sheet says under the streak of the stage.
const PACE_NOTES := {
	FamilyRules.Mood.BOTTLENECK: "Un cuello de botella frena esta etapa",
	FamilyRules.Mood.NORMAL: "El ritmo de esta etapa",
	FamilyRules.Mood.INSIGHT: "Una iluminación acelera esta etapa",
}
# The picture of the streak on the sheet of the speed.
const PACE_ICONS := {
	FamilyRules.Mood.BOTTLENECK: "bottleneck",
	FamilyRules.Mood.NORMAL: "speed",
	FamilyRules.Mood.INSIGHT: "insight",
}
# What rising a stage says about the streak it brings.
const STREAK_NEWS := {
	FamilyRules.Mood.BOTTLENECK: "Pasas por un cuello de botella: esta etapa irás más lento (× %s).",
	FamilyRules.Mood.NORMAL: "",
	FamilyRules.Mood.INSIGHT: "Tienes una iluminación: esta etapa irás más rápido (× %s).",
}
const REALMS_FILE := "res://data/mortal_plane.json"
const RULES_FILE := "res://data/rules.json"
## The sound of each judgment of a touch.
const TOUCH_CUES: Dictionary[TouchResult.Judgment, String] = {
	TouchResult.Judgment.PERFECT: "touch_perfect",
	TouchResult.Judgment.GOOD: "touch_good",
	TouchResult.Judgment.MISS: "touch_miss",
}
## A finger resting on the centre this long breathes (the guide hears of it).
const BREATH_SECONDS := 1.0
const FAMILY_FILE := "res://data/family.json"
const NAMES_FILE := "res://data/names.json"
const TASKS_FILE := "res://data/tasks.json"
const BUILDINGS_FILE := "res://data/buildings.json"
const FLAME_FILE := "res://data/flame.json"
const POWER_FILE := "res://data/power.json"
const AUTHORITY_FILE := "res://data/authority.json"
const EVENTS_FILE := "res://data/events.json"

## Where the save lives. Tests and screenshots point it somewhere else.
## Development only: the game was erased and another one began.
signal restarted

## The path of cultivation was asked for (its round disc).
signal path_asked
## Something the guide spark may speak of happened here ("circuit:touch",
## "circuit:lap", "stage_up", "insight", "bottleneck", "return",
## "breakthrough_won", "breakthrough_lost", "realm").
signal guide_happened(what: String)

## How wide the round disc of the path of cultivation is.
const PATH_DISC := 58.0
var save_folder: String = "user://"
## Replaced by tests to control time and chance.
var clock: Clock
var dice: Dice
var family_dice: Dice
## Chance for the player's streaks. The real game rolls them; a test that
## decides the other dice gets none unless it sets these.
var pace_dice: Dice
## Chance for the tide of the valley, the same way.
var tide_dice: Dice

var game: Game
var runner: CircuitRunner
var panel: ModalPanel
## Something else that may cover the screen, like the settings window: while
## it says so the pulse waits and touches do not go through.
var other_cover: Callable = Callable()

var _table: RealmTable
var _rules: GameRules
## The testing buttons, only when the game is opened with --dev-tools.
var _dev_tools_visible: bool = DevArguments.read().dev_tools
var _end_announced: bool = false
var _embedded: bool = false

var _name_label: Label
var _stage_label: Label
var _qi_bar: StageBar
var _qi_label: Label
var _percent_label: Label
var _power_label: PowerTag
var _details_button: Button
var path_button: Button
## The sheets of figures: "Tu cultivo" and the speed of cultivation.
var info: InfoSheet
## Where the player sits in 3D, and the pack their look is dressed from (empty:
## no figure, the circuit draws one in ink).
var _stage: CultivatorStage
var look_pack := ""
var _figure_look := {}
var _speed_button: Button
var _circuit_view: CircuitView
## The centre of the figure, where a resting finger breathes (for the guide).
var _centre: Control
## Seconds the finger has rested on the centre since the guide last heard of it.
var _breathed := 0.0
var _impulse_bar: ImpulseRing
var _impulse_label: Label
var _burst_label: Label
## Qi gathered since the last touch, shown on the next one.
var qi_since_touch: float = 0.0
## Qi gathered since the pulse last started, and the part guided cultivation
## added to it. Shown while the impulse lasts.
var burst_qi: float = 0.0
var burst_extra: float = 0.0
var _status_label: Label
var _breakthrough_button: Button
var _heal_button: Button
var _bath_button: Button
var _prep_label: Label
var _pill_row: HBoxContainer
var _pill_label: Label
var _pill_less: Button
var _pill_more: Button
## Support pills the player has set aside for the next attempt.
var pills_chosen: int = 0
var _dev_label: Label


## Puts this screen inside the game: it uses the game, the panel and the
## tables it is given instead of making its own. Call it before adding the
## screen to the tree.
func embed(shared_game: Game, table: RealmTable, rules: GameRules, shared_panel: ModalPanel) -> void:
	_embedded = true
	game = shared_game
	_table = table
	_rules = rules
	panel = shared_panel


func _ready() -> void:
	_build()
	if _embedded:
		runner = CircuitRunner.new(game.session, _rules)
		_refresh()
		return
	_table = RealmTable.load_from_file(REALMS_FILE)
	_rules = GameRules.load_from_file(RULES_FILE)
	var family_rules := FamilyRules.load_from_file(FAMILY_FILE)
	var names := NameLists.load_from_file(NAMES_FILE)
	var task_rules := TaskRules.load_from_file(TASKS_FILE)
	var building_rules := BuildingRules.load_from_file(BUILDINGS_FILE)
	var flame_rules := FlameRules.load_from_file(FLAME_FILE)
	var power_rules := PowerRules.load_from_file(POWER_FILE)
	var authority_rules := AuthorityRules.load_from_file(AUTHORITY_FILE)
	var event_rules := EventRules.load_from_file(EVENTS_FILE)
	var data_errors := _table.errors + _rules.errors + family_rules.errors + names.errors + task_rules.errors + building_rules.errors + flame_rules.errors + power_rules.errors + authority_rules.errors + event_rules.errors
	if not data_errors.is_empty():
		panel.notice("El juego no puede empezar", "Hay errores en las tablas de datos:\n\n" + "\n".join(data_errors), "Cerrar")
		set_process(false)
		return
	if clock == null:
		clock = Clock.new()
	if dice == null:
		dice = RiggedDice.new()
		if pace_dice == null:
			pace_dice = Dice.new()
		if tide_dice == null:
			tide_dice = Dice.new()
	game = Game.new(_table, _rules, family_rules, names, task_rules, building_rules, flame_rules, power_rules, authority_rules, event_rules, ChapterRules.load_from_file("res://data/chapter.json"), SaveStore.new(save_folder), clock, dice, family_dice)
	game.pace_dice = pace_dice
	game.tide_dice = tide_dice
	announce_start(game.start())
	runner = CircuitRunner.new(game.session, _rules)
	_refresh()


func _process(delta: float) -> void:
	# Inside the game the shell passes the time, whichever place is shown.
	if _embedded or game == null or game.is_blocked():
		return
	show_tick(game.tick(delta), delta)


## Shows what one frame of play did, and moves the pulse.
func show_tick(report: TickReport, delta: float) -> void:
	_count_burst(report.advance.qi_gained)
	if report.advance.stages_gained > 0:
		SoundBoard.cue("stage_up")
		announce_stage()
		guide_happened.emit("stage_up")
	# The pulse waits while a panel is open: the player cannot touch then, so
	# the points going by must not count as misses.
	if not is_covered():
		for missed in runner.update(delta):
			_circuit_view.flash(missed.point_index, missed.touch.judgment)
	if game.is_content_finished() and not _end_announced:
		_end_announced = true
		runner.stop()
		var pending := "" if game.is_chapter_closed() else "\n\nEl asunto de los Shen sigue pendiente: el capítulo no se cierra hasta resolverlo, en Sucesos, en la pestaña Los Shen."
		panel.notice("Condensación de Qi", "Has entrado en un reino nuevo.\n\nEl contenido de este reino todavía no está disponible. Tu progreso queda guardado.%s" % pending)
	_refresh()


func _notification(what: int) -> void:
	var leaving := what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT
	if leaving and game != null:
		game.save_now()
	# Phones stop the game in the background; the time away is caught up here.
	if what == NOTIFICATION_APPLICATION_RESUMED and _can_play():
		runner.stop()
		_announce_absence(game.resume())


# --- what the player does ---------------------------------------------------

## Whether something covers the screen: a panel, or the settings window.
func is_covered() -> bool:
	if panel.is_open() or (info != null and info.visible):
		return true
	return other_cover.is_valid() and bool(other_cover.call())


func tap_point(index: int) -> void:
	if is_covered() or not _can_play():
		return
	if not runner.is_running():
		if runner.start():
			qi_since_touch = 0.0
			burst_qi = 0.0
			burst_extra = 0.0
			guide_happened.emit("circuit:touch")
		return
	var beat := runner.tap(index)
	if beat != null:
		_circuit_view.flash(beat.point_index, beat.touch.judgment, qi_since_touch)
		qi_since_touch = 0.0
		SoundBoard.cue(TOUCH_CUES.get(beat.touch.judgment, ""))
		if beat.touch.lap_finished and beat.touch.lap_was_good:
			SoundBoard.cue("lap_good")
		if beat.touch.lap_finished:
			guide_happened.emit("circuit:lap")


# Adds the qi of a tick to what the touches and the burst show. The part
# guided cultivation added is worked out from the bonus of the moment.
func _count_burst(qi: float) -> void:
	if qi <= 0.0:
		return
	if runner.is_running():
		qi_since_touch += qi
	var bonus := game.session.bonus_now()
	if runner.is_running() or bonus > 0.0:
		burst_qi += qi
		burst_extra += qi * bonus / (1.0 + bonus)


func hold_centre(seconds: float) -> void:
	if is_covered() or not _can_play():
		return
	game.session.hold(seconds)
	_breathed += seconds
	if _breathed >= BREATH_SECONDS:
		_breathed = 0.0
		guide_happened.emit("circuit:breathe")


## Heals the player's injury with herbs.
func heal() -> void:
	if is_covered() or not _can_play():
		return
	if game.heal(Game.PLAYER) == TaskRules.Refusal.NONE:
		SoundBoard.cue("heal")
	_refresh()


## Takes a medicinal bath with herbs.
func take_bath() -> void:
	if is_covered() or not _can_play():
		return
	if game.take_bath() == TaskRules.Refusal.NONE:
		SoundBoard.cue("heal")
	_refresh()


## What the line under the impulse says about the qi of this burst.
func burst_text() -> String:
	return "Este rato: + %s qi, de ellos + %s por el cultivo guiado" % [Format.decimal(burst_qi), Format.decimal(burst_extra)]


## What the guide spark can point at here, by its name in data/guide.json
## ("qi_bar", "speed", "circuit", "centre", "impulse", "details", "path", "bath",
## "heal", "prep", "pills", "breakthrough"), or null.
func guide_part(part: String) -> Control:
	match part:
		"qi_bar":
			return _qi_bar
		"speed":
			return _speed_button
		"circuit":
			return _circuit_view
		"centre":
			return _centre
		"impulse":
			return _impulse_bar
		"details":
			return _details_button
		"path":
			return path_button
		"bath":
			return _bath_button
		"heal":
			return _heal_button
		"prep":
			return _prep_label
		"pills":
			return _pill_row
		"breakthrough":
			return _breakthrough_button
		"power":
			return _power_label
	return null


func bath_button() -> Button:
	return _bath_button


## Why the qi comes as fast as it does, factor by factor, on a sheet.
func open_speed_breakdown() -> void:
	var character := game.state.character
	var rows: Array = [
		{"icon": "cultivation", "name": "Base", "value": "%s qi/h" % Format.whole(_rules.base_qi_per_hour), "note": "Lo que reúne cualquiera que cultiva"},
		{"icon": "root", "name": "Talento · raíz %s" % Words.talent(character.talent), "value": "× %s" % Format.decimal(_rules.talent_multiplier(character.talent)), "note": "Tu raíz espiritual: cuánto qi aprovecha tu cuerpo"},
		{"icon": "lamp", "name": "Llama", "value": "× %s" % Format.decimal(maxf(character.flame, Character.MIN_FLAME)), "note": "La llama de tu lámpara en el Salón"},
	]
	if game.session.hall_multiplier() != 1.0:
		rows.append({"icon": "hall", "name": "Sala de meditación", "value": "× %s" % Format.decimal(game.session.hall_multiplier()), "note": "El edificio del valle donde se medita"})
	if game.session.bath_multiplier() != 1.0:
		rows.append({"icon": "bath", "name": "Baño medicinal", "value": "× %s" % Format.decimal(game.session.bath_multiplier()), "note": "Mientras dura el baño"})
	if game.session.tide_multiplier() != 1.0:
		rows.append({"icon": "tide", "name": "Marea del valle", "value": "× %s" % Format.decimal(game.session.tide_multiplier()), "note": "Cambia cada día, para todos"})
	if character.pace != 1.0:
		rows.append({"icon": PACE_ICONS[game.player_mood()], "name": "Racha de esta etapa", "value": "× %s" % Format.decimal(character.pace), "note": PACE_NOTES[game.player_mood()]})
	rows.append({"icon": "impulse", "name": "Cultivo guiado", "value": "+ %s" % Format.percent(game.session.bonus_now()), "note": "Sube con el impulso: toca los puntos del circuito"})
	if character.is_injured():
		rows.append({"icon": "injury", "name": "Lesión", "value": "× %s" % Format.decimal(_rules.injury_speed_multiplier), "note": "Hasta que te cures"})
	info.open("Velocidad de cultivo", rows, {"name": "Total", "value": "%s qi/h" % Format.whole(ClosedNumbers.round_closed(game.session.qi_per_hour()))})
	guide_happened.emit("info:speed")


## Sets aside one support pill more, or one less, for the next attempt.
func change_pills(by: int) -> void:
	if not _can_play():
		return
	pills_chosen = clampi(pills_chosen + by, 0, game.state.support_pills)
	_refresh()


## What the breakthrough asks for and what the family has, in a few lines.
func prep_text() -> String:
	return _prep_label.text if _prep_label.visible else ""


func pill_buttons() -> Array[Button]:
	return [_pill_less, _pill_more]


func open_breakthrough() -> void:
	pills_chosen = clampi(pills_chosen, 0, game.state.support_pills)
	var chance := game.breakthrough_chance(pills_chosen)
	var lines: PackedStringArray = []
	lines.append("Probabilidad de éxito: %s" % Format.percent(chance.total))
	lines.append("")
	lines.append("Base: %s" % Format.percent(chance.base))
	lines.append("Llama: + %s" % Format.percent(chance.flame_bonus))
	lines.append("Fundamento: + %s" % Format.percent(chance.foundation_bonus))
	lines.append("Talento: + %s" % Format.percent(chance.talent_bonus))
	if chance.preparation_bonus > 0.0:
		lines.append("Preparación (%s): + %s" % [_preparation_words(), Format.percent(chance.preparation_bonus)])
	lines.append("")
	lines.append("Cuesta %s piedras y %d raíces de niebla." % [Format.whole(game.breakthrough_cost_stones()), game.breakthrough_cost_roots()])
	if pills_chosen >= _rules.forced_from_pills:
		lines.append("Con %d píldoras o más la ruptura es forzada: deja un fundamento débil y nunca forja la raíz." % _rules.forced_from_pills)
	var refusal := game.breakthrough_refusal()
	if refusal == BreakthroughResult.Refusal.INJURED:
		lines.append("No puedes intentarlo mientras estés lesionado.")
	elif refusal != BreakthroughResult.Refusal.NONE:
		lines.append(Words.breakthrough_refusal(refusal))
	else:
		lines.append("Si fallas, se pierden las piedras y %s, quedarás lesionado %s y cultivarás a la mitad. Tres lesiones seguidas te hacen bajar una etapa." % [_roots(game.breakthrough_roots_lost()), Format.duration(_rules.injury_duration_seconds)])
	panel.ask("Ruptura de reino", "\n".join(lines), "Intentar", _attempt_breakthrough, "Todavía no", refusal == BreakthroughResult.Refusal.NONE)


# What the player prepared, in words: "baño medicinal y 2 píldoras".
func _preparation_words() -> String:
	var parts: PackedStringArray = []
	if game.state.bath_seconds_left > 0.0:
		parts.append("baño medicinal")
	if pills_chosen > 0:
		parts.append("1 píldora" if pills_chosen == 1 else "%d píldoras" % pills_chosen)
	return " y ".join(parts)


func _roots(count: int) -> String:
	return "1 raíz de niebla" if count == 1 else "%d raíces de niebla" % count


func _attempt_breakthrough() -> void:
	var result := game.attempt_breakthrough(pills_chosen)
	if not result.was_attempted():
		return
	pills_chosen = 0
	runner.stop()
	SoundBoard.cue("breakthrough_won" if result.success else "breakthrough_lost")
	guide_happened.emit("breakthrough_won" if result.success else "breakthrough_lost")
	if result.success:
		guide_happened.emit("realm")
	var spent := "Se gastaron %s piedras y %s." % [Format.whole(result.stones_spent), _roots(result.roots_spent)]
	if result.success:
		var text := "Tu cuerpo retiene el qi. Has roto el límite del reino."
		if result.root_forged:
			text += "\n\nTu raíz espiritual se ha forjado de nuevo: ahora es %s." % Words.talent(game.state.character.talent)
		if result.forced:
			text += "\n\nFue una ruptura forzada: tu nuevo reino nace con un fundamento débil."
		panel.notice("Ruptura lograda", "%s\n\n%s" % [text, spent])
		# Out of the first realm with the Shen still pending: the chapter is
		# not over, and the player must know where it goes on.
		if game.state.character.realm_order == 2 and not game.is_chapter_closed():
			panel.notice(_table.realm(2).name, "Has entrado en un reino nuevo.\n\nEl asunto de los Shen sigue pendiente: el capítulo no se cierra hasta resolverlo, en Sucesos, en la pestaña Los Shen.")
		return
	var text := "El qi se dispersa antes de asentarse.\n\nQuedas lesionado durante %s.\n\n%s" % [Format.duration(_rules.injury_duration_seconds), spent]
	if result.injury.dropped_stage:
		text += "\n\nEs tu tercera lesión seguida: has bajado una etapa."
	elif result.injury.lost_stage_qi:
		text += "\n\nEs tu tercera lesión seguida: el qi de esta etapa vuelve a cero."
	panel.notice("Ruptura fallida", text)


# --- development tools ------------------------------------------------------

func dev_set_time_scale(scale: float) -> void:
	if _can_play():
		game.time_scale = scale


func dev_skip_time(hours: float) -> void:
	if _can_play():
		runner.stop()
		_announce_return(game.simulate_absence(hours * 3600.0))


func dev_bring_event() -> void:
	if _can_play() and not game.dev_bring_event():
		_dev_label.text = "Ningún suceso puede llegar ahora (Sucesos cerrado o ya esperan dos)."


func dev_give() -> void:
	if _can_play():
		game.dev_give()
		game.save_now()


func dev_force_roll(success: bool) -> void:
	var rigged := dice as RiggedDice
	if rigged != null:
		rigged.force_next(success)


func dev_erase() -> void:
	if not _can_play():
		return
	game.erase_and_restart()
	runner = CircuitRunner.new(game.session, _rules)
	_end_announced = false
	restarted.emit()
	announce_stage()


# --- announcements ----------------------------------------------------------

func announce_start(report: StartReport) -> void:
	match report.status:
		StartReport.Status.BLOCKED:
			panel.notice("Actualiza el juego", "Tu partida fue guardada con una versión más nueva del juego.\n\nPara no dañarla, esta versión no la abrirá ni la modificará. Actualiza el juego para continuar.", "Entendido")
			return
		StartReport.Status.STARTED_OVER:
			panel.notice("No se pudo leer tu partida", "El guardado y su copia de respaldo estaban dañados. No se han borrado: quedaron apartados en la carpeta del juego.\n\nEmpieza una partida nueva.")
			announce_stage()
		StartReport.Status.RECOVERED:
			panel.notice("Partida recuperada", "El guardado estaba dañado y se usó la copia de respaldo. Puede faltar el progreso de los últimos segundos.")
		StartReport.Status.NEW_GAME:
			announce_stage()
	if report.summary != null:
		_announce_absence(report.summary)


func _announce_absence(summary: ReturnSummary) -> void:
	if summary.clock_went_back:
		panel.notice("Reloj del dispositivo", "La hora del dispositivo es anterior a la de tu última sesión. No se ha contado tiempo de ausencia.")
	elif summary.worth_showing:
		_announce_return(summary)


func _announce_return(summary: ReturnSummary) -> void:
	var lines: PackedStringArray = []
	lines.append("Estuviste fuera %s." % Format.duration(summary.seconds_away))
	if summary.seconds_lost > 0.0:
		lines.append("Solo cuentan %s; el resto no se acumula." % Format.duration(summary.seconds_counted))
	lines.append("")
	lines.append("Qi reunido: %s" % Format.whole(summary.qi_gained))
	if summary.stages_gained > 0:
		lines.append("Etapas subidas: %d" % summary.stages_gained)
	if summary.injury_ended:
		lines.append("Tu lesión se ha curado.")
	var family := summary.family
	if family.total_stages() > 0:
		lines.append("Etapas subidas por tu familia: %d" % family.total_stages())
	if family.stones > 0.0 or family.herbs > 0.0 or family.roots > 0:
		lines.append("")
		lines.append("Tu familia produjo:")
		if family.stones > 0.0:
			lines.append("Piedras: %s" % Format.decimal(family.stones))
		if family.herbs > 0.0:
			lines.append("Hierbas: %s" % Format.decimal(family.herbs))
		if family.roots > 0:
			var nests := ""
			if family.nests == 1:
				nests = " (un nido entero)"
			elif family.nests > 1:
				nests = " (%d nidos)" % family.nests
			lines.append("Raíces de niebla: %d%s" % [family.roots, nests])
	if not family.injured.is_empty():
		var hurt: PackedStringArray = []
		for id in family.injured:
			var member := game.state.member(id)
			if member != null and not hurt.has(member.character.name):
				hurt.append(member.character.name)
		lines.append("Se lesionaron trabajando: %s" % ", ".join(hurt))
	if family.loyalty_gained > 0.0:
		lines.append("El cuidado del Salón subió la lealtad de todos: + %d" % roundi(family.loyalty_gained))
	if family.flames_rose > 0 or family.flames_fell > 0:
		var changes: PackedStringArray = []
		if family.flames_rose > 0:
			changes.append("%d crecieron" % family.flames_rose if family.flames_rose > 1 else "1 creció")
		if family.flames_fell > 0:
			changes.append("%d se debilitaron" % family.flames_fell if family.flames_fell > 1 else "1 se debilitó")
		lines.append("Llamas de tu familia: %s. El porqué está en la ficha de cada uno." % " y ".join(changes))
	if summary.events_appeared > 0:
		lines.append("Algo pide tu atención en el valle.")
	panel.notice("Mientras no estabas", "\n".join(lines))
	guide_happened.emit("return")


func announce_stage() -> void:
	var stage := _current_stage()
	if stage == null:
		return
	var body := "%s\n\n%s" % [stage.tempers, Words.stage_unlocks(stage, _table.realm(game.state.character.realm_order))]
	var streak: String = STREAK_NEWS[game.player_mood()]
	match game.player_mood():
		FamilyRules.Mood.INSIGHT:
			guide_happened.emit("insight")
		FamilyRules.Mood.BOTTLENECK:
			guide_happened.emit("bottleneck")
	if streak != "":
		body += "\n\n" + streak % Format.decimal(game.state.character.pace)
	panel.notice("Etapa %d: %s" % [stage.number, stage.name], body)


# --- drawing the state ------------------------------------------------------

func _refresh() -> void:
	var character := game.state.character
	var realm := _table.realm(character.realm_order)
	var stage := _current_stage()
	_name_label.text = game.state.player_full_name()
	_power_label.show_power(game.power_of(Game.PLAYER), "Poder  ·  ")
	if stage == null:
		_stage_label.text = realm.name if realm != null else ""
		_qi_bar.value = 0.0
		_percent_label.text = ""
		_qi_label.text = "Reino sin contenido todavía"
		_speed_button.text = ""
	else:
		_stage_label.text = "%s  ·  Etapa %d  ·  %s" % [realm.name, stage.number, stage.name]
		var part := clampf(character.qi / stage.qi_cost, 0.0, 1.0) if stage.qi_cost > 0 else 1.0
		_qi_bar.value = part
		_percent_label.text = "%d %%" % floori(part * 100.0)
		_qi_label.text = "%s / %s qi" % [Format.whole(floorf(character.qi)), Format.whole(stage.qi_cost)]
		if game.is_at_realm_peak() and not game.has_next_realm():
			_speed_button.text = "El qi ya no puede crecer: has llegado al final del plano  ›"
		elif game.is_at_realm_peak():
			_speed_button.text = "El qi ya no puede crecer: falta la ruptura  ›"
		else:
			_speed_button.text = "%s de qi por hora  ›" % Format.whole(ClosedNumbers.round_closed(game.session.qi_per_hour()))
	# The speed glows gold as guided cultivation pushes it up.
	var push := clampf(game.session.bonus_now() / _rules.circulation.bonus_first_hour, 0.0, 1.0)
	_speed_button.add_theme_color_override("font_color", Style.INK_DIM.lerp(Style.GOLD, push))

	var circuit := game.session.circuit()
	_circuit_view.points = circuit.points if circuit != null else 0
	_circuit_view.running = runner.is_running()
	_circuit_view.next_point = runner.next_point()
	_circuit_view.progress = runner.progress_to_next_point()
	var guided_open := game.is_open(Unlocks.Feature.GUIDED_CULTIVATION)
	if not guided_open:
		_circuit_view.hint = "El cultivo guiado se abre en la etapa %d" % _rules.unlock_progress[Unlocks.Feature.GUIDED_CULTIVATION]
	else:
		_circuit_view.hint = "" if runner.is_running() or circuit == null else "Toca un punto para circular el qi"
	_impulse_label.visible = guided_open
	_impulse_bar.visible = guided_open
	_circuit_view.warmth = game.state.circulation.impulse / _rules.circulation.max_impulse
	_stage.warmth = _circuit_view.warmth

	var circulation := game.state.circulation
	var full := _rules.circulation.max_impulse
	_impulse_bar.value = circulation.impulse / full
	_impulse_bar.over = (circulation.impulse - full) / (_rules.circulation.over_impulse - full)
	_impulse_bar.words = str(roundi(circulation.impulse))
	_burst_label.visible = guided_open and burst_qi > 0.0
	_burst_label.text = burst_text()
	_impulse_label.text = impulse_words()
	_seat_figure()

	_status_label.text = _status_text(character)
	_status_label.visible = _status_label.text != ""
	_breakthrough_button.visible = game.is_at_realm_peak() and game.has_next_realm()
	_heal_button.visible = character.is_injured()
	_heal_button.text = "Curar tu lesión con %s hierbas" % Format.whole(game.heal_cost())
	_heal_button.disabled = game.heal_refusal(Game.PLAYER) != TaskRules.Refusal.NONE
	_bath_button.visible = game.is_open(Unlocks.Feature.BATHS)
	var bathing := game.state.bath_seconds_left > 0.0
	_bath_button.disabled = game.bath_refusal() != TaskRules.Refusal.NONE
	if bathing:
		_bath_button.text = "Baño medicinal: queda %s (qi + %s)" % [Format.duration(game.state.bath_seconds_left), Format.percent(game.state.bath_bonus)]
	else:
		_bath_button.text = "Tomar un baño medicinal: %s hierbas" % Format.whole(game.bath_cost())
	_refresh_prep()
	if _dev_label != null:
		_dev_label.text = "Tiempo × %d" % roundi(game.time_scale)


# What the breakthrough asks for, shown from the stage that opens its
# preparation until the realm is left behind.
func _refresh_prep() -> void:
	var open := game.is_open(Unlocks.Feature.BREAKTHROUGH_PREP) and not game.is_content_finished() and game.has_next_realm()
	_prep_label.visible = open
	pills_chosen = clampi(pills_chosen, 0, game.state.support_pills)
	_pill_row.visible = open and game.state.support_pills > 0
	if not open:
		return
	var text := "La ruptura pide %s piedras y %d raíces de niebla. Hay %s y %d." % [
		Format.whole(game.breakthrough_cost_stones()), game.breakthrough_cost_roots(),
		Format.whole(floorf(game.state.stones)), game.state.roots,
	]
	if game.state.bath_seconds_left > 0.0:
		text += " El baño en curso le suma %s." % Format.percent(_rules.bath_bonus)
	else:
		text += " Intentarla durante un baño medicinal le suma %s." % Format.percent(_rules.bath_bonus)
	_prep_label.text = text
	_pill_label.text = "Píldoras de apoyo para la ruptura: %d de %d (+ %s cada una)" % [pills_chosen, game.state.support_pills, Format.percent(_rules.support_pill_bonus)]
	_pill_less.disabled = pills_chosen <= 0
	_pill_more.disabled = pills_chosen >= game.state.support_pills


func _status_text(character: Character) -> String:
	var parts: PackedStringArray = []
	if character.is_injured():
		parts.append("Lesionado: %s" % Format.duration(character.injury_seconds_left))
	if character.injury_streak > 0:
		parts.append("Lesiones seguidas: %d de %d" % [character.injury_streak, _rules.injury_streak_to_drop_stage])
	return "   ·   ".join(parts)


## What the details sheet ("i") tells: the flame, the foundation, the tide of
## the day and, once guided cultivation is open, the impulse.
func details_rows() -> Array:
	var character := game.state.character
	var rows: Array = [
		{"icon": "lamp", "name": "Llama", "value": Format.decimal(character.flame), "note": "Arde en tu lámpara del Salón y multiplica tu qi"},
		{"icon": "foundation", "name": "Fundamento", "value": "%d / 100" % roundi(character.foundation()), "note": "Qué parte del qi del reino reuniste con el impulso alto. Ayuda en la ruptura"},
	]
	var multiplier := game.session.tide_multiplier()
	var tide := "Tranquila"
	match TideRules.kind_of(multiplier):
		TideRules.Kind.FAVORABLE:
			tide = "Propicia · + %s" % Format.percent(multiplier - 1.0)
		TideRules.Kind.ADVERSE:
			tide = "Aciaga · − %s" % Format.percent(1.0 - multiplier)
	rows.append({"icon": "tide", "name": "Marea del valle", "value": tide, "note": "Cambia cada día y vale para toda la familia"})
	if game.is_open(Unlocks.Feature.GUIDED_CULTIVATION):
		var circulation := game.state.circulation
		rows.append({"icon": "impulse", "name": "Impulso", "value": "%d" % roundi(circulation.impulse),
			"note": "Qi extra + %s · activo hoy %s" % [Format.percent(game.session.bonus_now()), Format.duration(circulation.active_seconds_today)]})
	return rows


func open_details() -> void:
	info.open("Tu cultivo", details_rows())
	guide_happened.emit("info:details")


## What the impulse says beside its ring: held full with the time it still
## holds, with overpower when there is, and the extra qi it gives.
func impulse_words() -> String:
	var circulation := game.state.circulation
	var extra := "qi extra + %s" % Format.percent(game.session.bonus_now())
	var head := "Impulso %d" % roundi(circulation.impulse)
	if circulation.impulse > _rules.circulation.max_impulse:
		head = "Sobrepotencia %d" % roundi(circulation.impulse)
	var held := game.session.held_seconds_left()
	if held > 0.0:
		return "%s · pleno, queda %s · %s" % [head, Format.duration(held), extra]
	return "%s · %s" % [head, extra]


## The player's figure seated in the middle, dressed again when their look
## changes. None when the pack of looks is not on this machine.
func _seat_figure() -> void:
	var look: Dictionary = game.state.character.look
	var drawn := not look_pack.is_empty() and not look.is_empty()
	_circuit_view.draw_body = not drawn
	if not drawn or look == _figure_look:
		return
	_figure_look = look.duplicate(true)
	_stage.show_figure(CharacterDresser.shared(look_pack).dress(look))


## The 3D stage the player sits on.
func stage_view() -> CultivatorStage:
	return _stage


## How the tide of qi in the valley runs today, or nothing on a calm day.
func tide_text() -> String:
	var multiplier := game.session.tide_multiplier()
	match TideRules.kind_of(multiplier):
		TideRules.Kind.FAVORABLE:
			return "Marea propicia: + %s de qi para todos hoy" % Format.percent(multiplier - 1.0)
		TideRules.Kind.ADVERSE:
			return "Marea aciaga: − %s de qi para todos hoy" % Format.percent(1.0 - multiplier)
	return ""


# False when there is no game to act on: the data tables are broken, or the
# save belongs to a newer game and must not be touched.
func _can_play() -> bool:
	return game != null and not game.is_blocked()


func _current_stage() -> StageDef:
	var realm := _table.realm(game.state.character.realm_order)
	return realm.stage(game.state.character.stage) if realm != null else null


# --- building the screen ----------------------------------------------------

## The sheet of the player's power: how it is made, line by line.
func open_power() -> void:
	PowerRows.open(info, game, _table, Game.PLAYER)
	guide_happened.emit("info:power")


func power_tag() -> PowerTag:
	return _power_label


func _build() -> void:
	theme = Style.theme()
	if not _embedded:
		add_child(Backdrop.new())

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	margin.add_theme_constant_override("margin_top", 44)
	# Embedded in the game, clear of the round way back to the valley at
	# the bottom left.
	margin.add_theme_constant_override("margin_bottom", int(NavBar.MARGIN + NavBar.MENU_DISC + 8) if _embedded else 28)
	add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)

	# The header: the name, the realm and stage, the power.
	_name_label = _label(column, Style.SIZE_TITLE, Style.CREAM)
	_name_label.add_theme_font_override("font", Style.display())
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage_label = _label(column, Style.SIZE_BODY, Style.GOLD)
	_stage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_power_label = PowerTag.new(Style.SIZE_SMALL, Style.INK)
	_power_label.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(_power_label)
	_power_label.make_tappable()
	_power_label.pressed.connect(open_power)

	# How far the stage has come: the bar and its share, the qi in small.
	var bar_row := HBoxContainer.new()
	bar_row.add_theme_constant_override("separation", 14)
	column.add_child(bar_row)
	_qi_bar = StageBar.new()
	_qi_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_qi_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_qi_bar.custom_minimum_size = Vector2(0, 22)
	bar_row.add_child(_qi_bar)
	_percent_label = Label.new()
	_percent_label.add_theme_font_size_override("font_size", Style.SIZE_HEADING)
	_percent_label.add_theme_font_override("font", Style.bold())
	_percent_label.add_theme_color_override("font_color", Style.GOLD)
	_percent_label.custom_minimum_size = Vector2(96, 0)
	_percent_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bar_row.add_child(_percent_label)
	var qi_row := HBoxContainer.new()
	column.add_child(qi_row)
	_qi_label = Label.new()
	_qi_label.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	_qi_label.add_theme_color_override("font_color", Style.INK_DIM)
	_qi_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	qi_row.add_child(_qi_label)
	_speed_button = Button.new()
	_speed_button.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speed_button.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	Style.make_plain(_speed_button)
	_speed_button.pressed.connect(open_speed_breakdown)
	qi_row.add_child(_speed_button)

	# The middle: the player seated in 3D, the circuit round them.
	_stage = CultivatorStage.new()
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage.custom_minimum_size = Vector2(0, 420)
	column.add_child(_stage)
	_circuit_view = CircuitView.new()
	_circuit_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_circuit_view.point_tapped.connect(tap_point)
	_circuit_view.centre_held.connect(hold_centre)
	_stage.add_child(_circuit_view)
	_centre = Control.new()
	_centre.name = "Centre"
	_centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_centre.set_anchors_preset(Control.PRESET_CENTER)
	_centre.offset_left = -CircuitView.CENTRE_RADIUS
	_centre.offset_right = CircuitView.CENTRE_RADIUS
	_centre.offset_top = -CircuitView.CENTRE_RADIUS
	_centre.offset_bottom = CircuitView.CENTRE_RADIUS
	_circuit_view.add_child(_centre)
	_details_button = _disc_button("i")
	_details_button.name = "Details"
	_details_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_details_button.offset_left = -56
	_details_button.offset_right = -4
	_details_button.offset_top = 4
	_details_button.offset_bottom = 56
	_details_button.pressed.connect(open_details)
	_stage.add_child(_details_button)
	# The path of cultivation: a round disc with the stairway up the mountain.
	path_button = IconDisc.new("path", "Camino del cultivo", PATH_DISC)
	path_button.name = "PathButton"
	path_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	path_button.offset_left = 4
	path_button.offset_top = 2
	path_button.offset_right = 4 + PATH_DISC
	path_button.offset_bottom = 2 + PATH_DISC
	path_button.pressed.connect(func() -> void: path_asked.emit())
	_stage.add_child(path_button)

	# The impulse, as a small ring with its words beside it.
	var impulse_row := HBoxContainer.new()
	impulse_row.add_theme_constant_override("separation", 14)
	column.add_child(impulse_row)
	_impulse_bar = ImpulseRing.new()
	impulse_row.add_child(_impulse_bar)
	var impulse_words := VBoxContainer.new()
	impulse_words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	impulse_words.alignment = BoxContainer.ALIGNMENT_CENTER
	impulse_row.add_child(impulse_words)
	_impulse_label = _label(impulse_words, Style.SIZE_SMALL, Style.INK_DIM)
	_burst_label = _label(impulse_words, Style.SIZE_SMALL, Style.GOLD)
	_status_label = _label(column, Style.SIZE_SMALL, Style.INK_DIM)

	_heal_button = Button.new()
	_heal_button.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	_heal_button.pressed.connect(heal)
	WhyNot.attach(_heal_button, func() -> String: return WhyNot.task(game, game.heal_refusal(Game.PLAYER), game.heal_cost()))
	column.add_child(_heal_button)
	_bath_button = Button.new()
	_bath_button.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	_bath_button.pressed.connect(take_bath)
	WhyNot.attach(_bath_button, func() -> String: return WhyNot.task(game, game.bath_refusal(), game.bath_cost()))
	column.add_child(_bath_button)

	_prep_label = _label(column, Style.SIZE_TINY, Style.INK_DIM)
	_pill_row = HBoxContainer.new()
	_pill_row.add_theme_constant_override("separation", 12)
	column.add_child(_pill_row)
	_pill_less = _pill_button("−", -1)
	_pill_label = Label.new()
	_pill_label.add_theme_font_size_override("font_size", Style.SIZE_TINY)
	_pill_label.add_theme_color_override("font_color", Style.INK)
	_pill_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pill_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pill_row.add_child(_pill_label)
	_pill_more = _pill_button("+", 1)
	WhyNot.attach(_pill_less, func() -> String: return "No has puesto ninguna píldora.")
	WhyNot.attach(_pill_more, func() -> String: return "No te quedan más píldoras de apoyo.")

	_breakthrough_button = Button.new()
	_breakthrough_button.text = "Intentar la ruptura de reino"
	_breakthrough_button.custom_minimum_size = Vector2(0, 84)
	_breakthrough_button.add_theme_font_size_override("font_size", Style.SIZE_LARGE)
	_breakthrough_button.add_theme_color_override("font_color", Style.GOLD)
	_breakthrough_button.pressed.connect(open_breakthrough)
	column.add_child(_breakthrough_button)

	if _dev_tools_visible:
		_build_dev_tools(column)

	info = InfoSheet.new()
	add_child(info)

	if not _embedded:
		panel = ModalPanel.new()
		add_child(panel)


func _pill_button(text: String, by: int) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(64, 0)
	button.add_theme_font_size_override("font_size", Style.SIZE_BODY)
	button.pressed.connect(change_pills.bind(by))
	_pill_row.add_child(button)
	return button


func _build_dev_tools(column: VBoxContainer) -> void:
	_dev_label = _label(column, Style.SIZE_TINY, Style.INK_FAINT)
	var row := HFlowContainer.new()
	column.add_child(row)
	for scale: int in [1, 60, 3600]:
		_dev_button(row, "×%d" % scale, dev_set_time_scale.bind(scale))
	for hours: int in [1, 8, 24]:
		_dev_button(row, "+%d h" % hours, dev_skip_time.bind(hours))
	_dev_button(row, "Traer suceso", dev_bring_event)
	_dev_button(row, "+Recursos", dev_give)
	_dev_button(row, "Forzar éxito", dev_force_roll.bind(true))
	_dev_button(row, "Forzar fallo", dev_force_roll.bind(false))
	_dev_button(row, "Borrar partida", dev_erase)


func _dev_button(row: HFlowContainer, text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size", Style.SIZE_TINY)
	Style.make_plain(button)
	button.add_theme_color_override("font_color", Style.INK_FAINT)
	button.pressed.connect(action)
	row.add_child(button)


func _label(column: VBoxContainer, font_size: int, color: Color = Style.INK) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(label)
	return label


# A small wooden disc with a word on it, like the round menu's.
func _disc_button(word: String) -> Button:
	var button := Style.word_button(word, 28, Style.CREAM, true)
	button.add_theme_font_override("font", Style.italic())
	button.custom_minimum_size = Vector2(52, 52)
	var ring := StyleBoxFlat.new()
	ring.bg_color = Color(Style.WOOD, 0.9)
	ring.border_color = Style.WOOD_EDGE
	ring.set_border_width_all(2)
	ring.set_corner_radius_all(26)
	for state: String in ["normal", "hover", "pressed"]:
		button.add_theme_stylebox_override(state, ring)
	return button
