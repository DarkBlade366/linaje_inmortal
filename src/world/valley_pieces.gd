class_name ValleyPieces
extends RefCounted
## What stands in the valley and where: each building with the model of the
## level it has reached in the game, the bridge, and the trees, rocks,
## lanterns, fences and the shrine. Models are the built .glb files of
## tools/art/valley (see 006-Arte-y-Sonido/006-edificios-del-valle-3d); a
## tree or a small piece is one node of trees.glb or props.glb.

const L := preload("res://src/world/valley_layout.gd")

## A piece put in the valley: the model it comes from (a .glb's name without
## its extension), the node of that model to copy ("" for all of it), where
## its foot stands, its turn about the vertical (degrees), its size, and two
## radii: the foot that must keep off paths and water, and the crown (or
## reach) that must not hang over a building.
class Placed:
	var model: String
	var node: String
	var at: Vector2
	var yaw: float
	var scale: float
	var foot: float
	var crown: float
	var rise: float

	func _init(p_model: String, p_node: String, p_at: Vector2, p_yaw: float = 0.0, p_scale: float = 1.0,
			p_foot: float = 0.0, p_crown: float = 0.0, p_rise: float = 0.0) -> void:
		model = p_model
		node = p_node
		at = p_at
		yaw = p_yaw
		scale = p_scale
		foot = p_foot
		crown = p_crown
		rise = p_rise


## Foot and crown radii of each tree and small piece, in metres.
const SIZES := {
	"tree_pine_tall": [1.5, 3.8], "tree_pine_young": [1.0, 2.1], "tree_bamboo": [1.7, 1.9],
	"tree_broad": [1.8, 3.6], "tree_plum": [1.1, 2.4], "tree_shrub": [1.1, 1.2],
	"prop_boulders": [1.3, 1.3], "prop_stones": [1.0, 1.0], "prop_stone_lantern": [0.4, 0.45],
	"prop_post_lantern": [0.3, 1.0], "prop_red_lantern": [0.2, 1.3], "prop_fence": [1.8, 1.8],
	"prop_shrine": [0.95, 1.0],
}

## A length of fence, post to post with its rails' ends; lengths in a row
## stand this far apart, end to end.
const FENCE_LENGTH := 3.5

## Trees and small pieces: node, where, turn.
const DECOR := [
	["tree_pine_tall", Vector2(-12, -51), 0.0],
	["tree_pine_tall", Vector2(15, -46), 40.0],
	["tree_pine_tall", Vector2(-45, -32), -30.0],
	["tree_pine_tall", Vector2(-22, 40), 160.0],
	["tree_pine_young", Vector2(-16, -17), 20.0],
	["tree_pine_young", Vector2(17, 25), -60.0],
	["tree_pine_young", Vector2(20, -32), 100.0],
	["tree_bamboo", Vector2(48, -19), 0.0],
	["tree_bamboo", Vector2(23, 32), 70.0],
	["tree_bamboo", Vector2(-43, 7), 140.0],
	["tree_broad", Vector2(19, 41), 30.0],
	["tree_broad", Vector2(29, -16), -20.0],
	["tree_broad", Vector2(-38, -45), 75.0],
	["tree_plum", Vector2(-10, -28), 0.0],
	["tree_plum", Vector2(15, 33), 120.0],
	["tree_shrub", Vector2(-16, 14), 0.0],
	["tree_shrub", Vector2(-6, -26), 50.0],
	["tree_shrub", Vector2(7, 41), 100.0],
	["prop_boulders", Vector2(-41, -21), 30.0],
	["prop_boulders", Vector2(41, -25), -40.0],
	["prop_stones", Vector2(10, 6), 0.0],
	["prop_stones", Vector2(-13, -4), 60.0],
	["prop_stone_lantern", Vector2(-4.5, -29.5), 0.0],
	["prop_stone_lantern", Vector2(4.5, -29.5), 0.0],
	["prop_stone_lantern", Vector2(1.6, 11.5), 0.0],
	["prop_post_lantern", Vector2(-4.6, -18.0), 180.0],
	["prop_post_lantern", Vector2(3.6, 38.6), 0.0],
	["prop_red_lantern", Vector2(12.6, 37.5), 180.0],
	["prop_red_lantern", Vector2(14.6, -14.6), 180.0],
	["prop_fence", Vector2(36.2, 13.6), 0.0],
	["prop_fence", Vector2(39.7, 13.6), 0.0],
	["prop_fence", Vector2(43.2, 13.6), 0.0],
	["prop_shrine", Vector2(6.0, -6.5), 0.0],
]


## The model of a building at the level the game has it at. Levels out of
## the models' range are held to the nearest one there is.
static func building_model(site_name: String, state: GameState) -> String:
	match site_name:
		"hall":
			return "hall_repaired" if state.hall_repaired else "hall_damaged"
		"vein":
			return "vein_%d" % clampi(state.vein_level, 1, 3)
		"fields":
			return "fields_%d" % clampi(state.fields_level, 1, 3)
		"meditation":
			return "meditation_%d" % clampi(state.meditation_level, 0, 3)
		"storehouse":
			return "storehouse"
		"house":
			return "house_family"
	return ""


## Every building on its site, and the bridge over the river.
static func buildings(state: GameState) -> Array[Placed]:
	var out: Array[Placed] = []
	for s in L.sites():
		out.append(Placed.new(building_model(s.name, state), "", s.centre, 0.0, 1.0, 0.0, 0.0, s.rise))
	# The model spans along x; turned, it spans along z, across the river.
	out.append(Placed.new("bridge", "", L.BRIDGE, 90.0, L.BRIDGE_SCALE))
	return out


## The trees and small pieces.
static func decor() -> Array[Placed]:
	var out: Array[Placed] = []
	for d in DECOR:
		var node: String = d[0]
		var size: Array = SIZES[node]
		var model := "trees" if node.begins_with("tree_") else "props"
		out.append(Placed.new(model, node, d[1], d[2], 1.0, size[0], size[1]))
	return out
