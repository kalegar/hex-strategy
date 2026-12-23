extends GutTest
## Both views of a map that wraps east to west (issue #86).

const WIDTH: int = 60
const HEIGHT: int = 9

var _rules: Ruleset
var _state: GameState
var _a: int


func before_each() -> void:
	_rules = TestRules.load()
	_start(true)


# The shipped map

func test_the_game_is_played_on_a_wide_wrapping_map() -> void:
	var rules: Ruleset = Ruleset.load_default()
	var result: MapLoader.Result = MapLoader.load_file(rules.setup.map_path, rules.terrain)
	assert_eq(result.error, "")
	var map: GameMap = result.map
	assert_true(map.wraps)
	assert_gte(map.width, GameMap.MIN_WRAP_WIDTH)
	assert_eq(map.starts.size(), 2)
	# The sea that the far north belongs to is the open one.
	var sea: Dictionary[Vector2i, bool] = _spread(map, Hex.from_offset(Vector2i.ZERO), rules.terrain.is_water)
	for start: Vector2i in map.starts:
		assert_true(map.neighbors(start).any(func(next: Vector2i) -> bool:
			return sea.has(next)
		), "on the open sea, so that ships can be tried")
	# The second player's ground is the first's turned around.
	var last: Vector2i = Vector2i(map.width - 1, map.height - 1)
	for hex: Vector2i in map.tiles:
		var turned: Vector2i = Hex.from_offset(last - Hex.to_offset(hex))
		# The same ground and a resource in the same places, though not the same one, so
		# that there is something to trade.
		var here: Tile = map.tiles[hex].copy()
		var there: Tile = map.tiles[turned].copy()
		assert_eq(there.resource_id.is_empty(), here.resource_id.is_empty(), str(Hex.to_offset(hex)))
		here.resource_id = ""
		there.resource_id = ""
		assert_eq(there.to_data(), here.to_data(), str(Hex.to_offset(hex)))
	assert_eq(Hex.from_offset(last - Hex.to_offset(map.starts[0])), map.starts[1])
	var reached: Dictionary[Vector2i, bool] = _spread(map, map.starts[0], rules.terrain.is_passable)
	assert_has(reached, map.starts[1], "reachable without ships")


# Where things are

func test_a_walk_across_the_seam_is_unrolled() -> void:
	var walk: Array[Vector2i] = [_at(58, 4), _at(59, 4), _at(0, 4), _at(1, 4)]
	var unrolled: Array[Vector2i] = _state.map.unrolled(walk)
	assert_eq(unrolled.size(), 4)
	for i: int in range(1, unrolled.size()):
		assert_eq(Hex.distance(unrolled[i - 1], unrolled[i]), 1)


func test_the_map_repeats_in_the_flat_view() -> void:
	var view: MapView = _map_view()
	var period: float = view.period()
	assert_almost_eq(period, WIDTH * sqrt(3.0) * MapView.HEX_SIZE, 0.01)
	for hex: Vector2i in [_at(0, 4), _at(59, 3), _at(30, 0)]:
		var center: Vector2 = view.layout.hex_to_pixel(hex)
		for shift: float in [-period, 0.0, period]:
			assert_eq(view.hex_at(center + Vector2(shift, 0.0)), hex)


func test_a_map_that_does_not_wrap_is_shown_once() -> void:
	_start(false)
	var view: MapView = _map_view()
	assert_eq(view.period(), 0.0)
	var center: Vector2 = view.layout.hex_to_pixel(_at(0, 4))
	assert_null(view.hex_at(center + Vector2(WIDTH * sqrt(3.0) * MapView.HEX_SIZE, 0.0)))


func test_a_city_name_can_be_clicked_on_any_copy() -> void:
	var city: City = CityRules.found(_state, _rules, _a, _at(0, 4))
	var view: MapView = _map_view()
	view.cities.show_cities(_state, _rules, view.layout)
	var middle: Vector2 = view.cities.label_rect(city).get_center()
	for shift: float in [-view.period(), 0.0, view.period()]:
		assert_eq(view.cities.city_label_at(middle + Vector2(shift, 0.0)), city.id)


# The camera

func test_the_camera_pans_round_but_not_past_north_or_south() -> void:
	var camera: MapCamera = _camera(1000.0)
	camera.drag(Vector2(-100.0, 0.0))
	assert_almost_eq(camera.position.x, 900.0, 0.01, "off the west edge and in from the east")
	camera.drag(Vector2(200.0, 0.0))
	assert_almost_eq(camera.position.x, 100.0, 0.01)
	camera.drag(Vector2(0.0, 10000.0))
	assert_eq(camera.position.y, camera.area.end.y)


func test_the_camera_still_stops_at_the_edges_of_other_maps() -> void:
	var camera: MapCamera = _camera(0.0)
	camera.drag(Vector2(-100.0, 0.0))
	assert_eq(camera.position.x, camera.area.position.x)


func test_zooming_out_never_shows_more_than_the_map_once() -> void:
	var camera: MapCamera = _camera(1.0)
	var across: float = camera.get_viewport_rect().size.x
	camera.frame(Rect2(0.0, 0.0, across * 2.0, 800.0), across * 2.0)
	assert_gte(camera.zoom.x, 0.5)
	camera.zoom_at(0.0001, Vector2.ZERO)
	assert_almost_eq(camera.zoom.x, 0.5, 0.001)
	# A view that sees farther must stop sooner.
	camera.stretch = 1.5
	camera.limit_zoom()
	assert_almost_eq(camera.zoom.x, 0.75, 0.001)


func test_auto_focus_takes_the_shorter_way_round() -> void:
	var camera: MapCamera = _camera(100000.0)
	camera.drag(Vector2(10.0, 0.0))
	var before: Vector2 = camera.position
	camera.bring_into_view(Vector2(100000.0 - 10.0, before.y))
	assert_eq(camera.position, before, "just across the seam is already on screen")


# The 3D view

func test_in_3d_everything_is_placed_around_the_camera() -> void:
	var unit: Unit = _add("warrior", _at(0, 4))
	var view: MapView = _map_view()
	var camera: MapCamera = add_child_autofree(MapCamera.new())
	var solid: MapView3D = _solid(view, camera)
	var period: float = WIDTH * sqrt(3.0)
	for column: int in [59, 0, 30]:
		camera.position = view.layout.hex_to_pixel(_at(column, 4))
		solid.refresh()
		var focus: float = camera.position.x / MapView.HEX_SIZE
		for hex: Vector2i in [_at(0, 4), _at(30, 4), _at(59, 4)]:
			assert_lte(absf(solid.tile_node(hex).position.x - focus), period / 2.0 + 0.01)
		assert_almost_eq(
			solid.unit_node(unit.id).position.x, solid.tile_node(unit.position).position.x, 0.01
		)
	camera.position = view.layout.hex_to_pixel(_at(59, 4))
	solid.refresh()
	assert_almost_eq(
		solid.tile_node(_at(0, 4)).position.x - solid.tile_node(_at(59, 4)).position.x,
		sqrt(3.0), 0.01, "the east edge runs on into the west"
	)


func test_hexes_across_the_seam_can_be_clicked_in_3d() -> void:
	var view: MapView = _map_view()
	var camera: MapCamera = add_child_autofree(MapCamera.new())
	var solid: MapView3D = _solid(view, camera)
	camera.position = view.layout.hex_to_pixel(_at(59, 4))
	camera.zoom = Vector2.ONE
	solid.refresh()
	for hex: Vector2i in [_at(59, 4), _at(0, 4), _at(1, 3)]:
		assert_eq(solid.hex_at(solid.screen_position(hex)), hex)


func test_borders_and_paths_join_up_across_the_seam_in_3d() -> void:
	CityRules.found(_state, _rules, _a, _at(0, 4))
	var view: MapView = _map_view()
	var camera: MapCamera = add_child_autofree(MapCamera.new())
	var solid: MapView3D = _solid(view, camera)
	view.show_path([_at(59, 4), _at(0, 4), _at(1, 4)] as Array[Vector2i])
	view.units.show_units(_state, _rules, view.layout)
	view.announce_world()
	solid.refresh()
	assert_eq(solid.border_count(), 18, "only the outer edges of seven tiles")
	for length: float in solid.marking_lengths("path"):
		assert_almost_eq(length, sqrt(3.0), 0.01)


func test_the_3d_view_asks_for_less_zooming_out() -> void:
	var view: MapView = _map_view()
	var camera: MapCamera = add_child_autofree(MapCamera.new())
	var solid: MapView3D = _solid(view, camera)
	assert_gt(MapView3D.STRETCH, 1.2)
	assert_eq(camera.stretch, MapView3D.STRETCH)
	solid.set_active(false)
	assert_eq(camera.stretch, 1.0)


# Moving everything round only when needed (issue #138)

func test_in_3d_nothing_is_moved_while_the_camera_is_still() -> void:
	var unit: Unit = _add("warrior", _at(0, 4))
	var view: MapView = _map_view()
	var camera: MapCamera = add_child_autofree(MapCamera.new())
	var solid: MapView3D = _solid(view, camera)
	camera.position = view.layout.hex_to_pixel(_at(59, 4))
	solid.refresh()
	var node: Node3D = solid.unit_node(unit.id)
	var placed: float = node.position.x

	node.position.x = placed + 5.0
	solid.refresh()
	assert_eq(node.position.x, placed + 5.0, "left alone")

	camera.position = view.layout.hex_to_pixel(_at(58, 4))
	solid.refresh()
	assert_almost_eq(node.position.x, placed, 0.01, "the camera moved")


func test_in_3d_what_is_rebuilt_is_placed_with_the_camera_still() -> void:
	var unit: Unit = _add("warrior", _at(0, 4))
	var view: MapView = _map_view()
	var camera: MapCamera = add_child_autofree(MapCamera.new())
	var solid: MapView3D = _solid(view, camera)
	camera.position = view.layout.hex_to_pixel(_at(59, 4))
	solid.refresh()
	var node: Node3D = solid.unit_node(unit.id)
	var placed: float = node.position.x

	node.position.x = placed + 5.0
	view.announce_world()
	solid.refresh()
	assert_almost_eq(node.position.x, placed, 0.01, "after the world changed")

	# Markings alone, drawn on the far side of the seam from where they are made.
	view.select(unit.position)
	solid.refresh()
	var marked: Array = solid.get_children().map(func(holder: Node) -> Array:
		return holder.get_children().filter(func(child: Node) -> bool:
			return child.get_meta(&"kind", "") == "selected"
		)
	).filter(func(found: Array) -> bool: return not found.is_empty())
	assert_almost_eq((marked[0][0] as Node3D).position.x, placed, 0.01, "a new marking")


# Helpers

## Every tile that fits, joined to the given one by tiles that fit.
func _spread(map: GameMap, from: Vector2i, fits: Callable) -> Dictionary[Vector2i, bool]:
	var reached: Dictionary[Vector2i, bool] = {from: true}
	var frontier: Array[Vector2i] = [from]
	while not frontier.is_empty():
		for next: Vector2i in map.neighbors(frontier.pop_back()):
			if not reached.has(next) and map.get_tile(next) != null and fits.call(map.get_tile(next)):
				reached[next] = true
				frontier.append(next)
	return reached


func _start(wraps: bool) -> void:
	var rows: Array[String] = []
	for row: int in HEIGHT:
		rows.append(" ".join(Array(range(WIDTH)).map(func(_i: int) -> String: return "G")))
	_state = GameState.new(7)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [], "wraps": wraps,
	}), _rules.terrain).map
	_a = _state.add_player("A").id


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))


func _add(type_id: String, hex: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], _a, hex)
	_state.add_entity(unit)
	return unit


func _map_view() -> MapView:
	var view: MapView = add_child_autofree(MapView.new())
	view.catalog = _rules.terrain
	view.show_map(_state.map)
	view.units.show_units(_state, _rules, view.layout)
	return view


func _solid(view: MapView, camera: MapCamera) -> MapView3D:
	var solid: MapView3D = add_child_autofree(MapView3D.new())
	solid.follow(view, camera)
	solid.set_active(true)
	return solid


## A camera at the west edge of an area 1000 wide.
func _camera(period: float) -> MapCamera:
	var camera: MapCamera = add_child_autofree(MapCamera.new())
	camera.frame(Rect2(0.0, 0.0, period if period > 0.0 else 1000.0, 500.0), period)
	camera.zoom = Vector2.ONE
	camera.position = Vector2(0.0, 250.0)
	return camera
