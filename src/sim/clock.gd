class_name Clock
extends RefCounted
## Source of the current time. Tests replace it to move through days at will.


## Seconds since 1970 (UTC).
func now() -> float:
	return Time.get_unix_time_from_system()


## Local date as "YYYY-MM-DD". Daily counters start over when it changes.
func today() -> String:
	return Time.get_date_string_from_system()
