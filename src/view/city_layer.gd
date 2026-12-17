class_name CityLayer
extends Node2D
## Draws borders, cities and the tiles the selected city is working.

const FONT_SIZE: int = 16

var _layout: HexLayout
var _state: GameState
var _rules: Ruleset
var _selected_id: int = 0
## The hexes in sight. What is elsewhere is remembered, and drawn fogged.
## Everything is drawn in full while this is empty.
var _visible: Dictionary[Vector2i, bool] = {}
## Where each city's name is drawn, by city ID.
var _labels: Dictionary[int, Rect2] = {}


func show_cities(
	state: GameState, rules: Ruleset, layout: HexLayout,
	visible_now: Dictionary[Vector2i, bool] = {}
) -> void:
	_visible = visible_now
	_state = state
	_rules = rules
	_layout = layout
	_labels.clear()
	for city: City in state.cities():
		_labels[city.id] = _label_rect(city)
	queue_redraw()


func select(city_id: int) -> void:
	_selected_id = city_id
	queue_redraw()


## The ID of the city whose name is at this position, or 0.
func city_label_at(point: Vector2) -> int:
	for city_id: int in _labels:
		if _labels[city_id].has_point(point):
			return city_id
	return 0


func is_fogged(hex: Vector2i) -> bool:
	return not _visible.is_empty() and not _visible.has(hex)


## The color to draw something on this hex with.
func shade(color: Color, hex: Vector2i) -> Color:
	return color.darkened(MapView.FOG_SHADE) if is_fogged(hex) else color


func _label_text(city: City) -> String:
	var text: String = "%s (%d)" % [city.name, city.population]
	if city.health < _rules.combat.city_health:
		text += " %d/%d" % [city.health, _rules.combat.city_health]
	return text


## The box behind a city's name, above the units that may share the hex.
func _label_rect(city: City) -> Rect2:
	var width: float = ThemeDB.fallback_font.get_string_size(
		_label_text(city), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE
	).x + 12.0
	var baseline: Vector2 = _layout.hex_to_pixel(city.position) \
			+ Vector2(0.0, -_layout.size * 0.6 - 4.0)
	return Rect2(baseline + Vector2(-width / 2.0, -FONT_SIZE), Vector2(width, FONT_SIZE + 5.0))


func _draw() -> void:
	if _state == null:
		return
	for hex: Vector2i in _state.territory:
		_draw_border(hex, shade(_color(_state.owner_of(hex)), hex))
	for city: City in _state.cities():
		var center: Vector2 = _layout.hex_to_pixel(city.position)
		var half: float = _layout.size * 0.6
		var color: Color = _color(city.owner_id)
		var box: Rect2 = Rect2(center - Vector2(half, half), Vector2(half, half) * 2.0)
		draw_rect(box, shade(color.darkened(0.3), city.position))
		var frame: Color = MapView.SELECTION_COLOR if city.id == _selected_id else Color.WHITE
		draw_rect(box, shade(frame, city.position), false, 3.0)
		# Above the units that may share the hex.
		var label: String = _label_text(city)
		var box_of_label: Rect2 = _labels[city.id]
		var at: Vector2 = Vector2(box_of_label.position.x, center.y - half - 4.0)
		var width: float = box_of_label.size.x
		draw_rect(box_of_label, Color(0.0, 0.0, 0.0, 0.65))
		draw_string(ThemeDB.fallback_font, at, label, HORIZONTAL_ALIGNMENT_CENTER, width, FONT_SIZE,
				shade(Color.WHITE, city.position))
		if city.capital_of != 0:
			_draw_diamond(
				Vector2(box_of_label.position.x - 9.0, box_of_label.get_center().y),
				shade(MapView.SELECTION_COLOR, city.position)
			)
	var selected: City = _state.get_entity(_selected_id) as City
	if selected != null:
		for hex: Vector2i in selected.worked:
			var locked: bool = selected.locked.has(hex)
			draw_circle(_layout.hex_to_pixel(hex) + Vector2(0.0, _layout.size * 0.55), 7.0,
					MapView.SELECTION_COLOR if locked else Color.WHITE)


## Marks an original capital.
func _draw_diamond(center: Vector2, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(0.0, -8.0), center + Vector2(7.0, 0.0),
		center + Vector2(0.0, 8.0), center + Vector2(-7.0, 0.0),
	]), color)


## Draws the edges of a tile that face land its owner does not hold.
func _draw_border(hex: Vector2i, color: Color) -> void:
	var corners: PackedVector2Array = _layout.corners(hex)
	var center: Vector2 = _layout.hex_to_pixel(hex)
	for next: Vector2i in Hex.neighbors(hex):
		if _state.owner_of(next) == _state.owner_of(hex):
			continue
		# The shared edge is the one whose two corners are nearest the neighbor.
		var toward: Vector2 = (_layout.hex_to_pixel(next) - center).normalized()
		var edge: Array[Vector2] = []
		for corner: Vector2 in corners:
			if (corner - center).normalized().dot(toward) > 0.8:
				edge.append(center.lerp(corner, 0.94))
		if edge.size() == 2:
			draw_line(edge[0], edge[1], color, 4.0, true)


func _color(player_id: int) -> Color:
	return UnitLayer.owner_color(_state, _rules, player_id)
