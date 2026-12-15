extends SceneTree
## Plays many whole games with the real rules and prints what came of them.
##
##   godot --headless --path . -s tools/simulation/simulate.gd -- --games=200
##
## Options: --games=N  --seed=N  --days=N  --profile=occasional|steady|dedicated|all
##          --debt=pay|duel  --stream=pay|dig|face  --revenge  --mountains=N
##          --until=N (go on past the first chapter until the ninth stage of
##                     realm N is full; set --days high enough)
##          --out=file (write the games instead of the summary)
##          --read=file,file (summary of games written before)
## tools/simulation/run.sh plays them on several processes at once.
##          --data=folder (other tables than res://data/)


func _init() -> void:
	var options := _options()
	var book := RuleBook.load_all(options.get("data", RuleBook.FOLDER))
	if not book.errors.is_empty():
		printerr("The tables of data have errors:\n" + "\n".join(book.errors))
		quit(1)
		return
	if options.has("read"):
		var read := _read(options["read"])
		for name: String in ["occasional", "steady", "dedicated"]:
			if read.has(name):
				var list: Array[PlaythroughResult] = []
				list.assign(read[name])
				print(SimulationReport.of(list).text())
		quit(0)
		return
	var games := int(options.get("games", "100"))
	var first_seed := int(options.get("seed", "1"))
	var days := float(options.get("days", "30"))
	var wanted: String = options.get("profile", "all")
	var names: Array[String] = ["occasional", "steady", "dedicated"]
	for name in names:
		if wanted != "all" and wanted != name:
			continue
		var results := _play(book, name, options, games, first_seed, days)
		if options.has("out"):
			_write(options["out"], results)
		else:
			print(SimulationReport.of(results).text())
	quit(0)


# Plays the games one after another.
func _play(book: RuleBook, name: String, options: Dictionary, games: int, first_seed: int, days: float) -> Array[PlaythroughResult]:
	var results: Array[PlaythroughResult] = []
	for game in range(games):
		results.append(Playthrough.new(book, _profile(name, options), first_seed + game).run(days))
	return results


# Results written before by other runs, one game on each line.
func _read(paths: String) -> Dictionary[String, Array]:
	var by_profile: Dictionary[String, Array] = {}
	for path in paths.split(",", false):
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			printerr("Cannot read " + path)
			continue
		while not file.eof_reached():
			var line := file.get_line().strip_edges()
			if line.is_empty():
				continue
			var result := PlaythroughResult.from_dict(JSON.parse_string(line))
			if not by_profile.has(result.profile):
				by_profile[result.profile] = []
			by_profile[result.profile].append(result)
	return by_profile


func _write(path: String, results: Array[PlaythroughResult]) -> void:
	var file := FileAccess.open(path, FileAccess.READ_WRITE) if FileAccess.file_exists(path) else FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		printerr("Cannot write " + path)
		return
	file.seek_end()
	for result in results:
		file.store_line(JSON.stringify(result.to_dict()))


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
	if options.has("mountains"):
		profile.mountain_hands = int(options["mountains"])
	if options.has("until"):
		profile.until_realm = int(options["until"])
	return profile


func _options() -> Dictionary:
	var options := {}
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	return options
