extends GutTest
## Phase 10 on screen: the moments of the story told in panels, and the
## Shen in the valley: the stream, the debt and the duel.

const FOLDER := "user://test_chapter_screens/"
const HOUR := 3600.0
const Trait := FamilyMember.Trait
const Task := FamilyMember.Task
const Role := FamilyMember.Role
const Elder := FamilyMember.Elder
const Stream := ChapterRules.Stream

var app: App
var clock: FixedClock
var dice: FixedDice
var shell: GameShell
var valley: ValleyScreen
var state: GameState
var adult: FamilyMember
var lower: FamilyMember
var higher: FamilyMember
var great: FamilyMember


func before_each() -> void:
	_clear()
	clock = FixedClock.new()
	# The two rolls of the names suggested on the way in.
	dice = FixedDice.new([0.0, 0.0])
	app = load("res://src/ui/app.tscn").instantiate()
	app.look_pack = ""  # straight to the names: the look-maker has its own tests
	app.save_folder = FOLDER
	app.clock = clock
	app.dice = dice
	app.family_dice = SeededDice.new(21)
	app.arguments = DevArguments.new()
	add_child(app)
	app.title.main_button.pressed.emit()
	app.new_game.set_names("Mei", "Zhao")
	app.new_game.begin_button.pressed.emit()
	app.new_game.finish_lighting()
	app.story.skip()
	app.finish_chapter_card()
	app.panel.press()
	shell = app.shell
	valley = shell.valley
	state = app.game.state
	state.event_seconds_left = 100000.0 * HOUR
	adult = null
	for member in state.family:
		# Uncles hard to win over: by the ninth stage a plain one would obey
		# on his own and stand as second in every duel.
		var plain: Array[FamilyMember.Trait] = [Trait.SERENE, Trait.GENEROUS]
		var proud: Array[FamilyMember.Trait] = [Trait.PROUD, Trait.AMBITIOUS]
		member.traits = proud if member.role == Role.UNCLE else plain
		if member.role == Role.ADULT and adult == null:
			adult = member
		match member.elder:
			Elder.LOWER_UNCLE:
				lower = member
			Elder.HIGHER_UNCLE:
				higher = member
			Elder.GREAT_UNCLE:
				great = member


func after_each() -> void:
	remove_child(app)
	app.free()


func after_all() -> void:
	_clear()
	DirAccess.remove_absolute(FOLDER)


func _clear() -> void:
	if not DirAccess.dir_exists_absolute(FOLDER):
		return
	TestFolders.clear(FOLDER)


# The rolls the player's dice will give from now on.
func _plan(rolls: Array[float]) -> void:
	dice.rolls = rolls
	dice.rolls_made = 0


# Puts the player at that stage and reads everything that comes up.
func _reach(stage: int) -> void:
	state.character.stage = stage
	state.character.qi = 0.0
	shell.advance(0.001)
	while app.panel.is_open():
		app.panel.press()


# Every panel in the queue, as "title: body", closing each.
func _read_panels() -> PackedStringArray:
	var read: PackedStringArray = []
	while app.panel.is_open():
		read.append("%s: %s" % [app.panel.title_text(), app.panel.body_text()])
		app.panel.press()
	return read


# The moments waiting in the notices, oldest first.
func _moment_notices() -> Array[Notice]:
	var found: Array[Notice] = []
	for notice in state.notices:
		if notice.kind == Notice.STORY and notice.pending:
			found.append(notice)
	return found


# Opens every moment waiting, as from its notice, and reads all their pages.
func _read_moments() -> PackedStringArray:
	for notice in _moment_notices():
		shell.tell_moment(Notices.moment_of(notice))
	return _read_panels()


# The ninth stage with the stream already back, so only the heir is left.
func _reach_heir() -> void:
	_reach(9)
	state.stream = Stream.RESOLVED
	shell.advance(0.001)


func _go_to_valley() -> void:
	shell.nav.choose(GameShell.PLACE_VALLEY)
	shell.advance(0.001)


# --- the moments ---------------------------------------------------------------------

func test_a_moment_waits_in_the_notices_and_opens_nothing_by_itself() -> void:
	state.character.stage = 3
	shell.advance(0.001)
	assert_false(app.panel.is_open(), "coming to it opens no page")
	var waiting := _moment_notices()
	assert_eq(waiting.size(), 1)
	assert_eq(Notices.moment_of(waiting[0]), "uncles_challenge")
	assert_eq(NoticeWords.line(waiting[0], state), "La voz de los mayores")
	assert_eq(NoticeWords.go_words(waiting[0], state), "Leer")
	shell.advance(1.0)
	assert_eq(_moment_notices().size(), 1, "noted once")


func test_the_third_stage_tells_how_the_elders_question_the_player() -> void:
	state.character.stage = 3
	shell.advance(0.001)
	var read := _read_moments()
	assert_eq(read.size(), 3, "the three pages of the moment")
	for page in read:
		assert_string_contains(page, "La voz de los mayores: ")
		assert_false(page.contains("{"), page)
	assert_string_contains(read[0], "tu %s %s te corta" % [Words.role(higher).to_lower(), higher.character.name])
	assert_string_contains(read[1], "Tu %s %s no dice nada" % [Words.role(lower).to_lower(), lower.character.name])
	assert_string_contains(read[1], "la encendió Mei")
	assert_string_contains(read[1], "%s golpea el suelo" % ("Tu %s %s" % [Words.role(great).to_lower(), great.character.name]))
	assert_eq(app.game.unread_moments(), [] as Array[String])
	shell.advance(1.0)
	assert_false(app.panel.is_open(), "told once")
	assert_eq(_moment_notices().size(), 0, "read, it waits no more")


func test_a_moment_counts_as_read_only_when_its_last_page_is_closed() -> void:
	state.character.stage = 3
	shell.advance(0.001)
	shell.tell_moment("uncles_challenge")
	app.panel.press()
	app.panel.press()
	assert_true(app.panel.is_open(), "the last page is still up")
	assert_eq(app.game.unread_moments(), ["uncles_challenge"] as Array[String])
	shell.advance(0.5)
	shell.tell_moment("uncles_challenge")
	assert_eq(_read_panels().size(), 1, "and it is not queued a second time meanwhile")
	assert_eq(app.game.unread_moments(), [] as Array[String])


func test_stages_climbed_at_once_tell_every_moment_in_order() -> void:
	state.character.stage = 7
	shell.advance(0.001)
	var titles: PackedStringArray = []
	for panel in _read_moments():
		var title := panel.get_slice(": ", 0)
		if not titles.has(title):
			titles.append(title)
	assert_eq(titles, PackedStringArray(["La voz de los mayores", "El arroyo", "La lámpara antigua"]))


func test_the_heir_speaks_differently_to_who_already_paid() -> void:
	state.stones = 60.0
	app.game.pay_debt()
	state.character.stage = 9
	shell.advance(0.001)
	var all := "\n".join(_read_moments())
	assert_string_contains(all, "Los Zhao pagan.")
	assert_false(all.contains("Se acabó el plazo"))


func test_the_heir_demands_from_who_still_owes() -> void:
	state.character.stage = 9
	shell.advance(0.001)
	var all := "\n".join(_read_moments())
	assert_string_contains(all, "Se acabó el plazo, Mei.")
	assert_false(all.contains("Los Zhao pagan."))


# --- the debt in the valley -----------------------------------------------------------

func test_the_valley_says_what_is_owed_from_the_start() -> void:
	_reach(2)
	_go_to_valley()
	assert_eq(valley.shen_text(), "Les debes 60 piedras.")
	assert_eq(valley.debt_buttons()[0].words(), "Abonar · 10 piedras")
	assert_eq(valley.debt_buttons()[1].words(), "Saldar la deuda · Las 60 piedras que faltan")
	assert_false(valley.debt_buttons()[0].visible and valley.debt_buttons()[0].disabled == false, "five stones do not pay ten")
	assert_true(valley.debt_buttons()[1].disabled)
	assert_false(valley.duel_button().visible)
	for button in valley.stream_buttons():
		assert_false(button.visible)


func test_the_debt_goes_down_part_by_part() -> void:
	_reach(2)
	state.stones = 25.0
	_go_to_valley()
	valley.debt_buttons()[0].pressed.emit()
	assert_eq(valley.shen_text(), "Les debes 50 piedras.")
	assert_string_contains(_storehouse(), "Deuda con los Shen: 50 piedras")
	assert_string_contains(_storehouse(), "Piedras espirituales: 15")
	assert_false(app.panel.is_open())
	valley.debt_buttons()[0].pressed.emit()
	assert_eq(state.debt, 40.0)
	assert_true(valley.debt_buttons()[0].disabled, "five stones are left")


func test_the_last_part_is_paid_with_the_button_that_pays_it_all() -> void:
	_reach(2)
	state.debt = 8.0
	state.stones = 20.0
	_go_to_valley()
	assert_false(valley.debt_buttons()[0].visible, "less than a part is left")
	assert_eq(valley.debt_buttons()[1].words(), "Saldar la deuda · Las 8 piedras que faltan")
	valley.debt_buttons()[1].pressed.emit()
	assert_eq(app.panel.title_text(), "Deuda saldada")
	app.panel.press()
	assert_eq(valley.shen_text(), "", "nothing left to say until the heir comes")
	assert_eq(state.stones, 12.0)


# --- the stream in the valley -----------------------------------------------------------

func test_the_diverted_stream_offers_its_three_answers() -> void:
	_reach(5)
	_go_to_valley()
	assert_string_contains(valley.shen_text(), "Los Shen tienen desviado el arroyo: los campos dan la mitad")
	assert_string_contains(valley.gives_text(BuildingRules.Building.FIELDS), "Sin el arroyo dan la mitad.")
	var buttons := valley.stream_buttons()
	for button in buttons:
		assert_true(button.visible)
	assert_eq(buttons[0].words(), "Pagar el dique · 15 piedras para que lo abran")
	assert_true(buttons[0].disabled, "five stones")
	assert_eq(buttons[1].words(), "Plantarte ante el dique · Sale bien el 50 %")
	assert_eq(buttons[2].words(), "Abrir otro cauce · Sin gasto ni riesgo. Tarda 24 h de juego")
	assert_eq([buttons[0].picture, buttons[1].picture, buttons[2].picture], ["pay", "face_shen", "dig"], "each with its picture")


func test_paying_for_the_stream_tells_it_and_clears_the_matter() -> void:
	_reach(5)
	state.stones = 20.0
	_go_to_valley()
	valley.stream_buttons()[0].pressed.emit()
	assert_eq(app.panel.title_text(), "El arroyo vuelve")
	app.panel.press()
	assert_eq(state.stones, 5.0)
	for button in valley.stream_buttons():
		assert_false(button.visible)
	assert_false(valley.shen_text().contains("arroyo"))
	assert_false(valley.gives_text(BuildingRules.Building.FIELDS).contains("mitad"))


func test_standing_before_the_dam_asks_first_with_the_chance_part_by_part() -> void:
	_reach(5)
	adult.task = Task.GUARD
	_go_to_valley()
	assert_eq(valley.stream_buttons()[1].words(), "Plantarte ante el dique · Sale bien el 63 %")
	_plan([])
	valley.stream_buttons()[1].pressed.emit()
	assert_eq(app.panel.title_text(), "Plantarte ante el dique")
	var body := app.panel.body_text()
	assert_string_contains(body, "Probabilidad de que cedan: 63 %")
	assert_string_contains(body, "Tu poder: 24 ✊")
	assert_string_contains(body, "Parientes de guardia que te acompañan (1): + 10 %")
	assert_string_contains(body, "Los hombres de los Shen: 24 ✊")
	assert_true(app.panel.draws_fist(), "the painted fist stands for the word 'marcas'")
	app.panel.press(false)
	assert_eq(app.game.stream(), Stream.DIVERTED)
	assert_eq(dice.rolls_made, 0)


func test_winning_and_losing_at_the_dam_are_told() -> void:
	_reach(5)
	_go_to_valley()
	_plan([0.99, 0.0])
	valley.stream_buttons()[1].pressed.emit()
	app.panel.press()
	assert_eq(app.panel.title_text(), "El dique sigue ahí")
	app.panel.press()
	assert_true(state.character.is_injured())
	assert_true(valley.stream_buttons()[1].visible, "it can be tried again")
	assert_eq(valley.stream_buttons()[1].words(), "Plantarte ante el dique · Sale bien el 14 %")
	state.character.injury_seconds_left = 0.0
	shell.advance(0.001)
	valley.stream_buttons()[1].pressed.emit()
	app.panel.press()
	assert_eq(app.panel.title_text(), "El arroyo vuelve")
	assert_string_contains(app.panel.body_text(), "tu trato sube")
	app.panel.press()
	assert_eq(app.game.stream(), Stream.RESOLVED)


func test_digging_says_how_long_is_left() -> void:
	_reach(5)
	_go_to_valley()
	valley.stream_buttons()[2].pressed.emit()
	assert_eq(app.panel.title_text(), "Otro cauce")
	app.panel.press()
	assert_string_contains(valley.shen_text(), "Se abre otro cauce desde el manantial alto: faltan 1 d.")
	for button in valley.stream_buttons():
		assert_false(button.visible)
	shell.advance(HOUR)
	while app.panel.is_open():
		app.panel.press()
	shell.advance(0.001)
	assert_string_contains(valley.shen_text(), "faltan 23 h")


# --- the duel in the valley ---------------------------------------------------------------

func test_the_heir_can_be_challenged_once_he_has_come() -> void:
	_reach(8)
	_go_to_valley()
	assert_false(valley.duel_button().visible)
	_reach(9)
	shell.advance(0.001)
	assert_true(valley.duel_button().visible)
	assert_eq(valley.duel_button().words(), "Retar a Shen Tao · Por la deuda")
	assert_string_contains(valley.shen_text(), "Les debes 60 piedras. Shen Tao exige el pago o la vena.")
	assert_string_contains(valley.shen_text(), "desviado el arroyo", "the stream is still its own matter")


func test_the_duel_asks_first_with_what_tilts_it() -> void:
	_reach_heir()
	# With the stream back the player's authority is enough for a proud
	# uncle too; this one was once kept waiting and still holds it against them.
	lower.wait_demand = 6.0
	state.bath_seconds_left = HOUR
	_go_to_valley()
	_plan([])
	valley.duel_button().pressed.emit()
	assert_eq(app.panel.title_text(), "Duelo con Shen Tao")
	var body := app.panel.body_text()
	assert_string_contains(body, "Probabilidad de ganar: 56 %")
	assert_string_contains(body, "Tu poder: 60 ✊")
	assert_string_contains(body, "Baño medicinal en curso: + 10 %")
	assert_false(body.contains("te obedece y te acompaña"), "no uncle obeys yet")
	assert_string_contains(body, "Shen Tao: 63 ✊")
	assert_string_contains(body, "la deuda subirá 20 piedras")
	app.panel.press(false)
	assert_eq(state.debt, 60.0)
	assert_eq(dice.rolls_made, 0)


func test_an_uncle_who_obeys_shows_in_the_duel() -> void:
	_reach_heir()
	lower.traits = [Trait.LOYAL, Trait.SERENE]
	lower.talks = 9
	lower.demonstrated = true
	_go_to_valley()
	valley.duel_button().pressed.emit()
	assert_string_contains(app.panel.body_text(), "Alguien de tus mayores te obedece y te acompaña: + 10 %")


func test_an_injury_shows_in_the_duel() -> void:
	_reach_heir()
	state.character.injury_seconds_left = HOUR
	_go_to_valley()
	valley.duel_button().pressed.emit()
	assert_string_contains(app.panel.body_text(), "Tu poder: 42 ✊ (con la lesión ya descontada)")
	assert_string_contains(app.panel.body_text(), "Probabilidad de ganar: 8 %")


func test_losing_and_winning_the_duel_for_the_debt_are_told() -> void:
	_reach_heir()
	_go_to_valley()
	_plan([0.99, 0.0])
	valley.duel_button().pressed.emit()
	app.panel.press()
	assert_eq(app.panel.title_text(), "Duelo perdido")
	assert_string_contains(app.panel.body_text(), "La deuda sube 20 piedras.")
	app.panel.press()
	assert_string_contains(valley.shen_text(), "Les debes 80 piedras.")
	state.character.injury_seconds_left = 0.0
	shell.advance(0.001)
	valley.duel_button().pressed.emit()
	app.panel.press()
	assert_eq(app.panel.title_text(), "Duelo ganado")
	assert_string_contains(app.panel.body_text(), "los Zhao ya no deben nada")
	app.panel.press()
	assert_eq(valley.shen_text(), "")
	assert_false(valley.duel_button().visible)
	assert_string_contains(_storehouse(), "Deuda con los Shen: 0 piedras")


func test_who_paid_is_offered_the_duel_of_revenge() -> void:
	state.stones = 60.0
	app.game.pay_debt()
	_reach_heir()
	_go_to_valley()
	assert_eq(valley.shen_text(), "La deuda está saldada: les pagaste 60 piedras. Puedes retar a Shen Tao para recuperarlas.")
	assert_eq(valley.duel_button().words(), "Retar a Shen Tao · Para recuperar lo pagado")
	_plan([0.0])
	valley.duel_button().pressed.emit()
	assert_string_contains(app.panel.body_text(), "Si ganas, recuperas las 60 piedras que pagaste.")
	assert_false(app.panel.body_text().contains("la deuda subirá"))
	app.panel.press()
	assert_eq(app.panel.title_text(), "Duelo ganado")
	assert_string_contains(app.panel.body_text(), "deja en tu puerta 60 piedras")
	app.panel.press()
	shell.advance(0.001)
	assert_eq(shell.resource_amount("stones"), "60")
	assert_false(valley.duel_button().visible)
	assert_eq(valley.shen_text(), "")


# --- the end of the chapter ---------------------------------------------------------------

func test_breaking_through_with_the_shen_pending_says_the_chapter_is_still_open() -> void:
	_reach(9)
	state.character.qi = 2600.0
	state.stones = 20.0
	state.roots = 3
	shell.advance(0.001)
	_plan([0.0])
	shell.cultivation.open_breakthrough()
	app.panel.press()
	app.panel.press()
	shell.advance(0.001)
	var all := "\n".join(_read_panels())
	assert_string_contains(all, "El asunto de los Shen sigue pendiente")
	assert_false(all.contains("Fin del capítulo 1"))


func test_the_chapter_ends_when_both_things_are_done() -> void:
	_reach(9)
	state.character.qi = 2600.0
	state.stones = 80.0
	state.roots = 3
	app.game.pay_debt()
	shell.advance(0.001)
	_plan([0.0])
	shell.cultivation.open_breakthrough()
	app.panel.press()
	app.panel.press()
	shell.advance(0.001)
	var read := _read_panels()
	read.append_array(_read_moments())
	var all := "\n".join(read)
	assert_false(all.contains("sigue pendiente"))
	assert_string_contains(all, "Fin del capítulo 1: El valle: ")
	assert_string_contains(all, "gente que nunca ha oído hablar de los Zhao")
	assert_string_contains(all, "Esta vez tu %s %s también lo ve." % [Words.role(great).to_lower(), great.character.name])
	shell.advance(1.0)
	assert_false(app.panel.is_open(), "told once")


# What the storehouse says now: it is read as the player would see it on
# opening its place.
func _storehouse() -> String:
	shell.storage.refresh()
	return shell.storage.store_text()


func test_past_the_realm_of_the_heir_the_valley_says_only_paying_is_left() -> void:
	_reach_heir()
	state.character.realm_order = 2
	state.character.stage = 1
	_go_to_valley()
	valley.refresh()
	assert_false(valley.duel_button().visible)
	assert_string_contains(valley.shen_text(), "Les debes 60 piedras.")
	assert_string_contains(valley.shen_text(), "no se medirá contigo. Solo queda pagar.")
