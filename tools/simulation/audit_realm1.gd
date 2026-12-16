extends SceneTree
## Plays whole games of the first realm under a [Realm1Watch] and writes one
## line of JSON for each: the usual result, what the watch saw, and whether
## every save could be read back.
##
##   godot --headless --path . -s tools/simulation/audit_realm1.gd -- \
##       --games=20 --profile=steady --out=file.jsonl
##
## Options: --games=N --seed=N --days=N --profile=occasional|steady|dedicated|all
##          --debt=pay|duel --stream=pay|dig|face --revenge
##          --duel-late (fight the heir only after the breakthrough)
##          --mountains=N (relatives kept in the mountains while roots lack)
##          --reload (close the game and open it again from its save at each
##                    new stage, and go on from there)
##          --check-every=N (read back one save in N; 1 by default)
##          --out=file (append the games there; printed otherwise)


func _init() -> void:
	var options := _options()
	var book := RuleBook.load_all(RuleBook.FOLDER)
	if not book.errors.is_empty():
		printerr("The tables of data have errors:\n" + "\n".join(book.errors))
		quit(1)
		return
	var games := int(options.get("games", "10"))
	var first_seed := int(options.get("seed", "1"))
	var days := float(options.get("days", "20"))
	var wanted: String = options.get("profile", "all")
	var out: FileAccess = null
	if options.has("out"):
		var path: String = options["out"]
		out = FileAccess.open(path, FileAccess.READ_WRITE) if FileAccess.file_exists(path) else FileAccess.open(path, FileAccess.WRITE)
		if out == null:
			printerr("Cannot write " + path)
			quit(1)
			return
		out.seek_end()
	for name: String in ["occasional", "steady", "dedicated"]:
		if wanted != "all" and wanted != name:
			continue
		for game in range(games):
			var line := _play(book, name, options, first_seed + game, days)
			if out != null:
				out.store_line(JSON.stringify(line))
				out.flush()
			else:
				print(JSON.stringify(line))
	quit(0)


func _play(book: RuleBook, name: String, options: Dictionary, seed_number: int, days: float) -> Dictionary:
	var played := AuditedPlaythrough.new(book, _profile(name, options), seed_number, options.has("reload"))
	played.store.check_every = int(options.get("check-every", "1"))
	var result := played.run(days)
	var line := result.to_dict()
	line["watch"] = played.watch.to_dict()
	line["saves"] = played.store.saves
	line["saves_checked"] = played.store.checked
	line["save_problems"] = played.store.problems
	line["reloads"] = played.reloads
	line["reload_problems"] = played.reload_problems
	return line


func _profile(name: String, options: Dictionary) -> PlayerProfile:
	var profile := PlayerProfile.by_name(name)
	if options.get("debt", "pay") == "duel":
		profile.debt = PlayerProfile.Debt.DUEL
	match options.get("stream", "pay"):
		"dig":
			profile.stream = PlayerProfile.Stream.DIG
		"face":
			profile.stream = PlayerProfile.Stream.FACE
	profile.revenge = options.has("revenge")
	profile.duel_late = options.has("duel-late")
	if options.has("mountains"):
		profile.mountain_hands = int(options["mountains"])
	return profile


func _options() -> Dictionary:
	var options := {}
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	return options
