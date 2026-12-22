extends GutTest
## The world wraps east to west, but not north to south (issue #86).

const SAVE_PATH: String = "user://test_wrap_save.json"
const WIDTH: int = 60

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int


func before_each() -> void:
	_rules = TestRules.load()
	_start(true)


func after_all() -> void:
	DirAccess.remove_absolute(SAVE_PATH)


# The map file

func test_a_map_says_whether_it_wraps() -> void:
	assert_true(_parse(WIDTH, true).map.wraps)
	assert_false(_parse(WIDTH, false).map.wraps)
	assert_false(_parse(WIDTH, null).map.wraps, "not unless it says so")


func test_a_wrapping_map_must_be_wide_enough() -> void:
	var result: MapLoader.Result = _parse(WIDTH - 1, true)
	assert_null(result.map)
	assert_string_contains(result.error, "60")
	assert_eq(_parse(WIDTH - 1, false).error, "", "others may be narrow")


func test_wraps_must_be_true_or_false() -> void:
	assert_null(_parse(WIDTH, "yes").map)


func test_the_shipped_map_does_not_wrap_yet() -> void:
	var rules: Ruleset = Ruleset.load_default()
	assert_false(MapLoader.load_file(rules.setup.map_path, rules.terrain).map.wraps)


# Neighbours and distance

func test_the_edges_are_neighbours() -> void:
	var map: GameMap = _state.map
	for hex: Vector2i in [_at(59, 4), _at(59, 3), _at(59, 5)]:
		assert_has(map.neighbors(_at(0, 4)), hex)
	for hex: Vector2i in [_at(0, 3), _at(0, 2), _at(0, 4)]:
		assert_has(map.neighbors(_at(59, 3)), hex)
	for hex: Vector2i in map.neighbors(_at(0, 4)):
		assert_not_null(map.get_tile(hex), str(Hex.to_offset(hex)))


func test_north_and_south_do_not_wrap() -> void:
	var map: GameMap = _state.map
	var on_map: Array = map.neighbors(_at(10, 0)).filter(
		func(hex: Vector2i) -> bool: return map.get_tile(hex) != null
	)
	assert_eq(on_map.size(), 4)
	assert_eq(map.distance(_at(10, 0), _at(10, 8)), 8)


func test_distance_takes_the_shorter_way_round() -> void:
	var map: GameMap = _state.map
	assert_eq(map.distance(_at(59, 4), _at(0, 4)), 1)
	assert_eq(map.distance(_at(1, 4), _at(58, 4)), 3)
	assert_eq(map.distance(_at(58, 4), _at(1, 4)), 3)
	assert_eq(map.distance(_at(0, 4), _at(30, 4)), 30)
	assert_eq(map.distance(_at(0, 4), _at(31, 4)), 29)


func test_ranges_and_lines_cross_the_seam() -> void:
	var map: GameMap = _state.map
	var around: Array[Vector2i] = map.hexes_in_range(_at(0, 4), 2)
	assert_eq(around.size(), 19)
	assert_has(around, _at(58, 4))
	for hex: Vector2i in around:
		assert_not_null(map.get_tile(hex), str(Hex.to_offset(hex)))
	assert_eq(
		map.line(_at(58, 4), _at(1, 4)),
		[_at(58, 4), _at(59, 4), _at(0, 4), _at(1, 4)] as Array[Vector2i]
	)


func test_a_map_that_does_not_wrap_keeps_its_edges() -> void:
	_start(false)
	assert_eq(_state.map.distance(_at(59, 4), _at(0, 4)), 59)
	for hex: Vector2i in _state.map.neighbors(_at(0, 4)):
		if _state.map.get_tile(hex) != null:
			assert_lt(Hex.to_offset(hex).x, 2)


# Movement

func test_units_move_across_the_seam() -> void:
	var warrior: Unit = _add("warrior", _a, _at(59, 4))
	assert_has(Movement.search(_state, _rules, warrior).destinations, _at(1, 4))
	assert_eq(_move(warrior, _at(1, 4)), "")
	assert_eq(warrior.position, _at(1, 4))


func test_paths_and_queued_moves_take_the_shorter_way() -> void:
	var warrior: Unit = _add("warrior", _a, _at(58, 4))
	assert_eq(Movement.turns_to(_state, _rules, warrior, _at(3, 4)), 3)
	assert_eq(_simulation.submit(QueueMoveCommand.create(_a, warrior.id, _at(3, 4))).error, "")
	_next_turn()
	_next_turn()
	_next_turn()
	assert_eq(warrior.position, _at(3, 4))


func test_zone_of_control_reaches_across_the_seam() -> void:
	_state.diplomacy.declare_war(_a, _b)
	_add("warrior", _b, _at(0, 4))
	var warrior: Unit = _add("warrior", _a, _at(58, 4))
	assert_eq(Movement.search(_state, _rules, warrior).remaining.get(_at(59, 4)), 0.0)


func test_ships_and_embarked_units_cross_the_seam() -> void:
	_rules.embark.enabled = true
	for column: int in [58, 59, 0, 1]:
		_water(_at(column, 4))
	_know_the_map()
	var ship: Unit = _add("galley", _a, _at(58, 4))
	assert_eq(_move(ship, _at(1, 4)), "")
	var warrior: Unit = _add("warrior", _a, _at(59, 3))
	assert_eq(_move(warrior, _at(59, 4)), "")


func test_a_city_is_coastal_across_the_seam() -> void:
	_water(_at(59, 4))
	assert_true(CityRules.is_coastal(_state, _rules, _at(0, 4)))


# Sight and combat

func test_sight_crosses_the_seam_and_cover_still_hides() -> void:
	var warrior: Unit = _add("warrior", _a, _at(59, 4))
	assert_true(Visibility.unit_sight(_state, _rules, warrior).has(_at(1, 4)))
	_state.map.tiles[_at(0, 4)] = Tile.new("grassland", "forest")
	assert_false(Visibility.unit_sight(_state, _rules, warrior).has(_at(1, 4)))


func test_units_attack_across_the_seam() -> void:
	_state.diplomacy.declare_war(_a, _b)
	var enemy: Unit = _add("warrior", _b, _at(0, 4))
	var archer: Unit = _add("archer", _a, _at(58, 4))
	assert_has(Combat.targets(_state, _rules, archer), enemy.position)
	var warrior: Unit = _add("warrior", _a, _at(59, 4))
	enemy.health = 1
	assert_eq(_simulation.submit(AttackCommand.create(_a, warrior.id, enemy.position)).error, "")
	assert_eq(warrior.position, _at(0, 4))


func test_cities_fire_across_the_seam() -> void:
	_state.diplomacy.declare_war(_a, _b)
	var city: City = CityRules.found(_state, _rules, _a, _at(59, 4))
	var enemy: Unit = _add("warrior", _b, _at(1, 4))
	assert_has(Combat.city_targets(_state, _rules, city), enemy.position)


# Cities

func test_a_citys_land_crosses_the_seam() -> void:
	var city: City = CityRules.found(_state, _rules, _a, _at(0, 4))
	for hex: Vector2i in [_at(59, 3), _at(59, 4), _at(59, 5)]:
		assert_eq(_state.city_of(hex), city.id)
		assert_true(CityRules.can_work(_state, _rules, city, hex))
	assert_true(Visibility.visible_hexes(_state, _rules, _a).has(_at(58, 4)), "beside its land")


func test_borders_grow_across_the_seam() -> void:
	var city: City = CityRules.found(_state, _rules, _a, _at(0, 4))
	for hex: Vector2i in _state.map.hexes_in_range(city.position, _rules.city.max_radius):
		if _state.map.get_tile(hex) != null and hex != _at(58, 4) and _state.owner_of(hex) == 0:
			_state.claim(hex, _a, city.id)
	assert_eq(CityRules.next_claim(_state, _rules, city), _at(58, 4))


func test_cities_keep_their_distance_across_the_seam() -> void:
	CityRules.found(_state, _rules, _a, _at(0, 4))
	var nearest: int = _rules.city.min_distance
	var close: Unit = _add("settler", _a, _at(WIDTH - nearest + 1, 4))
	var far: Unit = _add("settler", _a, _at(WIDTH - nearest, 4))
	assert_ne(_simulation.submit(FoundCityCommand.create(_a, close.id)).error, "")
	assert_eq(_simulation.submit(FoundCityCommand.create(_a, far.id)).error, "")


func test_new_units_can_appear_across_the_seam() -> void:
	var center: Vector2i = _at(0, 4)
	_add("warrior", _a, center)
	for hex: Vector2i in _state.map.neighbors(center):
		if hex != _at(59, 4):
			_add("warrior", _a, hex)
	assert_eq(
		Placement.free_hex(_state, _rules, _rules.units["warrior"], _a, center), _at(59, 4)
	)


# Keeping it

func test_saves_and_views_remember_that_the_map_wraps() -> void:
	_add("warrior", _a, _at(0, 4))
	assert_true(LocalSession.new(_simulation, GameTypes.entities()).get_view(_a).map.wraps)
	assert_eq(SaveGame.write(SAVE_PATH, _state), "")
	var result: SaveGame.Result = SaveGame.read(SAVE_PATH, _rules, GameTypes.entities())
	assert_eq(result.error, "")
	if result.state != null:
		assert_true(result.state.map.wraps)


func test_a_map_saved_without_the_setting_does_not_wrap() -> void:
	var data: Dictionary = _state.map.to_dict()
	data.erase("wraps")
	assert_false(GameMap.from_dict(data).wraps)


# Helpers

func _parse(width: int, wraps: Variant) -> MapLoader.Result:
	var rows: Array[String] = []
	for row: int in 9:
		rows.append(" ".join(Array(range(width)).map(func(_i: int) -> String: return "G")))
	var data: Dictionary = {
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	}
	if wraps != null:
		data["wraps"] = wraps
	return MapLoader.parse(JSON.stringify(data), _rules.terrain)


func _start(wraps: bool) -> void:
	var galley: UnitType = UnitType.new()
	galley.id = "galley"
	galley.name = "Galley"
	galley.naval = true
	galley.movement = 4
	galley.strength = 10
	_rules.units["galley"] = galley
	_state = GameState.new(7)
	_state.map = _parse(WIDTH, wraps).map
	_a = _state.add_player("A").id
	_b = _state.add_player("B").id
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))


func _water(hex: Vector2i) -> void:
	_state.map.tiles[hex] = Tile.new("water")


func _know_the_map() -> void:
	for id: int in _state.players:
		var known: Dictionary[Vector2i, bool] = {}
		for hex: Vector2i in _state.map.tiles:
			known[hex] = true
		_state.explored[id] = known


func _add(type_id: String, player_id: int, hex: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], player_id, hex)
	_state.add_entity(unit)
	for id: int in _state.players:
		Visibility.reveal(_state, _rules, id)
	return unit


func _move(unit: Unit, hex: Vector2i) -> String:
	return _simulation.submit(MoveUnitCommand.create(unit.owner_id, unit.id, hex)).error


func _next_turn() -> void:
	var turn: int = _state.turn
	while _state.turn == turn:
		for player_id: int in _state.living_player_ids():
			var result: CommandResult = TestTurns.end(_simulation, player_id)
			assert_eq(result.error, "")
			if not result.is_ok():
				return
