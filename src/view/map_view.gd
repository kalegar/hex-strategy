class_name MapView
extends Node2D
## Draws a map with placeholder art and tracks the hovered and selected hexes.
## It only reads the map it is given.
##
## The ground is drawn in narrow strips, one for each x that hex centers share, so
## that a change draws only its own strips again. On a map that wraps, each strip
## is moved to whichever side of the camera it is nearer.

## The hex under the mouse changed. Null when it is not over the map.
signal hover_changed(hex: Variant)
## The selected hex changed. Null when nothing is selected.
signal selection_changed(hex: Variant)
## A hex was left-clicked. Null for a click off the map, or when Esc is pressed.
signal hex_clicked(hex: Variant)
## A city's name was left-clicked.
signal city_label_clicked(city_id: int)
## A hex on the map was right-clicked without dragging.
signal hex_ordered(hex: Vector2i)
## The tiles, units or cities shown have changed.
signal world_changed
## The right button has begun or stopped aiming a move.
signal aiming_changed
## Whether pressing the right button would aim one has changed.
signal can_aim_changed
## The highlights, paths or hovered and selected hexes have changed.
signal markings_changed

const HEX_SIZE: float = 48.0
## How many tiles across and down a new game opens on.
const START_TILES: Vector2 = Vector2(9.0, 6.0)
## For terrain that has no definition.
const UNKNOWN_COLOR: Color = Color.MAGENTA
## Tiles never seen have no terrain ID.
const UNEXPLORED_COLOR: Color = Color("1c1c22")
## How much explored tiles out of sight are darkened.
const FOG_SHADE: float = 0.45
const OUTLINE_COLOR: Color = Color(0.0, 0.0, 0.0, 0.25)
const HOVER_COLOR: Color = Color(1.0, 1.0, 1.0, 0.6)
const SELECTION_COLOR: Color = Color("ffd84a")
const REACHABLE_COLOR: Color = Color(1.0, 1.0, 1.0, 0.25)
const FIRING_COLOR: Color = Color("ff7a1a")
const PATH_COLOR: Color = Color.WHITE
const QUEUED_COLOR: Color = Color("5ad1ff")
const TARGET_COLOR: Color = Color(1.0, 0.1, 0.1, 0.45)
const SWAP_COLOR: Color = Color(1.0, 0.85, 0.2, 0.5)
## A right press that moves further than this, in screen pixels, is a drag.
const CLICK_SLOP: float = 8.0

var layout: HexLayout = HexLayout.new(HEX_SIZE)
## Where terrain gets its looks. Set before the map is shown to use other data.
var catalog: TerrainCatalog
## A Vector2i, or null.
var hovered: Variant = null
## A Vector2i, or null.
var selected: Variant = null
## Turns to reach the hovered hex, shown on it. 0 shows nothing.
var turns_shown: int = 0
## The selected unit's queued route, from where it stands.
var queued_path: Array[Vector2i] = []
var cities: CityLayer = CityLayer.new()
var units: UnitLayer = UnitLayer.new()

var _map: GameMap = GameMap.new()
## Holds the strips, beneath everything else.
var _ground: Node2D = Node2D.new()
## Each strip and its hexes, by the half column they are in.
var _strips: Dictionary[int, Node2D] = {}
var _strip_hexes: Dictionary[int, Array] = {}
## What each strip last drew.
var _drawn: Dictionary[int, int] = {}
var _redrawn: int = 0
## The x the strips were last placed around.
var _placed_around: float = INF
## The hexes in sight now. Everything is shown in full while this is empty.
var _visible: Dictionary[Vector2i, bool] = {}
## Drawn separately so that moving the mouse does not redraw the whole map.
var _highlights: Node2D = Node2D.new()
var _reachable: Array[Vector2i] = []
var _targets: Array[Vector2i] = []
var _swaps: Array[Vector2i] = []
var _firing: Array[Vector2i] = []
var _path: Array[Vector2i] = []
## Set while a unit that can be ordered to move is selected. The right button
## then aims the move for as long as it is held.
var can_aim: bool = false:
	set(value):
		if value != can_aim:
			can_aim = value
			can_aim_changed.emit()
## Whether the right button is held, aiming a move.
var aiming: bool = false
## Where the right button went down on screen, or null.
var _order_press: Variant = null


## Has the engine repeat what a layer draws `apart` to each side, so that a
## wrapping map's things are drawn only once. 0 repeats nothing.
static func repeat(layer: CanvasItem, apart: float) -> void:
	layer.set_meta(&"repeat", apart)
	# Repeating twice gives one copy on each side.
	RenderingServer.canvas_set_item_repeat(
		layer.get_canvas_item(), Vector2(apart, 0.0), 2 if apart > 0.0 else 1
	)


static func repeated_every(layer: CanvasItem) -> float:
	return layer.get_meta(&"repeat", 0.0)


func _ready() -> void:
	if catalog == null:
		catalog = TerrainCatalog.load_default()
	add_child(_ground)
	_highlights.draw.connect(_draw_highlights)
	add_child(_highlights)
	add_child(cities)
	add_child(units)


func _process(_delta: float) -> void:
	_place_strips()
	# Checked every frame because the camera can move under a still mouse.
	var over_ui: bool = get_viewport().gui_get_hovered_control() != null
	set_hovered(null if over_ui else hex_at(get_global_mouse_position()))


func _unhandled_input(event: InputEvent) -> void:
	if gave_up_aim(event):
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click and click.button_index == MOUSE_BUTTON_LEFT and click.pressed:
		if click_city_label(get_global_mouse_position()):
			return
		var hex: Variant = hex_at(get_global_mouse_position())
		select(hex)
		hex_clicked.emit(hex)
	elif click and click.button_index == MOUSE_BUTTON_RIGHT:
		if click.pressed:
			press_order(click.position)
		else:
			release_order(click.position, hex_at(get_global_mouse_position()))
	elif event.is_action_pressed("ui_cancel"):
		select(null)
		hex_clicked.emit(null)


## The right button has gone down, at a position on screen.
func press_order(screen: Vector2) -> void:
	_order_press = screen
	if can_aim:
		aiming = true
		aiming_changed.emit()


## The right button has come up over `hex`, or over none. Orders whatever is
## selected there. Without an aim, a drag was panning and orders nothing.
func release_order(screen: Vector2, hex: Variant) -> void:
	if _order_press == null:
		return
	var start: Vector2 = _order_press
	var aimed: bool = aiming
	stop_aiming()
	var over_ui: bool = get_viewport().gui_get_hovered_control() != null
	if hex != null and not over_ui and (aimed or start.distance_to(screen) <= CLICK_SLOP):
		var ordered: Vector2i = hex
		hex_ordered.emit(ordered)


## Forgets the right button being down, so that letting go orders nothing.
func stop_aiming() -> void:
	_order_press = null
	if aiming:
		aiming = false
		aiming_changed.emit()


## Gives up an aim on Esc, or on finding the button is no longer down. True if
## the event is used up.
func gave_up_aim(event: InputEvent) -> bool:
	if not aiming:
		return false
	if event.is_action_pressed("ui_cancel"):
		stop_aiming()
		get_viewport().set_input_as_handled()
		return true
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	# The release can be missed, for example if the window loses the mouse.
	if motion and not motion.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		stop_aiming()
	return false


## Announces a click on a city's name. False if there is none there.
func click_city_label(global_point: Vector2) -> bool:
	var city_id: int = cities.city_label_at(to_local(global_point))
	if city_id == 0:
		return false
	city_label_clicked.emit(city_id)
	return true


## Highlights the hexes a unit can move to. Empty to clear.
func show_reachable(hexes: Array[Vector2i]) -> void:
	_reachable = hexes
	_redraw_markings()


## Highlights the hexes a unit can attack. Empty to clear.
func show_targets(hexes: Array[Vector2i]) -> void:
	_targets = hexes
	_redraw_markings()


## Outlines where the selected unit or city can fire. Empty to clear.
func show_firing(hexes: Array[Vector2i]) -> void:
	_firing = hexes
	_redraw_markings()


## Highlights the units the selected one could swap places with. Empty to clear.
func show_swaps(hexes: Array[Vector2i]) -> void:
	_swaps = hexes
	_redraw_markings()


## Draws a line through these hexes. Empty to clear.
func show_path(hexes: Array[Vector2i]) -> void:
	_path = hexes
	_redraw_markings()


## Draws a queued route and marks its end. Empty to clear.
func show_queued(hexes: Array[Vector2i]) -> void:
	queued_path = hexes
	_redraw_markings()


func show_turns(count: int) -> void:
	turns_shown = count
	_redraw_markings()


func show_map(map: GameMap) -> void:
	_map = map
	repeat(_highlights, period())
	set_hovered(null)
	select(null)
	_build_strips()
	world_changed.emit()


## Redraws a newer view of the same map, keeping the selection. `visible_now`
## holds the hexes in sight; other explored tiles are dimmed.
func update_map(map: GameMap, visible_now: Dictionary[Vector2i, bool]) -> void:
	_map = map
	repeat(_highlights, period())
	_visible = visible_now
	_refresh_strips()
	world_changed.emit()


func period() -> float:
	return layout.period(_map)


## How many tiles the last change to the map had drawn again.
func tiles_redrawn() -> int:
	return _redrawn


## The hex on the map at a global position, or null.
func hex_at(global_point: Vector2) -> Variant:
	var hex: Vector2i = _map.wrapped(layout.pixel_to_hex(to_local(global_point)))
	return hex if _map.get_tile(hex) != null else null


func select(hex: Variant) -> void:
	if hex == selected:
		return
	selected = hex
	_redraw_markings()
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


## The area to open a game on: centered on a hex, at least START_TILES in size,
## and large enough to hold all of `seen`.
func start_area(center: Vector2i, seen: Array) -> Rect2:
	var middle: Vector2 = layout.hex_to_pixel(center)
	var tile_half: Vector2 = Vector2(sqrt(3.0) / 2.0 * HEX_SIZE, HEX_SIZE)
	# Columns are a hex wide, and rows three quarters of a hex high.
	var half: Vector2 = START_TILES * Vector2(tile_half.x, tile_half.y * 0.75)
	var around: float = period()
	for hex: Vector2i in seen:
		var away: Vector2 = layout.hex_to_pixel(hex) - middle
		if around > 0.0:
			away.x = wrapf(away.x, -around / 2.0, around / 2.0)
		half = half.max(away.abs() + tile_half)
	return Rect2(middle - half, half * 2.0)


func set_hovered(hex: Variant) -> void:
	if hex == hovered:
		return
	hovered = hex
	_redraw_markings()
	hover_changed.emit(hovered)


## Tells the views that units or cities have changed.
func announce_world() -> void:
	world_changed.emit()


## What is shown, for another view of the same thing.
func shown_map() -> GameMap:
	return _map


func reachable_hexes() -> Array[Vector2i]:
	return _reachable


func target_hexes() -> Array[Vector2i]:
	return _targets


func swap_hexes() -> Array[Vector2i]:
	return _swaps


func firing_hexes() -> Array[Vector2i]:
	return _firing


## The edges around a group of hexes, each as [a hex in it, the one across].
static func outer_edges(map: GameMap, hexes: Array[Vector2i]) -> Array[Array]:
	var inside: Dictionary[Vector2i, bool] = {}
	for hex: Vector2i in hexes:
		inside[hex] = true
	var result: Array[Array] = []
	for hex: Vector2i in hexes:
		for next: Vector2i in Hex.neighbors(hex):
			if not inside.has(map.wrapped(next)):
				result.append([hex, next])
	return result


func path_shown() -> Array[Vector2i]:
	return _path


## Whether the hex is out of sight, and shows what was last seen.
func is_fogged(hex: Vector2i) -> bool:
	return not _visible.is_empty() and not _visible.has(hex)


func _redraw_markings() -> void:
	_highlights.queue_redraw()
	markings_changed.emit()


## Which half column a hex's center is in.
static func _strip_of(hex: Vector2i) -> int:
	return 2 * hex.x + hex.y


func _build_strips() -> void:
	for strip: Node2D in _strips.values():
		_ground.remove_child(strip)
		strip.queue_free()
	_strips.clear()
	_strip_hexes.clear()
	_drawn.clear()
	for hex: Vector2i in _map.tiles:
		var key: int = _strip_of(hex)
		if not _strips.has(key):
			var strip: Node2D = Node2D.new()
			strip.draw.connect(_draw_strip.bind(key))
			_ground.add_child(strip)
			_strips[key] = strip
			_strip_hexes[key] = []
		_strip_hexes[key].append(hex)
	_placed_around = INF
	_refresh_strips()
	_place_strips()


## Has the strips that look different drawn again.
func _refresh_strips() -> void:
	_redrawn = 0
	for key: int in _strips:
		var looks: Array = []
		for hex: Vector2i in _strip_hexes[key]:
			looks.append(_look_of(hex))
		var signature: int = looks.hash()
		if _drawn.get(key) != signature:
			_drawn[key] = signature
			_strips[key].queue_redraw()
			_redrawn += _strip_hexes[key].size()


## Everything the drawing of a tile depends on.
func _look_of(hex: Vector2i) -> Array:
	var tile: Tile = _map.tiles[hex]
	var roads: int = 0
	if not tile.road_id.is_empty():
		var around: Array[Vector2i] = Hex.neighbors(hex)
		for i: int in around.size():
			var other: Tile = _map.get_tile(_map.wrapped(around[i]))
			if other != null and not other.road_id.is_empty():
				roads |= 1 << i
	return [
		tile.terrain_id, tile.features.duplicate(), tile.road_id, roads, tile.improvement_id,
		tile.resource_id, is_fogged(hex),
	]


## Brings each strip of a wrapping map to the camera's side.
func _place_strips() -> void:
	var apart: float = period()
	var camera: Camera2D = get_viewport().get_camera_2d() if is_inside_tree() else null
	if apart <= 0.0 or camera == null:
		return
	var around: float = to_local(camera.get_screen_center_position()).x
	if around == _placed_around:
		return
	_placed_around = around
	for key: int in _strips:
		var home: float = layout.hex_to_pixel(_strip_hexes[key][0]).x
		_strips[key].position.x = roundf((around - home) / apart) * apart


func _draw_strip(key: int) -> void:
	var canvas: Node2D = _strips[key]
	for hex: Vector2i in _strip_hexes[key]:
		_draw_tile(canvas, hex)


func _draw_tile(canvas: CanvasItem, hex: Vector2i) -> void:
	var tile: Tile = _map.tiles[hex]
	var points: PackedVector2Array = layout.corners(hex)
	var color: Color = UNEXPLORED_COLOR
	if not tile.terrain_id.is_empty():
		color = terrain_color(catalog, tile.terrain_id)
	canvas.draw_colored_polygon(points, color)
	points.append(points[0])
	canvas.draw_polyline(points, OUTLINE_COLOR, 1.5, true)
	var center: Vector2 = layout.hex_to_pixel(hex)
	var terrain: TerrainType = catalog.terrains.get(tile.terrain_id)
	if terrain != null:
		_draw_decoration(canvas, center, terrain.decoration, terrain.decoration_color)
	for id: String in tile.features:
		var feature: FeatureType = catalog.features[id]
		_draw_decoration(canvas, center, feature.decoration, feature.decoration_color)
	_draw_road(canvas, hex, tile)
	_draw_improvement(canvas, center, tile)
	_draw_resource(canvas, center, tile)
	if is_fogged(hex) and not tile.terrain_id.is_empty():
		canvas.draw_colored_polygon(layout.corners(hex), Color(0.0, 0.0, 0.0, FOG_SHADE))


## A road runs toward each neighbor that has one.
func _draw_road(canvas: CanvasItem, hex: Vector2i, tile: Tile) -> void:
	var road: ImprovementType = catalog.improvements.get(tile.road_id)
	if road == null:
		return
	var center: Vector2 = layout.hex_to_pixel(hex)
	canvas.draw_circle(center, 5.0, road.color)
	for next: Vector2i in Hex.neighbors(hex):
		var other: Tile = _map.get_tile(_map.wrapped(next))
		if other != null and not other.road_id.is_empty():
			canvas.draw_line(center, center.lerp(layout.hex_to_pixel(next), 0.5), road.color, 7.0)


## A small labelled plate, clear of the units in the middle.
func _draw_improvement(canvas: CanvasItem, center: Vector2, tile: Tile) -> void:
	var built: ImprovementType = catalog.improvements.get(tile.improvement_id)
	if built == null:
		return
	var at: Vector2 = center + Vector2(-HEX_SIZE * 0.42, -HEX_SIZE * 0.42)
	canvas.draw_rect(Rect2(at - Vector2(13.0, 10.0), Vector2(26.0, 20.0)), Color(0.0, 0.0, 0.0, 0.65))
	canvas.draw_string(ThemeDB.fallback_font, at + Vector2(-13.0, 5.0), built.symbol,
			HORIZONTAL_ALIGNMENT_CENTER, 26.0, 14, built.color)


## A round badge, across the tile from the improvement's plate.
func _draw_resource(canvas: CanvasItem, center: Vector2, tile: Tile) -> void:
	var resource: ResourceType = catalog.resources.get(tile.resource_id)
	if resource == null:
		return
	var at: Vector2 = center + Vector2(HEX_SIZE * 0.42, -HEX_SIZE * 0.42)
	canvas.draw_circle(at, 12.0, Color(0.0, 0.0, 0.0, 0.65))
	canvas.draw_arc(at, 12.0, 0.0, TAU, 24, resource.color, 2.0, true)
	canvas.draw_string(ThemeDB.fallback_font, at + Vector2(-12.0, 5.0), resource.symbol,
			HORIZONTAL_ALIGNMENT_CENTER, 24.0, 13, resource.color)


static func terrain_color(terrain_catalog: TerrainCatalog, terrain_id: String) -> Color:
	var terrain: TerrainType = terrain_catalog.terrains.get(terrain_id)
	return terrain.color if terrain != null else UNKNOWN_COLOR


func _draw_decoration(
	canvas: CanvasItem, center: Vector2, shape: TerrainType.Decoration, color: Color
) -> void:
	match shape:
		TerrainType.Decoration.PEAK:
			_draw_peak(canvas, center, HEX_SIZE * 0.6, color)
		TerrainType.Decoration.HILLS:
			for offset: Vector2 in [Vector2(-0.28, 0.2), Vector2(0.26, -0.08)]:
				canvas.draw_arc(center + offset * HEX_SIZE, HEX_SIZE * 0.27, PI, TAU, 12, color, 3.0, true)
		TerrainType.Decoration.TREES:
			for offset: Vector2 in [Vector2(-0.3, 0.1), Vector2(0.3, 0.1), Vector2(0.0, -0.2)]:
				_draw_peak(canvas, center + offset * HEX_SIZE, HEX_SIZE * 0.25, color)


func _draw_peak(canvas: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	canvas.draw_colored_polygon(PackedVector2Array([
		center + Vector2(0.0, -radius),
		center + Vector2(radius, radius * 0.7),
		center + Vector2(-radius, radius * 0.7),
	]), color)


func _draw_highlights() -> void:
	for hex: Vector2i in _reachable:
		_highlights.draw_colored_polygon(layout.corners(hex), REACHABLE_COLOR)
	for hex: Vector2i in _targets:
		_highlights.draw_colored_polygon(layout.corners(hex), TARGET_COLOR)
	for hex: Vector2i in _swaps:
		_highlights.draw_colored_polygon(layout.corners(hex), SWAP_COLOR)
	# Dashed, on the very edge, to tell it from a border.
	for edge: Array in outer_edges(_map, _firing) if not _firing.is_empty() else []:
		var center: Vector2 = layout.hex_to_pixel(edge[0])
		var toward: Vector2 = (layout.hex_to_pixel(edge[1]) - center).normalized()
		var ends: Array[Vector2] = []
		for corner: Vector2 in layout.corners(edge[0]):
			if (corner - center).normalized().dot(toward) > 0.8:
				ends.append(corner)
		if ends.size() == 2:
			_highlights.draw_dashed_line(ends[0], ends[1], FIRING_COLOR, 4.0, 10.0)
	if queued_path.size() > 1:
		_draw_route(queued_path, QUEUED_COLOR)
		_highlights.draw_arc(layout.hex_to_pixel(queued_path.back()), HEX_SIZE * 0.35, 0.0, TAU,
				24, QUEUED_COLOR, 4.0, true)
	if _path.size() > 1:
		_draw_route(_path, PATH_COLOR)
	_draw_outline(hovered, HOVER_COLOR, 2.0)
	_draw_outline(selected, SELECTION_COLOR, 4.0)
	_draw_turns()


func _draw_route(hexes: Array[Vector2i], color: Color) -> void:
	var line: PackedVector2Array = PackedVector2Array()
	for hex: Vector2i in _map.unrolled(hexes):
		line.append(layout.hex_to_pixel(hex))
	_highlights.draw_polyline(line, color, 4.0, true)


## A plate on the hovered hex saying how many turns away it is.
func _draw_turns() -> void:
	if turns_shown <= 0 or hovered == null:
		return
	var hex: Vector2i = hovered
	var center: Vector2 = layout.hex_to_pixel(hex)
	var box: Rect2 = Rect2(center - Vector2(36.0, 13.0), Vector2(72.0, 26.0))
	_highlights.draw_rect(box, Color(0.0, 0.0, 0.0, 0.8))
	_highlights.draw_string(ThemeDB.fallback_font, center + Vector2(-36.0, 6.0),
			"%d turns" % turns_shown, HORIZONTAL_ALIGNMENT_CENTER, 72.0, 16)


func _draw_outline(hex: Variant, color: Color, width: float) -> void:
	if hex == null:
		return
	var coordinates: Vector2i = hex
	var points: PackedVector2Array = layout.corners(coordinates)
	points.append(points[0])
	_highlights.draw_polyline(points, color, width, true)
