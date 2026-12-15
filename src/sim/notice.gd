class_name Notice
extends RefCounted
## One thing the game tells the player: something that happened, or something
## that waits for them. It keeps what happened, not its words: the screens
## write those (NoticeWords), so they can change without touching saves.

## The parts the notices are shown in, each with its own count of unread.
enum Section { CULTIVATION, FAMILY, EVENTS, VALLEY, STORY }

## What happened. Their names are what the save keeps.
const STAGE_UP := "stage_up"
const HEALED := "healed"
const OPENED := "opened"
const MEMBER_ROSE := "member_rose"
const MEMBER_INJURED := "member_injured"
const MEMBERS_HEALED := "members_healed"
const FLAMES_ROSE := "flames_rose"
const FLAMES_FELL := "flames_fell"
const EVENT := "event"
const ASKS := "asks"
## A moment of the story came: it waits to be read, never pushed on the player.
const STORY := "story"

## Each kind's section, and whether it drops down on its own when it comes.
const KINDS := {
	STAGE_UP: {"section": Section.CULTIVATION, "pops": true},
	HEALED: {"section": Section.CULTIVATION, "pops": false},
	OPENED: {"section": Section.VALLEY, "pops": true},
	MEMBER_ROSE: {"section": Section.FAMILY, "pops": false},
	MEMBER_INJURED: {"section": Section.FAMILY, "pops": false},
	MEMBERS_HEALED: {"section": Section.FAMILY, "pops": false},
	FLAMES_ROSE: {"section": Section.FAMILY, "pops": false},
	FLAMES_FELL: {"section": Section.FAMILY, "pops": false},
	EVENT: {"section": Section.EVENTS, "pops": true},
	ASKS: {"section": Section.FAMILY, "pops": true},
	STORY: {"section": Section.STORY, "pops": true},
}

var id: int = 0
var kind: String = ""
## The relative it is about, or 0 when it is about several or none.
var member: int = 0
## How many it gathers: stages risen, relatives, events.
var count: int = 1
## A number it needs: the stage reached, the feature opened.
var number: int = 0
## What it waits for, while it waits: a pending event or a relative asking.
## Empty when it waits for nothing.
var key: String = ""
## Waiting for the player to act. It stops when that is done.
var pending: bool = false
var read: bool = false
## Already dropped down once, so it never drops again.
var popped: bool = false
## When it came, in seconds since 1970.
var at: float = 0.0


func section() -> Section:
	return KINDS[kind].section


## Whether it drops down on its own when it comes.
func pops() -> bool:
	return KINDS[kind].pops
