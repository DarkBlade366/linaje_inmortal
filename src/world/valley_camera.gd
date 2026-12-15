class_name ValleyCamera
extends Camera3D
## The camera over the valley: it looks at a point on the ground, from the
## front at first and from any side once turned. Far out it looks down steeply to show the whole valley; close in it
## leans towards the front to show the buildings' faces. It never leaves the
## valley's floor.
##
## Phone: one finger drags the valley, two pinch to zoom and twist to turn.
## PC: the mouse drags with its left button and turns with its right one, the
## wheel zooms, WASD and the arrows move, Q and E turn.

const FAR := 78.0
const NEAR := 16.0
const PITCH_FAR := 50.0
const PITCH_NEAR := 35.0
## Where the point looked at may go: the floor in front of the mountains.
const BOUNDS := Rect2(Vector2(-38, -40), Vector2(76, 66))
## Metres moved by a key in a second, at the zoom of the whole valley.
const KEY_SPEED := 40.0
## How quickly a glide closes in on its point (share per second).
const GLIDE_SPEED := 4.0
## How much one wheel step zooms.
const WHEEL_STEP := 0.08
## Screen pixels a press may move and still be a tap.
const TAP_SLOP := 12.0
## Radians a key turns in a second.
const KEY_TURN := 1.6
## Radians the right mouse button turns for a pixel dragged across.
const MOUSE_TURN := 0.008

## The point on the ground looked at (x, z).
var focus := Vector2(0, -6)
## 0 shows the whole valley, 1 is as close as it goes.
var zoom := 0.0
## How far the camera has gone round the point looked at, in radians: 0 looks
## from the front (from +z), and it grows turning the valley to the left.
var yaw := 0.0

signal tapped(screen_point: Vector2)
## The player moved, zoomed or turned the view: once a gesture that changed
## it ends (a finger or the mouse lifted, the keys let go), at once for a
## wheel step or a trackpad's pinch. A glide is not the player's.
signal moved

var _touches := {}
var _glide := Vector2.ZERO
var _gliding := false
var _pinch_from := 0.0
var _press_at := Vector2.ZERO
var _moved := false
var _dragging := false
var _turning := false
var _twist_from := NAN
# Whether the gesture under way, or the keys held, changed the view.
var _changed := false
var _keyed := false


func _ready() -> void:
	fov = 42.0
	keep_aspect = Camera3D.KEEP_WIDTH
	far = 500.0
	place()


## How far the camera is from the point it looks at.
func distance() -> float:
	return lerpf(FAR, NEAR, zoom)


## How far down it looks, in degrees.
func pitch() -> float:
	return lerpf(PITCH_FAR, PITCH_NEAR, zoom)


## Puts the camera where focus and zoom say.
func place() -> void:
	focus = clamp_focus(focus)
	var p := deg_to_rad(pitch())
	var at := Vector3(focus.x, 0.0, focus.y)
	var from := at + Vector3(sin(yaw) * cos(p), sin(p), cos(yaw) * cos(p)) * distance()
	look_at_from_position(from, at)


static func clamp_focus(f: Vector2) -> Vector2:
	return Vector2(clampf(f.x, BOUNDS.position.x, BOUNDS.end.x), clampf(f.y, BOUNDS.position.y, BOUNDS.end.y))


## Moves the point looked at by this many metres, as the screen shows them
## (x to its right, y towards the viewer), and places the camera.
func pan(by: Vector2) -> void:
	focus += screen_to_ground(by, yaw)
	place()


## A move as the screen shows it (x right, y towards the viewer) as a move on
## the ground, for a camera turned by yaw.
static func screen_to_ground(by: Vector2, turned: float) -> Vector2:
	var right := Vector2(cos(turned), -sin(turned))
	var towards := Vector2(sin(turned), cos(turned))
	return right * by.x + towards * by.y


## Turns round the point looked at by this many radians (positive turns the
## valley to the left), and places the camera.
func turn_by(radians: float) -> void:
	yaw = wrapf(yaw + radians, -PI, PI)
	place()


## Moves as a drag of these screen pixels would: the ground under the finger
## follows it.
func drag(pixels: Vector2) -> void:
	pan(-pixels * metres_per_pixel())


## Ground metres a screen pixel covers at the point looked at.
func metres_per_pixel() -> float:
	var h := get_viewport().get_visible_rect().size.x if is_inside_tree() else 720.0
	return 2.0 * distance() * tan(deg_to_rad(fov) * 0.5) / maxf(h, 1.0)


## Zooms in (positive) or out (negative) by this share of the whole range.
func zoom_by(amount: float) -> void:
	zoom = clampf(zoom + amount, 0.0, 1.0)
	place()


## Glides the point looked at to [param where] (on the ground) in a short,
## soft move; a drag of the player's stops it.
func glide_to(where: Vector2) -> void:
	_glide = clamp_focus(where)
	_gliding = true


## Whether the camera is gliding somewhere.
func is_gliding() -> bool:
	return _gliding


func _process(delta: float) -> void:
	if _gliding:
		focus = focus.lerp(_glide, minf(delta * GLIDE_SPEED, 1.0))
		if focus.distance_to(_glide) < 0.05:
			focus = _glide
			_gliding = false
		place()
	var dir := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		dir.x -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		dir.x += 1
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		dir.y -= 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		dir.y += 1
	if dir != Vector2.ZERO:
		pan(dir.normalized() * KEY_SPEED * delta * distance() / FAR)
		_keyed = true
	var spin := 0.0
	if Input.is_physical_key_pressed(KEY_Q):
		spin -= 1.0
	if Input.is_physical_key_pressed(KEY_E):
		spin += 1.0
	if spin != 0.0:
		turn_by(spin * KEY_TURN * delta)
		_keyed = true
	elif dir == Vector2.ZERO and _keyed:
		_keyed = false
		moved.emit()


## Takes the input meant for the valley. Returns true when it used it.
func handle(event: InputEvent) -> bool:
	if event is InputEventScreenDrag or (event is InputEventMouseMotion and (event as InputEventMouseMotion).button_mask != 0):
		_gliding = false
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_touches[t.index] = t.position
			if _touches.size() == 1:
				_press_at = t.position
				_moved = false
			else:
				_moved = true
				_pinch_from = _spread()
				_twist_from = _twist()
		else:
			_touches.erase(t.index)
			if _touches.is_empty() and not _moved:
				tapped.emit(t.position)
			if _touches.is_empty():
				_end_gesture()
			_pinch_from = _spread()
			_twist_from = _twist()
		return true
	if event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		_touches[d.index] = d.position
		if _touches.size() >= 2:
			var now := _spread()
			if _pinch_from > 0.0:
				zoom_by((now - _pinch_from) / 600.0)
				_changed = true
			_pinch_from = now
			var angle := _twist()
			if not is_nan(_twist_from):
				turn_by(angle_difference(_twist_from, angle))
				_changed = true
			_twist_from = angle
		else:
			_note_move(d.position)
			if _moved:
				drag(d.relative)
				_changed = true
		return true
	if event is InputEventMouseButton:
		var b := event as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_WHEEL_UP and b.pressed:
			zoom_by(WHEEL_STEP)
			moved.emit()
			return true
		if b.button_index == MOUSE_BUTTON_WHEEL_DOWN and b.pressed:
			zoom_by(-WHEEL_STEP)
			moved.emit()
			return true
		if b.button_index == MOUSE_BUTTON_RIGHT:
			_turning = b.pressed
			if not b.pressed:
				_end_gesture()
			return true
		if b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed:
				_dragging = true
				_press_at = b.position
				_moved = false
			else:
				_dragging = false
				if not _moved:
					tapped.emit(b.position)
				_end_gesture()
			return true
	if event is InputEventMouseMotion and _turning:
		turn_by((event as InputEventMouseMotion).relative.x * MOUSE_TURN)
		_changed = true
		return true
	if event is InputEventMouseMotion and _dragging:
		var m := event as InputEventMouseMotion
		_note_move(m.position)
		if _moved:
			drag(m.relative)
			_changed = true
		return true
	if event is InputEventMagnifyGesture:
		zoom_by(((event as InputEventMagnifyGesture).factor - 1.0) * 0.5)
		moved.emit()
		return true
	return false


# A gesture ended: if it changed the view, the player moved it.
func _end_gesture() -> void:
	if _changed:
		_changed = false
		moved.emit()


func _note_move(at: Vector2) -> void:
	if not _moved and at.distance_to(_press_at) > TAP_SLOP:
		_moved = true


# The angle of the line between the first two fingers on the screen, or NAN
# with fewer than two.
func _twist() -> float:
	if _touches.size() < 2:
		return NAN
	var pts: Array = _touches.values()
	return ((pts[1] as Vector2) - (pts[0] as Vector2)).angle()


func _spread() -> float:
	if _touches.size() < 2:
		return 0.0
	var pts: Array = _touches.values()
	return (pts[0] as Vector2).distance_to(pts[1])


## The point on the ground (y = 0) under a screen point, or null if the ray
## misses it.
func ground_point(screen_point: Vector2) -> Variant:
	var origin := project_ray_origin(screen_point)
	var dir := project_ray_normal(screen_point)
	if dir.y >= -0.0001:
		return null
	var t := -origin.y / dir.y
	var hit := origin + dir * t
	return Vector2(hit.x, hit.z)
