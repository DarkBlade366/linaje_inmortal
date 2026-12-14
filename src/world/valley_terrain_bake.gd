class_name ValleyTerrainBake
extends Resource
## The valley's ground worked out once and kept (tools/bake_valley_terrain.gd):
## the heights of its grid and its two meshes. Reading it takes milliseconds;
## working it out again takes over a second, several on a phone. A test checks
## it still matches what ValleyTerrain works out.

@export var lo: Vector2
@export var hi: Vector2
@export var cell: float
@export var heights: PackedFloat32Array
@export var ground: ArrayMesh
@export var water: ArrayMesh
