class_name Format
extends RefCounted
## Turns numbers into the texts the player reads, in neutral Spanish.


## Whole number with a dot every three digits: 2600 -> "2.600".
static func whole(value: float) -> String:
	var digits := str(absi(roundi(value)))
	var grouped := ""
	while digits.length() > 3:
		grouped = "." + digits.substr(digits.length() - 3) + grouped
		digits = digits.substr(0, digits.length() - 3)
	return ("-" if roundi(value) < 0 else "") + digits + grouped


## Share from 0 to 1 as a whole percentage: 0.5125 -> "51 %".
static func percent(fraction: float) -> String:
	return "%d %%" % roundi(fraction * 100.0)


## Number with two decimals and a decimal comma: 1.02 -> "1,02".
static func decimal(value: float) -> String:
	return ("%.2f" % value).replace(".", ",")


## Length of time with its two largest units: "5 h 20 min", "45 s".
static func duration(seconds: float) -> String:
	var total := maxi(roundi(seconds), 0)
	var days := total / 86400
	var hours := (total % 86400) / 3600
	var minutes := (total % 3600) / 60
	if days > 0:
		return "%d d %d h" % [days, hours] if hours > 0 else "%d d" % days
	if hours > 0:
		return "%d h %d min" % [hours, minutes] if minutes > 0 else "%d h" % hours
	if minutes > 0:
		return "%d min" % minutes
	return "%d s" % total
