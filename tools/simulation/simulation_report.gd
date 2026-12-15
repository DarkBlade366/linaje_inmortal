class_name SimulationReport
extends RefCounted
## Sums up many simulated games of one profile into the numbers that matter.

var profile: String = ""
var games: int = 0
var finished: int = 0
var reached_peak: int = 0
## One value per line of the table, in order: label -> text.
var lines: Array[PackedStringArray] = []


static func of(results: Array[PlaythroughResult]) -> SimulationReport:
	var report := SimulationReport.new()
	report.games = results.size()
	if results.is_empty():
		return report
	report.profile = results[0].profile
	var at_peak: Array[PlaythroughResult] = []
	var done: Array[PlaythroughResult] = []
	for result in results:
		if result.peak_hours >= 0.0:
			at_peak.append(result)
		if result.finished:
			done.append(result)
	report.reached_peak = at_peak.size()
	report.finished = done.size()
	report._line("Games", "%d" % report.games)
	report._line("Reached the peak of stage 9", _share(at_peak.size(), report.games))
	report._line("Closed the chapter", _share(done.size(), report.games))
	for stage in [3, 5, 7, 9]:
		report._line("Days to stage %d (median)" % stage, _days(_median(results, func(r: PlaythroughResult) -> float: return r.stage_hours.get(stage, -1.0))))
	report._line("Days to the peak (median | p10 | p90)", "%s | %s | %s" % [
		_days(_median(at_peak, func(r: PlaythroughResult) -> float: return r.peak_hours)),
		_days(_quantile(at_peak, func(r: PlaythroughResult) -> float: return r.peak_hours, 0.1)),
		_days(_quantile(at_peak, func(r: PlaythroughResult) -> float: return r.peak_hours, 0.9))])
	report._line("Stones earned by the peak (mean)", _number(_mean(at_peak, func(r: PlaythroughResult) -> float: return r.earned_at_peak)))
	report._line("Stones in store at the peak (mean)", _number(_mean(at_peak, func(r: PlaythroughResult) -> float: return r.stones_at_peak)))
	report._line("Debt left at the peak (mean)", _number(_mean(at_peak, func(r: PlaythroughResult) -> float: return r.debt_at_peak)))
	report._line("Had the roots at the peak", _share(_count(at_peak, func(r: PlaythroughResult) -> bool: return r.roots_at_peak >= 3), at_peak.size()))
	report._line("Days to the first attempt (median)", _days(_median(results, func(r: PlaythroughResult) -> float: return r.first_attempt_hours)))
	report._line("Chance of the first attempt (mean)", _percent(_mean(_having(results, func(r: PlaythroughResult) -> bool: return r.attempts > 0), func(r: PlaythroughResult) -> float: return r.first_attempt_chance)))
	report._line("Attempts (mean)", _number(_mean(done, func(r: PlaythroughResult) -> float: return float(r.attempts)), 2))
	report._line("Root forged", _share(_count(done, func(r: PlaythroughResult) -> bool: return r.root_forged), done.size()))
	report._line("Days to settle the Shen (median)", _days(_median(results, func(r: PlaythroughResult) -> float: return r.settled_hours)))
	report._line("Days to close the chapter (median | p10 | p90)", "%s | %s | %s" % [
		_days(_median(done, func(r: PlaythroughResult) -> float: return r.closed_hours)),
		_days(_quantile(done, func(r: PlaythroughResult) -> float: return r.closed_hours, 0.1)),
		_days(_quantile(done, func(r: PlaythroughResult) -> float: return r.closed_hours, 0.9))])
	report._line("Hours counted (mean)", _number(_mean(results, func(r: PlaythroughResult) -> float: return r.hours_counted)))
	report._line("Hours played (mean)", _number(_mean(results, func(r: PlaythroughResult) -> float: return r.hours_played), 1))
	report._line("Hours lost over the cap (mean)", _number(_mean(results, func(r: PlaythroughResult) -> float: return r.hours_lost)))
	report._line("Stones earned (mean)", _number(_mean(results, func(r: PlaythroughResult) -> float: return r.stones_earned)))
	report._line("Stones from selling herbs (mean)", _number(_mean(results, func(r: PlaythroughResult) -> float: return r.stones_from_herbs)))
	report._line("Stones on buildings (mean)", _number(_mean(results, func(r: PlaythroughResult) -> float: return r.stones_on_buildings)))
	report._line("Stones on the debt (mean)", _number(_mean(results, func(r: PlaythroughResult) -> float: return r.stones_on_debt)))
	report._line("Stones left (mean)", _number(_mean(results, func(r: PlaythroughResult) -> float: return r.stones_left)))
	report._line("Herbs earned | left (mean)", "%s | %s" % [_number(_mean(results, func(r: PlaythroughResult) -> float: return r.herbs_earned)), _number(_mean(results, func(r: PlaythroughResult) -> float: return r.herbs_left))])
	report._line("Roots found (mean)", _number(_mean(results, func(r: PlaythroughResult) -> float: return float(r.roots_found)), 1))
	report._line("Baths (mean)", _number(_mean(results, func(r: PlaythroughResult) -> float: return float(r.baths)), 1))
	report._line("Baths given to relatives (mean)", _number(_mean(results, func(r: PlaythroughResult) -> float: return float(r.kin_baths)), 1))
	report._line("Rare finds (mean)", _number(_mean(results, func(r: PlaythroughResult) -> float: return float(r.rare_finds)), 1))
	report._line("Events answered (mean)", _number(_mean(results, func(r: PlaythroughResult) -> float: return float(r.events_answered)), 1))
	report._line("Injuries of relatives (mean)", _number(_mean(results, func(r: PlaythroughResult) -> float: return float(r.injuries)), 1))
	var fought := _having(results, func(r: PlaythroughResult) -> bool: return r.duels > 0)
	report._line("Games with a duel", _share(fought.size(), report.games))
	report._line("Chance of the first duel (mean)", _percent(_mean(fought, func(r: PlaythroughResult) -> float: return r.duel_chance)))
	report._line("Relatives asking to break through (mean)", _number(_mean(results, func(r: PlaythroughResult) -> float: return float(r.kin_requests)), 2))
	report._line("Relatives who broke through (mean)", _number(_mean(results, func(r: PlaythroughResult) -> float: return float(r.kin_breakthroughs)), 2))
	report._line("Elders obeying at the end (mean of 3)", _number(_mean(results, func(r: PlaythroughResult) -> float: return float(r.elders_obeying)), 2))
	for count in [1, 2, 3]:
		report._line("Days until %d elders obey (median)" % count, _days(_median(results, func(r: PlaythroughResult) -> float: return r.obeyed_hours.get(count, -1.0))))
	report._line("Authority at the end (mean)", _number(_mean(results, func(r: PlaythroughResult) -> float: return r.authority)))
	report._line("Family flame, start -> end (mean)", "%s -> %s" % [_number(_mean(results, func(r: PlaythroughResult) -> float: return r.flame_start), 3), _number(_mean(results, func(r: PlaythroughResult) -> float: return r.flame_end), 3)])
	report._line("Player flame at the end (mean)", _number(_mean(results, func(r: PlaythroughResult) -> float: return r.player_flame), 3))
	report._line("Foundation at the peak (mean)", _number(_mean(at_peak, func(r: PlaythroughResult) -> float: return r.foundation)))
	report._line("Relatives at the peak before the player (mean)", _number(_mean(at_peak, func(r: PlaythroughResult) -> float: return float(r.kin_at_peak)), 2))
	# How far apart games of the same kind of player end up.
	report._spread("days to stage 9", results, func(r: PlaythroughResult) -> float: return r.stage_hours.get(9, -1.0) / 24.0 if r.stage_hours.has(9) else -1.0, 1)
	report._spread("stones earned", results, func(r: PlaythroughResult) -> float: return r.stones_earned)
	report._spread("herbs earned", results, func(r: PlaythroughResult) -> float: return r.herbs_earned)
	report._spread("roots found", results, func(r: PlaythroughResult) -> float: return float(r.roots_found))
	report._spread("relatives' mean stage at the end", results, func(r: PlaythroughResult) -> float: return r.kin_stage_mean, 1)
	report._spread("best relative's stage at the end", results, func(r: PlaythroughResult) -> float: return float(r.kin_best_stage))
	report._line("Games where a relative broke through", _share(_count(results, func(r: PlaythroughResult) -> bool: return r.kin_breakthroughs > 0), report.games))
	report._line("Great-uncle's stage at the end, across realms (mean)", _number(_mean(results, func(r: PlaythroughResult) -> float: return float(r.great_uncle_level)), 1))
	report._realms(results)
	return report


# Days the player spent in each realm, when the games went past the first.
func _realms(results: Array[PlaythroughResult]) -> void:
	var highest := 1
	for result in results:
		for realm: int in result.realm_hours:
			highest = maxi(highest, realm)
	if highest < 2:
		return
	for realm in range(1, highest + 1):
		var entered := func(r: PlaythroughResult) -> float: return r.realm_hours.get(realm, -1.0)
		var filled := func(r: PlaythroughResult) -> float:
			if not r.realm_peak_hours.has(realm) or not r.realm_hours.has(realm):
				return -1.0
			return r.realm_peak_hours[realm] - (r.realm_hours[realm] if realm > 1 else 0.0)
		var stayed := func(r: PlaythroughResult) -> float:
			if not r.realm_hours.has(realm + 1) or not r.realm_hours.has(realm):
				return -1.0
			return r.realm_hours[realm + 1] - r.realm_hours[realm]
		_line("Realm %d: reached it (games)" % realm, _share(_count(results, func(r: PlaythroughResult) -> bool: return r.realm_hours.has(realm)), results.size()))
		_line("Realm %d: days to enter it (median)" % realm, _days(_median(results, entered)))
		_line("Realm %d: days from entering to the full ninth stage (median | p10 | p90)" % realm, "%s | %s | %s" % [
			_days(_median(results, filled)), _days(_quantile(results, filled, 0.1)), _days(_quantile(results, filled, 0.9))])
		_line("Realm %d: days from entering to the next realm (median)" % realm, _days(_median(results, stayed)))
		_line("Realm %d: first relative inside (median days)" % realm, _days(_median(results, func(r: PlaythroughResult) -> float: return r.kin_realm_hours.get(realm, -1.0))))
		var spans: Array[float] = []
		for result in results:
			for key: int in result.kin_fill_hours:
				if key / 100 == realm:
					spans.append(result.kin_fill_hours[key])
		spans.sort()
		var middle := "-" if spans.is_empty() else _days(spans[spans.size() / 2])
		_line("Realm %d: days a relative took to fill it, entered here (median, cases)" % realm, "%s (%d)" % [middle, spans.size()])


func value(label: String) -> String:
	for line in lines:
		if line[0] == label:
			return line[1]
	return ""


func text() -> String:
	var out := "== %s ==\n" % profile
	for line in lines:
		out += "%-64s %s\n" % [line[0], line[1]]
	return out


# One line with the 10th percentile, the median and the 90th percentile.
func _spread(what: String, results: Array[PlaythroughResult], field: Callable, decimals: int = 0) -> void:
	var shown: PackedStringArray = []
	for share in [0.1, 0.5, 0.9]:
		shown.append(_number(_quantile(results, field, share), decimals))
	_line("Spread: %s (p10 | median | p90)" % what, " | ".join(shown))


func _line(label: String, shown: String) -> void:
	lines.append(PackedStringArray([label, shown]))


# The values of that field that exist (0 or more), sorted.
static func _values(results: Array[PlaythroughResult], field: Callable) -> Array[float]:
	var values: Array[float] = []
	for result in results:
		var one: float = field.call(result)
		if one >= 0.0:
			values.append(one)
	values.sort()
	return values


static func _quantile(results: Array[PlaythroughResult], field: Callable, share: float) -> float:
	var values := _values(results, field)
	if values.is_empty():
		return -1.0
	return values[clampi(int(round(share * (values.size() - 1))), 0, values.size() - 1)]


static func _median(results: Array[PlaythroughResult], field: Callable) -> float:
	return _quantile(results, field, 0.5)


static func _mean(results: Array[PlaythroughResult], field: Callable) -> float:
	if results.is_empty():
		return -1.0
	var sum := 0.0
	for result in results:
		sum += field.call(result)
	return sum / results.size()


static func _count(results: Array[PlaythroughResult], test: Callable) -> int:
	return _having(results, test).size()


static func _having(results: Array[PlaythroughResult], test: Callable) -> Array[PlaythroughResult]:
	var kept: Array[PlaythroughResult] = []
	for result in results:
		if test.call(result):
			kept.append(result)
	return kept


static func _days(hours: float) -> String:
	return "-" if hours < 0.0 else "%.1f" % (hours / 24.0)


static func _number(amount: float, decimals: int = 0) -> String:
	return "-" if amount < 0.0 else ("%." + str(decimals) + "f") % amount


static func _percent(share: float) -> String:
	return "-" if share < 0.0 else "%.0f %%" % (share * 100.0)


static func _share(part: int, whole: int) -> String:
	return "-" if whole <= 0 else "%.0f %%" % (100.0 * part / whole)
