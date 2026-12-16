class_name MapView
extends Node2D
## Draws a map with placeholder art and tracks the hovered and selected hexes.
## It only reads the map it is given.

## The hex under the mouse changed. Null when it is not over the map.
signal hover_changed(hex: Variant)
## The selected hex changed. Null when nothing is selected.
signal selection_changed(hex: Variant)

const HEX_SIZE: float = 48.0
const TERRAIN_COLORS: Dictionary[String, Color] = {
	"grassland": Color("6a9f4b"),
	"plains": Color("b5a75a"),
	"desert": Color("dcc88a"),
	"water": Color("3d6f9e"),
	"mountain": Color("7d7a76"),
}
const UNKNOWN_COLOR: Color = Color.MAGENTA
const OUTLINE_COLOR: Color = Color(0.0, 0.0, 0.0, 0.25)
const HOVER_COLOR: Color = Color(1.0, 1.0, 1.0, 0.6)
const SELECTION_COLOR: Color = Color("ffd84a")

var layout: HexLayout = HexLayout.new(HEX_SIZE)
## A Vector2i, or null.
var hovered: Variant = null
## A Vector2i, or null.
var selected: Variant = null

var _map: GameMap = GameMap.new()
## Drawn separately so that moving the mouse does not redraw the whole map.
var _highlights: Node2D = Node2D.new()


func _ready() -> void:
	_highlights.draw.connect(_draw_highlights)
	add_child(_highlights)


func _process(_delta: float) -> void:
	# Checked every frame because the camera can move under a still mouse.
	var over_ui: bool = get_viewport().gui_get_hovered_control() != null
	_set_hovered(null if over_ui else hex_at(get_global_mouse_position()))


func _unhandled_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		select(hex_at(get_global_mouse_position()))
	elif event.is_action_pressed("ui_cancel"):
		select(null)


func show_map(map: GameMap) -> void:
	_map = map
	_set_hovered(null)
	select(null)
	queue_redraw()


## The hex on the map at a global position, or null.
func hex_at(global_point: Vector2) -> Variant:
	var hex: Vector2i = layout.pixel_to_hex(to_local(global_point))
	return hex if _map.get_tile(hex) != null else null


func select(hex: Variant) -> void:
	if hex == selected:
		return
	selected = hex
	_highlights.queue_redraw()
	selection_changed.emit(selected)


## The area the map covers, in this node's coordinates.
func bounds() -> Rect2:
	var result: Rect2 = Rect2()
	var half: Vector2 = Vector2(sqrt(3.0) / 2.0 * HEX_SIZE, HEX_SIZE)
	var first: bool = true
	for hex: Vector2i in _map.tiles:
		var tile_area: Rect2 = Rect2(layout.hex_to_pixel(hex) - half, half * 2.0)
		result = tile_area if first else result.merge(tile_area)
		first = false
	return result


func _set_hovered(hex: Variant) -> void:
	if hex == hovered:
		return
	hovered = hex
	_highlights.queue_redraw()
	hover_changed.emit(hovered)


func _draw() -> void:
	for hex: Vector2i in _map.tiles:
		var tile: Tile = _map.tiles[hex]
		var points: PackedVector2Array = layout.corners(hex)
		draw_colored_polygon(points, TERRAIN_COLORS.get(tile.terrain_id, UNKNOWN_COLOR))
		points.append(points[0])
		draw_polyline(points, OUTLINE_COLOR, 1.5, true)
		var center: Vector2 = layout.hex_to_pixel(hex)
		if tile.terrain_id == "mountain":
			_draw_peak(center, HEX_SIZE * 0.6, Color("4e4a47"))
		if tile.feature_id == "hills":
			for offset: Vector2 in [Vector2(-0.28, 0.2), Vector2(0.26, -0.08)]:
				draw_arc(center + offset * HEX_SIZE, HEX_SIZE * 0.27, PI, TAU, 12,
						Color(0.25, 0.18, 0.08, 0.8), 3.0, true)
		elif tile.feature_id == "forest":
			for offset: Vector2 in [Vector2(-0.3, 0.1), Vector2(0.3, 0.1), Vector2(0.0, -0.2)]:
				_draw_peak(center + offset * HEX_SIZE, HEX_SIZE * 0.25, Color("2f5a2a"))


func _draw_peak(center: Vector2, radius: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(0.0, -radius),
		center + Vector2(radius, radius * 0.7),
		center + Vector2(-radius, radius * 0.7),
	]), color)


func _draw_highlights() -> void:
	_draw_outline(hovered, HOVER_COLOR, 2.0)
	_draw_outline(selected, SELECTION_COLOR, 4.0)


func _draw_outline(hex: Variant, color: Color, width: float) -> void:
	if hex == null:
		return
	var coordinates: Vector2i = hex
	var points: PackedVector2Array = layout.corners(coordinates)
	points.append(points[0])
	_highlights.draw_polyline(points, color, width, true)
