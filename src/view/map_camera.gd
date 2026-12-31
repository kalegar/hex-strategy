class_name MapCamera
extends Camera2D
## Pans with WASD, the arrow keys or a middle drag, and a right drag while that
## is not aiming a move. Zooms with the wheel,
## keeping the point under the mouse still. On a map that wraps, it pans east and
## west without end, and cannot zoom out far enough to show anything twice.

const PAN_SPEED: float = 900.0
const ZOOM_STEP: float = 1.15
const MIN_ZOOM: float = 0.25
const MAX_ZOOM: float = 3.0
## How near the edge of the screen, in pixels, the mouse pans while aiming a move.
const EDGE: float = 48.0

## The camera's center stays inside this area. Unlimited while empty.
var area: Rect2 = Rect2()
## The width after which a wrapping map repeats, or 0.
var period: float = 0.0
## How much wider the far edge of what is shown is than the middle.
var stretch: float = 1.0

## Cleared while the right button aims moves instead. See MapView.can_aim.
var right_drag_pans: bool = true

## Set while a move is aimed, so that one can be planned beyond the screen.
var edge_pans: bool = false
var _dragging: bool = false


## Centers on an area and zooms so that all of it is visible.
func frame(new_area: Rect2, new_period: float = 0.0) -> void:
	area = new_area
	period = new_period
	position = area.get_center()
	if area.has_area():
		var fit: Vector2 = get_viewport_rect().size / area.size
		zoom = Vector2.ONE * minf(fit.x, fit.y) * 0.95
		limit_zoom()


## Centers on part of an area, zoomed so that all of that part is visible.
func frame_part(new_area: Rect2, new_period: float, part: Rect2) -> void:
	area = new_area
	period = new_period
	position = part.get_center()
	var fit: Vector2 = get_viewport_rect().size / part.size
	zoom = Vector2.ONE * minf(fit.x, fit.y)
	limit_zoom()


## Zooms by a factor around a point given relative to the middle of the screen.
func zoom_at(factor: float, from_center: Vector2) -> void:
	var old_zoom: float = zoom.x
	zoom = Vector2.ONE * old_zoom * factor
	limit_zoom()
	var new_zoom: float = zoom.x
	_move_to(position + from_center / old_zoom - from_center / new_zoom)


## The farthest out the camera goes.
func min_zoom() -> float:
	if period <= 0.0:
		return MIN_ZOOM
	return maxf(MIN_ZOOM, get_viewport_rect().size.x * stretch / period)


func limit_zoom() -> void:
	var lowest: float = min_zoom()
	zoom = Vector2.ONE * clampf(zoom.x, lowest, maxf(MAX_ZOOM, lowest))


## Pans by a distance on the map.
func drag(by: Vector2) -> void:
	_move_to(position + by)


## Which way the mouse at this place on a screen of this size asks to pan.
static func edge_direction(mouse: Vector2, size: Vector2) -> Vector2:
	return Vector2(
		float(mouse.x >= size.x - EDGE) - float(mouse.x <= EDGE),
		float(mouse.y >= size.y - EDGE) - float(mouse.y <= EDGE)
	)


## Pans if edges do and the mouse is near one.
func edge_pan(mouse: Vector2, delta: float) -> void:
	if edge_pans:
		_pan(edge_direction(mouse, get_viewport_rect().size), delta)


func _process(delta: float) -> void:
	# The window or the view may have changed.
	limit_zoom()
	var direction: Vector2 = Vector2(
		_axis(KEY_A, KEY_LEFT, KEY_D, KEY_RIGHT),
		_axis(KEY_W, KEY_UP, KEY_S, KEY_DOWN)
	)
	_pan(direction, delta)
	edge_pan(get_viewport().get_mouse_position(), delta)


func _pan(direction: Vector2, delta: float) -> void:
	if direction != Vector2.ZERO:
		# Divided by zoom so that panning looks equally fast at every zoom level.
		drag(direction.normalized() * PAN_SPEED * delta / zoom.x)


func _unhandled_input(event: InputEvent) -> void:
	var button: InputEventMouseButton = event as InputEventMouseButton
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if button:
		var from_center: Vector2 = button.position - get_viewport_rect().size / 2.0
		match button.button_index:
			MOUSE_BUTTON_RIGHT:
				_dragging = button.pressed and right_drag_pans
			MOUSE_BUTTON_MIDDLE:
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
			drag(-motion.relative / zoom.x)


## Centers on a point, as far as the area allows.
func center_on(point: Vector2) -> void:
	_move_to(point)


## Centers on a point, unless it is already comfortably on screen.
func bring_into_view(point: Vector2) -> void:
	if period > 0.0:
		# Whichever copy of it is nearest.
		point.x = position.x + wrapf(point.x - position.x, -period / 2.0, period / 2.0)
	var size: Vector2 = get_viewport_rect().size / zoom.x
	# The outer part of the screen is where the panels are.
	var comfortable: Rect2 = Rect2(position - size * 0.3, size * 0.6)
	if not comfortable.has_point(point):
		_move_to(point)


func _move_to(target: Vector2) -> void:
	if not area.has_area():
		position = target
		return
	position = target.clamp(area.position, area.end)
	if period > 0.0:
		position.x = area.position.x + fposmod(target.x - area.position.x, period)


func _axis(low: Key, low_alt: Key, high: Key, high_alt: Key) -> float:
	var low_held: bool = Input.is_physical_key_pressed(low) or Input.is_physical_key_pressed(low_alt)
	var high_held: bool = Input.is_physical_key_pressed(high) or Input.is_physical_key_pressed(high_alt)
	return float(high_held) - float(low_held)
