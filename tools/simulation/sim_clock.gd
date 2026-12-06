class_name SimClock
extends Clock
## Clock of a simulated game: it only moves when the simulation moves it, and
## its days change at midnight like the real ones.

## 2027-01-01 00:00 UTC. Any midnight would do.
const FIRST_MIDNIGHT := 1798761600.0
const DAY := 86400.0

var time: float = FIRST_MIDNIGHT


func now() -> float:
	return time


func today() -> String:
	return Time.get_date_string_from_unix_time(int(time))


func pass_seconds(seconds: float) -> void:
	time += maxf(seconds, 0.0)


## Seconds gone since the first midnight.
func elapsed() -> float:
	return time - FIRST_MIDNIGHT


## Hour of the day, from 0 to 24 (excluded).
func hour_of_day() -> float:
	return fmod(elapsed(), DAY) / 3600.0
