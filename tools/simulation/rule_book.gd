class_name RuleBook
extends RefCounted
## Every table of data the game reads, loaded once for many simulated games.

const FOLDER := "res://data/"

var table: RealmTable
var rules: GameRules
var family: FamilyRules
var names: NameLists
var tasks: TaskRules
var buildings: BuildingRules
var flame: FlameRules
var power: PowerRules
var authority: AuthorityRules
var events: EventRules
var chapter: ChapterRules
var errors: PackedStringArray = []


static func load_all(folder: String = FOLDER) -> RuleBook:
	var book := RuleBook.new()
	book.table = RealmTable.load_from_file(folder + "mortal_plane.json")
	book.rules = GameRules.load_from_file(folder + "rules.json")
	book.family = FamilyRules.load_from_file(folder + "family.json")
	book.names = NameLists.load_from_file(folder + "names.json")
	book.tasks = TaskRules.load_from_file(folder + "tasks.json")
	book.buildings = BuildingRules.load_from_file(folder + "buildings.json")
	book.flame = FlameRules.load_from_file(folder + "flame.json")
	book.power = PowerRules.load_from_file(folder + "power.json")
	book.authority = AuthorityRules.load_from_file(folder + "authority.json")
	book.events = EventRules.load_from_file(folder + "events.json")
	book.chapter = ChapterRules.load_from_file(folder + "chapter.json")
	book.errors = book.table.errors + book.rules.errors + book.family.errors + book.names.errors + book.tasks.errors + book.buildings.errors + book.flame.errors + book.power.errors + book.authority.errors + book.events.errors + book.chapter.errors
	return book


## A game of its own over these tables, with nothing written to disk.
func new_game(clock: Clock, dice: Dice, family_dice: Dice, event_dice: Dice, pace_dice: Dice, tide_dice: Dice) -> Game:
	var game := Game.new(table, rules, family, names, tasks, buildings, flame, power, authority, events, chapter, NullStore.new(), clock, dice, family_dice)
	game.event_dice = event_dice
	game.pace_dice = pace_dice
	game.tide_dice = tide_dice
	return game
