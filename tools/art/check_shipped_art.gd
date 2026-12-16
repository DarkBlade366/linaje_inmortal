extends SceneTree
## Checks, from inside an exported pack, that the game finds what it draws
## with: the valley's models, the people's pack, its curation and palette and
## the animation libraries, and that a person can be drawn and dressed.
##   godot --headless --main-pack build/linux/linaje-inmortal.pck -s res://tools/art/check_shipped_art.gd
## Prints "SHIPPED ART OK" or what is missing, and quits with 0 or 1.

const POSE := preload("res://src/characters/character_pose.gd")


func _init() -> void:
	var problems: PackedStringArray = []
	if FileAccess.file_exists(CharacterMaker.PACK.path_join("bodies/hombre.glb")):
		problems.append("the source pack is here: this is not an exported game")
	if ValleyMap.models_dir() != ValleyMap.MODELS:
		problems.append("valley models not found in %s" % ValleyMap.MODELS)
	var pack := CharacterMaker.pack_dir()
	if pack != CharacterMaker.PACK_SHIPPED:
		problems.append("people's pack: '%s'" % pack)
	for lib: String in POSE.UAL:
		if POSE.library_file(lib) != POSE.UAL_SHIPPED[lib] or not FileAccess.file_exists(POSE.library_file(lib)):
			problems.append("animation library %s: '%s'" % [lib, POSE.library_file(lib)])
	var cur := CharacterDraw.load_curation()
	var pal := CharacterDraw.load_palette()
	if cur.is_empty() or pal.is_empty():
		problems.append("curation or palette empty")
	if problems.is_empty():
		var dresser := CharacterDresser.new(pack)
		dresser.cache_dir = "user://check_shipped_art"
		for body: String in CharacterDraw.BODIES:
			var rng := RandomNumberGenerator.new()
			rng.seed = 5
			var person := CharacterDraw.draw(pack, cur, pal, rng, -1, body)
			var figure: Node3D = dresser.dress(person) if not person.has("error") else null
			if figure == null:
				problems.append("%s could not be drawn and dressed" % body)
			else:
				figure.free()
		if POSE.source("ual1").is_empty():
			problems.append("the animations do not read")
	# Its cache goes with it: it lives in the game's own user folder.
	if DirAccess.dir_exists_absolute("user://check_shipped_art"):
		for file in DirAccess.get_files_at("user://check_shipped_art"):
			DirAccess.remove_absolute("user://check_shipped_art".path_join(file))
		DirAccess.remove_absolute("user://check_shipped_art")
	if problems.is_empty():
		print("SHIPPED ART OK")
	else:
		print("SHIPPED ART MISSING:\n- " + "\n- ".join(problems))
	quit(0 if problems.is_empty() else 1)
