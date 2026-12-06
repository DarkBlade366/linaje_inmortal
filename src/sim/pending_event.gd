class_name PendingEvent
extends RefCounted
## Something that happened in the valley and waits for the player to decide.

## Which event it is: a key of data/events.json.
var kind: String = ""
## Ids of the relatives it is about, in the order the event gives them.
var subjects: Array[int] = []
## Marks the event leaves on itself: what was already done in it, or how it
## is to be shown.
var marks: Array[String] = []
