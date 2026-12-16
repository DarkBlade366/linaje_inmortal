class_name Chapter
extends RefCounted
## The story of the first chapter as far as it changes the game: the
## moments that come with the stages, the stream the Shen divert, the debt
## and the duel with their heir.
##
## Nothing here runs on a deadline: every matter waits for the player.

## Why something could not be done.
enum Refusal { NONE, CLOSED, NOT_NOW, NOT_ENOUGH_STONES, NOTHING_OWED, NOTHING_TO_RECOVER }
## The duel the player can ask of the heir right now.
enum Duel { NONE, FOR_THE_DEBT, REVENGE }
## The realm the heir of the Shen stands in (ninth stage).
const HEIR_REALM := 1

var rules: ChapterRules

var _power: PowerRules
var _elders: Elders
var _injuries: Injuries


func _init(chapter_rules: ChapterRules, power: PowerRules, elders: Elders, injuries: Injuries) -> void:
	rules = chapter_rules
	_power = power
	_elders = elders
	_injuries = injuries


## Brings the moments the player has reached. Each comes once: it is noted
## as seen and waits, unread, for the screen to tell it. Returns how many came.
func advance(state: GameState) -> int:
	var came := 0
	var peak := Unlocks.peak_of(state)
	for id in ChapterRules.STAGED_MOMENTS:
		if peak >= rules.moment_stages[id] and not state.story_seen.has(id):
			_bring(state, id)
			came += 1
			if id == ChapterRules.MOMENT_STREAM and state.stream == ChapterRules.Stream.NONE:
				state.stream = ChapterRules.Stream.DIVERTED
	if is_closed(state) and not state.story_seen.has(ChapterRules.MOMENT_END):
		_bring(state, ChapterRules.MOMENT_END)
		came += 1
	return came


## The chapter closes when the matter of the Shen is settled and the player
## has left the first realm.
func is_closed(state: GameState) -> bool:
	return state.shen_settled and state.character.realm_order > 1


## The screen told that moment.
func read(state: GameState, id: String) -> void:
	state.story_unread.erase(id)


# --- the stream ---------------------------------------------------------------

func stream_is_cut(state: GameState) -> bool:
	return state.stream == ChapterRules.Stream.DIVERTED or state.stream == ChapterRules.Stream.DIGGING


## Why the player cannot answer the diverted stream right now, if so.
func stream_refusal(state: GameState) -> Refusal:
	return Refusal.NONE if state.stream == ChapterRules.Stream.DIVERTED else Refusal.NOT_NOW


## Pays the Shen to open the dam: the water is back at once.
func pay_stream(state: GameState) -> Refusal:
	var refusal := stream_refusal(state)
	if refusal != Refusal.NONE:
		return refusal
	if state.stones < rules.stream_pay_stones:
		return Refusal.NOT_ENOUGH_STONES
	state.stones -= rules.stream_pay_stones
	state.stream = ChapterRules.Stream.RESOLVED
	return Refusal.NONE


## Starts another channel from the high spring: no cost and no risk, but
## the fields stay short of water until it is dug.
func dig_stream(state: GameState) -> Refusal:
	var refusal := stream_refusal(state)
	if refusal != Refusal.NONE:
		return refusal
	state.stream = ChapterRules.Stream.DIGGING
	state.stream_seconds_left = rules.stream_dig_seconds
	return Refusal.NONE


## The player's chance of making the Shen open the dam by standing before
## it: their own power, plus a share for each relative on guard.
func stream_chance(state: GameState) -> DuelChance:
	var chance := _own(state)
	chance.guards = state.count_on(FamilyMember.Task.GUARD)
	chance.guards_bonus = rules.stream_guard_power * chance.guards
	chance.rival_power = rules.stream_shen_marks
	return _total(chance)


## Stands before the dam. Won: the water is back and the family remembers
## it. Lost: the player is injured and the dam stays; it can be tried again.
func face_shen(state: GameState, dice: Dice) -> DuelResult:
	var result := DuelResult.new()
	result.refusal = stream_refusal(state)
	if not result.was_fought():
		return result
	result.chance = stream_chance(state)
	result.won = dice.roll() < result.chance.total
	if result.won:
		state.stream = ChapterRules.Stream.RESOLVED
		_elders.change_dealing(state, rules.stream_dealing_gain)
	else:
		result.injury = _injuries.injure(state.character)
	return result


## Counted time passes for the channel being dug.
func advance_dig(state: GameState, seconds: float) -> void:
	if state.stream != ChapterRules.Stream.DIGGING or seconds <= 0.0:
		return
	state.stream_seconds_left -= seconds
	if state.stream_seconds_left <= FamilyCultivation.EPSILON:
		state.stream_seconds_left = 0.0
		state.stream = ChapterRules.Stream.RESOLVED


# --- the debt -----------------------------------------------------------------

## Why that many stones cannot be paid towards the debt, if so. Zero or
## less asks for all that is left.
func debt_refusal(state: GameState, amount: float) -> Refusal:
	if state.debt <= 0.0:
		return Refusal.NOTHING_OWED
	return Refusal.NONE if state.stones >= _part(state, amount) else Refusal.NOT_ENOUGH_STONES


## Pays that many stones towards the debt, never more than is owed. Paying
## it all settles the matter of the Shen.
func pay_debt(state: GameState, amount: float) -> Refusal:
	var refusal := debt_refusal(state, amount)
	if refusal != Refusal.NONE:
		return refusal
	var part := _part(state, amount)
	state.stones -= part
	state.debt -= part
	state.debt_paid += part
	settle_if_paid(state)
	return Refusal.NONE


## A debt that reached zero, however it did, settles the matter.
func settle_if_paid(state: GameState) -> void:
	if state.debt <= 0.0:
		state.debt = 0.0
		state.shen_settled = true


# --- the duel -----------------------------------------------------------------

## The duel the player can ask of the heir: for the debt while it stands,
## or to take back what was paid. None before the heir has come.
func duel_kind(state: GameState) -> Duel:
	if not state.story_seen.has(ChapterRules.MOMENT_DEMAND):
		return Duel.NONE
	# The heir stands in the first realm: past it, he no longer measures
	# himself against the player (the lock of the realm would make it a sure
	# thing). The debt can still be paid.
	if outgrew_heir(state):
		return Duel.NONE
	if not state.shen_settled:
		return Duel.FOR_THE_DEBT
	# Who won the duel for the debt has nothing left to take back.
	if state.debt_paid > 0.0 and not state.revenge_won and not state.duel_won:
		return Duel.REVENGE
	return Duel.NONE


## True once the player stands above the heir's realm.
func outgrew_heir(state: GameState) -> bool:
	return state.character.realm_order > HEIR_REALM


## The chance against the heir: a bath still running and an uncle who
## obeys, standing as second, each add to the player's power.
func duel_chance(state: GameState) -> DuelChance:
	var chance := _own(state)
	if state.bath_seconds_left > 0.0:
		chance.bath_bonus = rules.duel_bath_power
	if has_sponsor(state):
		chance.sponsor_bonus = rules.duel_sponsor_power
	chance.rival_power = rules.heir_marks
	return _total(chance)


## True when an uncle obeys the player and can stand as their second.
func has_sponsor(state: GameState) -> bool:
	for member in state.family:
		if member.role == FamilyMember.Role.UNCLE and _elders.standing(member, state) == Elders.Standing.OBEYS:
			return true
	return false


## Fights the heir. For the debt: winning clears it, losing injures the
## player and makes it grow. In revenge: winning brings back every stone
## paid, losing only injures.
func duel(state: GameState, dice: Dice) -> DuelResult:
	var result := DuelResult.new()
	result.kind = duel_kind(state)
	if result.kind == Duel.NONE:
		result.refusal = Refusal.NOT_NOW if state.story_seen.has(ChapterRules.MOMENT_DEMAND) else Refusal.CLOSED
		if result.refusal == Refusal.NOT_NOW and state.shen_settled and state.debt_paid <= 0.0 and not state.duel_won:
			result.refusal = Refusal.NOTHING_TO_RECOVER
		return result
	result.chance = duel_chance(state)
	result.won = dice.roll() < result.chance.total
	if not result.won:
		result.injury = _injuries.injure(state.character)
		if result.kind == Duel.FOR_THE_DEBT:
			result.debt_added = rules.duel_loss_debt
			state.debt += result.debt_added
		return result
	if result.kind == Duel.FOR_THE_DEBT:
		state.debt = 0.0
		state.shen_settled = true
		state.duel_won = true
	else:
		result.stones_back = state.debt_paid
		state.stones += result.stones_back
		state.revenge_won = true
	return result


func _bring(state: GameState, id: String) -> void:
	state.story_seen.append(id)
	state.story_unread.append(id)


func _part(state: GameState, amount: float) -> float:
	return state.debt if amount <= 0.0 else minf(amount, state.debt)


func _own(state: GameState) -> DuelChance:
	var chance := DuelChance.new()
	chance.own_power = _power.power_of(state.character)
	chance.injured = state.character.is_injured()
	return chance


func _total(chance: DuelChance) -> DuelChance:
	chance.power = chance.own_power * (1.0 + chance.bath_bonus + chance.sponsor_bonus + chance.guards_bonus)
	chance.total = rules.chance_against(chance.power, chance.rival_power)
	return chance
