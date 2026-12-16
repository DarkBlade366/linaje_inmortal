class_name AutoPlayer
extends RefCounted
## Plays the game the way a sensible person of a given profile would: it only
## does what the screens let a player do, through [Game], and writes down
## what it did.

const WORK_ORDER: Array[FamilyMember.Role] = [FamilyMember.Role.ADULT, FamilyMember.Role.UNCLE, FamilyMember.Role.YOUTH]
## Answers tried in order for each event; the first one that can be given wins.
const ANSWERS: Dictionary[String, Array] = {
	"overtraining": ["rest", "let"],
	"herb_dispute": ["right", "split", "wrong"],
	"child_seven": ["measure", "hide"],
	"shen_offer": ["reject", "accept"],
	"vein_crack": ["repair", "leave"],
	"herb_thief": ["forgive", "punish"],
	"youth_duel": ["allow", "forbid"],
	"blight": ["burn", "save"],
	"wanderer": ["host", "refuse"],
	"sick_child": ["give", "refuse", "sell"],
	"hidden_cave": ["go", "send"],
	"old_herb": ["eat", "sell", "give"],
	"awakening": ["nurture", "leave"],
	"master": ["player", "family", "refuse"],
	"collapse": ["pay", "dig"],
}
const BEAST_MIN_CHANCE := 0.8
const GOOD_OFFSET := 0.2

var game: Game
var profile: PlayerProfile
var result: PlaythroughResult

## Called right before every attempt to break through, so whoever keeps the
## record sees the peak even when it was filled in the same look (an event
## that gives qi, say) and left behind at once.
var before_breakthrough: Callable = Callable()
## Called right before every duel with the heir, so a watch can see the
## chance as it stands (a bath running, a sponsor).
var before_duel: Callable = Callable()

var _skill: Dice
var _next_building: int = 0
var _asked: Dictionary[int, bool] = {}


func _init(played: Game, how: PlayerProfile, written: PlaythroughResult, skill: Dice) -> void:
	game = played
	profile = how
	result = written
	_skill = skill


## Everything a player does when they look at the game.
func decide() -> void:
	_read_moments()
	_answer_events()
	_solve_stream()
	_deal_with_elders()
	_recognize()
	_arrange_tasks()
	_heal()
	_build()
	_pay_debt()
	_bathe()
	_duel()
	_break_through()
	_answer_requests()


## One point of the circuit went by.
func beat() -> void:
	var roll := _skill.roll()
	if roll < profile.perfect_share:
		game.session.touch(0.0)
	elif roll < profile.perfect_share + profile.good_share:
		game.session.touch(GOOD_OFFSET)
	else:
		game.session.miss()


## Stones that must not be spent on anything but the player's breakthrough.
func reserve() -> float:
	var state := game.state
	# In the first realm it counts from the highest stage ever reached, so a
	# stage lost to injuries does not free the stones.
	var stage := Unlocks.peak_of(state) if state.character.realm_order == 1 else state.character.stage
	if not _breaks_out_of_this_realm() or stage < 8:
		return 0.0
	return game.breakthrough_cost_stones()


## Roots of mist the player wants before calling the gatherers back: those
## of the profile in the first realm, and later one more than the next
## breakthrough asks for, plus those of the first relative asking for one.
func roots_wanted() -> int:
	if game.state.character.realm_order == 1:
		return profile.roots_wanted
	var wanted := game.breakthrough_cost_roots() + 1 if _breaks_out_of_this_realm() else 0
	var asking := game.breakthrough_requests()
	if not asking.is_empty():
		wanted += game.breakthrough_cost_roots(asking[0].id)
	return wanted


# True when the player means to break through out of the realm they stand in.
func _breaks_out_of_this_realm() -> bool:
	var realm := game.state.character.realm_order
	if not game.has_next_realm():
		return false
	return realm == 1 or realm < profile.until_realm


func _read_moments() -> void:
	for id: String in game.unread_moments().duplicate():
		game.moment_read(id)


func _answer_events() -> void:
	var guard := 0
	while not game.events().is_empty() and guard < 20:
		guard += 1
		var event := game.events()[0]
		match event.kind:
			"merchant":
				_trade()
			"beast":
				_hunt()
			_:
				_answer(ANSWERS.get(event.kind, []))
		result.events_answered += 1
		# Counted once it is answered: one that stays is not counted again.
		if EventRules.RARE_KINDS.has(event.kind) and not game.events().has(event):
			result.rare_finds += 1


# Gives the first answer of the list that can be given; the last option of
# the event when none can.
func _answer(keys: Array) -> void:
	var options := game.event_options(0)
	for key: String in keys:
		for index in range(options.size()):
			if options[index].key == key and options[index].enabled:
				if not game.choose_event(0, index).is_empty():
					return
	game.choose_event(0, options.size() - 1)


func _trade() -> void:
	var state := game.state
	var options := game.event_options(0)
	if options[0].enabled and state.herbs - profile.herbs_kept >= 20.0:
		var before := state.stones
		game.choose_event(0, 0)
		result.stones_from_herbs += state.stones - before
		options = game.event_options(0)
	var free_of_debt := profile.debt == PlayerProfile.Debt.DUEL or state.debt <= 0.0
	if options[1].enabled and free_of_debt and Unlocks.peak_of(state) >= 7 and state.stones - reserve() >= 30.0:
		game.choose_event(0, 1)
	game.choose_event(0, 2)


func _hunt() -> void:
	var options := game.event_options(0)
	var best := -1
	for index in range(options.size()):
		if options[index].key == "send" and (best < 0 or options[index].chance > options[best].chance):
			best = index
	if best >= 0 and options[best].chance >= BEAST_MIN_CHANCE:
		game.choose_event(0, best)
	else:
		game.choose_event(0, options.size() - 1)


func _solve_stream() -> void:
	if game.stream() != ChapterRules.Stream.DIVERTED or game.stream_refusal() != Chapter.Refusal.NONE:
		return
	match profile.stream:
		PlayerProfile.Stream.PAY:
			if game.pay_stream() != Chapter.Refusal.NONE:
				game.dig_stream()
		PlayerProfile.Stream.DIG:
			game.dig_stream()
		PlayerProfile.Stream.FACE:
			if game.state.character.is_injured():
				return
			if not game.face_shen().won:
				game.dig_stream()


func _deal_with_elders() -> void:
	for member in game.state.family:
		if not member.is_elder():
			continue
		if game.talk_refusal(member.id) == Elders.Refusal.NONE:
			game.talk(member.id)
		var pact := game.pact_refusal(member.id)
		if pact == Elders.Refusal.NO_SLOT:
			_free_one(FamilyMember.Task.VEIN)
			pact = game.pact_refusal(member.id)
		if pact == Elders.Refusal.NONE:
			game.make_pact(member.id)


func _recognize() -> void:
	var family := game.state.family
	var count := family.size()
	var start := 0
	for index in range(count):
		if family[index].id == game.state.recognized_member:
			start = index + 1
	for step in range(count):
		var member := family[(start + step) % count]
		if member.cultivates and not member.is_elder() and game.recognition_refusal(member.id) == Flames.Refusal.NONE:
			game.recognize(member.id)
			return


func _arrange_tasks() -> void:
	if not game.is_open(Unlocks.Feature.TASKS):
		return
	var state := game.state
	var in_mountains := profile.mountain_hands if state.roots < roots_wanted() else 0
	while state.count_on(FamilyMember.Task.MOUNTAINS) > in_mountains:
		if not _free_one(FamilyMember.Task.MOUNTAINS):
			break
	_fill(FamilyMember.Task.VEIN, game.task_slots(FamilyMember.Task.VEIN))
	_fill(FamilyMember.Task.FIELDS, game.task_slots(FamilyMember.Task.FIELDS))
	_fill(FamilyMember.Task.MOUNTAINS, in_mountains)


func _fill(task: FamilyMember.Task, wanted: int) -> void:
	var state := game.state
	for member in _hands(task):
		if state.count_on(task) >= wanted:
			return
		game.assign_task(member.id, task)


# Who could take that task, in the order the player would pick them: adults
# before uncles before the young, the poorer roots first.
func _hands(task: FamilyMember.Task) -> Array[FamilyMember]:
	var hands: Array[FamilyMember] = []
	for role in WORK_ORDER:
		var of_role: Array[FamilyMember] = []
		for member in game.state.family:
			if member.role != role or member.task != FamilyMember.Task.CULTIVATE:
				continue
			if task == FamilyMember.Task.MOUNTAINS and member.character.is_injured():
				continue
			if game.task_refusal(member.id, task) == TaskRules.Refusal.NONE:
				of_role.append(member)
		of_role.sort_custom(func(a: FamilyMember, b: FamilyMember) -> bool:
			if a.character.talent != b.character.talent:
				return a.character.talent < b.character.talent
			return a.id < b.id)
		hands.append_array(of_role)
	return hands


# Sends one relative of that task back to cultivate, never breaking a pact.
func _free_one(task: FamilyMember.Task) -> bool:
	for member in game.state.family:
		if member.task == task and not game.would_break_pact(member.id, FamilyMember.Task.CULTIVATE):
			if game.assign_task(member.id, FamilyMember.Task.CULTIVATE) == TaskRules.Refusal.NONE and member.task == FamilyMember.Task.CULTIVATE:
				return true
	return false


func _heal() -> void:
	if game.heal_refusal(Game.PLAYER) == TaskRules.Refusal.NONE:
		game.heal(Game.PLAYER)
	for member in game.state.family:
		if game.state.herbs - profile.herbs_kept < game.heal_cost():
			return
		if game.heal_refusal(member.id) == TaskRules.Refusal.NONE:
			game.heal(member.id)


func _build() -> void:
	var state := game.state
	while _next_building < profile.buildings.size():
		var building := profile.buildings[_next_building]
		var refusal := game.improve_refusal(building)
		if refusal == BuildingRules.Refusal.FINISHED:
			_next_building += 1
			continue
		var cost := game.building_cost(building)
		if refusal != BuildingRules.Refusal.NONE or state.stones - reserve() < cost:
			return
		game.improve(building)
		result.stones_on_buildings += cost
		result.buildings_bought += 1
		_next_building += 1


func _pay_debt() -> void:
	var state := game.state
	# Who meant to fight pays once the heir no longer accepts a duel.
	var must_pay := profile.debt == PlayerProfile.Debt.DUEL and game.outgrew_heir()
	if (profile.debt != PlayerProfile.Debt.PAY and not must_pay) or _next_building < profile.buildings.size():
		return
	while state.debt > 0.0:
		var part := minf(game.debt_installment(), state.debt)
		if state.stones - reserve() < part or game.pay_debt(part) != Chapter.Refusal.NONE:
			return
		result.stones_on_debt += part


func _bathe() -> void:
	if game.state.herbs - profile.herbs_kept >= game.bath_cost() and game.take_bath() == TaskRules.Refusal.NONE:
		result.baths += 1
	# Herbs to spare go to the relatives closest to the peak of the realm.
	var close: Array[FamilyMember] = []
	for member in game.state.family:
		if member.character.realm_order <= maxi(profile.until_realm, 1) and member.character.stage >= 7 and game.bath_refusal(member.id) == TaskRules.Refusal.NONE:
			close.append(member)
	close.sort_custom(func(a: FamilyMember, b: FamilyMember) -> bool: return a.character.stage > b.character.stage)
	for member in close:
		if game.state.herbs - profile.herbs_kept < game.bath_cost():
			return
		if game.bathe(member.id) == TaskRules.Refusal.NONE:
			result.kin_baths += 1


func _duel() -> void:
	var kind := game.duel_kind()
	var wanted := (kind == Chapter.Duel.FOR_THE_DEBT and profile.debt == PlayerProfile.Debt.DUEL) or (kind == Chapter.Duel.REVENGE and profile.revenge)
	if not wanted or game.state.character.is_injured():
		return
	if profile.duel_late and game.state.character.realm_order == 1:
		return
	if result.duels == 0:
		result.duel_chance = game.duel_chance().total
	if before_duel.is_valid():
		before_duel.call()
	var fought := game.duel()
	if fought.was_fought():
		result.duels += 1
		if fought.won:
			result.duels_won += 1


func _break_through() -> void:
	if not _breaks_out_of_this_realm() or game.breakthrough_refusal() != BreakthroughResult.Refusal.NONE:
		return
	if before_breakthrough.is_valid():
		before_breakthrough.call()
	var pills := mini(profile.pills_per_attempt, game.state.support_pills)
	var attempt := game.attempt_breakthrough(pills)
	if not attempt.was_attempted():
		return
	result.attempts += 1
	if result.attempts == 1:
		result.first_attempt_chance = attempt.chance.total
	if attempt.success:
		result.root_forged = attempt.root_forged


# Gives a relative the materials only when the player's own are safe.
func _answer_requests() -> void:
	var state := game.state
	var own := _breaks_out_of_this_realm()
	for member in game.breakthrough_requests():
		_asked[member.id] = true
		var stones_free := state.stones - (game.breakthrough_cost_stones() if own else 0.0)
		var roots_free := state.roots - (game.breakthrough_cost_roots() if own else 0)
		if stones_free < game.breakthrough_cost_stones(member.id) or roots_free < game.breakthrough_cost_roots(member.id):
			continue
		var attempt := game.grant_breakthrough(member.id)
		if attempt.was_attempted() and attempt.success:
			result.kin_breakthroughs += 1
	result.kin_requests = _asked.size()
