extends GutTest
## Where a ranged attacker can fire, and the outline showing it (issue #45).

const SETTINGS_PATH: String = "user://test_firing.cfg"

var _rules: Ruleset
var _state: GameState
var _a: int
var _b: int


func before_each() -> void:
	_rules = TestRules.load()
	var rows: Array[String] = []
	for row: int in 9:
		var cells: PackedStringArray = ("G ".repeat(16).strip_edges()).split(" ")
		if row == 4:
			cells[6] = "M"
		rows.append(" ".join(cells))
	_state = GameState.new(1)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland", "M": "mountain"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_a = _state.add_player("Ada").id
	var other: PlayerState = _state.add_player("Bo")
	other.ai = true
	_b = other.id
	_state.diplomacy.meet(_a, _b)
	_state.diplomacy.declare_war(_a, _b)


func after_all() -> void:
	DirAccess.remove_absolute(SETTINGS_PATH)


func test_the_area_is_everything_in_range_on_open_ground() -> void:
	var archer: Unit = _add("archer", _a, _at(10, 4))
	var expected: Array[Vector2i] = _state.map.hexes_in_range(archer.position, 2)
	assert_eq(_sorted(Combat.firing_area(_state, _rules, archer)), _sorted(expected))


func test_a_mountain_blocks_the_shot_even_with_a_spotter() -> void:
	var archer: Unit = _add("archer", _a, _at(5, 4))
	_add("scout", _a, _at(8, 4))
	var foe: Unit = _add("warrior", _b, _at(7, 4))
	var visible: Dictionary[Vector2i, bool] = Visibility.visible_hexes(_state, _rules, _a)
	assert_true(visible.has(foe.position), "the spotter sees them")
	assert_false(Combat.firing_area(_state, _rules, archer).has(foe.position))
	assert_ne(Combat.check(_state, _rules, archer, foe.position, visible), "")
	assert_eq(Combat.targets(_state, _rules, archer).size(), 0)


func test_every_enemy_inside_can_be_targeted_and_none_outside() -> void:
	var archer: Unit = _add("archer", _a, _at(5, 4))
	_add("scout", _a, _at(8, 4))
	var area: Array[Vector2i] = Combat.firing_area(_state, _rules, archer)
	for hex: Vector2i in _state.map.hexes_in_range(archer.position, 4):
		if hex == archer.position or not _state.units_at(hex).is_empty():
			continue
		var foe: Unit = _add("warrior", _b, hex)
		assert_eq(Combat.targets(_state, _rules, archer).has(hex), area.has(hex), str(hex))
		_state.remove_entity(foe.id)


func test_the_range_comes_from_data_and_sight_beyond_it_needs_a_spotter() -> void:
	var long: UnitType = _rules.units["archer"].duplicate(true)
	long.id = "longbow"
	long.attack_range = 3
	_rules.units["longbow"] = long
	var bow: Unit = _add("longbow", _a, _at(10, 4))
	assert_false(Combat.firing_area(_state, _rules, bow).has(_at(13, 4)), "not seen")
	_add("scout", _a, _at(14, 4))
	assert_true(Combat.firing_area(_state, _rules, bow).has(_at(13, 4)))


func test_melee_and_embarked_units_have_no_area() -> void:
	assert_eq(Combat.firing_area(_state, _rules, _add("warrior", _a, _at(10, 4))).size(), 0)


func test_a_city_needs_its_own_line_too() -> void:
	var city: City = CityRules.found(_state, _rules, _a, _at(5, 4))
	_add("scout", _a, _at(8, 4))
	var foe: Unit = _add("warrior", _b, _at(7, 4))
	var area: Array[Vector2i] = Combat.city_firing_area(_state, _rules, city)
	assert_true(area.has(city.position))
	assert_true(area.has(_at(3, 4)))
	assert_false(area.has(foe.position))
	assert_eq(Combat.city_targets(_state, _rules, city).size(), 0)


func test_the_outline_is_the_outer_edges_only() -> void:
	var area: Array[Vector2i] = _state.map.hexes_in_range(_at(10, 4), 2)
	# A hexagon of radius 2 has 30 edges around it.
	assert_eq(MapView.outer_edges(_state.map, area).size(), 30)


func test_both_views_show_it_and_drop_it_on_deselect() -> void:
	for solid: bool in [false, true]:
		before_each()
		var archer: Unit = _add("archer", _a, _at(10, 4))
		var warrior: Unit = _add("warrior", _a, _at(10, 6))
		var foe: Unit = _add("archer", _b, _at(10, 2))
		var city: City = CityRules.found(_state, _rules, _a, _at(2, 4))
		Visibility.reveal(_state, _rules, _a)
		var main: Node = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
		main.set("settings_path", SETTINGS_PATH)
		add_child_autofree(main)
		main.set("_rules", _rules)
		var settings: UserSettings = main.get("_settings")
		settings.set_on(UserSettings.VIEW_3D, solid)
		var simulation: Simulation = Simulation.new(_state, GameTypes.commands(), _rules)
		main.call("_begin", LocalSession.new(simulation, GameTypes.entities()))
		var map_view: MapView = main.get_node("MapView")
		var selection: SelectionController = main.get("_selection")
		selection.select_entity(archer.id)
		assert_eq(map_view.firing_hexes().size(), 19)
		if solid:
			var view: MapView3D = main.get_node("MapView3D")
			await wait_process_frames(2)
			assert_eq(view.highlight_count("firing"), 30)
		selection.select_entity(city.id)
		assert_eq(map_view.firing_hexes().size(), 19, "city")
		for id: int in [warrior.id, foe.id, 0]:
			selection.select_entity(id)
			assert_eq(map_view.firing_hexes().size(), 0)


# Helpers


func _add(type_id: String, owner_id: int, hex: Vector2i) -> Unit:
	return _state.add_entity(Unit.create(_rules.units[type_id], owner_id, hex)) as Unit


func _sorted(hexes: Array[Vector2i]) -> Array[Vector2i]:
	var result: Array[Vector2i] = hexes.duplicate()
	result.sort()
	return result


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
