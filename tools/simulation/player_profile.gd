class_name PlayerProfile
extends RefCounted
## A kind of player: when they open the game, for how long, how well they do
## the guided cultivation and how they decide.

enum Guided { NONE, CALM, ACTIVE }
enum Stream { PAY, DIG, FACE }
enum Debt { PAY, DUEL }

var name: String = ""
## Hours of the day at which the player opens the game, in order.
var session_hours: Array[float] = []
var session_minutes: float = 5.0
## Minutes of each session spent on guided cultivation.
var guided_minutes: float = 0.0
var guided: Guided = Guided.NONE
## Share of the touches that land perfect and good. The rest are misses.
var perfect_share: float = 0.0
var good_share: float = 0.0
## Buildings bought, in order, as soon as the stones allow.
var buildings: Array[BuildingRules.Building] = [
	BuildingRules.Building.FIELDS,
	BuildingRules.Building.MEDITATION,
	BuildingRules.Building.VEIN,
	BuildingRules.Building.MEDITATION,
	BuildingRules.Building.HALL,
]
## Relatives kept in the mountains while roots are missing.
var mountain_hands: int = 1
## Roots of mist the player wants before calling the gatherers back.
var roots_wanted: int = 4
var stream: Stream = Stream.PAY
var debt: Debt = Debt.PAY
## After paying the debt, challenge the heir to take the stones back.
var revenge: bool = false
## Fight the heir only once out of the first realm (tests whether waiting
## for the breakthrough makes the duel a sure thing).
var duel_late: bool = false
## Support pills taken to a breakthrough, as far as there are.
var pills_per_attempt: int = 1
## Herbs kept for healing before spending any on baths or the merchant.
var herbs_kept: float = 10.0
## The realm whose ninth stage ends the game. 0 plays only the first
## chapter: the game ends when it closes, and the player breaks through only
## out of the first realm.
var until_realm: int = 0


static func occasional() -> PlayerProfile:
	var profile := PlayerProfile.new()
	profile.name = "occasional"
	profile.session_hours = [8.0, 20.0]
	profile.session_minutes = 5.0
	profile.guided_minutes = 3.0
	profile.guided = Guided.CALM
	return profile


static func steady() -> PlayerProfile:
	var profile := PlayerProfile.new()
	profile.name = "steady"
	profile.session_hours = [8.0, 14.0, 21.0]
	profile.session_minutes = 10.0
	profile.guided_minutes = 5.0
	profile.guided = Guided.ACTIVE
	profile.perfect_share = 0.6
	profile.good_share = 0.3
	return profile


static func dedicated() -> PlayerProfile:
	var profile := PlayerProfile.new()
	profile.name = "dedicated"
	profile.session_hours = [8.0, 11.0, 14.0, 17.0, 20.0, 23.0]
	profile.session_minutes = 30.0
	profile.guided_minutes = 20.0
	profile.guided = Guided.ACTIVE
	profile.perfect_share = 0.75
	profile.good_share = 0.2
	return profile


static func by_name(wanted: String) -> PlayerProfile:
	match wanted:
		"occasional":
			return occasional()
		"steady":
			return steady()
		"dedicated":
			return dedicated()
	return null
