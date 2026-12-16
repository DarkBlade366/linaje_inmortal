class_name PowerReport
extends RefCounted
## How a character's power is made, line by line, for the sheet of power:
## the base of their stage, each bonus with its cap, the ceiling of the
## realm, the state and the total. Built by [method PowerRules.report].

## Marks of a healthy character at that stage, with no bonus.
var base: int = 0
var realm_order: int = 1
var stage: int = 1
## Grade of the tempered body that counts (0 = none) and the realm it was
## tempered in: a grade from the realm before counts for half.
var body_grade: int = 0
var body_realm: int = 1
var body_faded: bool = false
## Share it adds (0.04 = +4 %) and the most it could add in this realm.
var body_share: float = 0.0
var body_cap: float = 0.0
## Points of temper gathered in this realm and the points the next grade asks.
var body_points: float = 0.0
var body_next_points: float = 0.0
## Level of each lore (key -> 0 to 5), their sum, the share they add and its cap.
var lore_levels: Dictionary[String, int] = {}
var lore_total: int = 0
var lore_share: float = 0.0
var lore_cap: float = 0.0
## Every bonus summed before and after the ceiling of the realm.
var bonus_before_ceiling: float = 0.0
var bonus: float = 0.0
var ceiling: float = 0.0
var at_ceiling: bool = false
var injured: bool = false
## What the state multiplies by: 1 when healthy.
var state_multiplier: float = 1.0
## Marks in the end: base, bonuses and state, as a whole number. This is the
## steady power: nothing that lasts only a while is in it.
var power: int = 0
## The highest point of the path whose bare base this power reaches
## ([method Unlocks.progress_of] numbering): who they are worth.
var worth_progress: int = 1
