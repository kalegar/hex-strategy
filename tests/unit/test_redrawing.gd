extends GutTest
## Actions should not be slowed by the size of the map (issue #91).

var _rules: Ruleset
var _map: GameMap


func before_each() -> void:
	_rules = TestRules.load()
	var rows: Array[String] = []
	for row: int in 9:
		rows.append(" ".join(Array(range(60)).map(func(_i: int) -> String: return "G")))
	_map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [], "wraps": true,
	}), _rules.terrain).map


func test_the_search_queue_gives_the_soonest_hex_first() -> void:
	var queue: HexQueue = HexQueue.new()
	assert_true(queue.is_empty())
	queue.push(Vector2i(1, 0), 2, 5.0)
	queue.push(Vector2i(2, 0), 1, 0.0)
	queue.push(Vector2i(3, 0), 1, 2.0)
	queue.push(Vector2i(4, 0), 1, 2.0)
	queue.push(Vector2i(5, 0), 3, 1.0)
	var order: Array[int] = []
	while not queue.is_empty():
		var entry: Array = queue.pop()
		if entry.is_empty():
			break
		order.append(entry[3].x)
	assert_eq(order, [3, 4, 2, 1, 5] as Array[int])


func test_the_flat_view_draws_again_only_what_changed() -> void:
	var view: MapView = _map_view()
	view.update_map(_map, {})
	assert_eq(view.tiles_redrawn(), 0, "nothing changed")
	_map.tiles[Hex.from_offset(Vector2i(5, 4))] = Tile.new("water")
	view.update_map(_map, {})
	assert_between(view.tiles_redrawn(), 1, 20)


func test_the_3d_view_keeps_the_tiles_that_did_not_change() -> void:
	var view: MapView = _map_view()
	var camera: MapCamera = add_child_autofree(MapCamera.new())
	var solid: MapView3D = add_child_autofree(MapView3D.new())
	solid.follow(view, camera)
	solid.set_active(true)
	solid.refresh()
	var changed: Vector2i = Hex.from_offset(Vector2i(5, 4))
	var other: Vector2i = Hex.from_offset(Vector2i(20, 4))
	var kept: Node3D = solid.tile_node(other)
	var replaced: Node3D = solid.tile_node(changed)
	_map.tiles[changed] = Tile.new("water")
	view.update_map(_map, {})
	solid.refresh()
	assert_same(solid.tile_node(other), kept)
	assert_not_same(solid.tile_node(changed), replaced)


func test_a_tile_that_goes_out_of_sight_is_drawn_again_in_3d() -> void:
	var view: MapView = _map_view()
	var camera: MapCamera = add_child_autofree(MapCamera.new())
	var solid: MapView3D = add_child_autofree(MapView3D.new())
	solid.follow(view, camera)
	solid.set_active(true)
	solid.refresh()
	var seen: Vector2i = Hex.from_offset(Vector2i(5, 4))
	var visible: Dictionary[Vector2i, bool] = {seen: true}
	view.update_map(_map, visible)
	solid.refresh()
	assert_false(MapView3D.is_fogged(solid.tile_node(seen)))
	assert_true(MapView3D.is_fogged(solid.tile_node(Hex.from_offset(Vector2i(20, 4)))))


# Sight is worked out from stored lines; this is the plain rule they must match.
func test_sight_matches_the_rule_on_rough_ground() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 5
	for hex: Vector2i in _map.tiles:
		var roll: float = random.randf()
		if roll < 0.35:
			_map.tiles[hex] = Tile.new("grassland", "forest" if roll < 0.2 else "hills")
	var state: GameState = GameState.new()
	state.map = _map
	var scout: UnitType = _rules.units["scout"].duplicate()
	for sight: int in [1, 2, 4]:
		scout.sight = sight
		_rules.units["scout"] = scout
		for at: Vector2i in [Vector2i(0, 4), Vector2i(59, 3), Vector2i(1, 0), Vector2i(30, 8), Vector2i(17, 5)]:
			var unit: Unit = Unit.create(scout, 1, Hex.from_offset(at))
			var expected: Array = _plain_sight(unit.position, sight)
			var actual: Array = Visibility.unit_sight(state, _rules, unit).keys()
			expected.sort()
			actual.sort()
			assert_eq(actual, expected, "sight %d at %s" % [sight, at])


func _plain_sight(from: Vector2i, sight: int) -> Array:
	var seen: Dictionary[Vector2i, bool] = {}
	var level: int = _rules.terrain.elevation(_map.get_tile(from))
	for target: Vector2i in _map.hexes_in_range(from, sight):
		if _map.get_tile(target) == null:
			continue
		for side: float in [1.0, -1.0]:
			var line: Array[Vector2i] = _map.line(from, target, side)
			var clear: bool = true
			for i: int in range(1, line.size() - 1):
				var tile: Tile = _map.get_tile(line[i])
				if tile == null or _rules.terrain.cover_height(tile) > level:
					clear = false
			if clear:
				for hex: Vector2i in line:
					seen[hex] = true
	return seen.keys()

func test_the_3d_view_keeps_the_units_that_did_not_change() -> void:
	var state: GameState = GameState.new()
	state.map = _map
	var player: int = state.add_player("A").id
	var mover: Unit = Unit.create(_rules.units["warrior"], player, Hex.from_offset(Vector2i(5, 4)))
	var other: Unit = Unit.create(_rules.units["warrior"], player, Hex.from_offset(Vector2i(20, 4)))
	state.add_entity(mover)
	state.add_entity(other)
	var view: MapView = _map_view()
	var camera: MapCamera = add_child_autofree(MapCamera.new())
	var solid: MapView3D = add_child_autofree(MapView3D.new())
	solid.follow(view, camera)
	solid.set_active(true)
	view.units.show_units(state, _rules, view.layout)
	view.announce_world()
	solid.refresh()
	var kept: Node3D = solid.unit_node(other.id)
	var replaced: Node3D = solid.unit_node(mover.id)
	mover.position = Hex.from_offset(Vector2i(6, 4))
	view.announce_world()
	solid.refresh()
	assert_same(solid.unit_node(other.id), kept)
	assert_not_same(solid.unit_node(mover.id), replaced)
	state.remove_entity(mover.id)
	view.announce_world()
	solid.refresh()
	assert_null(solid.unit_node(mover.id))

func _map_view() -> MapView:
	var view: MapView = add_child_autofree(MapView.new())
	view.catalog = _rules.terrain
	view.show_map(_map)
	return view
