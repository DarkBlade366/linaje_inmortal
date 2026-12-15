class_name LookCreatorScreen
extends Control
## "¿Quién eres?": the player makes their own look before choosing their
## name. It rises out of the dark. On the left, the figure in 3D, tall; a
## drag turns it all the way round, a double touch faces it again, and under
## it "⟳ Al azar" draws a whole new look of the same body. On the right, the
## parts to change (body, face, hair, clothes, bottom, shoes, ornament);
## under them the colours of the part shown, then what can be chosen for it,
## a page at a time. Choosing the face or the hair brings the camera near
## the head; the magnifier on the figure goes back to the whole figure and
## near again. "Siguiente ›", at the bottom
## right, keeps the look and goes on to the names.

signal made(look: Dictionary)
signal back_pressed

## The parts, in the order they are offered, and how the player reads them.
const PARTS := ["body", "face", "hair", "clothes", "bottom", "shoes", "accessory"]
const PART_NAMES := {
	"body": "Cuerpo", "face": "Cara", "hair": "Pelo", "clothes": "Ropa", "bottom": "Abajo",
	"shoes": "Calzado", "accessory": "Adorno",
}
## The lists of choices: how each is headed when a part has more than one.
const ROW_NAMES := {
	"body": "Cuerpo", "expression": "Gesto", "beard": "Barba", "hair": "Peinado", "clothes": "Ropa",
	"bottom": "Abajo", "shoes": "Calzado", "accessory": "Adorno",
}
## The paint each part's swatches choose.
const PART_PAINT := {
	"body": "skin", "face": "eyes", "hair": "hair", "clothes": "clothes", "bottom": "bottom",
	"shoes": "shoes", "accessory": "accessory",
}
const PAINT_NAMES := {"skin": "Piel", "eyes": "Ojos"}
## How each colour of a piece is called: its main cloth, a second, details.
const ZONE_NAMES := ["Principal", "Secundario", "Detalles"]
## Where the camera goes near for each part: [height of what it looks at,
## as a share of the figure's height, from the feet; how wide a view, metres].
## Only the face and hair: the figure's column is narrow, and near the
## clothes or the shoes their sides were cut. A part not here is seen whole.
const ZONES := {
	"face": [0.9, 0.3], "hair": [0.88, 0.38],
}
## The whole figure: how much taller than it the view is.
const WHOLE_ROOM := 1.12
## How long the camera takes to go near or back, seconds.
const ZOOM_SECONDS := 0.45
## The figure's share of the page's width.
const STAGE_SHARE := 0.46
const FOV := 30.0
## How far a pixel dragged turns the figure, and how long facing it takes.
const TURN_PER_PIXEL := 0.012
const FACE_SECONDS := 0.35
## How long the screen takes to rise out of the dark.
const RISE_SECONDS := 0.6
## How many choices a page shows: two columns of three.
const PAGE := 6
const COLUMNS := 2
## A choice's tile's height, its picture over its name.
const TILE_HEIGHT := 178.0
const SWATCH := 30.0
const SIZE_PART := 21
const SIZE_CHOICE := 21
const SIZE_SMALL := 17

var maker: CharacterMaker
var dresser: CharacterDresser

var back_button: Button
var random_button: Button
var next_button: Button
## The magnifier on the figure: whole figure or near the part.
var zoom_button: Button
var stage: SubViewport
var stage_box: SubViewportContainer
## The dark the screen rises out of; freed once risen.
var curtain: ColorRect
## The part shown now.
var part := "body"
## A button for each part, by part.
var part_buttons := {}
## The choices of each list of the part shown, on its page: row -> tiles,
## each a picture of the choice over its name (meta "value", "chosen").
var choice_buttons := {}
## The pictures of the choices.
var thumbs: PieceThumbs
## The picture of each tile shown, by its picture's key.
var _tile_pictures := {}
## Each list's page: row -> page (from 0).
var pages := {}
## The page counter of each list, "2 / 5": row -> label.
var page_labels := {}
## The swatches of the part shown: colour name -> its button.
var swatches := {}
## The name of the colour chosen, over the swatches.
var colour_label: Label
## Which colour of the piece the swatches paint (0 its main cloth).
var zone := 0
## The tabs of the piece's colours, by zone, when it has more than one.
var zone_buttons: Array[Button] = []
## Whether any colour can be chosen now, with the picker open.
var picking := false
## The swatch that opens the picker, and the picker.
var own_button: Button
var picker: ColorPicker
## Whether the camera is near the part (when it has a zone) or on the whole.
var zoomed := true
## The figure dressed now, under the pivot.
var figure: Node3D

var _pivot: Node3D
var _camera: Camera3D
var _panel: VBoxContainer
var _turn := 0.0
var _height := 1.6
var _dirty := false
var _turn_tween: Tween
var _zoom_tween: Tween
## Where the camera looks from and at now, for its moves.
var _from := Vector3(0, 0.9, 3.6)
var _at := Vector3(0, 0.86, 0)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	MenuFrame.backdrop(self)
	var column := MenuFrame.page(self)
	column.add_theme_constant_override("separation", 8)
	back_button = MenuFrame.back_button(column)
	back_button.pressed.connect(func() -> void: back_pressed.emit())
	MenuFrame.heading(column, "¿Quién eres?")

	var halves := HBoxContainer.new()
	halves.add_theme_constant_override("separation", 14)
	halves.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(halves)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = STAGE_SHARE
	left.add_theme_constant_override("separation", 4)
	halves.add_child(left)
	_build_stage(left)
	random_button = MenuFrame.word(left, "⟳  Al azar", 24, Style.DULL_GOLD)
	random_button.pressed.connect(draw_new)

	_panel = VBoxContainer.new()
	_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_panel.size_flags_stretch_ratio = 1.0 - STAGE_SHARE
	_panel.add_theme_constant_override("separation", 10)
	halves.add_child(_panel)

	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(foot)
	next_button = MenuFrame.word(foot, "Siguiente  ›", 32, Style.GOLD)
	next_button.pressed.connect(submit)

	if maker != null and maker.look.is_empty():
		maker.draw_new()
	if thumbs == null and maker != null and dresser != null:
		thumbs = PieceThumbs.new(maker, dresser)
		add_child(thumbs)
	if thumbs != null:
		thumbs.made.connect(_on_picture)
	_refresh()
	_dress()
	_rise()


## Shows a part's colours and choices, the camera going near it.
func show_part(new_part: String) -> void:
	if not PARTS.has(new_part) or not _part_open(new_part):
		return
	part = new_part
	zoomed = true
	zone = 0
	picking = false
	_refresh()
	_aim()


## Chooses one of a list's choices.
func choose(row: String, value: String) -> void:
	match row:
		"body":
			maker.set_body(value)
		"expression":
			maker.set_expression(value)
		"beard":
			maker.set_beard(value)
		_:
			maker.wear(row, value)
	_changed()


## Moves a list's choice one step (-1 back, 1 on), round its ends.
func step(row: String, by: int) -> void:
	var choices := _choices(row)
	if choices.size() < 2:
		return
	var at := maxi(choices.find(_chosen(row)), 0)
	choose(row, choices[posmod(at + by, choices.size())])


## Turns a list's page (-1 back, 1 on), round its ends.
func turn_page(row: String, by: int) -> void:
	var count := page_count(row)
	pages[row] = posmod(int(pages.get(row, 0)) + by, count)
	_refresh(false)


## How many pages a list has.
func page_count(row: String) -> int:
	return maxi(ceili(float(_choices(row).size()) / PAGE), 1)


## Paints the part shown with a colour of its swatches, in the zone chosen.
func pick_colour(name: String) -> void:
	picking = false
	if maker.paint_zone(PART_PAINT[part], zone, name):
		_changed()


## Which colour of the piece the swatches paint.
func show_zone(new_zone: int) -> void:
	if new_zone < 0 or new_zone >= maker.zone_count(PART_PAINT[part]):
		return
	zone = new_zone
	picking = false
	_refresh(false)


## Opens or closes the picker of any colour.
func toggle_picker() -> void:
	if not maker.can_paint_free(PART_PAINT[part]):
		return
	picking = not picking
	_refresh(false)


## Paints the zone shown with any colour (the picker's). The figure is
## dressed again on the next frame; the right side stays as it is, so the
## picker is not rebuilt under the finger.
func pick_free(colour: Color) -> void:
	var paint: String = PART_PAINT[part]
	if not maker.paint_free(paint, zone, colour):
		return
	_dirty = true
	if colour_label != null:
		colour_label.text = _colour_line(paint)
	# the colour is no longer one of the swatches: none of them is ringed
	for n: String in swatches:
		var swatch: Button = swatches[n]
		for state: String in ["normal", "hover", "pressed", "disabled"]:
			swatch.add_theme_stylebox_override(state, _swatch_box(swatch.get_meta("fill"), false))
	if own_button != null:
		for state: String in ["normal", "hover", "pressed", "disabled"]:
			own_button.add_theme_stylebox_override(state, _swatch_box(colour, true))


## Between the whole figure and near the part.
func toggle_zoom() -> void:
	zoomed = not zoomed
	_refresh(false)
	_aim()


## Whether the part shown has a place to go near.
func has_zone() -> bool:
	return ZONES.has(part)


## A whole new look of the same body.
func draw_new() -> void:
	maker.draw_new(maker.body())
	_changed()


## Keeps the look: the names come next.
func submit() -> void:
	made.emit(maker.look.duplicate(true))


## Turns the figure back to face the player.
func face_front() -> void:
	if _turn_tween != null:
		_turn_tween.kill()
	var target := roundf(_turn / TAU) * TAU
	_turn_tween = create_tween()
	_turn_tween.tween_method(func(t: float) -> void: _turn = t, _turn, target, FACE_SECONDS) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## Where the camera looks from and at for the part shown (or the whole).
func view() -> Array:
	var aspect := stage_box.size.x / maxf(stage_box.size.y, 1.0) if stage_box != null and stage_box.size.y > 0 else 0.4
	var tan_half := tan(deg_to_rad(FOV) * 0.5)
	var at_y: float
	var tall: float
	if zoomed and has_zone():
		var zone: Array = ZONES[part]
		at_y = _height * float(zone[0])
		tall = float(zone[1]) / aspect
	else:
		at_y = _height * 0.5
		tall = maxf(_height * WHOLE_ROOM, 0.75 / aspect)
	var distance := tall * 0.5 / tan_half
	return [Vector3(0, at_y, distance), Vector3(0, at_y, 0)]


func _process(_delta: float) -> void:
	if _pivot != null:
		_pivot.rotation.y = _turn
	if _dirty:
		_dirty = false
		_dress()


func _changed() -> void:
	if not _part_open(part):
		part = "clothes"
	_refresh()
	_dirty = true


func _rise() -> void:
	curtain = ColorRect.new()
	curtain.name = "Curtain"
	curtain.color = Style.NIGHT
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(curtain)
	var tween := create_tween()
	tween.tween_property(curtain, "color:a", 0.0, RISE_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void:
		curtain.queue_free()
		curtain = null)


# Whether a part has anything to choose: the bottom, only under a top.
func _part_open(p: String) -> bool:
	if maker == null:
		return false
	if p == "bottom":
		return not maker.offered("bottom").is_empty()
	return true


func _rows_of(p: String) -> Array[String]:
	match p:
		"body":
			return ["body"]
		"face":
			var rows: Array[String] = ["expression"]
			if not maker.beards().is_empty():
				rows.append("beard")
			return rows
	return [p]


func _choices(row: String) -> Array:
	match row:
		"body":
			return CharacterMaker.BODIES
		"expression":
			return maker.expressions()
		"beard":
			return maker.beards()
	return maker.offered(row)


func _chosen(row: String) -> String:
	match row:
		"body":
			return maker.body()
		"expression":
			return String(maker.look.get("expression", ""))
		"beard":
			return maker.beard()
	return maker.worn(row)


func _choice_name(row: String, value: String) -> String:
	match row:
		"body":
			return CharacterMaker.BODY_NAMES[value]
		"expression":
			return CharacterMaker.EXPRESSION_NAMES.get(value, value)
		"beard":
			return CharacterMaker.BEARD_NAMES.get(value, value)
	return maker.piece_name(value)


## Rebuilds the right side. follow: each list turns to the page of what is
## chosen (not when the player turned a page themselves).
func _refresh(follow: bool = true) -> void:
	if maker == null or _panel == null:
		return
	for child in _panel.get_children():
		_panel.remove_child(child)
		child.queue_free()
	part_buttons.clear()
	choice_buttons.clear()
	_tile_pictures.clear()
	page_labels.clear()
	swatches.clear()
	colour_label = null
	zone_buttons.clear()
	own_button = null
	picker = null
	zone = clampi(zone, 0, maxi(maker.zone_count(PART_PAINT[part]) - 1, 0))

	var parts := HFlowContainer.new()
	parts.add_theme_constant_override("h_separation", 14)
	parts.add_theme_constant_override("v_separation", 2)
	_panel.add_child(parts)
	for p: String in PARTS:
		if not _part_open(p):
			continue
		var b := MenuFrame.word(parts, PART_NAMES[p], SIZE_PART, Style.GOLD if p == part else Style.INK_DIM)
		b.pressed.connect(show_part.bind(p))
		part_buttons[p] = b

	_add_swatches(PART_PAINT[part])
	# the picker takes the place of the choices: both would not fit
	if picker != null:
		_rows_done()
		return
	for row in _rows_of(part):
		if follow:
			pages[row] = maxi(_choices(row).find(_chosen(row)), 0) / PAGE
		_add_list(row)
	_rows_done()


func _rows_done() -> void:
	if zoom_button != null:
		zoom_button.visible = has_zone()
		zoom_button.text = "−" if zoomed else "+"


func _add_list(row: String) -> void:
	if _rows_of(part).size() > 1:
		MenuFrame.text(_panel, ROW_NAMES[row], SIZE_SMALL, Style.INK_DIM)
	var choices := _choices(row)
	var page := clampi(int(pages.get(row, 0)), 0, page_count(row) - 1)
	pages[row] = page
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_panel.add_child(grid)
	var buttons: Array[Button] = []
	var chosen := _chosen(row)
	for value: String in choices.slice(page * PAGE, (page + 1) * PAGE):
		var tile := _tile(row, value, value == chosen)
		tile.pressed.connect(choose.bind(row, value))
		grid.add_child(tile)
		buttons.append(tile)
	choice_buttons[row] = buttons
	if page_count(row) > 1:
		var turner := HBoxContainer.new()
		turner.alignment = BoxContainer.ALIGNMENT_CENTER
		turner.add_theme_constant_override("separation", 18)
		_panel.add_child(turner)
		var back := MenuFrame.word(turner, "‹", 36, Style.GOLD)
		back.pressed.connect(turn_page.bind(row, -1))
		var counter := MenuFrame.text(turner, "%d / %d" % [page + 1, page_count(row)], SIZE_SMALL, Style.INK_DIM)
		counter.autowrap_mode = TextServer.AUTOWRAP_OFF
		page_labels[row] = counter
		var on := MenuFrame.word(turner, "›", 36, Style.GOLD)
		on.pressed.connect(turn_page.bind(row, 1))


## A choice's tile: its picture (made the first time, in neutral colours)
## over its name, ringed in cream when it is the one chosen.
func _tile(row: String, value: String, is_chosen: bool) -> Button:
	var tile := Button.new()
	tile.custom_minimum_size = Vector2(0, TILE_HEIGHT)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.focus_mode = Control.FOCUS_NONE
	tile.tooltip_text = _choice_name(row, value)
	tile.set_meta("value", value)
	tile.set_meta("chosen", is_chosen)
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		tile.add_theme_stylebox_override(state, _tile_box(is_chosen))
	var inside := VBoxContainer.new()
	inside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inside.offset_left = 6
	inside.offset_right = -6
	inside.offset_top = 6
	inside.offset_bottom = -4
	inside.add_theme_constant_override("separation", 2)
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(inside)
	var picture := TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.add_child(picture)
	var body_name := value if row == "body" else maker.body()
	if thumbs != null and not (row == "accessory" and value == ""):
		picture.texture = thumbs.texture(body_name, row, value)
		_tile_pictures[thumbs.key_of(body_name, row, value)] = picture
	var name := Label.new()
	name.text = _choice_name(row, value)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name.max_lines_visible = 2
	name.add_theme_font_override("font", Style.bold() if is_chosen else Style.regular())
	name.add_theme_font_size_override("font_size", SIZE_SMALL - 2)
	name.add_theme_color_override("font_color", Style.GOLD if is_chosen else Style.INK)
	name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.add_child(name)
	WordAnswer.attach(tile)
	return tile


static func _tile_box(chosen: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(Style.NIGHT, 0.55)
	box.border_color = Style.CREAM if chosen else Color(Style.INK_FAINT, 0.6)
	box.set_border_width_all(3 if chosen else 1)
	box.set_corner_radius_all(12)
	return box


func _on_picture(key: String, texture: Texture2D) -> void:
	var picture: TextureRect = _tile_pictures.get(key)
	if picture != null and is_instance_valid(picture):
		picture.texture = texture


func _add_swatches(paint: String) -> void:
	if not maker.can_paint(paint):
		return
	var count := maker.zone_count(paint)
	if count > 1:
		var tabs := HBoxContainer.new()
		tabs.add_theme_constant_override("separation", 14)
		_panel.add_child(tabs)
		for z in count:
			var tab := MenuFrame.word(tabs, ZONE_NAMES[z], SIZE_SMALL, Style.GOLD if z == zone else Style.INK_DIM)
			tab.pressed.connect(show_zone.bind(z))
			zone_buttons.append(tab)
	colour_label = MenuFrame.text(_panel, _colour_line(paint), SIZE_SMALL, Style.INK_DIM)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	_panel.add_child(flow)
	var chosen := maker.zone_name(paint, zone)
	var colours := maker.colours(paint)
	for n: String in colours:
		var rgb: Array = colours[n]
		var swatch := Button.new()
		swatch.custom_minimum_size = Vector2(SWATCH, SWATCH)
		swatch.tooltip_text = n
		swatch.focus_mode = Control.FOCUS_NONE
		var fill := Color8(int(rgb[0]), int(rgb[1]), int(rgb[2]))
		for state: String in ["normal", "hover", "pressed", "disabled"]:
			swatch.add_theme_stylebox_override(state, _swatch_box(fill, n == chosen))
		swatch.set_meta("fill", fill)
		swatch.pressed.connect(pick_colour.bind(n))
		flow.add_child(swatch)
		swatches[n] = swatch
	if not maker.can_paint_free(paint):
		return
	# the last swatch: any colour, showing the zone's own when it has one
	own_button = Button.new()
	own_button.custom_minimum_size = Vector2(SWATCH, SWATCH)
	own_button.text = "+"
	own_button.tooltip_text = "Cualquier color"
	own_button.focus_mode = Control.FOCUS_NONE
	own_button.add_theme_font_size_override("font_size", 20)
	own_button.add_theme_color_override("font_color", Style.CREAM)
	var own := chosen == CharacterMaker.OWN
	var fill := _rgb_colour(maker.zone_rgb(paint, zone)) if own else Color(Style.NIGHT, 0.8)
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		own_button.add_theme_stylebox_override(state, _swatch_box(fill, own or picking))
	own_button.pressed.connect(toggle_picker)
	flow.add_child(own_button)
	if picking:
		picker = ColorPicker.new()
		picker.edit_alpha = false
		picker.picker_shape = ColorPicker.SHAPE_HSV_RECTANGLE
		picker.sampler_visible = false
		picker.color_modes_visible = false
		picker.sliders_visible = false
		picker.hex_visible = false
		picker.presets_visible = false
		picker.can_add_swatches = false
		picker.color = _rgb_colour(maker.zone_rgb(paint, zone))
		picker.color_changed.connect(pick_free)
		_panel.add_child(picker)
		var done := MenuFrame.word(_panel, "Listo", SIZE_SMALL, Style.GOLD)
		done.pressed.connect(toggle_picker)


## "Principal: jade", "Ojos: propio", "Detalles: a juego".
func _colour_line(paint: String) -> String:
	var title: String = PAINT_NAMES.get(paint, "Color")
	if maker.zone_count(paint) > 1:
		title = ZONE_NAMES[zone]
	var name := maker.zone_name(paint, zone)
	return "%s: %s" % [title, name if name != "" else "a juego"]


static func _rgb_colour(rgb: Array) -> Color:
	if rgb.size() < 3:
		return Color.GRAY
	return Color8(int(rgb[0]), int(rgb[1]), int(rgb[2]))


static func _swatch_box(fill: Color, chosen: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(int(SWATCH / 2.0))
	box.border_color = Style.CREAM if chosen else Color(Style.NIGHT, 0.6)
	box.set_border_width_all(4 if chosen else 2)
	box.anti_aliasing = true
	return box


func _build_stage(column: VBoxContainer) -> void:
	stage_box = SubViewportContainer.new()
	stage_box.name = "Stage"
	stage_box.stretch = true
	stage_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_box.mouse_filter = Control.MOUSE_FILTER_STOP
	stage_box.gui_input.connect(_on_stage_input)
	stage_box.resized.connect(func() -> void: _aim(true))
	column.add_child(stage_box)
	stage = SubViewport.new()
	stage.own_world_3d = true
	stage.transparent_bg = true
	stage.msaa_3d = Viewport.MSAA_4X
	stage_box.add_child(stage)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(1, 0.97, 0.9)
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	stage.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 25, 0)
	sun.light_energy = 0.95
	stage.add_child(sun)
	var back := DirectionalLight3D.new()
	back.rotation_degrees = Vector3(-20, 200, 0)
	back.light_energy = 0.35
	back.light_color = Color(1, 0.85, 0.6)
	stage.add_child(back)
	_camera = Camera3D.new()
	_camera.fov = FOV
	stage.add_child(_camera)
	_pivot = Node3D.new()
	stage.add_child(_pivot)

	# the magnifier, at the figure's top right: the whole figure or near
	zoom_button = Style.word_button("−", 34, Style.CREAM, true)
	zoom_button.name = "Zoom"
	zoom_button.custom_minimum_size = Vector2(52, 52)
	var ring := StyleBoxFlat.new()
	ring.bg_color = Color(Style.WOOD, 0.85)
	ring.border_color = Style.WOOD_EDGE
	ring.set_border_width_all(2)
	ring.set_corner_radius_all(26)
	for state: String in ["normal", "hover", "pressed"]:
		zoom_button.add_theme_stylebox_override(state, ring)
	zoom_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	zoom_button.offset_left = -56
	zoom_button.offset_right = -4
	zoom_button.offset_top = 4
	zoom_button.offset_bottom = 56
	zoom_button.pressed.connect(toggle_zoom)
	stage_box.add_child(zoom_button)


func _on_stage_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).double_click:
		face_front()
	elif event is InputEventScreenTouch and (event as InputEventScreenTouch).double_tap:
		face_front()
	elif event is InputEventMouseMotion and (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT:
		_turn_by((event as InputEventMouseMotion).relative.x)
	elif event is InputEventScreenDrag:
		_turn_by((event as InputEventScreenDrag).relative.x)


func _turn_by(pixels: float) -> void:
	if _turn_tween != null:
		_turn_tween.kill()
	_turn += pixels * TURN_PER_PIXEL


## Moves the camera to the view of the part shown; at once when told.
func _aim(at_once: bool = false) -> void:
	if _camera == null:
		return
	var v := view()
	if _zoom_tween != null:
		_zoom_tween.kill()
	if at_once or not is_inside_tree():
		_from = v[0]
		_at = v[1]
		_camera.look_at_from_position(_from, _at)
		return
	var from0 := _from
	var at0 := _at
	_zoom_tween = create_tween()
	_zoom_tween.tween_method(func(t: float) -> void:
		_from = from0.lerp(v[0], t)
		_at = at0.lerp(v[1], t)
		_camera.look_at_from_position(_from, _at), 0.0, 1.0, ZOOM_SECONDS) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Dresses the figure anew with the look as it is.
func _dress() -> void:
	if dresser == null or maker == null or maker.look.is_empty():
		return
	var body := dresser.dress(maker.look)
	if body == null:
		return
	if figure != null:
		_pivot.remove_child(figure)
		figure.queue_free()
	figure = body
	_pivot.add_child(figure)
	CharacterDresser.play(figure, "idle")
	var box := ValleyCard.bounds(figure)
	if box.size.y > 0.5:
		_height = box.end.y
	_aim(true)
