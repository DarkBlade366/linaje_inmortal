extends GutTest
## Step 8: the screen, driven the way a player would, without a window.

const HOUR := 3600.0
const FOLDER := "user://test_screen/"

var clock: FixedClock
var dice: FixedDice
var screen: CultivationScreen


func before_each() -> void:
	_clear()
	clock = FixedClock.new()
	dice = FixedDice.new()
	screen = _open_screen()


func after_all() -> void:
	_clear()
	DirAccess.remove_absolute(FOLDER)


# --- first launch -----------------------------------------------------------

func test_a_new_game_welcomes_with_the_first_stage() -> void:
	assert_true(screen.panel.is_open())
	assert_eq(screen.panel.title_text(), "Etapa 1: Piel")
	assert_string_contains(screen.panel.body_text(), "La piel deja de romperse")


func test_the_header_shows_who_and_where() -> void:
	screen.panel.press()
	assert_eq(_text("_name_label"), "Li Wei")
	assert_eq(_text("_stage_label"), "Temple del Cuerpo  ·  Etapa 1  ·  Piel")
	assert_eq(_text("_qi_label"), "0 / 100 qi")
	assert_eq(_text("_speed_button"), "100 de qi por hora  ›")
	assert_eq(_text("_power_label"), "Poder  ·  10", "the fist of Power stands for the word 'marcas'")
	assert_eq((_node("_power_label") as PowerTag).picture.texture, GameIcons.texture("power"))
	assert_eq(_text("_percent_label"), "0 %")


func test_a_panel_covers_the_whole_screen() -> void:
	assert_gt(screen.size.x, 0.0)
	assert_eq(screen.panel.size, screen.size)
	assert_eq(screen.panel.position, Vector2.ZERO)


func test_the_breakthrough_button_is_hidden_until_the_peak() -> void:
	assert_false(_node("_breakthrough_button").visible)


# --- time passing -----------------------------------------------------------

func test_qi_grows_on_screen_as_time_passes() -> void:
	screen.panel.press()
	screen._process(HOUR / 2.0)
	assert_eq(_text("_qi_label"), "50 / 100 qi")
	assert_eq(_node("_qi_bar").value, 0.5)
	assert_eq(_text("_percent_label"), "50 %")


func test_rising_a_stage_announces_it() -> void:
	screen.panel.press()
	screen._process(HOUR)
	assert_eq(screen.panel.title_text(), "Etapa 2: Carne")
	assert_string_contains(screen.panel.body_text(), "Se abre: El Salón de las Lámparas y el valle, con sus sucesos.")
	assert_eq(_text("_stage_label"), "Temple del Cuerpo  ·  Etapa 2  ·  Carne")


func test_big_numbers_are_shown_with_dots() -> void:
	screen.panel.press()
	screen.game.state.character.stage = 9
	screen.game.state.character.qi = 1234.7
	screen._process(0.001)
	assert_eq(_text("_qi_label"), "1.234 / 2.600 qi")


# --- guided cultivation -----------------------------------------------------

func test_the_first_tap_starts_the_pulse() -> void:
	screen.panel.press()
	assert_false(screen.runner.is_running())
	screen.tap_point(0)
	assert_true(screen.runner.is_running())
	assert_eq(screen.game.state.circulation.impulse, 0.0, "the tap that starts it is not judged")


func test_touching_in_time_builds_impulse_and_speed() -> void:
	screen.panel.press()
	screen.tap_point(0)
	for point in range(6):
		screen._process(1.2)
		screen.tap_point(point)
	assert_almost_eq(screen.game.state.circulation.impulse, 22.0, 0.0001, "six perfect touches (24), minus 0.4 faded before each of the last five")
	screen._process(0.001)
	assert_string_contains(_text("_impulse_label"), "Impulso 22")
	assert_eq(screen.game.state.circulation.good_laps_today, 1)


func test_the_circuit_view_follows_the_runner() -> void:
	screen.panel.press()
	screen.tap_point(0)
	screen._process(0.6)
	var view := _node("_circuit_view") as CircuitView
	assert_eq(view.points, 6)
	assert_true(view.running)
	assert_eq(view.next_point, 0)
	assert_almost_eq(view.progress, 0.5, 0.0001)


func test_while_guided_cultivation_is_closed_the_screen_says_when_it_opens() -> void:
	screen.panel.press()
	screen._rules.unlock_progress[Unlocks.Feature.GUIDED_CULTIVATION] = 4
	screen._process(0.001)
	assert_eq(screen._circuit_view.hint, "El cultivo guiado se abre en la etapa 4")
	assert_false(screen._impulse_bar.visible)
	assert_false(screen._impulse_label.visible)
	screen.tap_point(0)
	assert_false(screen.runner.is_running())
	screen.game.state.character.stage = 4
	screen._process(0.001)
	assert_true(screen._impulse_bar.visible)
	assert_string_contains(screen._circuit_view.hint, "Toca un punto")


func test_a_touch_shows_the_qi_gathered_since_the_one_before() -> void:
	screen.panel.press()
	screen.tap_point(0)
	screen._process(1.2)
	screen.tap_point(0)
	assert_eq(screen._circuit_view.flash_text(), "Perfecto\n+0,03 qi", "1.2 s at 100 qi per hour")
	assert_eq(screen.qi_since_touch, 0.0)


func test_more_impulse_brings_more_qi_per_touch() -> void:
	screen.panel.press()
	screen.game.state.circulation.impulse = 90.0
	screen.tap_point(0)
	screen._process(1.2)
	screen.tap_point(0)
	assert_eq(screen._circuit_view.flash_text(), "Perfecto\n+0,06 qi", "almost double, and the bar does not overflow yet")


func test_the_impulse_tells_how_long_its_full_bar_still_holds() -> void:
	screen.panel.press()
	screen.game.state.circulation.day = screen.clock.today()
	screen.game.state.circulation.impulse = 96.0
	screen.game.session.touch(0.0)
	screen._process(10.0 * 60.0)
	assert_eq(screen.game.state.circulation.impulse, 100.0)
	assert_eq(screen.impulse_words(), "Impulso 100 · pleno, queda %s · qi extra + 100 %%" % Format.duration(50.0 * 60.0))
	assert_eq(_node("_impulse_bar").over, 0.0)


func test_overpower_shows_on_the_ring_and_in_words() -> void:
	screen.panel.press()
	screen.game.state.circulation.day = screen.clock.today()
	screen.game.state.circulation.impulse = 96.0
	for i in 7:
		screen.game.session.touch(0.0)
	screen._process(0.001)
	assert_string_contains(screen.impulse_words(), "Sobrepotencia 124")
	assert_almost_eq(_node("_impulse_bar").over, 24.0 / 50.0, 0.01)
	assert_eq(_node("_impulse_bar").value, 1.0)


func test_an_untouched_point_shows_no_qi() -> void:
	screen.panel.press()
	screen.tap_point(0)
	screen._process(1.51)
	assert_eq(screen._circuit_view.flash_text(), "")


func test_the_burst_counts_the_qi_and_the_part_guided_cultivation_added() -> void:
	screen.panel.press()
	assert_false(_node("_burst_label").visible, "nothing played yet")
	screen.game.state.circulation.impulse = 100.0
	screen.tap_point(0)
	for _i in range(30):
		screen._process(1.0)
	assert_false(screen.runner.is_running(), "two untouched points stopped the pulse")
	assert_gt(screen.game.state.circulation.impulse, 80.0, "time fades it, not stopping")
	assert_almost_eq(screen.burst_qi, 30.0 * 100.0 / HOUR * 1.95, 0.02)
	assert_gt(screen.burst_extra, screen.burst_qi * 0.45)
	assert_lt(screen.burst_extra, screen.burst_qi * 0.5)
	assert_true(_node("_burst_label").visible)
	assert_string_contains(_text("_burst_label"), "Este rato: + 1,6")


func test_the_burst_starts_again_with_the_pulse() -> void:
	screen.panel.press()
	screen.game.state.circulation.impulse = 100.0
	screen.tap_point(0)
	screen._process(10.0)
	assert_gt(screen.burst_qi, 0.0)
	screen.tap_point(0)
	assert_eq(screen.burst_qi, 0.0)
	assert_eq(screen.burst_extra, 0.0)


func test_the_speed_glows_gold_as_the_impulse_rises() -> void:
	screen.panel.press()
	assert_eq(_node("_speed_button").get_theme_color("font_color"), Style.INK_DIM)
	screen.game.state.circulation.impulse = 100.0
	screen._process(0.01)
	assert_eq(_text("_speed_button"), "200 de qi por hora  ›")
	assert_true(_node("_speed_button").get_theme_color("font_color").is_equal_approx(Style.INK_DIM.lerp(Style.GOLD, screen.game.session.bonus_now())))
	assert_gt(screen.game.session.bonus_now(), 0.99)


func test_holding_the_centre_fills_the_impulse_calmly() -> void:
	screen.panel.press()
	screen.hold_centre(10.0)
	assert_almost_eq(screen.game.state.circulation.impulse, 20.0, 0.0001)


func test_taps_are_ignored_while_a_panel_is_open() -> void:
	screen.tap_point(0)
	screen.hold_centre(10.0)
	assert_false(screen.runner.is_running())
	assert_eq(screen.game.state.circulation.impulse, 0.0)


func test_the_pulse_waits_while_a_panel_is_open() -> void:
	screen.panel.press()
	screen.game.state.circulation.impulse = 50.0
	screen.tap_point(0)
	screen.panel.notice("Aviso", "Algo que leer")
	screen._process(5.0)
	assert_true(screen.runner.is_running())
	assert_eq(screen.runner.next_point(), 0, "no point was left behind")
	assert_almost_eq(screen.game.state.circulation.impulse, 50.0 - 5.0 / 3.0, 0.0001, "it only faded: no misses")
	screen.panel.press()
	screen._process(1.2)
	screen.tap_point(0)
	assert_eq(screen.runner.next_point(), 1, "the pulse went on from where it was")


# --- breakthrough -----------------------------------------------------------

func test_at_the_peak_the_button_appears_and_explains_the_chance() -> void:
	_go_to_peak()
	assert_true(_node("_breakthrough_button").visible)
	assert_eq(_text("_speed_button"), "El qi ya no puede crecer: falta la ruptura  ›")
	screen.open_breakthrough()
	assert_eq(screen.panel.title_text(), "Ruptura de reino")
	assert_string_contains(screen.panel.body_text(), "Probabilidad de éxito: 51 %")
	assert_string_contains(screen.panel.body_text(), "quedarás lesionado 6 h")


func test_declining_the_breakthrough_changes_nothing() -> void:
	_go_to_peak()
	screen.open_breakthrough()
	screen.panel.press(false)
	assert_false(screen.panel.is_open())
	assert_eq(screen.game.state.character.realm_order, 1)
	assert_eq(dice.rolls_made, 0)


func test_a_successful_breakthrough_enters_qi_condensation_and_cultivates_on() -> void:
	# Before December 2026 this ended the content; now the realm has its stages.
	_go_to_peak()
	dice.rolls = [0.0]
	screen.open_breakthrough()
	screen.panel.press()
	assert_eq(screen.panel.title_text(), "Ruptura lograda")
	screen.panel.press()
	screen._process(0.1)
	# With the Shen still pending, the chapter goes on: the player is told so.
	assert_eq(screen.panel.title_text(), "Condensación de Qi")
	assert_string_contains(screen.panel.body_text(), "El asunto de los Shen sigue pendiente")
	assert_false(screen.panel.body_text().contains("no está disponible"), "no notice of content that ends")
	screen.panel.press()
	screen._process(0.1)
	assert_false(screen.panel.is_open(), "told once")
	assert_eq(_text("_stage_label"), "Condensación de Qi  ·  Etapa 1  ·  Primer hilo")
	assert_eq(_text("_qi_label"), "0 / %s qi" % Format.whole(screen.game.stage_cost()))
	assert_false(_node("_breakthrough_button").visible)
	assert_gt((_node("_circuit_view") as CircuitView).points, 0, "guided cultivation goes on")


func test_a_stage_of_a_later_realm_says_its_opening_is_only_planned() -> void:
	screen.panel.press()
	var character := screen.game.state.character
	character.realm_order = 2
	character.stage = 2
	screen.announce_stage()
	assert_eq(screen.panel.title_text(), "Etapa 2: Corriente")
	assert_string_contains(screen.panel.body_text(), "Más adelante abrirá: Técnicas de cultivo")
	assert_string_contains(screen.panel.body_text(), "Todavía no está en el juego.")
	assert_false(screen.panel.body_text().contains("Se abre:"))


func test_a_stage_of_the_first_realm_says_what_it_opens() -> void:
	screen.panel.press()
	screen.game.state.character.stage = 3
	screen.announce_stage()
	assert_string_contains(screen.panel.body_text(), "Se abre: Asignar tareas a los miembros.")


func test_the_peak_of_the_last_realm_offers_no_breakthrough() -> void:
	screen.panel.press()
	var character := screen.game.state.character
	character.realm_order = 5
	character.stage = 9
	character.qi = screen.game.stage_cost()
	screen._process(0.001)
	assert_true(screen.game.is_at_realm_peak())
	assert_false(_node("_breakthrough_button").visible, "nothing to break into")
	assert_false(_node("_prep_label").visible, "no materials to prepare")
	assert_eq(_text("_speed_button"), "El qi ya no puede crecer: has llegado al final del plano  ›")
	assert_eq(_text("_stage_label"), "Alma Naciente  ·  Etapa 9  ·  Umbral")


func test_a_failed_breakthrough_shows_the_injury() -> void:
	_go_to_peak()
	dice.rolls = [0.99]
	screen.open_breakthrough()
	screen.panel.press()
	assert_eq(screen.panel.title_text(), "Ruptura fallida")
	screen.panel.press()
	screen._process(0.001)
	assert_string_contains(_text("_status_label"), "Lesionado: 6 h")
	assert_string_contains(_text("_status_label"), "Lesiones seguidas: 1 de 3")
	screen.open_speed_breakdown()
	assert_string_contains(screen.info.text(), "Lesión · × 0,50 · Hasta que te cures")
	assert_string_contains(screen.info.text(), "Total: 50 qi/h")


func test_the_breakthrough_cannot_be_confirmed_while_injured() -> void:
	_go_to_peak()
	dice.rolls = [0.99]
	screen.open_breakthrough()
	screen.panel.press()
	screen.panel.press()
	screen.open_breakthrough()
	assert_string_contains(screen.panel.body_text(), "No puedes intentarlo mientras estés lesionado.")
	screen.panel.press()
	assert_true(screen.panel.is_open(), "the main button is disabled")
	assert_eq(dice.rolls_made, 1)


func test_the_third_failure_in_a_row_says_a_stage_was_lost() -> void:
	_go_to_peak()
	dice.rolls = [0.99, 0.99, 0.99]
	for attempt in range(3):
		screen.open_breakthrough()
		screen.panel.press()
		if attempt < 2:
			screen.panel.press()
			screen._process(6.0 * HOUR)
	assert_string_contains(screen.panel.body_text(), "has bajado una etapa")
	screen.panel.press()
	screen._process(0.001)
	assert_eq(_text("_stage_label"), "Temple del Cuerpo  ·  Etapa 8  ·  Meridianos")


# --- the speed breakdown ----------------------------------------------------

func test_the_speed_breakdown_adds_up() -> void:
	screen.panel.press()
	screen.game.state.circulation.impulse = 100.0
	screen.open_speed_breakdown()
	assert_true(screen.info.visible)
	assert_true(screen.is_covered(), "the pulse waits under the sheet")
	var body := screen.info.text()
	assert_string_contains(body, "Velocidad de cultivo")
	assert_string_contains(body, "Base · 100 qi/h")
	assert_string_contains(body, "Talento · raíz Común · × 1,00")
	assert_string_contains(body, "Cultivo guiado · + 100 %")
	assert_string_contains(body, "Total: 200 qi/h")
	assert_false(body.contains("Sala de meditación"), "nothing built")
	assert_false(body.contains("Baño"), "no bath")


func test_the_speed_breakdown_shows_the_hall_and_the_bath() -> void:
	screen.panel.press()
	screen.game.state.meditation_level = 2
	screen.game.state.bath_seconds_left = 3600.0
	screen.game.state.bath_bonus = 0.5
	screen.open_speed_breakdown()
	var body := screen.info.text()
	assert_string_contains(body, "Sala de meditación · × 1,20")
	assert_string_contains(body, "Baño medicinal · × 1,50")
	assert_string_contains(body, "Total: 180 qi/h", "100 × 1.2 × 1.5: the lines multiply up to the total")


func test_the_speed_breakdown_shows_the_streak_of_the_stage() -> void:
	screen.panel.press()
	screen.open_speed_breakdown()
	assert_false(screen.info.text().contains("Racha"), "pace 1: nothing to show")
	screen.info.close()
	screen.game.state.character.pace = 1.3
	screen.open_speed_breakdown()
	var body := screen.info.text()
	assert_string_contains(body, "Racha de esta etapa · × 1,30 · Una iluminación acelera esta etapa")
	assert_string_contains(body, "Total: 130 qi/h")
	screen.game.state.character.pace = 0.85
	screen.open_speed_breakdown()
	assert_string_contains(screen.info.text(), "Racha de esta etapa · × 0,85 · Un cuello de botella frena esta etapa")
	screen.game.state.character.pace = 1.05
	screen.open_speed_breakdown()
	assert_string_contains(screen.info.text(), "Racha de esta etapa · × 1,05 · El ritmo de esta etapa")
	assert_eq(screen.info.text().count("Racha"), 1, "opening again shows the rows once")


func test_rising_a_stage_tells_the_streak_it_brings() -> void:
	screen.panel.press()
	var character := screen.game.state.character
	character.stage = 5
	character.qi = screen.game.stage_cost() - 1.0
	screen.game.pace_dice = FixedDice.new([0.999999, 0.999999])
	screen._process(60.0)
	assert_eq(character.stage, 6)
	assert_string_contains(screen.panel.body_text(), "Tienes una iluminación: esta etapa irás más rápido (× 1,29).")
	screen.panel.press()
	character.qi = screen.game.stage_cost() - 1.0
	screen.game.pace_dice = FixedDice.new([0.0, 0.0])
	screen._process(60.0)
	assert_eq(character.stage, 7)
	assert_string_contains(screen.panel.body_text(), "Pasas por un cuello de botella: esta etapa irás más lento (× 0,75).")


func test_a_plain_streak_says_nothing_when_rising() -> void:
	screen.panel.press()
	screen.game.pace_dice = FixedDice.new([0.5, 0.5])
	screen._process(HOUR + 1.0)
	assert_eq(screen.game.state.character.stage, 2)
	assert_false(screen.panel.body_text().contains("Racha"))
	assert_false(screen.panel.body_text().contains("cuello"))
	assert_false(screen.panel.body_text().contains("iluminación"))


func test_the_tide_of_the_day_is_shown_and_counted() -> void:
	screen.panel.press()
	screen._process(0.001)
	assert_eq(screen.tide_text(), "", "a calm day says nothing")
	assert_false(_text("_status_label").contains("Marea"))
	screen.open_details()
	assert_string_contains(screen.info.text(), "Marea del valle · Tranquila")
	screen.game.state.tide_multiplier = 1.2
	screen._process(0.001)
	assert_false(_text("_status_label").contains("Marea"), "the tide went to the details sheet")
	screen.open_details()
	assert_string_contains(screen.info.text(), "Marea del valle · Propicia · + 20 %")
	screen.open_speed_breakdown()
	assert_string_contains(screen.info.text(), "Marea del valle · × 1,20")
	assert_string_contains(screen.info.text(), "Total: 120 qi/h")
	screen.info.close()
	screen.game.state.tide_multiplier = 0.9
	screen._process(0.001)
	screen.open_details()
	assert_string_contains(screen.info.text(), "Marea del valle · Aciaga · − 10 %")


# --- coming back ------------------------------------------------------------

func test_coming_back_after_hours_tells_what_happened() -> void:
	screen.panel.press()
	screen.game.save_now()
	_close_screen()
	clock.pass_seconds(20.0 * HOUR)
	screen = _open_screen()
	assert_eq(screen.panel.title_text(), "Mientras no estabas")
	var body := screen.panel.body_text()
	assert_string_contains(body, "Estuviste fuera 20 h.")
	assert_string_contains(body, "Solo cuentan 8 h")
	assert_string_contains(body, "Qi reunido: 800")
	assert_string_contains(body, "Etapas subidas: 3")


func test_coming_back_says_when_the_roots_were_a_whole_nest() -> void:
	screen.panel.press()
	var summary := ReturnSummary.new()
	summary.seconds_away = 2.0 * HOUR
	summary.seconds_counted = 2.0 * HOUR
	summary.worth_showing = true
	summary.family = FamilyAdvance.new()
	summary.family.roots = 1
	screen._announce_absence(summary)
	assert_true(screen.panel.body_text().ends_with("Raíces de niebla: 1"), "a single root says nothing more")
	screen.panel.press()
	summary.family.roots = 3
	summary.family.nests = 1
	screen._announce_absence(summary)
	assert_string_contains(screen.panel.body_text(), "Raíces de niebla: 3 (un nido entero)")
	screen.panel.press()
	summary.family.roots = 6
	summary.family.nests = 2
	screen._announce_absence(summary)
	assert_string_contains(screen.panel.body_text(), "Raíces de niebla: 6 (2 nidos)")


func test_coming_back_right_away_shows_no_panel() -> void:
	screen.panel.press()
	screen.game.save_now()
	_close_screen()
	clock.pass_seconds(20.0)
	screen = _open_screen()
	assert_false(screen.panel.is_open())


func test_coming_back_from_the_background_tells_what_happened() -> void:
	screen.panel.press()
	screen.tap_point(0)
	screen.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	clock.pass_seconds(2.0 * HOUR)
	screen.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	assert_eq(screen.panel.title_text(), "Mientras no estabas")
	assert_string_contains(screen.panel.body_text(), "Qi reunido: 200")
	assert_false(screen.runner.is_running(), "the lap does not survive the pause")
	assert_eq(screen.game.state.character.stage, 2)


func test_a_short_trip_to_the_background_shows_no_panel() -> void:
	screen.panel.press()
	screen.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	clock.pass_seconds(20.0)
	screen.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	assert_false(screen.panel.is_open())


func test_when_the_save_could_not_be_read_the_new_game_still_welcomes() -> void:
	screen.game.save_now()
	screen.game.save_now()
	_close_screen()
	var store := SaveStore.new(FOLDER)
	for path: String in [store.save_path(), store.backup_path()]:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string("broken")
		file.close()
	screen = _open_screen()
	assert_eq(screen.panel.title_text(), "No se pudo leer tu partida")
	screen.panel.press()
	assert_string_contains(screen.panel.title_text(), "Etapa 1")


func test_closing_the_window_saves() -> void:
	screen.panel.press()
	screen._process(HOUR / 2.0)
	clock.pass_seconds(HOUR / 2.0)
	screen.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	var on_disk := SaveStore.new(FOLDER).load().state
	assert_almost_eq(on_disk.character.qi, 50.0, 0.001)
	assert_eq(on_disk.saved_at, clock.now())


func test_a_save_from_a_newer_game_blocks_the_screen() -> void:
	screen.game.save_now()
	_close_screen()
	var store := SaveStore.new(FOLDER)
	var text := FileAccess.get_file_as_string(store.save_path()).replace('"version": %d' % SaveCodec.VERSION, '"version": 99')
	var file := FileAccess.open(store.save_path(), FileAccess.WRITE)
	file.store_string(text)
	file.close()
	screen = _open_screen()
	assert_eq(screen.panel.title_text(), "Actualiza el juego")
	screen.panel.press()
	screen._process(HOUR)
	screen.tap_point(0)
	assert_false(screen.runner.is_running())
	screen.dev_skip_time(8)
	assert_false(screen.panel.is_open(), "the development tools do nothing either")
	screen.dev_erase()
	screen.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	screen.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert_eq(FileAccess.get_file_as_string(store.save_path()), text)


# --- development tools ------------------------------------------------------

func test_skipping_time_shows_the_return_panel() -> void:
	screen.panel.press()
	screen.dev_skip_time(8)
	assert_eq(screen.panel.title_text(), "Mientras no estabas")
	assert_string_contains(screen.panel.body_text(), "Qi reunido: 800")


func test_erasing_the_game_starts_over() -> void:
	screen.panel.press()
	screen._process(2.0 * HOUR)
	screen.panel.press()
	screen.tap_point(0)
	screen.dev_erase()
	assert_eq(screen.game.state.character.stage, 1)
	assert_eq(screen.game.state.character.qi, 0.0)
	assert_false(screen.runner.is_running())


# --- helpers ----------------------------------------------------------------

func _open_screen() -> CultivationScreen:
	var opened: CultivationScreen = load("res://src/ui/cultivation_screen.tscn").instantiate()
	opened.save_folder = FOLDER
	opened.clock = clock
	opened.dice = dice
	opened.family_dice = SeededDice.new(1)
	opened.set_process(false)
	add_child(opened)
	opened.set_process(false)
	return opened


func _close_screen() -> void:
	remove_child(screen)
	screen.free()


func _go_to_peak() -> void:
	screen.panel.press()
	screen.game.state.character.stage = 9
	screen.game.state.character.qi = 2600.0
	# Enough for several attempts: what an attempt costs has its own tests.
	screen.game.state.stones = 100.0
	screen.game.state.roots = 9
	screen._process(0.001)


func _node(property: String) -> Control:
	return screen.get(property)


func _text(property: String) -> String:
	return screen.get(property).text


func _clear() -> void:
	if is_instance_valid(screen):
		_close_screen()
	if not DirAccess.dir_exists_absolute(FOLDER):
		return
	TestFolders.clear(FOLDER)


# --- the new look -----------------------------------------------------------

func test_the_details_sheet_tells_the_flame_foundation_and_impulse() -> void:
	screen.panel.press()
	screen.open_details()
	assert_true(screen.info.visible)
	var details := screen.info.text()
	assert_true(details.begins_with("Tu cultivo"))
	assert_string_contains(details, "Llama · 1,00 · Arde en tu lámpara")
	assert_string_contains(details, "Fundamento · ")
	assert_string_contains(details, "Impulso · 0 · Qi extra + 0 %")
	assert_false(details.contains("Total"), "the details have no total")
	screen.info.close_button.pressed.emit()
	assert_false(screen.info.visible)
	assert_false(screen.is_covered())


func test_the_status_line_hides_when_there_is_nothing_wrong() -> void:
	screen.panel.press()
	screen._process(0.001)
	assert_false(_node("_status_label").visible)
	screen.game.state.character.injury_seconds_left = 6 * HOUR
	screen._process(0.001)
	assert_true(_node("_status_label").visible)


func test_the_power_follows_the_stage() -> void:
	screen.panel.press()
	screen.game.state.character.stage = 4
	screen._process(0.001)
	assert_eq(_text("_power_label"), "Poder  ·  %s" % Format.whole(screen.game.power_of(Game.PLAYER)))
	assert_eq(_text("_power_label"), "Poder  ·  20", "10 × 1,25³ rounds to 20")


func test_the_testing_buttons_are_not_there_without_dev_tools() -> void:
	assert_null(screen._dev_label, "a normal run shows no testing buttons")


func test_without_a_pack_the_circuit_draws_the_body_in_ink() -> void:
	screen.panel.press()
	screen._process(0.001)
	assert_eq(screen.look_pack, "")
	assert_true(screen._circuit_view.draw_body)
	assert_null(screen.stage_view().figure)


func test_the_circuit_lets_drags_fall_through_to_the_figure() -> void:
	assert_eq(screen._circuit_view.mouse_filter, Control.MOUSE_FILTER_PASS)
	assert_eq(screen._circuit_view.get_parent(), screen.stage_view())


func test_each_row_of_the_sheets_carries_its_picture() -> void:
	screen.game.state.character.injury_seconds_left = 3600.0
	screen.open_speed_breakdown()
	var expected := ["cultivation", "root", "lamp", "impulse", "injury"]
	var pictures: Array[Texture2D] = []
	for row in screen.info.rows_box.get_children():
		var icon := row.get_node_or_null("Icon") as TextureRect
		assert_not_null(icon, "every row has its picture")
		if icon != null:
			pictures.append(icon.texture)
	for name in expected:
		assert_true(pictures.has(GameIcons.texture(name)), name)
	screen.open_details()
	for row in screen.info.rows_box.get_children():
		assert_not_null(row.get_node_or_null("Icon"))
	assert_eq((screen.info.rows_box.get_child(0).get_node("Icon") as TextureRect).texture, GameIcons.texture("lamp"))
	assert_eq((screen.info.rows_box.get_child(1).get_node("Icon") as TextureRect).texture, GameIcons.texture("foundation"))


func test_a_row_with_no_picture_is_only_words() -> void:
	screen.info.open("Prueba", [{"name": "Algo", "value": "1"}, {"icon": "no_such_picture", "name": "Otro", "value": "2"}])
	for row in screen.info.rows_box.get_children():
		assert_null(row.get_node_or_null("Icon"))
	assert_string_contains(screen.info.text(), "Algo · 1")
