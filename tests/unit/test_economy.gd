extends GutTest
## What gold is spent on: military upkeep and buying buildings (issue #49).

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int


func before_each() -> void:
	_reset_economy()
	_rules = TestRules.load()
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G G G G G")
	var map_text: String = JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	})
	_state = GameState.new(3)
	_state.map = MapLoader.parse(map_text, _rules.terrain).map
	_a = _state.add_player("A").id
	_b = _state.add_player("B").id
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


# Upkeep

func test_the_numbers_come_from_data() -> void:
	assert_eq(_rules.economy.free_military_units, 10)
	assert_eq(_rules.economy.military_upkeep, 1)
	assert_eq(_rules.economy.building_price_multiple, 4)
	assert_eq(_rules.economy.unpaid_damage_penalty, 5)
	assert_eq(_rules.economy.unpaid_damage_penalty_max, 40)
	assert_eq(_rules.economy.unpaid_production_grace, 3)
	assert_eq(_rules.economy.unpaid_production_penalty, 10)
	assert_eq(_rules.economy.unpaid_production_penalty_max, 50)
	assert_eq(_rules.problems, [] as Array[String])


func test_military_units_up_to_the_limit_are_free() -> void:
	_rules.economy.free_military_units = 3
	_add_units("warrior", _a, 3)
	assert_eq(Economy.upkeep(_state, _rules, _a), 0)
	_add_units("warrior", _a, 2)
	assert_eq(Economy.upkeep(_state, _rules, _a), 2)


func test_the_cost_of_each_extra_unit_comes_from_data() -> void:
	_rules.economy.free_military_units = 1
	_rules.economy.military_upkeep = 3
	_add_units("warrior", _a, 3)
	assert_eq(Economy.upkeep(_state, _rules, _a), 6)


func test_civilians_cost_nothing_and_do_not_use_up_the_free_units() -> void:
	_rules.economy.free_military_units = 1
	_add_units("worker", _a, 4)
	_add_units("settler", _a, 2)
	assert_eq(Economy.upkeep(_state, _rules, _a), 0)
	_add_units("warrior", _a, 2)
	assert_eq(Economy.upkeep(_state, _rules, _a), 1)


func test_other_players_units_are_not_counted() -> void:
	_rules.economy.free_military_units = 0
	_add_units("warrior", _b, 4)
	assert_eq(Economy.upkeep(_state, _rules, _a), 0)


func test_upkeep_is_paid_each_turn() -> void:
	_rules.economy.free_military_units = 1
	_add_units("warrior", _a, 4)
	_state.players[_a].gold = 10
	_next_turn()
	assert_eq(_state.players[_a].gold, 7)
	assert_eq(_units_of(_a).size(), 4)


func test_income_is_added_and_upkeep_taken() -> void:
	_rules.economy.free_military_units = 0
	var city: City = CityRules.found(_state, _rules, _a, Hex.from_offset(Vector2i(3, 4)))
	var income: int = CityRules.yields(_state, _rules, city).gold
	_add_units("warrior", _a, 2)
	_state.players[_a].gold = 10
	assert_eq(Economy.income(_state, _rules, _a), income)
	_next_turn()
	assert_eq(_state.players[_a].gold, 10 + income - 2)


func test_unpaid_upkeep_empties_the_treasury_and_counts_the_turn_without_disbanding() -> void:
	_rules.economy.free_military_units = 0
	var units: Array[Unit] = _add_units("warrior", _a, 3)
	_state.players[_a].gold = 1
	var events: Array[GameEvent] = _end_turns()
	assert_eq(_state.players[_a].gold, 0)
	assert_eq(_state.players[_a].unpaid_turns, 1)
	for unit: Unit in units:
		assert_not_null(_state.get_entity(unit.id), "nobody is disbanded")
	var told: Array[GameEvent] = events.filter(
		func(event: GameEvent) -> bool: return event.type == "upkeep_unpaid"
	)
	assert_eq(told.size(), 1)
	assert_eq(told[0].audience, _a)
	assert_eq(told[0].data["turns"], 1)


func test_each_turn_that_upkeep_goes_unpaid_counts() -> void:
	_rules.economy.free_military_units = 0
	_add_units("warrior", _a, 2)
	_state.players[_a].gold = 0
	for turn: int in 3:
		_next_turn()
	assert_eq(_state.players[_a].unpaid_turns, 3)
	assert_eq(_units_of(_a).size(), 2)


func test_paying_again_ends_the_penalties() -> void:
	_rules.economy.free_military_units = 0
	_add_units("warrior", _a, 2)
	_state.players[_a].unpaid_turns = 4
	_state.players[_a].gold = 5
	_next_turn()
	assert_eq(_state.players[_a].unpaid_turns, 0)
	assert_eq(_state.players[_a].gold, 3)


func test_a_player_with_nothing_to_pay_has_no_unpaid_turns() -> void:
	_state.players[_a].gold = 0
	_next_turn()
	assert_eq(_state.players[_a].unpaid_turns, 0)


func test_the_damage_penalty_grows_each_turn_up_to_a_limit() -> void:
	_rules.economy.unpaid_damage_penalty = 5
	_rules.economy.unpaid_damage_penalty_max = 12
	_state.players[_a].unpaid_turns = 0
	assert_eq(Economy.damage_penalty(_state, _rules, _a), 0)
	_state.players[_a].unpaid_turns = 1
	assert_eq(Economy.damage_penalty(_state, _rules, _a), 5)
	_state.players[_a].unpaid_turns = 2
	assert_eq(Economy.damage_penalty(_state, _rules, _a), 10)
	_state.players[_a].unpaid_turns = 9
	assert_eq(Economy.damage_penalty(_state, _rules, _a), 12)


func test_the_production_penalty_starts_after_a_grace_period_and_grows() -> void:
	_rules.economy.unpaid_production_grace = 3
	_rules.economy.unpaid_production_penalty = 10
	_rules.economy.unpaid_production_penalty_max = 25
	var expected: Dictionary[int, int] = {0: 0, 1: 0, 3: 0, 4: 10, 5: 20, 6: 25, 20: 25}
	for turns: int in expected:
		_state.players[_a].unpaid_turns = turns
		assert_eq(Economy.production_penalty(_state, _rules, _a), expected[turns], str(turns))


func test_unpaid_units_deal_less_damage_and_only_their_owner_is_affected() -> void:
	_state.diplomacy.declare_war(_a, _b)
	var attacker: Unit = _add_units("warrior", _a, 1)[0]
	var defender: Unit = _add_units("warrior", _b, 1)[0]
	defender.position = attacker.position + Vector2i(1, 0)
	var normal: Combat.Forecast = Combat.forecast(_state, _rules, attacker, defender.position)
	_rules.economy.unpaid_damage_penalty = 10
	_state.players[_a].unpaid_turns = 2
	var weakened: Combat.Forecast = Combat.forecast(_state, _rules, attacker, defender.position)
	assert_eq(weakened.dealt_max, roundi(normal.dealt_max * 0.8))
	assert_eq(weakened.dealt_min, roundi(normal.dealt_min * 0.8))
	assert_eq(weakened.taken_max, normal.taken_max, "the other side is paid")
	# The defender's return fire is weakened when its owner is the one in debt.
	_state.players[_a].unpaid_turns = 0
	_state.players[_b].unpaid_turns = 1
	var hit_back: Combat.Forecast = Combat.forecast(_state, _rules, attacker, defender.position)
	assert_eq(hit_back.taken_max, roundi(normal.taken_max * 0.9))
	assert_eq(hit_back.dealt_max, normal.dealt_max)


func test_the_penalty_applies_to_a_real_attack() -> void:
	_state.diplomacy.declare_war(_a, _b)
	_rules.economy.unpaid_damage_penalty = 50
	_rules.economy.unpaid_damage_penalty_max = 50
	_state.players[_a].unpaid_turns = 1
	var attacker: Unit = _add_units("warrior", _a, 1)[0]
	var defender: Unit = _add_units("warrior", _b, 1)[0]
	defender.position = attacker.position + Vector2i(1, 0)
	var forecast: Combat.Forecast = Combat.forecast(_state, _rules, attacker, defender.position)
	var result: CommandResult = _simulation.submit(
		AttackCommand.create(_a, attacker.id, defender.position)
	)
	assert_eq(result.error, "")
	assert_between(result.events[0].data["dealt"], forecast.dealt_min, forecast.dealt_max)


func test_cities_are_not_weakened_by_unpaid_upkeep() -> void:
	_state.diplomacy.declare_war(_a, _b)
	var city: City = _city()
	var enemy: Unit = _add_units("warrior", _b, 1)[0]
	enemy.position = city.position + Vector2i(1, 0)
	var normal: Combat.Forecast = Combat.city_forecast(_state, _rules, city, enemy.position)
	_rules.economy.unpaid_damage_penalty = 10
	_state.players[_a].unpaid_turns = 3
	var now: Combat.Forecast = Combat.city_forecast(_state, _rules, city, enemy.position)
	assert_eq(now.dealt_max, normal.dealt_max)


func test_cities_lose_production_once_the_penalty_starts() -> void:
	var city: City = _city()
	_rules.economy.unpaid_production_grace = 2
	_rules.economy.unpaid_production_penalty = 20
	_rules.economy.unpaid_production_penalty_max = 60
	var normal: int = CityRules.yields(_state, _rules, city).production
	_state.players[_a].unpaid_turns = 2
	assert_eq(CityRules.yields(_state, _rules, city).production, normal, "still in grace")
	_state.players[_a].unpaid_turns = 3
	assert_eq(CityRules.yields(_state, _rules, city).production, roundi(normal * 0.8))
	_state.players[_a].unpaid_turns = 30
	assert_eq(CityRules.yields(_state, _rules, city).production, roundi(normal * 0.4))
	assert_gt(CityRules.yields(_state, _rules, city).production, 0)


func test_the_production_penalty_reaches_what_a_city_builds() -> void:
	var city: City = _city()
	city.queue.assign(["warrior"])
	_rules.economy.unpaid_production_grace = 0
	_rules.economy.unpaid_production_penalty = 50
	_rules.economy.unpaid_production_penalty_max = 50
	var normal: int = CityRules.yields(_state, _rules, city).production
	_state.players[_a].unpaid_turns = 1
	var penalised: int = CityRules.yields(_state, _rules, city).production
	assert_lt(penalised, normal)
	assert_gt(CityRules.turns_to_finish(_state, _rules, city), 0)
	_state.players[_a].gold = 100
	var stored: int = city.production_stored
	CityRules.process_turn(_state, _rules, city)
	assert_eq(city.production_stored - stored, penalised)


func test_the_bar_warns_of_the_penalties() -> void:
	_rules.economy.unpaid_damage_penalty = 5
	_rules.economy.unpaid_production_grace = 1
	_rules.economy.unpaid_production_penalty = 10
	_state.players[_a].unpaid_turns = 3
	var bar: TurnBar = add_child_autofree(TurnBar.new())
	bar.show_state(_state, _rules, _a)
	var text: String = (bar.get_child(1) as Label).text
	assert_string_contains(text, "Upkeep unpaid for 3 turns")
	assert_string_contains(text, "-15% damage")
	assert_string_contains(text, "-20% production")
	_state.players[_a].unpaid_turns = 0
	bar.show_state(_state, _rules, _a)
	assert_false((bar.get_child(1) as Label).text.contains("unpaid"))


func test_unpaid_turns_are_saved_and_stay_private() -> void:
	_state.players[_a].unpaid_turns = 4
	var restored: PlayerState = PlayerState.from_dict(_state.players[_a].to_dict())
	assert_eq(restored.unpaid_turns, 4)
	var broken: Dictionary = _state.players[_a].to_dict()
	broken["unpaid_turns"] = "four"
	assert_null(PlayerState.from_dict(broken))
	_add_units("warrior", _a, 1)
	_add_units("warrior", _b, 1)
	var session: LocalSession = LocalSession.new(_simulation, GameTypes.entities())
	assert_eq(session.get_view(_a).players[_a].unpaid_turns, 4)
	for player: PlayerState in session.get_view(_b).players.values():
		assert_eq(player.unpaid_turns, 0, "another player's debt is not shown")


func test_gold_never_goes_below_nothing() -> void:
	_rules.economy.free_military_units = 0
	_add_units("warrior", _a, 2)
	_state.players[_a].gold = 0
	_next_turn()
	assert_eq(_state.players[_a].gold, 0)


func test_a_player_who_can_pay_loses_nothing() -> void:
	_rules.economy.free_military_units = 0
	_add_units("warrior", _a, 3)
	_state.players[_a].gold = 3
	_next_turn()
	assert_eq(_state.players[_a].gold, 0)
	assert_eq(_units_of(_a).size(), 3)


func test_the_bar_shows_income_upkeep_and_net() -> void:
	_rules.economy.free_military_units = 0
	var city: City = CityRules.found(_state, _rules, _a, Hex.from_offset(Vector2i(3, 4)))
	_add_units("warrior", _a, 2)
	_state.players[_a].gold = 25
	var income: int = CityRules.yields(_state, _rules, city).gold
	var bar: TurnBar = add_child_autofree(TurnBar.new())
	bar.show_state(_state, _rules, _a)
	var text: String = (bar.get_child(1) as Label).text
	assert_string_contains(text, "Gold 25")
	assert_string_contains(text, "Income %d" % income)
	assert_string_contains(text, "upkeep 2")
	assert_string_contains(text, "%+d a turn" % (income - 2))


# Buying

func test_a_building_is_bought_at_once_for_a_multiple_of_its_cost() -> void:
	var city: City = _city()
	_state.players[_a].gold = 500
	var price: int = _rules.buildings["granary"].cost * _rules.economy.building_price_multiple
	assert_eq(Economy.price(_rules, "granary"), price)
	var result: CommandResult = _buy(_a, city, "granary")
	assert_eq(result.error, "")
	assert_eq(_state.players[_a].gold, 500 - price)
	assert_has(city.buildings, "granary")


func test_the_price_multiple_comes_from_data() -> void:
	var city: City = _city()
	_rules.economy.building_price_multiple = 2
	_state.players[_a].gold = 500
	_buy(_a, city, "granary")
	assert_eq(_state.players[_a].gold, 500 - _rules.buildings["granary"].cost * 2)


func test_a_bought_building_leaves_the_queue() -> void:
	var city: City = _city()
	city.queue.assign(["warrior", "granary", "scout"])
	_state.players[_a].gold = 500
	_buy(_a, city, "granary")
	assert_eq(city.queue, ["warrior", "scout"] as Array[String])


func test_production_already_saved_stays_for_the_next_item() -> void:
	var city: City = _city()
	city.queue.assign(["granary", "warrior"])
	city.production_stored = 12
	_state.players[_a].gold = 500
	_buy(_a, city, "granary")
	assert_eq(city.production_stored, 12)
	assert_eq(city.queue, ["warrior"] as Array[String])


func test_units_cannot_be_bought() -> void:
	var city: City = _city()
	_state.players[_a].gold = 5000
	assert_ne(_buy(_a, city, "warrior").error, "")
	assert_eq(_state.players[_a].gold, 5000)


func test_a_building_the_city_has_cannot_be_bought_again() -> void:
	var city: City = _city()
	city.buildings.append("granary")
	_state.players[_a].gold = 5000
	assert_eq(_buy(_a, city, "granary").error, "The city already has a Granary")
	assert_eq(_state.players[_a].gold, 5000)


func test_a_building_that_is_too_dear_cannot_be_bought() -> void:
	var city: City = _city()
	var price: int = Economy.price(_rules, "granary")
	_state.players[_a].gold = price - 1
	assert_eq(_buy(_a, city, "granary").error, "Not enough gold")
	assert_eq(_state.players[_a].gold, price - 1)
	assert_does_not_have(city.buildings, "granary")
	_state.players[_a].gold = price
	assert_eq(_buy(_a, city, "granary").error, "")
	assert_eq(_state.players[_a].gold, 0)


func test_only_the_owner_can_buy_and_only_real_things() -> void:
	var city: City = _city()
	_state.players[_a].gold = 5000
	_state.players[_b].gold = 5000
	assert_ne(_buy(_b, city, "granary").error, "")
	assert_ne(_buy(_a, city, "dragon").error, "")
	assert_ne(_simulation.submit(BuyBuildingCommand.create(_a, 9999, "granary")).error, "")
	assert_eq(_state.players[_a].gold, 5000)


func test_the_city_screen_shows_each_price_and_offers_to_buy() -> void:
	var city: City = _city()
	_state.players[_a].gold = 500
	var screen: CityScreen = add_child_autofree(CityScreen.new())
	watch_signals(screen)
	screen.show_city(_state, city, _rules)
	await wait_process_frames(1)
	var buttons: Array[Button] = []
	for node: Node in screen.find_children("*", "Button", true, false):
		var button: Button = node as Button
		if button.text.begins_with("Buy"):
			buttons.append(button)
	var buildable: int = _rules.buildings.keys().filter(
		func(id: String) -> bool: return CityRules.requirement_problem(_rules, city, id).is_empty()
	).size()
	assert_lt(buildable, _rules.buildings.size(), "the castle waits for walls")
	assert_eq(buttons.size(), buildable, "one for each building that can be built, none for units")
	var granary: Button = null
	for button: Button in buttons:
		var choice: Button = button.get_parent().get_child(0) as Button
		if choice != button and choice.text.begins_with("Granary"):
			granary = button
	assert_not_null(granary)
	granary.pressed.emit()
	assert_signal_emitted_with_parameters(screen, "buy_requested", [city.id, "granary"])


func test_the_city_screen_disables_what_cannot_be_afforded_or_is_owned() -> void:
	var city: City = _city()
	city.buildings.append("granary")
	_state.players[_a].gold = 0
	var screen: CityScreen = add_child_autofree(CityScreen.new())
	screen.show_city(_state, city, _rules)
	await wait_process_frames(1)
	for node: Node in screen.find_children("*", "Button", true, false):
		var button: Button = node as Button
		if button.text.begins_with("Buy"):
			assert_true(button.disabled, button.text)


func test_the_controller_buys() -> void:
	var city: City = _city()
	_state.players[_a].gold = 500
	var map_view: MapView = add_child_autofree(MapView.new())
	map_view.show_map(_state.map)
	var session: LocalSession = LocalSession.new(_simulation, GameTypes.entities())
	var controller: SelectionController = SelectionController.new(session, _rules, map_view)
	controller.show_state(session.get_view(_a), _a)
	controller.buy(city.id, "granary")
	assert_has(city.buildings, "granary")


func _buy(player: int, city: City, item: String) -> CommandResult:
	return _simulation.submit(BuyBuildingCommand.create(player, city.id, item))


func _city() -> City:
	return CityRules.found(_state, _rules, _a, Hex.from_offset(Vector2i(3, 4)))


func _add_units(type_id: String, owner: int, count: int) -> Array[Unit]:
	var made: Array[Unit] = []
	for i: int in count:
		# Different hexes, as a hex holds one of each class.
		var unit: Unit = Unit.create(
			_rules.units[type_id], owner, Hex.from_offset(Vector2i(8 + i, 2 + owner))
		)
		_state.add_entity(unit)
		made.append(unit)
	return made


func _end_turns() -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var turn: int = _state.turn
	while _state.turn == turn:
		for player_id: int in _state.living_player_ids():
			events.append_array(TestTurns.end(_simulation, player_id).events)
	return events


func _next_turn() -> void:
	_end_turns()


func _units_of(player: int) -> Array[Unit]:
	var found: Array[Unit] = []
	for entity: SimEntity in _state.entities.values():
		var unit: Unit = entity as Unit
		if unit != null and unit.owner_id == player:
			found.append(unit)
	return found


func after_each() -> void:
	_reset_economy()


## Rules resources are shared between loads, so a test that changes a number puts
## it back for the ones after it.
func _reset_economy() -> void:
	var economy: EconomySettings = TestRules.load().economy
	economy.free_military_units = 10
	economy.military_upkeep = 1
	economy.building_price_multiple = 4
	economy.unpaid_damage_penalty = 5
	economy.unpaid_damage_penalty_max = 40
	economy.unpaid_production_grace = 3
	economy.unpaid_production_penalty = 10
	economy.unpaid_production_penalty_max = 50
