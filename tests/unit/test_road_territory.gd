extends GutTest
## Road movement cost by whose territory the unit is in (issue #56).

const MODS: String = "user://test_road_mods/"

var _rules: Ruleset
var _state: GameState
var _a: int
var _b: int
var _theirs: City


func after_all() -> void:
	for path: String in ["roads/improvements/highway.json", "roads/improvements", "roads", ""]:
		DirAccess.remove_absolute(MODS + path)


func before_each() -> void:
	_rules = TestRules.load()
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G ".repeat(20).strip_edges())
	_state = GameState.new(1)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_a = _state.add_player("Ada").id
	_b = _state.add_player("Bo").id
	_theirs = CityRules.found(_state, _rules, _b, _at(15, 7))
	_state.diplomacy.meet(_a, _b)
	# A road along the whole of row 2.
	for column: int in 20:
		_state.map.get_tile(_at(column, 2)).road_id = "road"


func test_the_shipped_road_is_no_faster_in_enemy_land() -> void:
	var road: ImprovementType = Ruleset.load_from("res://data/").terrain.improvements["road"]
	assert_eq(
		[road.movement_cost, road.neutral_movement_cost, road.enemy_movement_cost],
		[0.5, 0.5, 0.0]
	)


func test_each_territory_has_its_own_cost() -> void:
	var road: ImprovementType = _rules.terrain.improvements["road"]
	road.movement_cost = 0.25
	road.neutral_movement_cost = 0.5
	road.enemy_movement_cost = 0.75
	var unit: Unit = _warrior(_at(2, 2))
	_claim(_a)
	assert_eq(_left_after_a_step(unit), 1.75, "own")
	_claim(0)
	assert_eq(_left_after_a_step(unit), 1.5, "neutral")
	_claim(_b)
	_state.diplomacy.add_agreement(Agreement.new(Agreement.OPEN_BORDERS, _b, _a, 0, 30))
	assert_eq(_left_after_a_step(unit), 1.5, "at peace counts as neutral")
	_state.diplomacy.declare_war(_a, _b)
	assert_eq(_left_after_a_step(unit), 1.25, "enemy")


func test_no_discount_in_enemy_land() -> void:
	var unit: Unit = _warrior(_at(2, 2))
	_claim(_b)
	_state.diplomacy.declare_war(_a, _b)
	assert_eq(_left_after_a_step(unit), 1.0)


func test_the_tile_entered_decides() -> void:
	var unit: Unit = _warrior(_at(2, 2))
	_state.diplomacy.declare_war(_a, _b)
	_state.claim(_at(2, 2), _b, _theirs.id)
	assert_eq(_left_after_a_step(unit), 1.5, "leaving their land")


func test_reach_and_preview_take_it_into_account() -> void:
	var unit: Unit = _warrior(_at(2, 2))
	_see_all()
	assert_true(_reaches(unit, _at(6, 2)), "four steps of road")
	assert_eq(Movement.route(_state, _rules, unit, _at(6, 2)).turns(), 1)
	_state.claim(_at(4, 2), _b, _theirs.id)
	_state.diplomacy.declare_war(_a, _b)
	_see_all()
	assert_false(_reaches(unit, _at(6, 2)))
	assert_eq(Movement.route(_state, _rules, unit, _at(6, 2)).turns(), 2)


func test_borders_not_seen_do_not_change_the_preview() -> void:
	var unit: Unit = _warrior(_at(2, 2))
	_state.diplomacy.declare_war(_a, _b)
	# Seen as nobody's, then claimed out of sight.
	_see_all()
	_state.claim(_at(5, 2), _b, _theirs.id)
	assert_true(_reaches(unit, _at(6, 2)))
	assert_eq(Movement.route(_state, _rules, unit, _at(6, 2)).turns(), 1)


func test_moving_pays_for_the_land_as_it_is() -> void:
	var unit: Unit = _warrior(_at(2, 2))
	_state.diplomacy.declare_war(_a, _b)
	_state.claim(_at(3, 2), _b, _theirs.id)
	var path: Array[Vector2i] = [_at(3, 2)]
	Movement.follow(_state, _rules, unit, path)
	assert_eq(unit.moves_left, 1.0)


func test_a_mods_road_sets_its_own_costs() -> void:
	_write_mod({"neutral_movement_cost": 0.75, "enemy_movement_cost": 1.5})
	var rules: Ruleset = Ruleset.load_from(TestRules.DIR, MODS)
	assert_eq(rules.problems, [] as Array[String])
	var road: ImprovementType = rules.terrain.improvements["highway"]
	assert_eq(
		[road.movement_cost, road.neutral_movement_cost, road.enemy_movement_cost],
		[0.25, 0.75, 1.5]
	)


func test_a_cost_cannot_be_negative() -> void:
	_write_mod({"neutral_movement_cost": -1.0, "enemy_movement_cost": -1.0})
	var report: String = "\n".join(Ruleset.load_from(TestRules.DIR, MODS).problems)
	assert_string_contains(report, "neutral_movement_cost cannot be negative")
	assert_string_contains(report, "enemy_movement_cost cannot be negative")


# Helpers


func _write_mod(costs: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(MODS + "roads/improvements")
	var file: FileAccess = FileAccess.open(MODS + "roads/improvements/highway.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({
		"id": "highway", "name": "Highway", "road": true, "anywhere": true, "movement_cost": 0.25,
	}.merged(costs)))


func _warrior(hex: Vector2i) -> Unit:
	return _state.add_entity(Unit.create(_rules.units["warrior"], _a, hex)) as Unit


## Gives the hex east of the unit's start to a player, or to nobody.
func _claim(owner: int) -> void:
	_state.claim(_at(3, 2), owner, _theirs.id if owner != 0 else 0)


func _left_after_a_step(unit: Unit) -> float:
	_see_all()
	return Movement.search(_state, _rules, unit).remaining[_at(3, 2)]


func _reaches(unit: Unit, hex: Vector2i) -> bool:
	return Movement.search(_state, _rules, unit).destinations.has(hex)


func _see_all() -> void:
	var all: Dictionary[Vector2i, bool] = {}
	for hex: Vector2i in _state.map.tiles:
		all[hex] = true
	_state.explored.get_or_add(_a, {}).merge(all)
	_state.memory_of(_a).record(_state, all)


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
