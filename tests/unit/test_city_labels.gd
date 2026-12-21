extends GutTest
## The production line under a city's name on the map (issue #46).

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _session: LocalSession
var _map_view: MapView
var _controller: SelectionController
var _a: int
var _b: int
var _city: City


func before_each() -> void:
	_rules = TestRules.load()
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G G G")
	var map_text: String = JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	})
	_state = GameState.new(1)
	_state.map = MapLoader.parse(map_text, _rules.terrain).map
	_a = _state.add_player("A").id
	_b = _state.add_player("B").id
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)
	_session = LocalSession.new(_simulation, GameTypes.entities())
	_city = CityRules.found(_state, _rules, _a, Hex.from_offset(Vector2i(3, 4)))
	_map_view = add_child_autofree(MapView.new())
	_map_view.show_map(_state.map)
	_controller = SelectionController.new(_session, _rules, _map_view)


func test_the_line_names_the_item_and_the_turns_left() -> void:
	_city.queue.assign(["warrior"])
	_city.production_stored = 0
	_show(_a)
	var per_turn: int = CityRules.yields(_state, _rules, _city).production
	var turns: int = ceili(float(_rules.item_cost("warrior")) / per_turn)
	var expected: String = "%s: %d %s" % [
		_rules.item_name("warrior"), turns, "turn" if turns == 1 else "turns"
	]
	assert_eq(_map_view.cities.production_text(_own_city()), expected)


func test_the_turns_match_the_city_screen_and_follow_stored_production() -> void:
	_city.queue.assign(["warrior"])
	_city.production_stored = _rules.item_cost("warrior") - 1
	_show(_a)
	assert_eq(CityRules.turns_to_finish(_state, _rules, _city), 1)
	assert_eq(
		_map_view.cities.production_text(_own_city()), _rules.item_name("warrior") + ": 1 turn"
	)
	_city.production_stored = 0
	_show(_a)
	assert_eq(
		CityRules.turns_to_finish(_state, _rules, _city) == 1,
		_map_view.cities.production_text(_own_city()).ends_with(": 1 turn")
	)


func test_the_line_follows_a_changed_queue() -> void:
	_city.queue.assign(["warrior"])
	_show(_a)
	assert_string_contains(_map_view.cities.production_text(_own_city()), _rules.item_name("warrior"))
	_city.queue.assign(["scout"])
	_show(_a)
	assert_string_contains(_map_view.cities.production_text(_own_city()), _rules.item_name("scout"))


func test_an_empty_queue_is_shown_as_such() -> void:
	_city.queue.clear()
	_show(_a)
	assert_eq(_map_view.cities.production_text(_own_city()), "Nothing queued")


func test_a_finished_unit_without_room_is_shown_as_waiting() -> void:
	_city.queue.assign(["warrior"])
	_city.production_stored = _rules.item_cost("warrior")
	for hex: Vector2i in [_city.position] + Hex.neighbors(_city.position):
		_state.add_entity(Unit.create(_rules.units["warrior"], _a, hex))
	_show(_a)
	assert_true(CityRules.is_waiting_for_room(_state, _rules, _city))
	assert_eq(
		_map_view.cities.production_text(_own_city()),
		_rules.item_name("warrior") + ": waiting for room"
	)


func test_a_finished_unit_with_room_is_not_waiting() -> void:
	_city.queue.assign(["warrior"])
	_city.production_stored = _rules.item_cost("warrior")
	assert_false(CityRules.is_waiting_for_room(_state, _rules, _city))


func test_other_players_cities_show_no_production() -> void:
	_city.queue.assign(["warrior"])
	_state.add_entity(Unit.create(_rules.units["warrior"], _b, Hex.from_offset(Vector2i(5, 4))))
	_show(_b)
	var seen: City = _session.get_view(_b).get_entity(_city.id) as City
	assert_not_null(seen)
	assert_eq(_map_view.cities.production_text(seen), "")


func test_a_hotseat_hand_over_does_not_carry_production_across() -> void:
	_city.queue.assign(["warrior"])
	_state.add_entity(Unit.create(_rules.units["warrior"], _b, Hex.from_offset(Vector2i(5, 4))))
	_show(_a)
	assert_ne(_map_view.cities.production_text(_own_city()), "")
	_show(_b)
	var seen: City = _session.get_view(_b).get_entity(_city.id) as City
	assert_eq(_map_view.cities.production_text(seen), "")


func test_either_line_of_the_label_opens_the_city() -> void:
	_city.queue.assign(["warrior"])
	_show(_a)
	var box: Rect2 = _map_view.cities.label_rect(_own_city())
	var first_line: Vector2 = box.position + Vector2(box.size.x / 2.0, 4.0)
	var second_line: Vector2 = box.position + Vector2(box.size.x / 2.0, box.size.y - 4.0)
	assert_eq(_map_view.cities.city_label_at(first_line), _city.id)
	assert_eq(_map_view.cities.city_label_at(second_line), _city.id)
	assert_gt(box.size.y, float(CityLayer.FONT_SIZE) * 1.8, "two lines tall")


func test_a_label_without_production_stays_one_line() -> void:
	_state.add_entity(Unit.create(_rules.units["warrior"], _b, Hex.from_offset(Vector2i(5, 4))))
	_show(_b)
	var seen: City = _session.get_view(_b).get_entity(_city.id) as City
	assert_lt(_map_view.cities.label_rect(seen).size.y, float(CityLayer.FONT_SIZE) * 1.8)


func _show(viewer: int) -> void:
	_controller.show_state(_session.get_view(viewer), viewer)


func _own_city() -> City:
	return _session.get_view(_a).get_entity(_city.id) as City
