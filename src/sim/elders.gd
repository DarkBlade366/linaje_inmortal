class_name Elders
extends RefCounted
## The relatives who are stronger than the player and do not obey just
## because the player heads the family.
##
## Each elder demands a certain authority. The player gets there by raising
## their authority, which counts before everyone, or by lowering what one
## elder demands by dealing with them.

## How an elder answers the player right now.
enum Standing { OBEYS, HALFWAY, REFUSES }
## Why the player could not deal with an elder.
enum Refusal { NONE, CLOSED, NOT_AN_ELDER, ALREADY_TODAY, NOTHING_MORE, NOT_OFFERED, NO_SLOT }

var rules: AuthorityRules


func _init(authority_rules: AuthorityRules) -> void:
	rules = authority_rules


## Says which elder each one is. The uncle who is further along is the one
## who wants the vein. Done once: it never changes afterwards.
func name_elders(family: Array[FamilyMember]) -> void:
	var uncles: Array[FamilyMember] = []
	for member in family:
		if member.elder != FamilyMember.Elder.NONE:
			continue
		if member.role == FamilyMember.Role.GREAT_UNCLE:
			member.elder = FamilyMember.Elder.GREAT_UNCLE
		elif member.role == FamilyMember.Role.UNCLE:
			uncles.append(member)
	uncles.sort_custom(func(a: FamilyMember, b: FamilyMember) -> bool:
		var a_progress := Unlocks.progress_of(a.character)
		var b_progress := Unlocks.progress_of(b.character)
		return a_progress < b_progress or (a_progress == b_progress and a.id < b.id))
	for index in range(uncles.size()):
		uncles[index].elder = FamilyMember.Elder.LOWER_UNCLE if index == 0 else FamilyMember.Elder.HIGHER_UNCLE


## Changes how fairly the family feels dealt with, between 0 and its top: a
## fair act above the top is not stored, so a later unfair one always shows.
func change_dealing(state: GameState, amount: float) -> void:
	state.dealing = clampf(state.dealing + amount, 0.0, rules.dealing_max)


func authority(state: GameState) -> AuthorityReport:
	var report := AuthorityReport.new()
	report.legitimacy = rules.head_lamp + (rules.hall_repaired if state.hall_repaired else 0.0)
	report.legitimacy = minf(report.legitimacy, rules.legitimacy_max)
	report.power = minf(rules.power_per_stage * Unlocks.progress_of(state.character), rules.power_max)
	# Every level built counts, and so does the Hall once it is repaired.
	var built := (state.vein_level - 1) + (state.fields_level - 1) + state.meditation_level + (1 if state.hall_repaired else 0)
	var from_events := minf(rules.per_good_event * state.good_events, rules.max_from_events)
	var from_kin := rules.per_kin_breakthrough * state.kin_breakthroughs
	if state.stream == ChapterRules.Stream.RESOLVED:
		from_kin += rules.stream_resolved
	if state.shen_settled:
		from_kin += rules.shen_settled
	report.achievements = minf(minf(rules.per_building_level * built, rules.max_from_buildings) + from_events + from_kin, rules.achievements_max)
	var owing := 0
	for member in state.family:
		if member.favor_owed:
			owing += 1
	report.favors = minf(rules.favor_per_elder * owing, rules.favors_max)
	report.dealing = clampf(state.dealing, 0.0, rules.dealing_max)
	return report


## The authority that elder demands right now, with every way counted.
func demand(member: FamilyMember, state: GameState) -> float:
	if member.elder == FamilyMember.Elder.NONE:
		return 0.0
	var wanted := rules.demands[member.elder]
	if member.has_trait(FamilyMember.Trait.LOYAL):
		wanted += rules.trait_loyal
	if member.has_trait(FamilyMember.Trait.PROUD):
		wanted += rules.trait_proud
	if member.has_trait(FamilyMember.Trait.AMBITIOUS):
		wanted += rules.trait_ambitious
	if member.demonstrated:
		wanted -= rules.demonstration
	if member.pact == FamilyMember.Pact.KEPT:
		wanted -= rules.pact
	elif member.pact == FamilyMember.Pact.BROKEN:
		wanted += rules.pact_broken
	if shares_goal(member, state):
		wanted -= rules.shared_goal
	wanted -= bond(member)
	wanted += member.wait_demand
	if member.surpassed:
		wanted += rules.surpassed
	return maxf(wanted, rules.lowest_demand)


## What the conversations have lowered that elder's demand so far.
func bond(member: FamilyMember) -> float:
	@warning_ignore("integer_division")
	return minf(rules.bond_step * (member.talks / rules.talks_per_step), rules.bond_max)


## True when the great-uncle sees the lineage rising: the Hall is repaired
## and the player has come far enough.
func shares_goal(member: FamilyMember, state: GameState) -> bool:
	if member.elder != FamilyMember.Elder.GREAT_UNCLE:
		return false
	return state.hall_repaired and Unlocks.peak_of(state) >= rules.shared_goal_stage


func standing(member: FamilyMember, state: GameState) -> Standing:
	if member.elder == FamilyMember.Elder.NONE:
		return Standing.OBEYS
	var short := demand(member, state) - authority(state).total()
	if short <= 0.0:
		return Standing.OBEYS
	return Standing.HALFWAY if short <= rules.half_within else Standing.REFUSES


## Share of the normal output that relative gives because of how they obey.
func yield_of(member: FamilyMember, state: GameState) -> float:
	return 1.0 if standing(member, state) == Standing.OBEYS else rules.unwilling_yield


## The player has reached an uncle's stage: he will always demand less.
func note_demonstrations(state: GameState) -> void:
	var mine := Unlocks.progress_of(state.character)
	for member in state.family:
		if member.role == FamilyMember.Role.UNCLE and not member.demonstrated and mine >= Unlocks.progress_of(member.character):
			member.demonstrated = true


## One more day that relative waited for the materials of a breakthrough. An
## elder who does not obey takes it badly, up to a limit.
func waited_a_day(member: FamilyMember, state: GameState) -> void:
	if member.elder != FamilyMember.Elder.NONE and standing(member, state) != Standing.OBEYS:
		member.wait_demand = minf(member.wait_demand + rules.wait_per_day, rules.wait_max)


## That relative was given the materials: the wait is over and, for an
## elder, the player has done them a favor.
func granted(member: FamilyMember) -> void:
	member.waiting_seconds = 0.0
	member.waiting_days = 0
	member.wait_demand = 0.0
	owe_favor(member)


## That relative broke through. An elder who did not obey when asking now
## stands a whole realm above the player, and demands more.
func broke_through(member: FamilyMember, state: GameState, obeyed: bool) -> void:
	if member.elder != FamilyMember.Elder.NONE and not obeyed:
		member.surpassed = true
	state.kin_breakthroughs += 1


## The player did that elder a favor they will not forget.
func owe_favor(member: FamilyMember) -> void:
	if member.elder != FamilyMember.Elder.NONE:
		member.favor_owed = true


func talk_refusal(state: GameState, member_id: int, today: String) -> Refusal:
	var member := state.member(member_id)
	if member == null or member.elder == FamilyMember.Elder.NONE:
		return Refusal.NOT_AN_ELDER
	if bond(member) >= rules.bond_max:
		return Refusal.NOTHING_MORE
	if member.talked_day == today:
		return Refusal.ALREADY_TODAY
	return Refusal.NONE


## A conversation with an elder: once a day each. Every few of them, that
## elder demands a little less.
func talk(state: GameState, member_id: int, today: String) -> Refusal:
	var refusal := talk_refusal(state, member_id, today)
	if refusal != Refusal.NONE:
		return refusal
	var member := state.member(member_id)
	member.talks += 1
	member.talked_day = today
	return Refusal.NONE


func pact_refusal(state: GameState, member_id: int, vein_slots: int) -> Refusal:
	var member := state.member(member_id)
	if member == null or member.elder == FamilyMember.Elder.NONE:
		return Refusal.NOT_AN_ELDER
	if member.elder != FamilyMember.Elder.HIGHER_UNCLE or member.pact != FamilyMember.Pact.NONE:
		return Refusal.NOT_OFFERED
	if member.task != FamilyMember.Task.VEIN and state.count_on(FamilyMember.Task.VEIN) >= vein_slots:
		return Refusal.NO_SLOT
	return Refusal.NONE


## The pact of the vein: that uncle takes charge of it, and demands less for
## as long as nobody moves him.
func make_pact(state: GameState, member_id: int, vein_slots: int) -> Refusal:
	var refusal := pact_refusal(state, member_id, vein_slots)
	if refusal != Refusal.NONE:
		return refusal
	var member := state.member(member_id)
	member.pact = FamilyMember.Pact.KEPT
	if member.task != FamilyMember.Task.VEIN:
		member.task = FamilyMember.Task.VEIN
		member.task_seconds = 0.0
	return Refusal.NONE


func would_break_pact(member: FamilyMember, task: FamilyMember.Task) -> bool:
	return member != null and member.pact == FamilyMember.Pact.KEPT and task != FamilyMember.Task.VEIN


## Call it before giving a relative another task: moving the uncle of the
## pact away from the vein breaks it, for good.
func before_moving(member: FamilyMember, task: FamilyMember.Task, state: GameState) -> void:
	if not would_break_pact(member, task):
		return
	member.pact = FamilyMember.Pact.BROKEN
	change_dealing(state, -rules.broken_pact_dealing)
