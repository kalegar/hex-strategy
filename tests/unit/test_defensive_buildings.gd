extends GutTest
## Walls and castles: buildings that toughen a city and sharpen its shot (issue #71).

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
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
	_state = GameState.new(7)
	_state.map = MapLoader.parse(map_text, _rules.terrain).map
	_a = _state.add_player("A").id
	_b = _state.add_player("B").id
	_state.diplomacy.declare_war(_a, _b)
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)
	_city = CityRules.found(_state, _rules, _a, Hex.from_offset(Vector2i(3, 4)))


func test_walls_and_the_castle_are_data() -> void:
	var walls: BuildingType = _rules.buildings["walls"]
	var castle: BuildingType = _rules.buildings["castle"]
	assert_eq(walls.city_health_percent, 50)
	assert_eq(walls.city_attack_percent, 0)
	assert_eq(walls.requires, "")
	assert_eq(castle.requires, "walls")
	assert_eq(castle.city_health_percent, 50)
	assert_gt(castle.city_attack_percent, 0)
	assert_eq(_rules.problems, [] as Array[String])


func test_buildings_add_to_a_cities_maximum_health() -> void:
	var base: int = _rules.combat.city_health
	assert_eq(Combat.max_health(_rules, _city), base)
	_city.buildings.append("walls")
	assert_eq(Combat.max_health(_rules, _city), base * 3 / 2)
	_city.buildings.append("castle")
	assert_eq(Combat.max_health(_rules, _city), base * 2, "the bonuses add together")


func test_a_new_city_starts_at_the_base_health() -> void:
	assert_eq(_city.health, _rules.combat.city_health)


func test_a_city_heals_back_to_its_new_maximum() -> void:
	_city.buildings.append("walls")
	var most: int = Combat.max_health(_rules, _city)
	assert_gt(most, _city.health)
	_next_turn()
	assert_eq(_city.health, _rules.combat.city_health + _rules.combat.city_healing)
	for i: int in 10:
		_next_turn()
	assert_eq(_city.health, most)


func test_a_city_without_walls_does_not_heal_past_the_base() -> void:
	_city.health = _rules.combat.city_health - 5
	_next_turn()
	assert_eq(_city.health, _rules.combat.city_health)


func test_walls_do_not_change_the_cities_shot() -> void:
	var enemy: Unit = _enemy_next_to_city()
	var before: Combat.Forecast = Combat.city_forecast(_state, _rules, _city, enemy.position)
	_city.buildings.append("walls")
	_city.health = Combat.max_health(_rules, _city)
	var after: Combat.Forecast = Combat.city_forecast(_state, _rules, _city, enemy.position)
	assert_eq(after.dealt_min, before.dealt_min)
	assert_eq(after.dealt_max, before.dealt_max)


func test_a_castle_increases_the_damage_of_the_cities_shot() -> void:
	var enemy: Unit = _enemy_next_to_city()
	var before: Combat.Forecast = Combat.city_forecast(_state, _rules, _city, enemy.position)
	_city.buildings.append_array(["walls", "castle"])
	_city.health = Combat.max_health(_rules, _city)
	var percent: int = _rules.buildings["castle"].city_attack_percent
	var after: Combat.Forecast = Combat.city_forecast(_state, _rules, _city, enemy.position)
	assert_eq(after.dealt_max, roundi(before.dealt_max * (100 + percent) / 100.0))
	assert_eq(after.dealt_min, roundi(before.dealt_min * (100 + percent) / 100.0))


func test_the_real_shot_uses_the_castle_too() -> void:
	var enemy: Unit = _enemy_next_to_city()
	_city.buildings.append_array(["walls", "castle"])
	_city.health = Combat.max_health(_rules, _city)
	var forecast: Combat.Forecast = Combat.city_forecast(_state, _rules, _city, enemy.position)
	var result: CommandResult = _simulation.submit(
		CityAttackCommand.create(_a, _city.id, enemy.position)
	)
	assert_eq(result.error, "")
	assert_between(result.events[0].data["dealt"], forecast.dealt_min, forecast.dealt_max)


func test_a_wounded_city_is_judged_against_its_own_maximum() -> void:
	var enemy: Unit = _enemy_next_to_city()
	var healthy: Combat.Forecast = Combat.city_forecast(_state, _rules, _city, enemy.position)
	_city.buildings.append("walls")
	_city.health = Combat.max_health(_rules, _city)
	var walled: Combat.Forecast = Combat.city_forecast(_state, _rules, _city, enemy.position)
	assert_eq(walled.dealt_max, healthy.dealt_max, "full health is full strength")
	_city.health = _rules.combat.city_health
	var hurt: Combat.Forecast = Combat.city_forecast(_state, _rules, _city, enemy.position)
	assert_lt(hurt.dealt_max, healthy.dealt_max)


func test_a_building_cannot_be_queued_until_its_requirement_is_built() -> void:
	var error: String = _set_queue(["castle"])
	assert_ne(error, "")
	assert_string_contains(error, "Walls")
	assert_ne(_set_queue(["walls", "castle"]), "", "queueing the requirement is not enough")
	assert_eq(_set_queue(["walls"]), "")
	_city.buildings.append("walls")
	assert_eq(_set_queue(["castle"]), "")


func test_a_building_cannot_be_bought_until_its_requirement_is_built() -> void:
	_state.players[_a].gold = 5000
	var result: CommandResult = _simulation.submit(BuyBuildingCommand.create(_a, _city.id, "castle"))
	assert_string_contains(result.error, "Walls")
	assert_eq(_state.players[_a].gold, 5000)
	_city.buildings.append("walls")
	assert_eq(
		_simulation.submit(BuyBuildingCommand.create(_a, _city.id, "castle")).error, ""
	)


func test_the_city_screen_hides_what_cannot_be_built_yet() -> void:
	var screen: CityScreen = add_child_autofree(CityScreen.new())
	screen.show_city(_state, _city, _rules)
	await wait_process_frames(1)
	assert_false(_has_button(screen, "Castle"), "not shown without walls")
	assert_true(_has_button(screen, "Walls"))
	# Queued walls are not built walls.
	_city.queue.assign(["walls"])
	screen.show_city(_state, _city, _rules)
	await wait_process_frames(1)
	assert_false(_has_button(screen, "Castle"))
	_city.queue.clear()
	_city.buildings.append("walls")
	screen.show_city(_state, _city, _rules)
	await wait_process_frames(1)
	assert_true(_has_button(screen, "Castle"))


func test_the_city_screen_describes_the_bonuses() -> void:
	assert_string_contains(CityScreen.describe_effects(_rules.buildings["walls"]), "+50% city health")
	var castle: String = CityScreen.describe_effects(_rules.buildings["castle"])
	assert_string_contains(castle, "+50% city health")
	assert_string_contains(castle, "+50% city ranged damage")
	var stats: String = CityScreen.describe_stats(_state, _city, _rules)
	assert_string_contains(stats, "Health %d/%d" % [_city.health, _rules.combat.city_health])
	_city.buildings.append("walls")
	stats = CityScreen.describe_stats(_state, _city, _rules)
	assert_string_contains(stats, "Health %d/%d" % [_city.health, Combat.max_health(_rules, _city)])


func test_the_map_label_shows_health_against_the_new_maximum() -> void:
	_city.buildings.append("walls")
	var map_view: MapView = add_child_autofree(MapView.new())
	map_view.show_map(_state.map)
	var session: LocalSession = LocalSession.new(_simulation, GameTypes.entities())
	var controller: SelectionController = SelectionController.new(session, _rules, map_view)
	controller.show_state(session.get_view(_a), _a)
	var seen: City = session.get_view(_a).get_entity(_city.id) as City
	assert_string_contains(
		map_view.cities.label_text(seen),
		"%d/%d" % [_city.health, Combat.max_health(_rules, _city)]
	)


func test_a_captured_city_keeps_its_walls_and_their_bonus() -> void:
	_city.buildings.append_array(["walls", "castle"])
	_city.health = 1
	var warrior: Unit = Unit.create(_rules.units["warrior"], _b, _city.position - Vector2i(1, 0))
	_state.add_entity(warrior)
	var result: CommandResult = _simulation.submit(
		AttackCommand.create(_b, warrior.id, _city.position)
	)
	assert_eq(result.error, "")
	assert_eq(_city.owner_id, _b)
	assert_has(_city.buildings, "walls")
	assert_has(_city.buildings, "castle")
	assert_eq(_city.health, Combat.max_health(_rules, _city) / 2)
	assert_eq(Combat.max_health(_rules, _city), _rules.combat.city_health * 2)


func test_a_requirement_must_name_another_building() -> void:
	_rules.buildings["castle"].requires = "moat"
	assert_ne(_rules.check(), [] as Array[String])
	_rules.buildings["castle"].requires = "castle"
	assert_ne(_rules.check(), [] as Array[String])
	_rules.buildings["castle"].requires = "warrior"
	assert_ne(_rules.check(), [] as Array[String], "a unit is not a building")
	_rules.buildings["walls"].requires = "castle"
	_rules.buildings["castle"].requires = "walls"
	assert_ne(_rules.check(), [] as Array[String], "a loop can never be built")
	_rules.buildings["walls"].requires = ""
	_rules.buildings["castle"].requires = "walls"
	assert_eq(_rules.check(), [] as Array[String])


func after_each() -> void:
	# Rules resources are shared between loads, so put back what a test changed.
	var rules: Ruleset = TestRules.load()
	rules.buildings["walls"].requires = ""
	rules.buildings["castle"].requires = "walls"


func _has_button(screen: CityScreen, prefix: String) -> bool:
	for node: Node in screen.find_children("*", "Button", true, false):
		if (node as Button).text.begins_with(prefix):
			return true
	return false


func _enemy_next_to_city() -> Unit:
	var enemy: Unit = Unit.create(_rules.units["warrior"], _b, _city.position + Vector2i(1, 0))
	_state.add_entity(enemy)
	return enemy


func _set_queue(items: Array[String]) -> String:
	return _simulation.submit(SetProductionCommand.create(_a, _city.id, items)).error


func _next_turn() -> void:
	var turn: int = _state.turn
	while _state.turn == turn:
		for player_id: int in _state.living_player_ids():
			TestTurns.end(_simulation, player_id)
