class_name ValleyEvents
extends RefCounted
## The day to day of the valley: things that happen and wait for the player
## to decide. Nothing here has a deadline or resolves by itself.
##
## An event appears every few hours of counted time, never more than a few
## waiting at once, and never one of the latest again.

const HOUR := 3600.0

## Keeps the dealing within its bounds, when given.
var elders: Elders
## Knows what a stage costs, for the finds that complete one.
var cultivation: Cultivation
var rules: EventRules

var _flames: Flames
var _injuries: Injuries
var _power: PowerRules
var _dice: Dice


func _init(event_rules: EventRules, flames: Flames, injuries: Injuries, power: PowerRules, dice: Dice) -> void:
	rules = event_rules
	_flames = flames
	_injuries = injuries
	_power = power
	_dice = dice


## Lets [param seconds] of counted time pass. Returns how many events appeared.
func advance(state: GameState, seconds: float, open: bool) -> int:
	if seconds <= 0.0:
		return 0
	state.child_wait_seconds = maxf(state.child_wait_seconds - seconds, 0.0)
	drop_stale(state)
	if not open:
		return 0
	if state.event_seconds_left < 0.0:
		state.event_seconds_left = _roll_wait()
	var appeared := 0
	var left := seconds
	while left > 0.0:
		if state.event_seconds_left > left:
			state.event_seconds_left -= left
			break
		left -= state.event_seconds_left
		# With the queue full no event comes: the wait starts again, so the
		# next one does not jump in the moment the player answers one.
		if state.events.size() >= rules.max_waiting:
			state.event_seconds_left = _roll_wait()
			continue
		if _appear(state):
			appeared += 1
		state.event_seconds_left = _roll_wait()
	return appeared


## Makes that event appear now, if it can. For tests and development.
func force(state: GameState, kind: String) -> bool:
	var event := _make(kind, state)
	if event == null:
		return false
	state.events.append(event)
	return true


## Development: one of the events that could come now appears at once, as
## if its wait were over. False when none can (or two already wait).
func bring(state: GameState) -> bool:
	if state.events.size() >= rules.max_waiting:
		return false
	return _appear(state)


## Chance that the next event is a rare find, when one can come.
func rare_chance(state: GameState) -> float:
	# How far along the realm the player stands, not the whole path.
	var along := clampf(float(state.character.stage - 1) / float(RealmDef.STAGES_PER_REALM - 1), 0.0, 1.0)
	return lerpf(rules.rare_chance_first_stage, rules.rare_chance_last_stage, along)


## Takes away the waiting events that no longer make sense: one about a
## relative who left the family, the Shen offer once the debt is gone, or a
## cave nobody can use any more.
func drop_stale(state: GameState) -> void:
	for index in range(state.events.size() - 1, -1, -1):
		if _is_stale(state.events[index], state):
			state.events.remove_at(index)


func title(event: PendingEvent, state: GameState) -> String:
	return _fill(rules.title(event.kind), _names(event, state))


func text(event: PendingEvent, state: GameState) -> String:
	return _fill(rules.text(event.kind), _names(event, state))


## What the player can answer, in the order it is shown.
func options(event: PendingEvent, state: GameState) -> Array[EventOption]:
	var names := _names(event, state)
	var list: Array[EventOption] = []
	match event.kind:
		"beast":
			for member in state.family:
				if member.cultivates and not member.character.is_injured():
					var option := _option(event.kind, "send", [member.character.name])
					option.member_id = member.id
					option.chance = _beast_chance(member, state)
					list.append(option)
			list.append(_option(event.kind, "refuse", names))
		"herb_dispute":
			var order: Array[String] = ["right", "wrong"]
			if event.marks.has("swap"):
				order.reverse()
			for key in order:
				list.append(_option(event.kind, key, names))
			var split := _option(event.kind, "split", names)
			_needs(split, "hierbas", state.herbs, rules.number(event.kind, "split_herbs"))
			list.append(split)
		"merchant":
			var sell := _option(event.kind, "sell", names)
			_needs(sell, "hierbas", state.herbs, rules.number(event.kind, "herbs_per_stone"))
			if event.marks.has("sell"):
				_refuse(sell, "Ya le vendiste hierbas.")
			var buy := _option(event.kind, "buy", names)
			_needs(buy, "piedras", state.stones, rules.number(event.kind, "pill_cost"))
			if event.marks.has("buy"):
				_refuse(buy, "Ya le compraste su píldora.")
			list.append(sell)
			list.append(buy)
			list.append(_option(event.kind, "leave", names))
		_:
			for key: String in rules.option_keys(event.kind):
				list.append(_option(event.kind, key, names))
	match event.kind:
		"vein_crack":
			_needs(list[0], "piedras", state.stones, rules.number(event.kind, "repair_stones"))
		"wanderer":
			_needs(list[0], "hierbas", state.herbs, rules.number(event.kind, "herbs"))
		"sick_child":
			_needs(list[0], "hierbas", state.herbs, rules.number(event.kind, "herbs"))
			_needs(list[1], "hierbas", state.herbs, rules.number(event.kind, "herbs"))
		"hidden_cave":
			if not _can_complete(state.character):
				_refuse(list[0], "Tu etapa ya está completa: solo una ruptura te lleva más allá.")
			var relative := _subject(event, 0, state)
			if relative == null or not _can_complete(relative.character):
				_refuse(list[1], "Su etapa ya está completa: solo una ruptura le lleva más allá.")
		"awakening":
			_needs(list[0], "hierbas", state.herbs, rules.number(event.kind, "herbs"))
		"master":
			_needs(list[0], "piedras", state.stones, rules.number(event.kind, "stones"))
			_needs(list[1], "piedras", state.stones, rules.number(event.kind, "stones"))
		"collapse":
			_needs(list[0], "piedras", state.stones, rules.number(event.kind, "stones"))
	# Every option left to chance says how likely it is to turn out well.
	for option in list:
		var chance := _good_chance(event.kind, option.key)
		if chance >= 0.0:
			option.chance = chance
	return list


## Answers the event at that place of the queue with that option. Returns
## what happened, in words, or "" when the answer cannot be given.
func choose(state: GameState, event_index: int, option_index: int, today: String) -> String:
	if event_index < 0 or event_index >= state.events.size():
		return ""
	var event := state.events[event_index]
	if _is_stale(event, state):
		return ""
	var list := options(event, state)
	if option_index < 0 or option_index >= list.size() or not list[option_index].enabled:
		return ""
	var option := list[option_index]
	var outcome := _resolve(event, option, state, today)
	# The merchant stays until the player lets him go.
	var stays := event.kind == "merchant" and option.key != "leave"
	if stays:
		event.marks.append(option.key)
	else:
		state.events.remove_at(event_index)
		state.recent_events.append(event.kind)
		while state.recent_events.size() > rules.no_repeat_last:
			state.recent_events.pop_front()
	return outcome


func _resolve(event: PendingEvent, option: EventOption, state: GameState, today: String) -> String:
	var kind := event.kind
	var names := _names(event, state)
	var first := _subject(event, 0, state)
	var second := _subject(event, 1, state)
	var result := "done"
	match [kind, option.key]:
		["overtraining", "let"]:
			_flame(first, rules.number(kind, "flame_gain"), today)
			result = "ok"
			if first != null and _dice.roll() < rules.number(kind, "injury_chance"):
				_injuries.injure(first.character)
				result = "hurt"
		["overtraining", "rest"]:
			if first != null:
				var loss := rules.number(kind, "flame_loss")
				if first.has_trait(FamilyMember.Trait.RECKLESS):
					loss = rules.number(kind, "flame_loss_reckless")
				elif first.has_trait(FamilyMember.Trait.PRUDENT):
					loss = 0.0
				_flame(first, -loss, today)
				_loyalty(first, rules.number(kind, "loyalty_gain"))
		["herb_dispute", "right"]:
			_deal(state, rules.number(kind, "dealing_fair"))
			state.good_events += 1
			_loyalty(first, rules.number(kind, "right_loyalty"))
			_flame(first, rules.number(kind, "right_flame"), today)
			_loyalty(second, -rules.number(kind, "wrong_loyalty"))
		["herb_dispute", "wrong"]:
			_deal(state, -rules.number(kind, "dealing_unfair"))
			_loyalty(first, -rules.number(kind, "wronged_loyalty"))
			_flame(first, -rules.number(kind, "wronged_flame") * _pride(first), today)
		["herb_dispute", "split"]:
			state.herbs -= rules.number(kind, "split_herbs")
		["beast", "send"]:
			var sent := state.member(option.member_id)
			names = [sent.character.name]
			if _dice.roll() < option.chance:
				state.herbs += rules.number(kind, "herbs_gift")
				state.good_events += 1
				result = "ok"
			else:
				_injuries.injure(sent.character)
				result = "hurt"
		["merchant", "sell"]:
			var per_stone := rules.number(kind, "herbs_per_stone")
			var stones := floorf(minf(state.herbs, rules.number(kind, "max_herbs")) / per_stone)
			state.herbs -= stones * per_stone
			state.stones += stones
		["merchant", "buy"]:
			state.stones -= rules.number(kind, "pill_cost")
			state.support_pills += 1
		["child_seven", "measure"]:
			if first != null:
				first.role = FamilyMember.Role.YOUTH
				first.cultivates = true
				first.talent_known = true
				first.task = FamilyMember.Task.CULTIVATE
				first.character.realm_order = 1
				first.character.stage = 1
				first.character.qi = 0.0
				state.measured_child = first.id
			state.done_events.append(kind)
		["child_seven", "hide"]:
			state.child_wait_seconds = rules.number(kind, "hide_hours") * HOUR
		["shen_offer", "accept"]:
			var cut := rules.number(kind, "debt_cut")
			if first != null and first.character.talent >= Character.Talent.PURE:
				cut = rules.number(kind, "debt_cut_pure")
			state.debt = maxf(state.debt - cut, 0.0)
			state.family.erase(first)
			_deal(state, -rules.number(kind, "dealing_unfair"))
			for member in state.family:
				_loyalty(member, -rules.number(kind, "loyalty_loss"))
				_flame(member, -rules.number(kind, "flame_loss") * _pride(member), today)
			state.done_events.append(kind)
		["shen_offer", "reject"]:
			_deal(state, rules.number(kind, "dealing_fair"))
			state.good_events += 1
			for member in state.family:
				_loyalty(member, rules.number(kind, "loyalty_gain"))
			state.done_events.append(kind)
		["vein_crack", "repair"]:
			state.stones -= rules.number(kind, "repair_stones")
		["vein_crack", "leave"]:
			result = "ok"
			if _dice.roll() < rules.number(kind, "worse_chance"):
				state.stones = maxf(state.stones - rules.number(kind, "loss_stones"), 0.0)
				result = "bad"
		["herb_thief", "forgive"]:
			state.herbs = maxf(state.herbs - rules.number(kind, "herbs"), 0.0)
			_deal(state, rules.number(kind, "dealing_fair"))
		["herb_thief", "punish"]:
			_deal(state, -rules.number(kind, "dealing_unfair"))
		["youth_duel", "allow"]:
			# Power decides, with some luck: whoever is stronger wins more
			# often, not always.
			var winner := first
			var loser := second
			if first == null or (second != null and _dice.roll() >= _power.contest_chance(first.character, second.character)):
				winner = second
				loser = first
			names = [_name(winner), _name(loser)]
			_flame(winner, rules.number(kind, "winner_flame"), today)
			_flame(loser, -rules.number(kind, "loser_flame"), today)
			result = "ok"
			if loser != null and _dice.roll() < rules.number(kind, "injury_chance"):
				_injuries.injure(loser.character)
				result = "hurt"
		["youth_duel", "forbid"]:
			_loyalty(first, -rules.number(kind, "loyalty_loss"))
			_loyalty(second, -rules.number(kind, "loyalty_loss"))
		["blight", "burn"]:
			state.herbs = maxf(state.herbs - rules.number(kind, "burn_herbs"), 0.0)
		["blight", "save"]:
			result = "ok"
			if _dice.roll() < rules.number(kind, "spread_chance"):
				state.herbs = maxf(state.herbs - rules.number(kind, "spread_herbs"), 0.0)
				result = "bad"
		["wanderer", "host"]:
			state.herbs -= rules.number(kind, "herbs")
			result = "bad"
			if first != null and _dice.roll() < rules.number(kind, "teach_chance"):
				_flame(first, rules.number(kind, "flame_gain"), today)
				result = "ok"
		["sick_child", "give"]:
			state.herbs -= rules.number(kind, "herbs")
			_deal(state, rules.number(kind, "dealing_fair"))
			for member in state.family:
				_loyalty(member, rules.number(kind, "loyalty_gain"))
		["sick_child", "sell"]:
			state.herbs -= rules.number(kind, "herbs")
			state.stones += rules.number(kind, "stones")
			_deal(state, -rules.number(kind, "dealing_unfair"))
		["hidden_cave", "go"]:
			_complete_stage(state.character)
		["hidden_cave", "send"]:
			if first != null:
				_complete_stage(first.character)
		["old_herb", "eat"]:
			state.character.flame += rules.number(kind, "flame")
		["old_herb", "give"]:
			_flame(first, rules.number(kind, "flame"), today)
		["old_herb", "sell"]:
			state.stones += rules.number(kind, "stones")
		["awakening", "nurture"]:
			state.herbs -= rules.number(kind, "herbs")
			_awaken(first)
		["awakening", "leave"]:
			result = "bad"
			if _dice.roll() < rules.number(kind, "take_chance"):
				_awaken(first)
				result = "ok"
		["master", "family"]:
			state.stones -= rules.number(kind, "stones")
			for member in state.family:
				if member.cultivates:
					_flame(member, rules.number(kind, "family_flame"), today)
		["master", "player"]:
			state.stones -= rules.number(kind, "stones")
			state.character.flame += rules.number(kind, "player_flame")
		["collapse", "pay"]:
			state.stones -= rules.number(kind, "stones")
		["collapse", "dig"]:
			result = "ok"
			if first != null and _dice.roll() >= rules.number(kind, "dig_chance"):
				_injuries.injure(first.character)
				result = "hurt"
	if EventRules.RARE_KINDS.has(kind) and not state.done_events.has(kind):
		state.done_events.append(kind)
	return _fill(rules.result(kind, option.key, result), names)


# Tries to make an event appear. False when none can right now.
# A rare find comes, when one is ready, as often as [method rare_chance] says.
func _appear(state: GameState) -> bool:
	var ready: Array[PendingEvent] = []
	var rare: Array[PendingEvent] = []
	for kind in EventRules.KINDS:
		if state.recent_events.has(kind) or _is_waiting(kind, state):
			continue
		var event := _make(kind, state)
		if event == null:
			continue
		if EventRules.RARE_KINDS.has(kind):
			rare.append(event)
		else:
			ready.append(event)
	if not rare.is_empty() and _dice.roll() < rare_chance(state):
		ready = rare
	if ready.is_empty():
		return false
	state.events.append(ready[mini(int(_dice.roll() * ready.size()), ready.size() - 1)])
	return true


# The event of that kind with its subjects chosen, or null when its
# conditions are not met.
func _make(kind: String, state: GameState) -> PendingEvent:
	if not EventRules.KINDS.has(kind) or state.done_events.has(kind):
		return null
	var event := PendingEvent.new()
	event.kind = kind
	var youths := _cultivating(state, FamilyMember.Role.YOUTH)
	match kind:
		"overtraining", "wanderer":
			if youths.is_empty() or (kind == "wanderer" and state.herbs < rules.number(kind, "herbs")):
				return null
			event.subjects = [_pick(youths).id]
		"herb_dispute":
			var adults: Array[FamilyMember] = []
			for member in state.family:
				if member.role == FamilyMember.Role.ADULT:
					adults.append(member)
			if adults.size() < 2:
				return null
			var right := _pick(adults)
			adults.erase(right)
			event.subjects = [right.id, _pick(adults).id]
			if _dice.roll() < 0.5:
				event.marks.append("swap")
		"youth_duel":
			if youths.size() < 2:
				return null
			var one := _pick(youths)
			youths.erase(one)
			event.subjects = [one.id, _pick(youths).id]
		"child_seven":
			var child := _child(state)
			if child == null or state.child_wait_seconds > 0.0 or Unlocks.peak_of(state) < rules.number(kind, "from_stage"):
				return null
			event.subjects = [child.id]
		"shen_offer":
			if state.member(state.measured_child) == null or state.debt <= 0.0:
				return null
			event.subjects = [state.measured_child]
		"vein_crack":
			if Unlocks.peak_of(state) < rules.number(kind, "from_stage"):
				return null
		"herb_thief":
			if state.herbs < rules.number(kind, "herbs"):
				return null
		"blight":
			if state.herbs < rules.number(kind, "burn_herbs"):
				return null
		"sick_child":
			if state.herbs < rules.number(kind, "herbs"):
				return null
	if EventRules.RARE_KINDS.has(kind):
		if Unlocks.peak_of(state) < rules.number(kind, "from_stage"):
			return null
		var candidates: Array[FamilyMember] = []
		for member in state.family:
			if _fits_rare(kind, member):
				candidates.append(member)
		if kind != "master":
			if candidates.is_empty():
				return null
			event.subjects = [_pick(candidates).id]
	return event


# Who a rare find can be about.
func _fits_rare(kind: String, member: FamilyMember) -> bool:
	if not member.cultivates:
		return false
	match kind:
		"hidden_cave":
			return _can_complete(member.character)
		"awakening":
			return member.talent_known and member.character.talent <= Character.Talent.COMMON
		"collapse":
			return member.task == FamilyMember.Task.VEIN
	return true


# True when the character has a stage of this realm left to complete.
func _can_complete(character: Character) -> bool:
	return cultivation != null and cultivation.stage_cost(character) > 0 and not cultivation.is_at_realm_peak(character)


# Fills the stage in progress: it rises with the next moment of time.
func _complete_stage(character: Character) -> void:
	if not _can_complete(character):
		return
	var gift := cultivation.stage_cost(character) - character.qi
	# The gift takes the share of solid qi already gathered: it neither
	# thins the foundation nor builds it.
	if character.realm_qi_total > 0.0:
		character.realm_qi_solid += gift * character.realm_qi_solid / character.realm_qi_total
	character.qi += gift
	character.realm_qi_total += gift
	# Rounding can leave the solid part a hair above the whole: never let it.
	character.realm_qi_solid = minf(character.realm_qi_solid, character.realm_qi_total)


func _awaken(member: FamilyMember) -> void:
	if member != null:
		member.character.talent = mini(member.character.talent + 1, Character.Talent.CELESTIAL) as Character.Talent


func _beast_chance(member: FamilyMember, state: GameState) -> float:
	var kind := "beast"
	var strong := _power.power_of(member.character) >= rules.number(kind, "strong_from_marks")
	var chance := rules.number(kind, "chance_strong") if strong else rules.number(kind, "chance_weak")
	chance += rules.number(kind, "per_guard") * state.count_on(FamilyMember.Task.GUARD)
	return minf(chance, rules.number(kind, "max_chance"))


# The option asks for that much of something: short of it, it is switched
# off and says how much is missing.
func _needs(option: EventOption, what: String, have: float, need: float) -> void:
	if have < need:
		_refuse(option, "Faltan %s: tienes %d de %d." % [what, floori(have), ceili(need)])


func _refuse(option: EventOption, why: String) -> void:
	option.enabled = false
	option.why = why


func _option(kind: String, key: String, names: Array[String]) -> EventOption:
	var option := EventOption.new()
	option.key = key
	option.label = _fill(rules.label(kind, key), names)
	option.stake = _fill(rules.stake(kind, key), names)
	return option


func _is_waiting(kind: String, state: GameState) -> bool:
	for event in state.events:
		if event.kind == kind:
			return true
	return false


func _cultivating(state: GameState, role: FamilyMember.Role) -> Array[FamilyMember]:
	var list: Array[FamilyMember] = []
	for member in state.family:
		if member.role == role and member.cultivates and member.task == FamilyMember.Task.CULTIVATE and not member.character.is_injured():
			list.append(member)
	return list


func _child(state: GameState) -> FamilyMember:
	for member in state.family:
		if member.role == FamilyMember.Role.CHILD and not member.cultivates:
			return member
	return null


# Chance that an option left to chance turns out well, or -1 for an option
# with no chance in it (the beast works its own out, by who is sent).
func _good_chance(kind: String, key: String) -> float:
	match [kind, key]:
		["overtraining", "let"], ["youth_duel", "allow"]:
			return 1.0 - rules.number(kind, "injury_chance")
		["vein_crack", "leave"]:
			return 1.0 - rules.number(kind, "worse_chance")
		["blight", "save"]:
			return 1.0 - rules.number(kind, "spread_chance")
		["wanderer", "host"]:
			return rules.number(kind, "teach_chance")
		["awakening", "leave"]:
			return rules.number(kind, "take_chance")
		["collapse", "dig"]:
			return rules.number(kind, "dig_chance")
	return -1.0


func _is_stale(event: PendingEvent, state: GameState) -> bool:
	for id in event.subjects:
		if state.member(id) == null:
			return true
	# A cave nobody can use any more would wait forever with no answer.
	if event.kind == "hidden_cave":
		var relative := _subject(event, 0, state)
		return not _can_complete(state.character) and (relative == null or not _can_complete(relative.character))
	return event.kind == "shen_offer" and state.debt <= 0.0


func _pick(list: Array[FamilyMember]) -> FamilyMember:
	return list[mini(int(_dice.roll() * list.size()), list.size() - 1)]


func _subject(event: PendingEvent, place: int, state: GameState) -> FamilyMember:
	return state.member(event.subjects[place]) if place < event.subjects.size() else null


func _names(event: PendingEvent, state: GameState) -> Array[String]:
	var names: Array[String] = []
	for id in event.subjects:
		names.append(_name(state.member(id)))
	return names


func _name(member: FamilyMember) -> String:
	return member.character.name if member != null else "alguien"


func _fill(template: String, names: Array[String]) -> String:
	var filled := template
	if names.size() > 0:
		filled = filled.replace("{a}", names[0])
	if names.size() > 1:
		filled = filled.replace("{b}", names[1])
	return filled


func _roll_wait() -> float:
	return rules.seconds_between_lowest + (rules.seconds_between_highest - rules.seconds_between_lowest) * _dice.roll()


func _flame(member: FamilyMember, amount: float, today: String) -> void:
	if member != null and amount != 0.0:
		_flames.event(member, amount, today)


func _loyalty(member: FamilyMember, change: float) -> void:
	if member != null:
		member.change_loyalty(change)


func _deal(state: GameState, change: float) -> void:
	if elders != null:
		elders.change_dealing(state, change)
	else:
		state.dealing = maxf(state.dealing + change, 0.0)


# The proud take an unfair decision twice as hard.
func _pride(member: FamilyMember) -> float:
	return 2.0 if member != null and member.has_trait(FamilyMember.Trait.PROUD) else 1.0
