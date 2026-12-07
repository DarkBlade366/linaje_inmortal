class_name Flames
extends RefCounted
## Everything that makes a relative's flame rise or fall.
##
## The flame multiplies how fast someone cultivates. The player never sees
## the number: only the lamp, and the history of why it grew or weakened.
## In one day a flame cannot rise or fall more than a cap; what is left over
## is lost.

## Why a flame changed. Saved by its key, never by its position.
enum Cause {
	CONSTANCY, STAGE_UP, RECOGNITION, LEADER_STAGE_UP, BREAKTHROUGH_SEEN,
	GENEROUS_KIN, ABANDONMENT, INJURY, ENVY, SENT_TO_DANGER, EVENT_GOOD, EVENT_BAD,
	WAITING, BREAKTHROUGH_FAILED, RISE_AFTER_FAILURE,
}
## Why somebody was not recognised.
enum Refusal { NONE, CLOSED, NOBODY, ALREADY_TODAY, TWO_DAYS_IN_A_ROW, FLAME_FULL_TODAY }

const CAUSE_KEYS: Array[String] = [
	"constancy", "stage_up", "recognition", "leader_stage_up", "breakthrough_seen",
	"generous_kin", "abandonment", "injury", "envy", "sent_to_danger", "event_good", "event_bad",
	"waiting", "breakthrough_failed", "rise_after_failure",
]
const SECONDS_PER_DAY := 86400.0
# Differences below this are rounding noise.
const EPSILON := 0.000000001

var rules: FlameRules


func _init(flame_rules: FlameRules) -> void:
	rules = flame_rules


## Changes a flame by [param amount] within the limits of the day and writes
## it in the relative's history. Returns what the flame really changed.
func change(member: FamilyMember, amount: float, cause: Cause, today: String) -> float:
	if member.flame_day != today:
		member.flame_day = today
		member.flame_up_today = 0.0
		member.flame_down_today = 0.0
	var applied := 0.0
	if amount > 0.0:
		applied = minf(amount, rules.daily_cap_up - member.flame_up_today)
		if applied < EPSILON:
			return 0.0
		member.flame_up_today += applied
	else:
		var room := minf(rules.daily_cap_down - member.flame_down_today, member.character.flame - rules.lowest)
		applied = -minf(-amount, room)
		if applied > -EPSILON:
			return 0.0
		member.flame_down_today -= applied
	member.character.flame += applied
	var note := FlameNote.new()
	note.cause = cause
	note.rose = applied > 0.0
	member.history.append(note)
	while member.history.size() > rules.history_size:
		member.history.pop_front()
	return applied


## A day of cultivating without another task.
func constancy(member: FamilyMember, today: String) -> float:
	if member.has_trait(FamilyMember.Trait.LAZY):
		return 0.0
	var gain := rules.constancy_gain
	if member.has_trait(FamilyMember.Trait.DISCIPLINED):
		gain *= 2.0
	return change(member, gain, Cause.CONSTANCY, today)


## One more day in a row with a task other than cultivating.
func abandonment(member: FamilyMember, today: String) -> float:
	return change(member, -rules.abandonment_loss, Cause.ABANDONMENT, today)


## The relative rose a stage: what it does to their own flame.
func stage_risen(member: FamilyMember, today: String) -> float:
	var gain := rules.stage_up
	if member.has_trait(FamilyMember.Trait.AMBITIOUS):
		gain *= 2.0
	return change(member, gain, Cause.STAGE_UP, today)


## What a relative's rise does to the others: a generous one lifts the
## young, and the envious of the same generation resent it.
## [param also_rose] holds the ids of those who rose in the same stretch: the
## envious among them have nothing to resent.
func stage_witnessed(riser: FamilyMember, family: Array[FamilyMember], today: String, also_rose: Dictionary = {}) -> void:
	for other in family:
		if other == riser:
			continue
		if riser.has_trait(FamilyMember.Trait.GENEROUS) and other.role == FamilyMember.Role.YOUTH:
			change(other, rules.generous_gift, Cause.GENEROUS_KIN, today)
		if other.has_trait(FamilyMember.Trait.ENVIOUS) and other.role == riser.role and not also_rose.has(other.id):
			change(other, -rules.envy, Cause.ENVY, today)


## The player rose a stage: the young take heart.
func leader_stage_risen(family: Array[FamilyMember], today: String) -> void:
	for member in family:
		if member.role == FamilyMember.Role.YOUTH:
			change(member, rules.leader_stage_up_youths, Cause.LEADER_STAGE_UP, today)


## Someone of the family broke through to the next realm, and everyone else
## saw. [param who] is the relative who did it; null when it was the player.
func breakthrough_seen(family: Array[FamilyMember], today: String, who: FamilyMember = null) -> void:
	for member in family:
		if member != who:
			change(member, rules.breakthrough_seen, Cause.BREAKTHROUGH_SEEN, today)


## One more day at the peak of the realm without the materials to break through.
func waiting(member: FamilyMember, today: String) -> float:
	return change(member, -rules.waiting, Cause.WAITING, today)


## The relative's own breakthrough failed. The patient take it in stride.
func breakthrough_failed(member: FamilyMember, today: String) -> float:
	member.failed_breakthroughs += 1
	if member.has_trait(FamilyMember.Trait.PATIENT):
		return 0.0
	return change(member, -rules.breakthrough_failed, Cause.BREAKTHROUGH_FAILED, today)


## The relative broke through: if they had failed before, getting up again
## feeds their flame.
func breakthrough_achieved(member: FamilyMember, today: String) -> float:
	if member.failed_breakthroughs <= 0:
		return 0.0
	return change(member, rules.rise_after_failure, Cause.RISE_AFTER_FAILURE, today)


func injured(member: FamilyMember, today: String) -> float:
	if member.has_trait(FamilyMember.Trait.RECKLESS):
		return 0.0
	return change(member, -rules.injury, Cause.INJURY, today)


## The relative was sent to a task with risk. Only the prudent mind.
func sent_to_danger(member: FamilyMember, today: String) -> float:
	if not member.has_trait(FamilyMember.Trait.PRUDENT):
		return 0.0
	return change(member, -rules.prudent_danger, Cause.SENT_TO_DANGER, today)


## Something decided in an event of the valley. It reaches the serene by half.
func event(member: FamilyMember, amount: float, today: String) -> float:
	var felt := amount * (0.5 if member.has_trait(FamilyMember.Trait.SERENE) else 1.0)
	return change(member, felt, Cause.EVENT_GOOD if felt > 0.0 else Cause.EVENT_BAD, today)


## Why the player cannot recognise that relative today, if so.
func recognition_refusal(state: GameState, member_id: int, today: String) -> Refusal:
	if state.member(member_id) == null:
		return Refusal.NOBODY
	if state.recognized_day == today:
		return Refusal.ALREADY_TODAY
	if state.recognized_member == member_id and _days_between(state.recognized_day, today) <= 1:
		return Refusal.TWO_DAYS_IN_A_ROW
	# Recognising someone whose flame cannot grow any more today would only
	# waste the day's recognition.
	var member := state.member(member_id)
	if member.flame_day == today and member.flame_up_today >= rules.daily_cap_up - EPSILON:
		return Refusal.FLAME_FULL_TODAY
	return Refusal.NONE


## The player recognises a relative before the family: once a day, and never
## the same one two days in a row.
func recognize(state: GameState, member_id: int, today: String) -> Refusal:
	var refusal := recognition_refusal(state, member_id, today)
	if refusal != Refusal.NONE:
		return refusal
	var member := state.member(member_id)
	var gain := rules.recognition_gain
	if member.has_trait(FamilyMember.Trait.PROUD):
		gain *= 2.0
	change(member, gain, Cause.RECOGNITION, today)
	member.change_loyalty(rules.recognition_loyalty)
	state.recognized_day = today
	state.recognized_member = member_id
	return Refusal.NONE


# Whole days from one "YYYY-MM-DD" to another. A date that cannot be read
# counts as long ago.
func _days_between(earlier: String, later: String) -> int:
	if earlier.is_empty() or later.is_empty():
		return 1_000_000
	var from := Time.get_unix_time_from_datetime_string(earlier)
	var to := Time.get_unix_time_from_datetime_string(later)
	return absi(roundi((to - from) / SECONDS_PER_DAY))
