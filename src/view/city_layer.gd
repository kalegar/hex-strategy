class_name CityLayer
extends Node2D
## Draws borders, cities and the tiles the selected city is working.

var _layout: HexLayout
var _state: GameState
var _selected_id: int = 0


func show_cities(state: GameState, layout: HexLayout) -> void:
	_state = state
	_layout = layout
	queue_redraw()


func select(city_id: int) -> void:
	_selected_id = city_id
	queue_redraw()


func _draw() -> void:
	if _state == null:
		return
	var player_ids: Array[int] = _state.players.keys()
	player_ids.sort()
	for hex: Vector2i in _state.territory:
		_draw_border(hex, _color(player_ids, _state.owner_of(hex)))
	for city: City in _state.cities():
		var center: Vector2 = _layout.hex_to_pixel(city.position)
		var half: float = _layout.size * 0.6
		var color: Color = _color(player_ids, city.owner_id)
		var box: Rect2 = Rect2(center - Vector2(half, half), Vector2(half, half) * 2.0)
		draw_rect(box, color.darkened(0.3))
		draw_rect(box, MapView.SELECTION_COLOR if city.id == _selected_id else Color.WHITE,
				false, 3.0)
		# Above the units that may share the hex.
		var label: String = "%s (%d)" % [city.name, city.population]
		var at: Vector2 = center + Vector2(-_layout.size * 2.0, -half - 4.0)
		var width: float = _layout.size * 4.0
		draw_string_outline(ThemeDB.fallback_font, at, label, HORIZONTAL_ALIGNMENT_CENTER,
				width, 16, 5, Color.BLACK)
		draw_string(ThemeDB.fallback_font, at, label, HORIZONTAL_ALIGNMENT_CENTER, width, 16)
	var selected: City = _state.get_entity(_selected_id) as City
	if selected != null:
		for hex: Vector2i in selected.worked:
			var locked: bool = selected.locked.has(hex)
			draw_circle(_layout.hex_to_pixel(hex) + Vector2(0.0, _layout.size * 0.55), 7.0,
					MapView.SELECTION_COLOR if locked else Color.WHITE)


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


func _color(player_ids: Array[int], player_id: int) -> Color:
	return UnitLayer.OWNER_COLORS[player_ids.find(player_id) % UnitLayer.OWNER_COLORS.size()]
