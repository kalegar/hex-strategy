class_name MapOverlay3D
extends CanvasLayer
## The writing over the 3D map: city names, unit symbols with their badges and
## health, and the turns to a far tile. Drawn flat so that it stays readable.

const FONT_SIZE: int = 15
const LINE_HEIGHT: float = FONT_SIZE + 3.0

var _view: MapView3D
var _map_view: MapView
var _canvas: Node2D = Node2D.new()


func _ready() -> void:
	# Beneath the HUD.
	layer = 0
	_canvas.draw.connect(_draw)
	add_child(_canvas)


func follow(view: MapView3D, map_view: MapView) -> void:
	_view = view
	_map_view = map_view


func queue_redraw() -> void:
	_canvas.queue_redraw()


## The lines of a city's label, one to a line: its name, then its production if
## it is the viewer's own.
func city_text(city_id: int) -> String:
	var city: City = _map_view.units.state.get_entity(city_id) as City
	return "\n".join(_map_view.cities.label_lines(city)) if city != null else ""


## The box holding a city's label, on screen.
func city_label_rect(city_id: int) -> Rect2:
	var city: City = _map_view.units.state.get_entity(city_id) as City
	var lines: PackedStringArray = city_text(city_id).split("\n")
	var width: float = 0.0
	for line: String in lines:
		width = maxf(width, ThemeDB.fallback_font.get_string_size(
			line, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE
		).x)
	width += 12.0
	var extra: float = LINE_HEIGHT * (lines.size() - 1)
	var at: Vector2 = _view.screen_position(city.position, 1.35)
	return Rect2(
		at - Vector2(width / 2.0, FONT_SIZE + 5.0 + extra), Vector2(width, FONT_SIZE + 6.0 + extra)
	)


## The city whose name is at a screen position, or 0.
func city_at(screen: Vector2) -> int:
	var state: GameState = _map_view.units.state
	if state == null:
		return 0
	for city: City in state.cities():
		if city_label_rect(city.id).has_point(screen):
			return city.id
	return 0


## A unit's symbol, followed by its badge if it has one.
func unit_text(unit_id: int) -> String:
	var unit: Unit = _map_view.units.state.get_entity(unit_id) as Unit
	if unit == null:
		return ""
	var symbol: String = _map_view.units.rules.units[unit.type_id].symbol
	var badge: String = UnitLayer.badge(unit)
	return symbol if badge.is_empty() else "%s [%s]" % [symbol, badge]


func turns_text() -> String:
	if _map_view.turns_shown <= 0 or _map_view.hovered == null:
		return ""
	return "%d turns" % _map_view.turns_shown


func _draw() -> void:
	if _map_view == null or _map_view.units.state == null:
		return
	var state: GameState = _map_view.units.state
	var rules: Ruleset = _map_view.units.rules
	for entity: SimEntity in state.entities.values():
		var unit: Unit = entity as Unit
		if unit == null or _view.unit_node(unit.id) == null:
			continue
		var at: Vector2 = _view.camera.unproject_position(
			_view.unit_node(unit.id).position + Vector3(0.0, 1.0, 0.0)
		)
		_plate(at, unit_text(unit.id), Color.WHITE)
		var full: int = rules.units[unit.type_id].health
		if unit.health < full:
			var bar: Rect2 = Rect2(at + Vector2(-16.0, 8.0), Vector2(32.0, 5.0))
			_canvas.draw_rect(bar, Color.BLACK)
			bar.size.x *= float(unit.health) / full
			_canvas.draw_rect(bar, Color.LIME_GREEN)
	for city: City in state.cities():
		var box: Rect2 = city_label_rect(city.id)
		var fogged: bool = _map_view.is_fogged(city.position)
		_canvas.draw_rect(box, Color(0.0, 0.0, 0.0, 0.65))
		var text_color: Color = Color.WHITE.darkened(MapView.FOG_SHADE if fogged else 0.0)
		var lines: PackedStringArray = city_text(city.id).split("\n")
		for i: int in lines.size():
			_canvas.draw_string(
				ThemeDB.fallback_font,
				box.position + Vector2(6.0, FONT_SIZE + 1.0 + LINE_HEIGHT * i),
				lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, text_color
			)
		if city.capital_of != 0:
			var center: Vector2 = Vector2(box.position.x - 9.0, box.get_center().y)
			_canvas.draw_colored_polygon(PackedVector2Array([
				center + Vector2(0.0, -8.0), center + Vector2(7.0, 0.0),
				center + Vector2(0.0, 8.0), center + Vector2(-7.0, 0.0),
			]), MapView.SELECTION_COLOR.darkened(MapView.FOG_SHADE if fogged else 0.0))
	if not turns_text().is_empty():
		_plate(_view.screen_position(_map_view.hovered), turns_text(), Color.WHITE)


## A line of text on a dark box, centered on a point.
func _plate(at: Vector2, text: String, color: Color) -> void:
	var width: float = ThemeDB.fallback_font.get_string_size(
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE
	).x + 10.0
	var box: Rect2 = Rect2(at - Vector2(width / 2.0, 11.0), Vector2(width, 21.0))
	_canvas.draw_rect(box, Color(0.0, 0.0, 0.0, 0.65))
	_canvas.draw_string(ThemeDB.fallback_font, box.position + Vector2(5.0, 16.0), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, color)
