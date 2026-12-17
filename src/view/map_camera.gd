class_name MapCamera
extends Camera2D
## Pans with WASD, the arrow keys or a right or middle drag. Zooms with the wheel,
## keeping the point under the mouse still.

const PAN_SPEED: float = 900.0
const ZOOM_STEP: float = 1.15
const MIN_ZOOM: float = 0.25
const MAX_ZOOM: float = 3.0

## The camera's center stays inside this area. Unlimited while empty.
var area: Rect2 = Rect2()

var _dragging: bool = false


## Centers on an area and zooms so that all of it is visible.
func frame(new_area: Rect2) -> void:
	area = new_area
	position = area.get_center()
	if area.has_area():
		var fit: Vector2 = get_viewport_rect().size / area.size
		zoom = Vector2.ONE * clampf(minf(fit.x, fit.y) * 0.95, MIN_ZOOM, MAX_ZOOM)


## Zooms by a factor around a point given relative to the middle of the screen.
func zoom_at(factor: float, from_center: Vector2) -> void:
	var old_zoom: float = zoom.x
	var new_zoom: float = clampf(old_zoom * factor, MIN_ZOOM, MAX_ZOOM)
	zoom = Vector2.ONE * new_zoom
	_move_to(position + from_center / old_zoom - from_center / new_zoom)


func _process(delta: float) -> void:
	var direction: Vector2 = Vector2(
		_axis(KEY_A, KEY_LEFT, KEY_D, KEY_RIGHT),
		_axis(KEY_W, KEY_UP, KEY_S, KEY_DOWN)
	)
	if direction != Vector2.ZERO:
		# Divided by zoom so that panning looks equally fast at every zoom level.
		_move_to(position + direction.normalized() * PAN_SPEED * delta / zoom.x)


func _unhandled_input(event: InputEvent) -> void:
	var button: InputEventMouseButton = event as InputEventMouseButton
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if button:
		var from_center: Vector2 = button.position - get_viewport_rect().size / 2.0
		match button.button_index:
			MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
				_dragging = button.pressed
			MOUSE_BUTTON_WHEEL_UP:
				if button.pressed:
					zoom_at(ZOOM_STEP, from_center)
			MOUSE_BUTTON_WHEEL_DOWN:
				if button.pressed:
					zoom_at(1.0 / ZOOM_STEP, from_center)
	elif motion and _dragging:
		# The release can be missed, for example if it happens over the UI.
		_dragging = motion.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE) != 0
		if _dragging:
			_move_to(position - motion.relative / zoom.x)


## Centers on a point, unless it is already comfortably on screen.
func bring_into_view(point: Vector2) -> void:
	var size: Vector2 = get_viewport_rect().size / zoom.x
	# The outer part of the screen is where the panels are.
	var comfortable: Rect2 = Rect2(position - size * 0.3, size * 0.6)
	if not comfortable.has_point(point):
		_move_to(point)


func _move_to(target: Vector2) -> void:
	position = target.clamp(area.position, area.end) if area.has_area() else target


func _axis(low: Key, low_alt: Key, high: Key, high_alt: Key) -> float:
	var low_held: bool = Input.is_physical_key_pressed(low) or Input.is_physical_key_pressed(low_alt)
	var high_held: bool = Input.is_physical_key_pressed(high) or Input.is_physical_key_pressed(high_alt)
	return float(high_held) - float(low_held)
