extends SceneTree
## Plays many whole games with the real rules and prints what came of them.
##
##   godot --headless --path . -s tools/simulation/simulate.gd -- --games=200
##
## Options: --games=N  --seed=N  --days=N  --profile=occasional|steady|dedicated|all
##          --debt=pay|duel  --stream=pay|dig|face  --revenge  --mountains=N
##          --data=folder (other tables than res://data/)


func _init() -> void:
	var options := _options()
	var book := RuleBook.load_all(options.get("data", RuleBook.FOLDER))
	if not book.errors.is_empty():
		printerr("The tables of data have errors:\n" + "\n".join(book.errors))
		quit(1)
		return
	var games := int(options.get("games", "100"))
	var first_seed := int(options.get("seed", "1"))
	var days := float(options.get("days", "30"))
	var wanted: String = options.get("profile", "all")
	var names: Array[String] = ["occasional", "steady", "dedicated"]
	for name in names:
		if wanted != "all" and wanted != name:
			continue
		var results: Array[PlaythroughResult] = []
		for game in range(games):
			results.append(Playthrough.new(book, _profile(name, options), first_seed + game).run(days))
		print(SimulationReport.of(results).text())
	quit(0)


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
	return profile


func _options() -> Dictionary:
	var options := {}
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	return options
