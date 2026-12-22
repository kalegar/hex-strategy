extends GutTest
## Cities fire on nearby enemy units (issue #30).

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
	_city = CityRules.found(_state, _rules, _a, _at(3, 4))


func test_a_city_fires_on_an_enemy_unit_in_range_without_return_fire() -> void:
	var enemy: Unit = _add("warrior", _b, _city.position + Vector2i(2, 0))
	var health: int = _city.health
	var result: CommandResult = _fire(enemy.position)
	assert_eq(result.error, "")
	assert_between(100 - enemy.health, 20, 40)
	assert_eq(_city.health, health, "no return fire")
	assert_eq(result.events[0].type, "combat")
	assert_eq(result.events[0].data["taken"], 0)


func test_a_city_fires_once_a_turn() -> void:
	var enemy: Unit = _add("warrior", _b, _city.position + Vector2i(1, 0))
	assert_eq(_fire(enemy.position).error, "")
	var after_first: int = enemy.health
	assert_eq(_fire(enemy.position).error, "The city has already fired")
	assert_eq(enemy.health, after_first)
	_next_turn()
	_city.health = _rules.combat.city_health
	assert_eq(_fire(enemy.position).error, "")


func test_only_units_of_players_at_war_can_be_fired_on() -> void:
	var enemy: Unit = _add("warrior", _b, _city.position + Vector2i(1, 0))
	_state.diplomacy.make_peace(_a, _b)
	assert_eq(_fire(enemy.position).error, "You are not at war with them")
	assert_eq(enemy.health, 100)


func test_range_comes_from_data() -> void:
	var far: Unit = _add("warrior", _b, _city.position + Vector2i(3, 0))
	# Sees the hex, so only the range is in the way.
	_add("warrior", _a, _city.position + Vector2i(2, 1))
	assert_eq(_fire(far.position).error, "Out of range")
	_rules.combat.city_range = 3
	assert_eq(_fire(far.position).error, "")


func test_only_what_the_owner_can_see_can_be_fired_on() -> void:
	_rules.combat.city_range = 4
	var hidden: Unit = _add("warrior", _b, _city.position + Vector2i(4, 0))
	assert_false(Visibility.visible_hexes(_state, _rules, _a).has(hidden.position))
	assert_eq(_fire(hidden.position).error, "Nothing to attack there")
	assert_eq(_city.has_fired, false, "guessing costs nothing")


func test_ranged_strength_comes_from_data() -> void:
	var enemy: Unit = _add("warrior", _b, _city.position + Vector2i(1, 0))
	var weak: Combat.Forecast = Combat.city_forecast(_state, _rules, _city, enemy.position)
	_rules.combat.city_ranged_strength = 60
	var strong: Combat.Forecast = Combat.city_forecast(_state, _rules, _city, enemy.position)
	assert_gt(strong.dealt_max, weak.dealt_max)
	assert_eq(strong.taken_max, 0)


func test_a_wounded_city_fires_weaker() -> void:
	var enemy: Unit = _add("warrior", _b, _city.position + Vector2i(1, 0))
	var healthy: Combat.Forecast = Combat.city_forecast(_state, _rules, _city, enemy.position)
	_city.health = 10
	var hurt: Combat.Forecast = Combat.city_forecast(_state, _rules, _city, enemy.position)
	assert_lt(hurt.dealt_max, healthy.dealt_max)


func test_a_city_can_destroy_a_unit() -> void:
	var enemy: Unit = _add("warrior", _b, _city.position + Vector2i(1, 0))
	enemy.health = 1
	var result: CommandResult = _fire(enemy.position)
	assert_eq(result.error, "")
	assert_null(_state.get_entity(enemy.id))
	assert_true(result.events[0].data["destroyed"])


func test_a_city_cannot_fire_on_civilians_cities_or_its_own_side() -> void:
	var worker: Unit = _add("worker", _b, _city.position + Vector2i(1, 0))
	assert_eq(_fire(worker.position).error, "Ranged units cannot attack civilians")
	var own: Unit = _add("warrior", _a, _city.position + Vector2i(0, 1))
	assert_eq(_fire(own.position).error, "Nothing to attack there")
	var other: City = CityRules.found(_state, _rules, _b, _at(7, 4))
	_rules.combat.city_range = 4
	_add("warrior", _a, _at(6, 4))
	assert_eq(_fire(other.position).error, "Nothing to attack there")


func test_only_the_owner_can_order_a_city_to_fire() -> void:
	var enemy: Unit = _add("warrior", _b, _city.position + Vector2i(1, 0))
	var result: CommandResult = _simulation.submit(
		CityAttackCommand.create(_b, _city.id, enemy.position)
	)
	assert_ne(result.error, "")
	assert_eq(enemy.health, 100)


func test_the_target_owner_hears_of_it_and_bystanders_learn_no_more_than_they_see() -> void:
	var c: int = _state.add_player("C").id
	var enemy: Unit = _add("warrior", _b, _city.position + Vector2i(2, 0))
	# Sees the target but not the city, and has not met the city's owner.
	var watcher: Unit = _add("warrior", c, enemy.position + Vector2i(2, 0))
	assert_false(Visibility.visible_hexes(_state, _rules, c).has(_city.position))
	assert_false(_state.diplomacy.has_met(c, _a))
	var events: Array[GameEvent] = _fire(enemy.position).events
	var by_player: Dictionary[int, GameEvent] = {}
	for event: GameEvent in events:
		# Seeing each other can also make players meet, which is news of its own.
		if event.type == "combat":
			by_player[event.audience] = event
	assert_eq(by_player[_a].data["attacker"], _a)
	assert_eq(by_player[_b].data["attacker"], _a)
	assert_true(by_player.has(c), "seen from afar")
	assert_eq(by_player[c].data["attacker"], 0, "not met")
	assert_false(by_player[c].data.has("from"), "the city is out of sight")
	assert_true(by_player[_b].data.has("from"))
	assert_eq(watcher.health, 100)


func test_a_player_who_cannot_see_the_target_hears_nothing() -> void:
	var c: int = _state.add_player("C").id
	_add("warrior", c, _at(12, 8))
	var enemy: Unit = _add("warrior", _b, _city.position + Vector2i(1, 0))
	for event: GameEvent in _fire(enemy.position).events:
		assert_ne(event.audience, c)


func test_firing_takes_back_an_offer_of_peace() -> void:
	var enemy: Unit = _add("warrior", _b, _city.position + Vector2i(1, 0))
	_state.diplomacy.set_offer(Deal.new(_b, _a))
	_fire(enemy.position)
	assert_false(_state.diplomacy.has_offered(_b, _a))


func test_having_fired_is_saved() -> void:
	_city.has_fired = true
	var copy: City = SimEntity.from_dict(_city.to_dict(), GameTypes.entities()) as City
	assert_true(copy.has_fired)
	var broken: Dictionary = _city.to_dict()
	broken["data"]["has_fired"] = "yes"
	assert_null(SimEntity.from_dict(broken, GameTypes.entities()))


func test_other_players_do_not_learn_whether_a_city_has_fired() -> void:
	_city.has_fired = true
	assert_false(_city.public_copy().has_fired)


func test_the_controller_offers_targets_and_a_preview_and_fires() -> void:
	var enemy: Unit = _add("warrior", _b, _city.position + Vector2i(2, 0))
	var map_view: MapView = add_child_autofree(MapView.new())
	map_view.show_map(_state.map)
	var session: LocalSession = LocalSession.new(_simulation, GameTypes.entities())
	var controller: SelectionController = SelectionController.new(session, _rules, map_view)
	var previews: Array[String] = []
	controller.forecast_changed.connect(func(text: String) -> void: previews.append(text))
	controller.show_state(session.get_view(_a), _a)

	controller.open_city(_city.id)
	assert_eq(map_view.target_hexes(), [enemy.position] as Array[Vector2i])
	map_view.set_hovered(enemy.position)
	assert_string_contains(previews[-1], "Right-click to attack: deal")
	assert_string_contains(previews[-1], "no return fire")

	controller.order(enemy.position)
	assert_lt(enemy.health, 100)
	assert_true(_city.has_fired)
	controller.show_state(session.get_view(_a), _a)
	controller.open_city(_city.id)
	assert_eq(map_view.target_hexes().size(), 0, "nothing more to fire on this turn")


func _fire(hex: Vector2i) -> CommandResult:
	return _simulation.submit(CityAttackCommand.create(_a, _city.id, hex))


func _add(type_id: String, owner: int, hex: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, hex)
	_state.add_entity(unit)
	return unit


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))


func _next_turn() -> void:
	var turn: int = _state.turn
	while _state.turn == turn:
		for player_id: int in _state.living_player_ids():
			TestTurns.end(_simulation, player_id)
