class_name DuelChance
extends RefCounted
## The chance of winning a contest of power, with what it comes from so the
## screen can show it.

## The player's own power, in marks. An injury is already taken out of it.
var own_power: float = 0.0
var injured: bool = false
## Shares of power added on top: 0.1 means +10 %.
var bath_bonus: float = 0.0
var sponsor_bonus: float = 0.0
var guards_bonus: float = 0.0
## Relatives on guard who come along (only when facing the Shen at the dam).
var guards: int = 0
## Own power with every bonus.
var power: float = 0.0
var rival_power: float = 0.0
## 0 to 1.
var total: float = 0.0
