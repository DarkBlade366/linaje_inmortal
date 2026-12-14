extends SceneTree
## Works out the valley's ground and keeps it in assets/world/, so the game
## reads it instead of working it out each time. Run it again after changing
## the valley's plan or terrain (test_valley_terrain says when):
##   godot --headless --path . -s tools/bake_valley_terrain.gd


func _init() -> void:
	var err := ValleyTerrain.new().bake()
	print("baked %s: %s" % [ValleyTerrain.BAKED, error_string(err)])
	quit(0 if err == OK else 1)
