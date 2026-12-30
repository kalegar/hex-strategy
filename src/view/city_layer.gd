class_name CityLayer
extends Node2D
## Draws borders, cities and the tiles the selected city is working.

const FONT_SIZE: int = 16
## The distance from one line of a label to the next.
const LINE_HEIGHT: float = FONT_SIZE + 3.0

var _layout: HexLayout
var _state: GameState
var _rules: Ruleset
## How many cities the last drawing drew, so that tests can tell.
var drawn: int = 0
var selected_id: int = 0
## Whose view this is. Only their cities show what they are building.
var viewer_id: int = 0
## The hexes in sight. What is elsewhere is remembered, and drawn fogged.
## Everything is drawn in full while this is empty.
var _visible: Dictionary[Vector2i, bool] = {}
## Where each city's name is drawn, by city ID.
var _labels: Dictionary[int, Rect2] = {}


func show_cities(
	state: GameState, rules: Ruleset, layout: HexLayout,
	visible_now: Dictionary[Vector2i, bool] = {}, viewer: int = 0
) -> void:
	_visible = visible_now
	viewer_id = viewer
	_state = state
	_rules = rules
	_layout = layout
	MapView.repeat(self, layout.period(state.map))
	_labels.clear()
	for city: City in state.cities():
		_labels[city.id] = label_rect(city)
	queue_redraw()


func select(city_id: int) -> void:
	selected_id = city_id
	queue_redraw()


## The ID of the city whose name is at this position, or 0.
func city_label_at(point: Vector2) -> int:
	if _state == null:
		return 0
	for offset: float in _layout.copies(_state.map):
		for city_id: int in _labels:
			if _labels[city_id].has_point(point - Vector2(offset, 0.0)):
				return city_id
	return 0


func is_fogged(hex: Vector2i) -> bool:
	return not _visible.is_empty() and not _visible.has(hex)


## The color to draw something on this hex with.
func shade(color: Color, hex: Vector2i) -> Color:
	return color.darkened(MapView.FOG_SHADE) if is_fogged(hex) else color


func label_text(city: City) -> String:
	var text: String = "%s (%d)" % [city.name, city.population]
	if city.health < Combat.max_health(_rules, city):
		text += " %d/%d" % [city.health, Combat.max_health(_rules, city)]
	return text


## What the viewer's own city is building and when it will be done, or an empty
## string for any other city, since their production is not known.
func production_text(city: City) -> String:
	if city.owner_id != viewer_id:
		return ""
	if city.queue.is_empty():
		return "Nothing queued"
	var item: String = _rules.item_name(city.queue[0])
	if CityRules.is_on_project(_rules, city):
		return "%s: %s" % [item, CityScreen.describe_project(_state, _rules, city)]
	var missing: String = Resources.waiting_for(_state, _rules, city)
	if not missing.is_empty():
		return "%s: waiting for %s" % [item, missing]
	if CityRules.is_waiting_for_room(_state, _rules, city):
		return "%s: waiting for room" % item
	var turns: int = CityRules.turns_to_finish(_state, _rules, city)
	return "%s: %d %s" % [item, turns, "turn" if turns == 1 else "turns"]


## The lines of a city's label: its name, then its production if the viewer owns it.
func label_lines(city: City) -> Array[String]:
	var lines: Array[String] = [label_text(city)]
	var production: String = production_text(city)
	if not production.is_empty():
		lines.append(production)
	return lines


## The box behind a city's label, above the units that may share the hex.
func label_rect(city: City) -> Rect2:
	var lines: Array[String] = label_lines(city)
	var width: float = 0.0
	for line: String in lines:
		width = maxf(width, ThemeDB.fallback_font.get_string_size(
			line, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE
		).x)
	width += 12.0
	var baseline: Vector2 = _layout.hex_to_pixel(city.position) \
			+ Vector2(0.0, -_layout.size * 0.6 - 4.0)
	var extra: float = LINE_HEIGHT * (lines.size() - 1)
	return Rect2(
		baseline + Vector2(-width / 2.0, -FONT_SIZE - extra),
		Vector2(width, FONT_SIZE + 5.0 + extra)
	)


func _draw() -> void:
	if _state == null:
		return
	drawn = 0
	_draw_all()


func _draw_all() -> void:
	for hex: Vector2i in _state.territory:
		_draw_border(hex, shade(_color(_state.owner_of(hex)), hex))
	for city: City in _state.cities():
		drawn += 1
		var center: Vector2 = _layout.hex_to_pixel(city.position)
		var half: float = _layout.size * 0.6
		var color: Color = _color(city.owner_id)
		var box: Rect2 = Rect2(center - Vector2(half, half), Vector2(half, half) * 2.0)
		draw_rect(box, shade(color.darkened(0.3), city.position))
		var frame: Color = MapView.SELECTION_COLOR if city.id == selected_id else Color.WHITE
		draw_rect(box, shade(frame, city.position), false, 3.0)
		# Above the units that may share the hex.
		var box_of_label: Rect2 = _labels[city.id]
		var width: float = box_of_label.size.x
		draw_rect(box_of_label, Color(0.0, 0.0, 0.0, 0.65))
		var lines: Array[String] = label_lines(city)
		for i: int in lines.size():
			var at: Vector2 = box_of_label.position + Vector2(0.0, FONT_SIZE + LINE_HEIGHT * i)
			draw_string(ThemeDB.fallback_font, at, lines[i], HORIZONTAL_ALIGNMENT_CENTER, width,
					FONT_SIZE, shade(Color.WHITE, city.position))
		draw_marks(self, city, box_of_label, shade(MapView.SELECTION_COLOR, city.position))
	var selected: City = _state.get_entity(selected_id) as City
	if selected != null:
		for hex: Vector2i in selected.worked:
			var locked: bool = selected.locked.has(hex)
			draw_circle(_layout.hex_to_pixel(hex) + Vector2(0.0, _layout.size * 0.55), 7.0,
					MapView.SELECTION_COLOR if locked else Color.WHITE)


## What is marked beside a city's label.
static func marks(city: City) -> Array[String]:
	var result: Array[String] = []
	if city.capital_of != 0:
		result.append("original")
	if city.capital:
		result.append("capital")
	return result


## A diamond left of the label for an original capital, and a star right of it for
## a capital now. Both map views draw them.
static func draw_marks(canvas: CanvasItem, city: City, box: Rect2, color: Color) -> void:
	var shown: Array[String] = marks(city)
	if shown.has("original"):
		var left: Vector2 = Vector2(box.position.x - 9.0, box.get_center().y)
		canvas.draw_colored_polygon(PackedVector2Array([
			left + Vector2(0.0, -8.0), left + Vector2(7.0, 0.0),
			left + Vector2(0.0, 8.0), left + Vector2(-7.0, 0.0),
		]), color)
	if shown.has("capital"):
		var right: Vector2 = Vector2(box.end.x + 11.0, box.get_center().y)
		var points: PackedVector2Array = []
		for i: int in 10:
			var reach: float = 9.0 if i % 2 == 0 else 4.0
			points.append(right + Vector2.from_angle(TAU * i / 10.0 - PI / 2.0) * reach)
		canvas.draw_colored_polygon(points, color)


## Draws the edges of a tile that face land its owner does not hold.
func _draw_border(hex: Vector2i, color: Color) -> void:
	var corners: PackedVector2Array = _layout.corners(hex)
	var center: Vector2 = _layout.hex_to_pixel(hex)
	for next: Vector2i in Hex.neighbors(hex):
		if _state.owner_of(_state.map.wrapped(next)) == _state.owner_of(hex):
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
