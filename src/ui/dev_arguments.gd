class_name DevArguments
extends RefCounted
## Development only. Arguments after "--" on the command line:
##   --save-folder=user://somewhere/   keep this run away from the real save
##   --shot=/path/file.png             save a picture of the screen and quit
##   --shot-after=2.5                  seconds to wait before the picture
##   --screen=title|slots|new|story|play  open that screen (with a game going, the
##                                     game opens straight into it otherwise)
##   --story-page=3                    with --screen=story, the page to show
##   --place=family|hall|valley        with --screen=play, the place to show
##   --member=4                        with --place=family, the sheet to open
##   --stage=3                         with --screen=play, put the player at that stage
##   --event=beast                     with --screen=play, make that event of the valley appear
##   --asks=4                         with --screen=play, that relative asks for a breakthrough
##   --stones=60 --roots=3 --pills=2   with --screen=play, what the storehouse holds
##   --skip-panels                     close the opening panels by themselves
##   --dev-tools                       show the testing buttons in Cultivo (time, rolls, erase)
##   --start-pulse                     start guided cultivation right away
##   --map3d=/models/dir               the valley's 3D map with the models of that folder
##                                     (without it, those of art_bases/map/built, if there)
##   --map-look=x,z,zoom[,turn]        where the map's camera looks (zoom 0-1,
##                                     turn in degrees round the point)
##   --map-card=storehouse             with --place=map, open that building's card
##   --map-person=0                    with --place=map, open that person's card (0 you)
##   --map-menu                        with --place=map, unfold the round menu
##   --no-guide                        the guide spark says nothing

var save_folder: String = ""
var shot_path: String = ""
var shot_after: float = 1.0
var screen: String = ""
var story_page: int = 1
var place: String = ""
var member: int = 0
var stage: int = 0
var event: String = ""
var asks: int = 0
var stones: int = -1
var roots: int = -1
var pills: int = -1
var skip_panels: bool = false
var dev_tools: bool = false
var start_pulse: bool = false
## "" off, "default" the models of art_bases/map/built, else their folder.
var map3d: String = ""
## The point the 3D map looks at and its zoom (x, z, zoom), or empty.
var map_look: PackedFloat64Array = []
var map_card: String = ""
## The person whose card the map opens (0 the player), or -1.
var map_person: int = -1
var map_menu: bool = false
## The guide spark stays silent.
var no_guide: bool = false
## Hours the game behaves as if it had been closed, before showing it.
var away_hours: float = 0.0
## Opens the list of notices.
var notices: bool = false
## Opens the first notice of the list whole.
var notice_open: bool = false
## The part the look-maker opens at (body, face, hair...), with --screen=new.
var look_part: String = ""
## The body the look-maker begins with (hombre, mujer), or "" for either.
var look_body: String = ""


## Reads the command line. In a released game it reads nothing.
static func read() -> DevArguments:
	return parse(OS.get_cmdline_user_args() if OS.is_debug_build() else PackedStringArray())


static func parse(arguments: PackedStringArray) -> DevArguments:
	var parsed := DevArguments.new()
	for argument in arguments:
		if argument.begins_with("--save-folder="):
			parsed.save_folder = argument.trim_prefix("--save-folder=")
		elif argument.begins_with("--shot="):
			parsed.shot_path = argument.trim_prefix("--shot=")
		elif argument.begins_with("--shot-after="):
			parsed.shot_after = argument.trim_prefix("--shot-after=").to_float()
		elif argument.begins_with("--screen="):
			parsed.screen = argument.trim_prefix("--screen=")
		elif argument.begins_with("--story-page="):
			parsed.story_page = maxi(argument.trim_prefix("--story-page=").to_int(), 1)
		elif argument.begins_with("--place="):
			parsed.place = argument.trim_prefix("--place=")
		elif argument.begins_with("--member="):
			parsed.member = maxi(argument.trim_prefix("--member=").to_int(), 0)
		elif argument.begins_with("--stage="):
			parsed.stage = clampi(argument.trim_prefix("--stage=").to_int(), 0, RealmDef.STAGES_PER_REALM)
		elif argument.begins_with("--event="):
			parsed.event = argument.trim_prefix("--event=")
		elif argument.begins_with("--asks="):
			parsed.asks = maxi(argument.trim_prefix("--asks=").to_int(), 0)
		elif argument.begins_with("--stones="):
			parsed.stones = maxi(argument.trim_prefix("--stones=").to_int(), 0)
		elif argument.begins_with("--roots="):
			parsed.roots = maxi(argument.trim_prefix("--roots=").to_int(), 0)
		elif argument.begins_with("--pills="):
			parsed.pills = maxi(argument.trim_prefix("--pills=").to_int(), 0)
		elif argument == "--skip-panels":
			parsed.skip_panels = true
		elif argument == "--dev-tools":
			parsed.dev_tools = true
		elif argument == "--map3d":
			parsed.map3d = "default"
		elif argument == "--map-menu":
			parsed.map_menu = true
		elif argument == "--no-guide":
			parsed.no_guide = true
		elif argument == "--notices":
			parsed.notices = true
		elif argument == "--notice-open":
			parsed.notices = true
			parsed.notice_open = true
		elif argument.begins_with("--look-part="):
			parsed.look_part = argument.trim_prefix("--look-part=")
		elif argument.begins_with("--look-body="):
			parsed.look_body = argument.trim_prefix("--look-body=")
		elif argument.begins_with("--away="):
			parsed.away_hours = maxf(float(argument.trim_prefix("--away=")), 0.0)

		elif argument.begins_with("--map-person="):
			parsed.map_person = int(argument.trim_prefix("--map-person="))
		elif argument.begins_with("--map-card="):
			parsed.map_card = argument.trim_prefix("--map-card=")
		elif argument.begins_with("--map-look="):
			var parts := argument.trim_prefix("--map-look=").split(",")
			if parts.size() == 3 or parts.size() == 4:
				parsed.map_look = PackedFloat64Array(Array(parts).map(func(p: String) -> float: return p.to_float()))
		elif argument.begins_with("--map3d="):
			parsed.map3d = argument.trim_prefix("--map3d=")
		elif argument == "--start-pulse":
			parsed.start_pulse = true
	return parsed
