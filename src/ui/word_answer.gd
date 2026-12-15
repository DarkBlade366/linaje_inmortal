class_name WordAnswer
extends RefCounted
## How a button made of words answers a touch: it grows and lights under the
## pointer (or when chosen with the keys) and sinks while pressed, so a touch
## is always seen. Only the look changes: the action is not delayed.

const HOVER_SCALE := 1.08
const PRESS_SCALE := 0.9
const HOVER_LIGHT := Color(1.3, 1.25, 1.15)
const PRESS_LIGHT := Color(1.7, 1.6, 1.4)
const ANSWER_SECONDS := 0.12


## Makes [param button] answer touches. Safe to call once per button.
static func attach(button: Button) -> void:
	if button.has_meta("answers"):
		return
	button.set_meta("answers", true)
	button.pivot_offset = button.size / 2.0
	button.resized.connect(func() -> void: button.pivot_offset = button.size / 2.0)
	button.mouse_entered.connect(func() -> void: _answer(button, HOVER_SCALE, HOVER_LIGHT))
	button.mouse_exited.connect(func() -> void: _answer(button, 1.0, Color.WHITE))
	button.focus_entered.connect(func() -> void: _answer(button, HOVER_SCALE, HOVER_LIGHT))
	button.focus_exited.connect(func() -> void: _answer(button, 1.0, Color.WHITE))
	button.button_down.connect(func() -> void: _answer(button, PRESS_SCALE, PRESS_LIGHT))
	button.button_up.connect(func() -> void:
		# a button let go as it leaves the screen has nowhere to look for the pointer
		if not button.is_inside_tree():
			return
		var over := button.get_global_rect().has_point(button.get_global_mouse_position())
		_answer(button, HOVER_SCALE if over else 1.0, HOVER_LIGHT if over else Color.WHITE))


static func _answer(button: Button, to_scale: float, light: Color) -> void:
	if not button.is_inside_tree():
		return
	# A word that cannot be pressed does not answer, but always settles back.
	if button.disabled and to_scale != 1.0:
		return
	var tween := button.create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(button, "scale", Vector2.ONE * to_scale, ANSWER_SECONDS)
	tween.tween_property(button, "self_modulate", light, ANSWER_SECONDS)
