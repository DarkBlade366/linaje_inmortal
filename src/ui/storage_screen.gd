class_name StorageScreen
extends Control
## The storehouse of the family: a large tile for each thing it keeps, with
## its painted icon and how much there is; a touch on one says where it
## comes from and what it is for. Under them, the debt with the Shen on a
## card of its own, with how much of it is paid. It is the first form of the
## family's inventory; the pills, objects and wares of later chapters will
## come here.

## The side of a tile's picture.
const TILE_ICON := 96.0
const TILE_HEIGHT := 196.0
const TILE_RADIUS := 18
const COLUMNS := 2
const DEBT_ICON := 72.0
const MARGIN := 24
## What is kept, in order: its icon, its name and where it comes from and
## what it is for.
const THINGS: Array[Array] = [
	["stones", "Piedras espirituales",
		"Las saca de la vena quien trabaja en ella. Pagan las mejoras de los edificios, las rupturas y la deuda con los Shen."],
	["herbs", "Hierbas",
		"Salen de los campos y de las montañas. Curan las lesiones, pagan los baños medicinales y algunos sucesos."],
	["roots", "Raíces de niebla",
		"Las encuentra, a veces, quien recorre las montañas. Toda ruptura de reino las pide, y si falla se pierde parte."],
	["pills", "Píldoras de apoyo",
		"Cada una sube la probabilidad de una ruptura. Con dos o más la ruptura es forzada y el reino nuevo queda sobre un fundamento débil."],
]

var _game: Game
var _amounts: Dictionary[String, Label] = {}
var _tiles: Dictionary[String, Button] = {}
## The thing whose words are shown under the tiles, or "".
var chosen := ""
var _about: PanelContainer
var _about_icon: TextureRect
var _about_title: Label
var _about_text: Label
var _debt_card: PanelContainer
var _debt_amount: Label
var _debt_line: Label
var _debt_bar: StageBar
var _debt_seal: TextureRect


## Something the guide spark may wait for happened ("storage:tile").
signal guide_happened(what: String)

func _init(game: Game) -> void:
	_game = game


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	refresh()


func refresh() -> void:
	var state := _game.state
	for thing: Array in THINGS:
		var words := ResourceBar.amount(state, thing[0])
		if _amounts[thing[0]].text != words:
			_amounts[thing[0]].text = words
	var owed := state.debt > 0.0
	_debt_amount.text = "%s piedras" % Format.whole(state.debt) if owed else "Saldada"
	_debt_amount.add_theme_color_override("font_color", Style.EMBER if owed else Style.INK_DIM)
	var whole := state.debt + state.debt_paid
	_debt_bar.visible = owed and whole > 0.0
	_debt_bar.value = state.debt_paid / whole if whole > 0.0 else 0.0
	if owed:
		_debt_line.text = "Pagadas %s de %s. Se paga desde Sucesos." % [Format.whole(state.debt_paid), Format.whole(whole)] if state.debt_paid > 0.0 else "Se paga desde Sucesos, a plazos o de una vez."
	else:
		_debt_line.text = "La familia no les debe nada."
	_debt_seal.visible = not owed


## What the storehouse says the family has, one line each.
## What the guide spark can point at here: "tiles" or "debt", or null.
func guide_part(part: String) -> Control:
	match part:
		"tiles":
			return _tiles["stones"].get_parent() as Control if _tiles.has("stones") else null
		"debt":
			return _debt_card
	return null


func store_text() -> String:
	var lines: PackedStringArray = []
	for thing: Array in THINGS:
		lines.append("%s: %s" % [thing[1], _amounts[thing[0]].text])
	lines.append(debt_text())
	return "\n".join(lines)


func amount_text(kind: String) -> String:
	return _amounts[kind].text if _amounts.has(kind) else ""


func debt_text() -> String:
	return "Deuda con los Shen: %s piedras" % Format.whole(_game.state.debt)


## The large number of the debt card (its colour tells whether it is owed).
func debt_amount() -> Label:
	return _debt_amount


## How much of the debt is paid, as the card's bar shows it, or -1 hidden.
func debt_share() -> float:
	return _debt_bar.value if _debt_bar.visible else -1.0


func tile(kind: String) -> Button:
	return _tiles.get(kind)


## Shows what a thing is under the tiles; the same again hides it.
func choose(kind: String) -> void:
	chosen = "" if chosen == kind or not _tiles.has(kind) else kind
	_about.visible = not chosen.is_empty()
	for each: String in _tiles:
		_tiles[each].add_theme_stylebox_override("normal", _tile_box(each == chosen))
	for thing: Array in THINGS:
		if thing[0] == chosen:
			_about_icon.texture = GameIcons.texture(chosen)
			_about_title.text = thing[1]
			_about_text.text = thing[2]
	guide_happened.emit("storage:tile")


## The words shown for the chosen thing, or "".
func about_text() -> String:
	return _about_text.text if _about.visible else ""


func _build() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, MARGIN)
	margin.add_theme_constant_override("margin_top", 28)
	# Room for the round buttons of the places at the foot.
	margin.add_theme_constant_override("margin_bottom", NavBar.MENU_DISC + NavBar.MARGIN + 16)
	scroll.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)
	var title := _label(column, Style.SIZE_TITLE, Style.CREAM_GOLD)
	title.text = "Almacén"
	title.add_theme_font_override("font", Style.display())
	_label(column, Style.SIZE_SMALL, Style.INK_DIM).text = "Lo que guarda la familia. Toca una cosa para saber de dónde sale y para qué sirve."
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	column.add_child(grid)
	for thing: Array in THINGS:
		grid.add_child(_tile(thing[0], thing[1]))
	column.add_child(_build_about())
	column.add_child(_build_debt())


func _tile(kind: String, title: String) -> Button:
	var button := Button.new()
	button.name = "Tile_" + kind
	button.focus_mode = Control.FOCUS_NONE
	button.tooltip_text = title
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(0, TILE_HEIGHT)
	button.add_theme_stylebox_override("normal", _tile_box(false))
	button.add_theme_stylebox_override("hover", _tile_box(false, 0.08))
	button.add_theme_stylebox_override("pressed", _tile_box(true))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.pressed.connect(choose.bind(kind))
	var stack := VBoxContainer.new()
	stack.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_theme_constant_override("separation", 2)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(stack)
	var picture := GameIcons.view(kind)
	picture.custom_minimum_size = Vector2(TILE_ICON, TILE_ICON)
	picture.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(picture)
	var amount := _label(stack, Style.SIZE_HEADING, Style.GOLD)
	amount.name = "Amount"
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	amount.autowrap_mode = TextServer.AUTOWRAP_OFF
	_amounts[kind] = amount
	var name_label := _label(stack, Style.SIZE_SMALL, Style.CREAM)
	name_label.text = title
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tiles[kind] = button
	return button


func _build_about() -> PanelContainer:
	_about = PanelContainer.new()
	_about.name = "About"
	_about.visible = false
	_about.add_theme_stylebox_override("panel", _card_box(Color(Style.GOLD, 0.6)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_about.add_child(row)
	_about_icon = TextureRect.new()
	_about_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_about_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_about_icon.custom_minimum_size = Vector2(56, 56)
	_about_icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(_about_icon)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	_about_title = _label(words, Style.SIZE_BODY, Style.CREAM_GOLD)
	_about_title.add_theme_font_override("font", Style.display())
	_about_text = _label(words, Style.SIZE_SMALL, Style.CREAM)
	return _about


func _build_debt() -> PanelContainer:
	_debt_card = PanelContainer.new()
	_debt_card.name = "Debt"
	_debt_card.add_theme_stylebox_override("panel", _card_box(Color(Style.EMBER, 0.55)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	_debt_card.add_child(row)
	var banner := GameIcons.view("shen")
	banner.custom_minimum_size = Vector2(DEBT_ICON, DEBT_ICON)
	banner.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(banner)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 4)
	row.add_child(words)
	var title := _label(words, Style.SIZE_BODY, Style.CREAM_GOLD)
	title.text = "Deuda con los Shen"
	title.add_theme_font_override("font", Style.display())
	_debt_amount = _label(words, Style.SIZE_HEADING, Style.EMBER)
	_debt_amount.name = "DebtAmount"
	_debt_bar = StageBar.new()
	_debt_bar.custom_minimum_size = Vector2(0, 14)
	words.add_child(_debt_bar)
	_debt_line = _label(words, Style.SIZE_TINY, Style.INK_DIM)
	_debt_seal = GameIcons.view("seal_done")
	_debt_seal.name = "Seal"
	_debt_seal.custom_minimum_size = Vector2(56, 56)
	_debt_seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_debt_seal)
	return _debt_card


static func _tile_box(lit: bool, lighter := 0.0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(Color("1a0f08").lightened(lighter), 0.75)
	box.border_color = Style.GOLD if lit else Color(Style.WOOD_EDGE, 0.35)
	box.set_border_width_all(3 if lit else 1)
	box.set_corner_radius_all(TILE_RADIUS)
	return box


static func _card_box(rim: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(Color("1a0f08"), 0.8)
	box.border_color = rim
	box.set_border_width_all(2)
	box.set_corner_radius_all(TILE_RADIUS)
	for side: String in ["left", "right", "top", "bottom"]:
		box.set("content_margin_" + side, 16)
	return box


func _label(column: Container, font_size: int, color: Color = Style.INK) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(label)
	return label
