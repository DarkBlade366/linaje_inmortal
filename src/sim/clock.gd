class_name Clock
extends RefCounted
## Source of the current time. Tests replace it to move through days at will.


## Seconds since 1970 (UTC).
func now() -> float:
	return Time.get_unix_time_from_system()
