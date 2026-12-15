class_name EventOption
extends RefCounted
## One thing the player can answer to an event.

var key: String = ""
## The relative this option sends or names, or 0.
var member_id: int = 0
var label: String = ""
## What is at stake, in words.
var stake: String = ""
## Chance that it goes well, from 0 to 1, or -1 when chance plays no part.
var chance: float = -1.0
var enabled: bool = true
## Why it cannot be chosen, in words, when it is not enabled.
var why: String = ""
