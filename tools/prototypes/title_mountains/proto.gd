extends Control
## Prototype of the new title. Arguments after "--":
##   --variant=fire|elements   how the name of the game shines
##   --font=cinzel|kaushan|yuji|marcellus|noto
##   --sheet                   show the four fonts instead of the title
##   --shot=path.png --after=3 save a picture and quit

const FONTS := {
	"cinzel": "res://fonts/cinzeldecorative_CinzelDecorative-Bold.ttf",
	"kaushan": "res://fonts/kaushanscript_KaushanScript-Regular.ttf",
	"yuji": "res://fonts/yujisyuku_YujiSyuku-Regular.ttf",
	"marcellus": "res://fonts/marcellussc_MarcellusSC-Regular.ttf",
	"noto": "res://assets/fonts/NotoSerif-Bold.ttf",
}
const LABELS := {
	"cinzel": "Cinzel Decorative (épica)",
	"kaushan": "Kaushan Script (pincel)",
	"yuji": "Yuji Syuku (pincel oriental)",
	"marcellus": "Marcellus SC (sobria, afilada)",
}

const TITLE_SHADER := "
shader_type canvas_item;
uniform int mode = 0;
uniform vec2 box = vec2(600.0, 90.0);
uniform float reveal = 2.0;
uniform float shine_every = 5.0;
varying vec2 pos;

vec3 element(float t) {
	vec3 c[5] = vec3[5](vec3(0.43, 0.66, 0.86), vec3(0.53, 0.81, 0.68), vec3(0.86, 0.42, 0.28), vec3(0.79, 0.63, 0.35), vec3(0.90, 0.91, 0.94));
	t = fract(t) * 5.0;
	int i = int(floor(t));
	return mix(c[i], c[(i + 1) % 5], smoothstep(0.0, 1.0, fract(t)));
}

void vertex() { pos = VERTEX; }

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float x = pos.x / box.x;
	float y = clamp(pos.y / box.y, 0.0, 1.0);
	vec3 gold = vec3(0.914, 0.698, 0.298);
	vec3 c;
	if (mode == 0) {
		float flick = 0.06 * sin(TIME * 3.0 + x * 9.0) + 0.04 * sin(TIME * 5.1 - x * 15.0);
		float h = y + flick;
		vec3 hot = vec3(1.0, 0.95, 0.82);
		vec3 ember = vec3(0.86, 0.36, 0.22);
		c = h < 0.5 ? mix(hot, gold, smoothstep(0.1, 0.5, h)) : mix(gold, ember, smoothstep(0.5, 1.0, h));
	} else {
		vec3 e = element(x * 0.9 - TIME * 0.07);
		c = mix(gold, e, 0.6);
	}
	// A glint that crosses the name now and then.
	float phase = mod(TIME, shine_every) / shine_every * 2.2 - 0.6;
	float glint = exp(-pow((x - phase - (y - 0.5) * 0.25) * 9.0, 2.0));
	c = mix(c, vec3(1.0, 0.98, 0.92), glint * 0.75);
	// Letters light one by one at first.
	float edge = reveal * 1.2 - 0.1;
	float lit = 1.0 - smoothstep(edge - 0.08, edge, x);
	float spark = exp(-pow((x - edge) * 22.0, 2.0)) * step(reveal, 1.0);
	c += vec3(1.0, 0.8, 0.4) * spark;
	COLOR = vec4(c, tex.a * COLOR.a * max(lit, spark));
}
"

var variant := "fire"
var font_key := "cinzel"
var sheet := false
var shot := ""
var after := 3.0
var _titles: Array[Label] = []


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=", true, 1)
		match parts[0]:
			"variant": variant = parts[1]
			"font": font_key = parts[1]
			"sheet": sheet = true
			"shot": shot = parts[1]
			"after": after = float(parts[1])
	theme = Style.theme()
	add_child(Backdrop.new())
	if sheet:
		_build_sheet()
	else:
		_build_title()
	if shot != "":
		await get_tree().create_timer(after).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shot)
		get_tree().quit()


func _build_title() -> void:
	add_child(Mountains.new())
	var halo := _Halo.new()
	add_child(halo)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.offset_left = 40
	column.offset_right = -40
	column.offset_top = 120
	column.offset_bottom = -60
	column.add_theme_constant_override("separation", 6)
	add_child(column)
	var size: int = {"cinzel": 60, "marcellus": 66, "kaushan": 86, "yuji": 70, "noto": 64}[font_key]
	var title := _title_label(column, "Linaje Inmortal", size)
	_reveal(title, 2.4)
	var sub := Label.new()
	sub.text = "El talento se agota; la llama no."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_override("font", Style.italic())
	sub.add_theme_font_size_override("font_size", Style.SIZE_BODY)
	sub.add_theme_color_override("font_color", Style.INK_DIM)
	sub.modulate.a = 0.0
	column.add_child(sub)
	create_tween().tween_property(sub, "modulate:a", 1.0, 1.0).set_delay(2.2)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(gap)
	var menu := VBoxContainer.new()
	menu.add_theme_constant_override("separation", 10)
	menu.modulate.a = 0.0
	column.add_child(menu)
	create_tween().tween_property(menu, "modulate:a", 1.0, 0.8).set_delay(2.8)
	var main := Button.new()
	main.text = "Continuar"
	main.custom_minimum_size = Vector2(0, 92)
	main.add_theme_font_override("font", load(FONTS[font_key]))
	main.add_theme_font_size_override("font_size", 34)
	main.add_theme_color_override("font_color", Style.GOLD)
	menu.add_child(main)
	var who := Label.new()
	who.text = "Zhao Mei · Temple del Cuerpo, etapa 4"
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	who.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
	who.add_theme_color_override("font_color", Style.INK_DIM)
	menu.add_child(who)
	for text in ["Nueva partida", "Ajustes"]:
		var b := Button.new()
		b.text = text
		b.add_theme_font_override("font", load(FONTS[font_key]))
		b.add_theme_font_size_override("font_size", 28)
		Style.make_plain(b)
		b.add_theme_color_override("font_color", Style.INK)
		menu.add_child(b)
	halo.target = title


func _build_sheet() -> void:
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.offset_left = 30
	column.offset_right = -30
	column.offset_top = 40
	column.add_theme_constant_override("separation", 4)
	add_child(column)
	for key: String in ["cinzel", "kaushan", "yuji", "marcellus"]:
		font_key = key
		var note := Label.new()
		note.text = LABELS[key]
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note.add_theme_font_size_override("font_size", Style.SIZE_SMALL)
		note.add_theme_color_override("font_color", Style.INK_DIM)
		column.add_child(note)
		var size := 64 if key in ["cinzel", "marcellus"] else 78
		_title_label(column, "Linaje Inmortal", size)
		var buttons := Label.new()
		buttons.text = "Continuar · Nueva partida · Ajustes"
		buttons.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		buttons.add_theme_font_override("font", load(FONTS[key]))
		buttons.add_theme_font_size_override("font_size", 28)
		buttons.add_theme_color_override("font_color", Style.INK)
		column.add_child(buttons)
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(0, 26)
		column.add_child(gap)


func _title_label(column: Control, text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", load(FONTS[font_key]))
	label.add_theme_font_size_override("font_size", font_size)
	var shader := Shader.new()
	shader.code = TITLE_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("mode", 0 if variant == "fire" else 1)
	label.material = mat
	column.add_child(label)
	label.resized.connect(func() -> void: mat.set_shader_parameter("box", label.size))
	_titles.append(label)
	return label


func _reveal(label: Label, seconds: float) -> void:
	var mat := label.material as ShaderMaterial
	mat.set_shader_parameter("reveal", 0.0)
	create_tween().tween_method(func(v: float) -> void: mat.set_shader_parameter("reveal", v), 0.0, 1.0, seconds).set_delay(0.4)


class _Halo:
	extends Control
	var target: Label
	var t := 0.0

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	func _draw() -> void:
		if target == null:
			return
		var centre := target.global_position + target.size * 0.5
		Style.draw_glow(self, centre, 330, Style.GOLD, 0.35 + 0.05 * sin(t * 1.1))
