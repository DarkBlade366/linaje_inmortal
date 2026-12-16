class_name ValleyScreen
extends Control
## The valley of the family: its events, the Shen and the buildings that can
## be improved with stones. What it keeps is in the storehouse.
##
## Each event waiting is a wide wooden button with its painted picture; open,
## it shows the picture large, its story on a card and each answer as a wide
## button saying what is at stake. The Shen have a card of their own with
## their banner, the stream and the debt, and a wide button for each thing
## that can be done; each building a card with its picture.
##
## So the place stays easy to go through as it grows, its three parts are
## wooden tabs: the events (with how many wait), the Shen (only while there
## is something to say about them) and the buildings.

const Building := BuildingRules.Building

## The picture of each event, by its kind in data/events.json.
const EVENT_ICONS: Dictionary[String, String] = {
	"overtraining": "event_overwork", "herb_dispute": "event_herb_dispute",
	"beast": "event_beast", "merchant": "event_merchant",
	"child_seven": "event_birthday", "shen_offer": "event_shen_offer",
	"vein_crack": "event_vein_crack", "herb_thief": "event_thief",
	"youth_duel": "event_spar", "blight": "event_blight",
	"wanderer": "event_wanderer", "sick_child": "event_villager",
	"hidden_cave": "event_stagnant_cave", "old_herb": "event_old_herb",
	"awakening": "event_awakening", "master": "event_master",
	"collapse": "event_collapse",
}
## An event of a kind with no picture of its own.
const EVENT_ICON_ANY := "valley"
## The picture of each answer, by "kind/key" in data/events.json; an answer
## that sends someone shows that person's face instead when there is one.
const OPTION_ICONS: Dictionary[String, String] = {
	"overtraining/let": "impulse", "overtraining/rest": "bath",
	"herb_dispute/right": "favour", "herb_dispute/wrong": "favour",
	"herb_dispute/split": "herbs",
	"beast/send": "duel", "beast/refuse": "seal_missing",
	"merchant/sell": "herbs", "merchant/buy": "pills", "merchant/leave": "seal_missing",
	"child_seven/measure": "root", "child_seven/hide": "family",
	"shen_offer/accept": "seal_done", "shen_offer/reject": "seal_missing",
	"vein_crack/repair": "stones", "vein_crack/leave": "seal_missing",
	"herb_thief/forgive": "favour", "herb_thief/punish": "task_guard",
	"youth_duel/allow": "duel", "youth_duel/forbid": "seal_missing",
	"blight/burn": "event_blight", "blight/save": "heal",
	"wanderer/host": "hall", "wanderer/refuse": "seal_missing",
	"sick_child/give": "herbs", "sick_child/sell": "stones", "sick_child/refuse": "seal_missing",
	"hidden_cave/go": "cultivation", "hidden_cave/send": "family",
	"old_herb/eat": "cultivation", "old_herb/give": "family", "old_herb/sell": "stones",
	"awakening/nurture": "herbs", "awakening/leave": "insight",
	"master/family": "task_teach", "master/player": "cultivation", "master/refuse": "seal_missing",
	"collapse/pay": "stones", "collapse/dig": "dig",
}
## An answer with no picture of its own.
const OPTION_ICON_ANY := "valley"
## The picture of each building, in the order of BuildingRules.Building.
const BUILDING_ICONS: Array[String] = ["vein", "task_fields", "meditation", "hall"]
## Something the guide spark may wait for happened ("valley:shen").
signal guide_happened(what: String)

enum Page { EVENTS, SHEN, BUILDINGS }
## Each tab: its page, its picture and its words.
const PAGES: Array[Dictionary] = [
	{"page": Page.EVENTS, "icon": "valley", "name": "Sucesos"},
	{"page": Page.SHEN, "icon": "shen", "name": "Los Shen"},
	{"page": Page.BUILDINGS, "icon": "meditation", "name": "Edificios"},
]
const EVENT_PICTURE := 168.0
const CARD_ICON := 64.0
const MARGIN := 24

var _game: Game
var _rules: GameRules
var _main: ScrollContainer
var _events_box: VBoxContainer
var _no_events: Label
var _event_view: ScrollContainer
var _event_title: Label
var _event_text: Label
var _event_result: Label
var _options_box: VBoxContainer
var _continue_button: WideButton
var _event_picture: TextureRect
var _event_buttons: Array[WideButton] = []
var _option_buttons: Array[WideButton] = []
# The relative each answer sends, or 0, for their faces arriving later.
var _option_members: Array[int] = []
# The event on screen, or null.
var _shown: PendingEvent
var _closed_note: Label
var _status: Dictionary[int, Label] = {}
var _gives: Dictionary[int, Label] = {}
var _buttons: Dictionary[int, Button] = {}
# Each building's card: only those that can still be improved show.
var _building_cards: Dictionary[int, Control] = {}
var _shen_card: PanelContainer
var _shen_box: VBoxContainer
var _shen_text: Label
var _stream_pay: WideButton
var _stream_face: WideButton
var _stream_dig: WideButton
var _debt_part: WideButton
var _debt_all: WideButton
var _duel_button: WideButton
## The tab shown.
var page := Page.EVENTS
var _pages: Dictionary[int, Control] = {}
var _page_buttons: Dictionary[int, Button] = {}
var _pages_drawn := ""
## Set by whoever shows this screen, to ask before what cannot be undone
## and to tell how it went.
var panel: ModalPanel
## Who takes the faces of the family (none in tests without the looks).
var faces: FacePhotos


func _init(game: Game, rules: GameRules) -> void:
	_game = game
	_rules = rules


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	refresh()


## The line that says when buildings open, while they are closed.
func closed_note() -> Label:
	return _closed_note


## The card of a building on the buildings' tab.
func building_card(building: int) -> Control:
	return _building_cards[building]


func status_text(building: BuildingRules.Building) -> String:
	return _status[building].text


func gives_text(building: BuildingRules.Building) -> String:
	return _gives[building].text


func improve_button(building: BuildingRules.Building) -> Button:
	return _buttons[building]


## Pays for the next level of that building.
func improve(building: BuildingRules.Building) -> void:
	if _game.improve(building) == BuildingRules.Refusal.NONE:
		SoundBoard.cue("coins")
	refresh()


## Shows the page of that tab.
func show_page(which: Page) -> void:
	page = which
	_show_pages()
	if page == which and which == Page.SHEN:
		guide_happened.emit("valley:shen")


## The tab button of a page (for tests).
## What the guide spark can point at here: "tabs" or "shen" (its tab), or null.
func guide_part(part: String) -> Control:
	match part:
		"tabs":
			return page_button(Page.EVENTS).get_parent() as Control
		"shen":
			return page_button(Page.SHEN)
	return null


func page_button(which: Page) -> Button:
	return _page_buttons[which]


# Only the page chosen shows; the Shen's tab only while there is something
# to say about them. The tabs say how many events wait.
func _show_pages() -> void:
	var shen := _shen_box.visible
	_page_buttons[Page.SHEN].visible = shen
	if page == Page.SHEN and not shen:
		page = Page.EVENTS
	# The buildings' tab only once they can be improved.
	var building := _game != null and _game.is_open(Unlocks.Feature.BUILDINGS)
	_page_buttons[Page.BUILDINGS].visible = building
	if page == Page.BUILDINGS and not building:
		page = Page.EVENTS
	for which: int in _pages:
		_pages[which].visible = which == page
	var waiting := _game.events().size()
	var events_words := "Sucesos · %d" % waiting if waiting > 0 else "Sucesos"
	if _page_buttons[Page.EVENTS].text != events_words:
		_page_buttons[Page.EVENTS].text = events_words
	var mark := "%d" % page
	if _pages_drawn == mark:
		return
	_pages_drawn = mark
	for which: int in _page_buttons:
		var button := _page_buttons[which]
		var on := which == page
		for state: String in ["normal", "hover", "pressed", "focus"]:
			button.add_theme_stylebox_override(state, FamilyScreen.tab_box(on))
		for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			button.add_theme_color_override(state, Style.CREAM_GOLD if on else Color(Style.CREAM, 0.65))


func refresh() -> void:
	_refresh_events()
	_refresh_options()
	# A face is photographed a moment after it is first asked for.
	for place in range(_option_buttons.size()):
		var face := _face_of(_option_members[place])
		if face != null and _option_buttons[place].face != face:
			_option_buttons[place].face = face
	_refresh_shen()
	var open := _game.is_open(Unlocks.Feature.BUILDINGS)
	var any := false
	for building: int in _buttons:
		var which := building as BuildingRules.Building
		_status[building].text = BuildingInfo.status(_game, which)
		_gives[building].text = BuildingInfo.gives(_game, which)
		var button := _buttons[building]
		var can := open and not BuildingInfo.finished(_game, which)
		any = any or can
		# Only what can be improved now: one at its top no longer shows.
		_building_cards[building].visible = can
		button.visible = can
		button.text = BuildingInfo.improve_text(_game, which)
		button.disabled = _game.improve_refusal(which) != BuildingRules.Refusal.NONE
	_closed_note.visible = open and not any
	_closed_note.text = "Todos los edificios están en lo más alto que se puede ahora."
	_show_pages()


# --- the Shen: the stream, the debt and the duel -------------------------------

## What the valley says about the Shen, or "" when there is nothing to say.
func shen_text() -> String:
	return _shen_text.text if _shen_box.visible else ""


func stream_buttons() -> Array[WideButton]:
	return [_stream_pay, _stream_face, _stream_dig]


func debt_buttons() -> Array[WideButton]:
	return [_debt_part, _debt_all]


func duel_button() -> WideButton:
	return _duel_button


func _refresh_shen() -> void:
	var state := _game.state
	var stream := _game.stream()
	var duel := _game.duel_kind()
	var lines: PackedStringArray = []
	if stream == ChapterRules.Stream.DIVERTED:
		lines.append("Los Shen tienen desviado el arroyo: los campos dan la mitad hasta que el agua vuelva.")
	elif stream == ChapterRules.Stream.DIGGING:
		lines.append("Se abre otro cauce desde el manantial alto: faltan %s. Hasta entonces los campos dan la mitad." % Format.duration(state.stream_seconds_left))
	if state.debt > 0.0:
		lines.append("Les debes %s piedras.%s" % [Format.whole(state.debt), " %s exige el pago o la vena." % Words.HEIR if duel == Chapter.Duel.FOR_THE_DEBT else ""])
	if state.debt > 0.0 and _game.outgrew_heir():
		lines.append("Ya estás por encima de %s: no se medirá contigo. Solo queda pagar." % Words.HEIR)
	elif duel == Chapter.Duel.REVENGE:
		lines.append("La deuda está saldada: les pagaste %s piedras. Puedes retar a %s para recuperarlas." % [Format.whole(state.debt_paid), Words.HEIR])
	_shen_box.visible = not lines.is_empty()
	_show_pages()
	_shen_text.text = "\n".join(lines)
	var diverted := stream == ChapterRules.Stream.DIVERTED
	for button in stream_buttons():
		button.visible = diverted
	_stream_pay.title = "Pagar el dique"
	_stream_pay.says = "%s piedras para que lo abran" % Format.whole(_game.stream_pay_cost())
	_stream_pay.disabled = state.stones < _game.stream_pay_cost()
	_stream_face.title = "Plantarte ante el dique"
	_stream_face.says = "Sale bien el %s" % Format.percent(_game.stream_chance().total)
	_stream_dig.title = "Abrir otro cauce"
	_stream_dig.says = "Sin gasto ni riesgo. Tarda %s h de juego" % Format.whole(_game.stream_dig_hours())
	var installment := minf(_game.debt_installment(), state.debt)
	_debt_part.visible = state.debt > installment
	_debt_part.title = "Abonar"
	_debt_part.says = "%s piedras" % Format.whole(installment)
	_debt_part.disabled = _game.debt_refusal(installment) != Chapter.Refusal.NONE
	_debt_all.visible = state.debt > 0.0
	_debt_all.title = "Saldar la deuda"
	_debt_all.says = "Las %s piedras que faltan" % Format.whole(state.debt)
	_debt_all.disabled = _game.debt_refusal() != Chapter.Refusal.NONE
	_duel_button.visible = duel != Chapter.Duel.NONE
	_duel_button.title = "Retar a %s" % Words.HEIR
	_duel_button.says = "Por la deuda" if duel == Chapter.Duel.FOR_THE_DEBT else "Para recuperar lo pagado"


func pay_stream() -> void:
	if _game.pay_stream() == Chapter.Refusal.NONE:
		SoundBoard.cue("coins")
		_tell("El arroyo vuelve", "Los Shen cuentan las piedras dos veces y abren el dique. El agua llega a los campos esa misma tarde.", "stream")
	refresh()


func dig_stream() -> void:
	if _game.dig_stream() == Chapter.Refusal.NONE:
		_tell("Otro cauce", "La familia sube al manantial alto con palas y cuerdas. El agua nueva tardará en llegar, pero no le deberá nada a nadie.", "dig")
	refresh()


## Stands before the dam, asking first when there is a panel to ask with.
func face_shen() -> void:
	if _game.stream_refusal() != Chapter.Refusal.NONE:
		return
	if panel == null:
		_face_shen()
		return
	var chance := _game.stream_chance()
	var lines: PackedStringArray = ["Probabilidad de que cedan: %s" % Format.percent(chance.total), ""]
	lines.append_array(Words.contest(chance, "Los hombres de los Shen"))
	lines.append("")
	lines.append("Cada pariente con la tarea de guardar el valle te suma fuerza. Si sale mal, quedarás con una lesión y el dique seguirá ahí.")
	panel.ask("Plantarte ante el dique", "\n".join(lines), "Ir", _face_shen, "Todavía no", true, "face_shen")


func _face_shen() -> void:
	var result := _game.face_shen()
	refresh()
	if not result.was_fought():
		return
	SoundBoard.cue("duel_won" if result.won else "duel_lost")
	if result.won:
		_tell("El arroyo vuelve", "Te plantas ante el dique y no te mueves. El capataz mira a los tuyos, mira a los suyos, y manda quitar las piedras.\n\nLa familia lo recordará: tu trato sube.", "stream")
	else:
		_tell("El dique sigue ahí", "No ceden, y la cosa acaba a golpes. Vuelves con una lesión y el arroyo sigue desviado.\n\nPuedes volver a intentarlo.", "face_shen")


func pay_debt(all: bool) -> void:
	var amount := 0.0 if all else minf(_game.debt_installment(), _game.state.debt)
	var paid := _game.pay_debt(amount) == Chapter.Refusal.NONE
	if paid:
		SoundBoard.cue("coins")
	if paid and _game.state.debt <= 0.0:
		_tell("Deuda saldada", "Los Shen reciben la última piedra sin dar las gracias. La familia ya no les debe nada.", "seal_done")
	refresh()


## Asks the heir for a duel, asking the player first when there is a panel.
func duel() -> void:
	var kind := _game.duel_kind()
	if kind == Chapter.Duel.NONE:
		return
	if panel == null:
		_duel()
		return
	var chance := _game.duel_chance()
	var lines: PackedStringArray = ["Probabilidad de ganar: %s" % Format.percent(chance.total), ""]
	lines.append_array(Words.contest(chance, Words.HEIR))
	lines.append("")
	if kind == Chapter.Duel.FOR_THE_DEBT:
		lines.append("Si ganas, la deuda queda saldada. Si pierdes, quedarás con una lesión y la deuda subirá %s piedras. Podrás volver a retarlo." % Format.whole(_game.duel_loss_debt()))
	else:
		lines.append("Si ganas, recuperas las %s piedras que pagaste. Si pierdes, quedarás con una lesión. Podrás volver a retarlo." % Format.whole(_game.state.debt_paid))
	lines.append("Un baño medicinal en curso y alguien de tus mayores que te obedezca te dan ventaja.")
	panel.ask("Duelo con %s" % Words.HEIR, "\n".join(lines), "Retarlo", _duel, "Todavía no", true, "duel")


func _duel() -> void:
	var result := _game.duel()
	refresh()
	if not result.was_fought():
		return
	SoundBoard.cue("duel_won" if result.won else "duel_lost")
	if not result.won:
		var lost := "%s te deja en el suelo delante de todo el valle. Quedas con una lesión." % Words.HEIR
		if result.debt_added > 0.0:
			lost += "\n\nLa deuda sube %s piedras." % Format.whole(result.debt_added)
		if result.injury.dropped_stage:
			lost += "\n\nEs tu tercera lesión seguida: has bajado una etapa."
		_tell("Duelo perdido", lost, "duel")
	elif result.kind == Chapter.Duel.FOR_THE_DEBT:
		_tell("Duelo ganado", "%s cae de rodillas delante de todo el valle. Se levanta, se sacude el polvo y dice lo que tiene que decir: los %s ya no deben nada." % [Words.HEIR, _game.state.family_name], "duel")
	else:
		_tell("Duelo ganado", "%s cae de rodillas delante de todo el valle. Esa tarde un criado de los Shen deja en tu puerta %s piedras, sin una palabra." % [Words.HEIR, Format.whole(result.stones_back)], "duel")


func _tell(title: String, body: String, picture := "") -> void:
	if panel != null:
		panel.notice(title, body, "Continuar", picture if not picture.is_empty() else null)


func _build() -> void:
	_main = _scroll()
	var column := _column(_main)
	_title(column, "Sucesos del valle")
	var tabs := HBoxContainer.new()
	tabs.name = "Tabs"
	tabs.add_theme_constant_override("separation", 4)
	column.add_child(tabs)
	for each in PAGES:
		var which: Page = each["page"]
		var button := Button.new()
		button.name = "Page%d" % which
		button.text = String(each["name"])
		button.icon = GameIcons.texture(String(each["icon"]))
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_constant_override("icon_max_width", 30)
		button.add_theme_constant_override("h_separation", 6)
		button.add_theme_font_override("font", Style.display())
		button.add_theme_font_size_override("font_size", Style.SIZE_TINY)
		button.pressed.connect(show_page.bind(which))
		tabs.add_child(button)
		_page_buttons[which] = button

	var events_page := VBoxContainer.new()
	events_page.name = "EventsPage"
	events_page.add_theme_constant_override("separation", 12)
	column.add_child(events_page)
	_pages[Page.EVENTS] = events_page
	_no_events = _label(events_page, Style.SIZE_SMALL, Style.INK_DIM)
	_no_events.text = "Nada pide tu atención ahora."
	_events_box = VBoxContainer.new()
	_events_box.add_theme_constant_override("separation", 10)
	events_page.add_child(_events_box)

	_shen_card = _card(Color(Style.EMBER, 0.55))
	_shen_card.name = "Shen"
	column.add_child(_shen_card)
	_pages[Page.SHEN] = _shen_card
	_shen_box = VBoxContainer.new()
	_shen_box.add_theme_constant_override("separation", 10)
	_shen_card.add_child(_shen_box)
	_heading(_shen_box, "shen", "Los Shen")
	_shen_text = _label(_shen_box, Style.SIZE_SMALL, Style.CREAM)
	_stream_pay = _shen_button("pay", pay_stream)
	WhyNot.attach(_stream_pay, func() -> String: return WhyNot.short_of("piedras", _game.state.stones, _game.stream_pay_cost()))
	_stream_face = _shen_button("face_shen", face_shen)
	_stream_dig = _shen_button("dig", dig_stream)
	_debt_part = _shen_button("pay", pay_debt.bind(false))
	_debt_all = _shen_button("debt", pay_debt.bind(true))
	WhyNot.attach(_debt_part, func() -> String:
		var installment := minf(_game.debt_installment(), _game.state.debt)
		return WhyNot.chapter(_game, _game.debt_refusal(installment), installment))
	WhyNot.attach(_debt_all, func() -> String: return WhyNot.chapter(_game, _game.debt_refusal(), _game.state.debt))
	_duel_button = _shen_button("duel", duel)

	var buildings_page := VBoxContainer.new()
	buildings_page.name = "BuildingsPage"
	buildings_page.add_theme_constant_override("separation", 12)
	column.add_child(buildings_page)
	_pages[Page.BUILDINGS] = buildings_page
	_closed_note = _label(buildings_page, Style.SIZE_SMALL, Style.INK_DIM)
	for building: int in Building.values():
		var card := _card(Color(Style.WOOD_EDGE, 0.35))
		card.name = "Building_%d" % building
		buildings_page.add_child(card)
		_building_cards[building] = card
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		card.add_child(row)
		var picture := GameIcons.view(BUILDING_ICONS[building])
		picture.custom_minimum_size = Vector2(CARD_ICON, CARD_ICON)
		picture.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(picture)
		var words := VBoxContainer.new()
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.add_theme_constant_override("separation", 4)
		row.add_child(words)
		var name_label := _label(words, Style.SIZE_BODY, Style.CREAM_GOLD)
		name_label.add_theme_font_override("font", Style.display())
		name_label.text = Words.building(building)
		_status[building] = _label(words, Style.SIZE_SMALL, Style.GOLD)
		_gives[building] = _label(words, Style.SIZE_SMALL, Style.INK_DIM)
		var button := Button.new()
		Style.wood_button(button, Style.SIZE_SMALL)
		button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		button.pressed.connect(improve.bind(building))
		WhyNot.attach(button, func() -> String: return BuildingInfo.refusal_text(_game, _rules, building as Building))
		words.add_child(button)
		_buttons[building] = button

	_event_view = _scroll()
	_event_view.visible = false
	var sheet := _column(_event_view)
	var back := Button.new()
	back.text = "‹  Sucesos"
	back.alignment = HORIZONTAL_ALIGNMENT_LEFT
	back.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	Style.make_plain(back)
	back.pressed.connect(close_event)
	sheet.add_child(back)
	_event_picture = TextureRect.new()
	_event_picture.name = "Picture"
	_event_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_event_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_event_picture.custom_minimum_size = Vector2(EVENT_PICTURE, EVENT_PICTURE)
	_event_picture.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sheet.add_child(_event_picture)
	_event_title = _label(sheet, Style.SIZE_HEADING, Style.CREAM_GOLD)
	_event_title.add_theme_font_override("font", Style.display())
	_event_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var story := _card(Color(Style.WOOD_EDGE, 0.35))
	sheet.add_child(story)
	_event_text = _label(story, Style.SIZE_BODY, Style.CREAM)
	_event_result = _label(sheet, Style.SIZE_BODY, Style.GOLD)
	_options_box = VBoxContainer.new()
	_options_box.add_theme_constant_override("separation", 10)
	sheet.add_child(_options_box)
	_continue_button = WideButton.new("valley", "Volver a Sucesos")
	_continue_button.pressed.connect(close_event)
	sheet.add_child(_continue_button)


# --- events -------------------------------------------------------------------

## The buttons of the events that wait, oldest first.
func event_buttons() -> Array[WideButton]:
	return _event_buttons


## The buttons of what can be answered to the event on screen.
func option_buttons() -> Array[WideButton]:
	return _option_buttons


func is_event_open() -> bool:
	return _event_view.visible


func event_title_text() -> String:
	return _event_title.text


func event_body_text() -> String:
	return _event_text.text


## What happened after the last answer, or "".
func result_text() -> String:
	return _event_result.text if _event_result.visible else ""


## The event's picture, large, on its page.
func event_picture() -> TextureRect:
	return _event_picture


func continue_button() -> WideButton:
	return _continue_button


## Shows the event at that place of the queue with what can be answered.
func open_event(index: int) -> void:
	if index < 0 or index >= _game.events().size():
		return
	_shown = _game.events()[index]
	_event_result.text = ""
	_event_result.visible = false
	_main.visible = false
	_event_view.visible = true
	_event_view.scroll_vertical = 0
	_show_event()


## Goes back to the valley.
func close_event() -> void:
	_shown = null
	_event_view.visible = false
	_main.visible = true
	refresh()


## Answers the event on screen with the option at that place.
func answer(option: int) -> void:
	var index := _game.events().find(_shown)
	if index == -1:
		return
	var outcome := _game.choose_event(index, option)
	if outcome.is_empty():
		return
	_event_result.text = outcome
	_event_result.visible = true
	_show_event()
	refresh()


# Draws the event on screen. Once it is answered and gone, only what
# happened is left, with the way back.
func _show_event() -> void:
	for old in _options_box.get_children():
		_options_box.remove_child(old)
		old.queue_free()
	_option_buttons.clear()
	_option_members.clear()
	var index := _game.events().find(_shown)
	_continue_button.visible = index == -1
	if index == -1:
		return
	_event_title.text = _game.event_title(index)
	_event_text.text = _game.event_text(index)
	_event_picture.texture = GameIcons.texture(event_icon(_shown.kind))
	var options := _game.event_options(index)
	for place in range(options.size()):
		var option := options[place]
		var lines: PackedStringArray = []
		if option.chance >= 0.0:
			lines.append("Sale bien el %s." % Format.percent(option.chance))
		if not option.stake.is_empty():
			lines.append(option.stake)
		var button := WideButton.new(option_icon(_shown.kind, option.key), option.label, " ".join(lines))
		button.face = _face_of(option.member_id)
		button.disabled = not option.enabled
		button.pressed.connect(answer.bind(place))
		WhyNot.attach(button, _option_why.bind(place))
		_options_box.add_child(button)
		_option_buttons.append(button)
		_option_members.append(option.member_id)


# The answers of the event on screen follow the game: one that could not be
# chosen (too few stones, nobody free) lights up once it can, and the other
# way round. An event gone meanwhile leaves the way back.
func _refresh_options() -> void:
	if _shown == null or not _event_view.visible:
		return
	var index := _game.events().find(_shown)
	if index == -1:
		if not _option_buttons.is_empty():
			_show_event()
		return
	var options := _game.event_options(index)
	if options.size() != _option_buttons.size():
		_show_event()
		return
	for place in range(options.size()):
		_option_buttons[place].disabled = not options[place].enabled


# Why the answer at [param place] of the event on screen cannot be chosen now.
func _option_why(place: int) -> String:
	var index := _game.events().find(_shown) if _shown != null else -1
	if index == -1:
		return ""
	var options := _game.event_options(index)
	return options[place].why if place < options.size() else ""


func _refresh_events() -> void:
	var waiting := _game.events()
	_no_events.visible = waiting.is_empty()
	var titles: PackedStringArray = []
	for index in range(waiting.size()):
		titles.append(_game.event_title(index))
	var shown: PackedStringArray = []
	for button in _event_buttons:
		shown.append(button.title)
	if titles == shown:
		return
	for old in _events_box.get_children():
		_events_box.remove_child(old)
		old.queue_free()
	_event_buttons.clear()
	for index in range(waiting.size()):
		var button := WideButton.new(event_icon(waiting[index].kind), titles[index], "Espera tu decisión ›")
		button.pressed.connect(open_event.bind(index))
		_events_box.add_child(button)
		_event_buttons.append(button)


## The picture of the answer [param key] to an event of that kind.
static func option_icon(kind: String, key: String) -> String:
	return OPTION_ICONS.get("%s/%s" % [kind, key], OPTION_ICON_ANY)


## The face of the relative an answer sends, or null.
func _face_of(member_id: int) -> Texture2D:
	if member_id == 0 or faces == null:
		return null
	var member := _game.state.member(member_id)
	if member == null or member.character.look.is_empty():
		return null
	return faces.photo(member.character.look)


## The picture of an event of that kind.
static func event_icon(kind: String) -> String:
	return EVENT_ICONS.get(kind, EVENT_ICON_ANY)


func _shen_button(icon_name: String, action: Callable) -> WideButton:
	var button := WideButton.new(icon_name)
	button.pressed.connect(action)
	_shen_box.add_child(button)
	return button


func _title(column: VBoxContainer, words: String) -> void:
	var label := _label(column, Style.SIZE_TITLE, Style.CREAM_GOLD)
	label.add_theme_font_override("font", Style.display())
	label.text = words


func _heading(column: VBoxContainer, icon_name: String, words: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	column.add_child(row)
	var picture := GameIcons.view(icon_name)
	picture.custom_minimum_size = Vector2(40, 40)
	row.add_child(picture)
	var label := Label.new()
	label.text = words
	label.add_theme_font_override("font", Style.display())
	label.add_theme_font_size_override("font_size", Style.SIZE_BODY)
	label.add_theme_color_override("font_color", Style.GOLD)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)


func _card(rim: Color) -> PanelContainer:
	var card := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(Color("1a0f08"), 0.75)
	box.border_color = rim
	box.set_border_width_all(2)
	box.set_corner_radius_all(18)
	for side: String in ["left", "right", "top", "bottom"]:
		box.set("content_margin_" + side, 16)
	card.add_theme_stylebox_override("panel", box)
	return card


func _scroll() -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	return scroll


func _column(scroll: ScrollContainer) -> VBoxContainer:
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, MARGIN)
	margin.add_theme_constant_override("margin_top", 28)
	# Room for the round buttons of the places at the foot.
	margin.add_theme_constant_override("margin_bottom", NavBar.MENU_DISC + NavBar.MARGIN + 16)
	scroll.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	return column


func _label(column: Container, font_size: int, color: Color = Style.INK) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(label)
	return label
