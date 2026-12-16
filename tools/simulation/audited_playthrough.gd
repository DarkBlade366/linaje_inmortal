class_name AuditedPlaythrough
extends Playthrough
## A [Playthrough] under a [Realm1Watch], whose every save is read back by a
## [CheckingStore]. With [member reload_each_stage] the game is also closed
## and opened again from its own save each time the player reaches a stage,
## and goes on from there, the way a phone would.

var watch: Realm1Watch
var store: CheckingStore
var reload_each_stage: bool = false
## Times the game was opened again from its save, and what failed doing it.
var reloads: int = 0
var reload_problems: PackedStringArray = []

var _book: RuleBook
var _reloaded_at: int = 0


func _init(book: RuleBook, profile: PlayerProfile, seed_number: int, reload: bool = false) -> void:
	super(book, profile, seed_number)
	_book = book
	reload_each_stage = reload
	# The game the playthrough began is opened again from its first save,
	# into a store that checks every save from here on.
	store = CheckingStore.new()
	store.last_text = JSON.stringify(store.codec().encode(game.state), "", true, true)
	_swap_game()
	watch = Realm1Watch.new(game, book)
	player.before_duel = func() -> void: watch.before_duel(_hours())


func _note() -> void:
	super()
	if watch == null:
		return
	watch.look(_hours())
	var progress := Unlocks.progress_of(game.state.character)
	if reload_each_stage and progress != _reloaded_at:
		_reloaded_at = progress
		game.save_now()
		_swap_game()


# A new game over the same tables, clock and dice, loaded from the last save.
func _swap_game() -> void:
	var old := game
	var fresh := Game.new(_book.table, _book.rules, _book.family, _book.names, _book.tasks, _book.buildings, _book.flame, _book.power, _book.authority, _book.events, _book.chapter, store, clock, old._dice, old.kin_dice)
	fresh.event_dice = old.event_dice
	fresh.pace_dice = old.pace_dice
	fresh.tide_dice = old.tide_dice
	var report := fresh.start()
	if report.status != StartReport.Status.CONTINUED:
		reload_problems.append("reload at hour %.2f: status %s, %s" % [_hours(), StartReport.Status.keys()[report.status], "; ".join(report.problems)])
		return
	reloads += 1
	game = fresh
	player.game = fresh
	if watch != null:
		watch.follow(fresh)
