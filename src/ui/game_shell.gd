class_name GameShell
extends VBoxContainer
## The game being played: the place the player is in, and the bar that moves
## between places.

const PLACE_CULTIVATION := "cultivation"
const PLACE_FAMILY := "family"
const PLACE_HALL := "hall"

var cultivation: CultivationScreen
var nav: NavBar

var _game: Game
var _table: RealmTable
var _rules: GameRules
var _panel: ModalPanel


func _init(game: Game, table: RealmTable, rules: GameRules, panel: ModalPanel) -> void:
	_game = game
	_table = table
	_rules = rules
	_panel = panel


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_theme_constant_override("separation", 0)

	cultivation = CultivationScreen.new()
	cultivation.embed(_game, _table, _rules, _panel)
	cultivation.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(cultivation)

	nav = NavBar.new()
	add_child(nav)
	nav.add_place(PLACE_CULTIVATION, "Cultivo", true)
	nav.add_place(PLACE_FAMILY, "Familia", false)
	nav.add_place(PLACE_HALL, "Salón", false)
	nav.closed_place_touched.connect(_on_closed_place)
	nav.choose(PLACE_CULTIVATION)


func _on_closed_place(_id: String) -> void:
	_panel.notice("Todavía no", "Este lugar todavía no está disponible en esta versión del juego.", "Cerrar")
