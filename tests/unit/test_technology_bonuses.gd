extends GutTest
## Technologies that give bonuses, and the trade route limit (issue #82).

const MODS: String = "user://test_bonus_mods/"

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int
var _home: City
var _targets: Array[City] = []


func before_each() -> void:
	_rules = TestRules.load()
	_rules.trade.base_route_limit = 0
	_rules.embark.enabled = true
	_add_technology("roads", [], {"trade_routes": 1})
	_add_technology("currency", [], {"trade_routes": 1})
	_add_technology("navigation", [], {"embarked_movement": 1, "trade_routes": 1})
	_rules.units["trade_caravan"] = _caravan_type()
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G W W W W W W")
	_state = GameState.new(1)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland", "W": "water"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_a = _state.add_player("Ada").id
	_b = _state.add_player("Bo").id
	_home = CityRules.found(_state, _rules, _a, _at(2, 4))
	_targets = [
		CityRules.found(_state, _rules, _b, _at(7, 2)),
		CityRules.found(_state, _rules, _b, _at(7, 6)),
	]
	_state.diplomacy.meet(_a, _b)
	_explore(_a)


func after_all() -> void:
	DirAccess.remove_absolute(MODS + "lore/technologies/guilds.json")
	DirAccess.remove_absolute(MODS + "lore/technologies")
	DirAccess.remove_absolute(MODS + "lore")
	DirAccess.remove_absolute(MODS)


# The data


func test_the_games_technologies_give_the_agreed_bonuses() -> void:
	var rules: Ruleset = Ruleset.load_default()
	assert_eq(rules.problems, [] as Array[String])
	assert_eq(rules.trade.base_route_limit, 0)
	var expected: Dictionary = {
		"roads": {"trade_routes": 1},
		"sailing": {"trade_routes": 1},
		"currency": {"trade_routes": 1},
		"guilds": {"trade_routes": 1},
		"navigation": {"trade_routes": 1, "embarked_movement": 1},
	}
	for id: String in rules.technologies:
		assert_eq(rules.technologies[id].bonuses, expected.get(id, {}), id)
	assert_eq(rules.technologies["guilds"].cost, 120)
	assert_eq(rules.technologies["guilds"].requires, ["currency"] as Array[String])
	assert_eq(rules.technologies["navigation"].cost, 60)
	assert_eq(rules.technologies["navigation"].requires, ["sailing"] as Array[String])


func test_a_mod_can_give_a_bonus() -> void:
	DirAccess.make_dir_recursive_absolute(MODS + "lore/technologies")
	var file: FileAccess = FileAccess.open(MODS + "lore/technologies/guilds.json", FileAccess.WRITE)
	file.store_string('{"id": "guilds", "name": "Guilds", "cost": 90, "bonuses": {"trade_routes": 2}}')
	file.close()
	var rules: Ruleset = Ruleset.load_from(TestRules.DIR, MODS)
	assert_eq(rules.problems, [] as Array[String])
	_rules.technologies["guilds"] = rules.technologies["guilds"]
	_learn("guilds")
	assert_eq(TradeRoutes.limit(_state, _rules, _a), 2)


func test_bad_bonuses_are_reported() -> void:
	for bonuses: Dictionary in [
		{"flying": 1}, {"trade_routes": 0}, {"trade_routes": 1.5}, {"trade_routes": "one"},
	]:
		_rules.technologies["roads"].bonuses = bonuses
		var found: Array = _rules.check().filter(
			func(problem: String) -> bool: return problem.begins_with("roads:")
		)
		assert_eq(found.size(), 1, str(bonuses))


func test_bonuses_of_researched_technologies_add_up() -> void:
	assert_eq(TradeRoutes.limit(_state, _rules, _a), 0, "starts at 0")
	_learn("roads")
	assert_eq(TradeRoutes.limit(_state, _rules, _a), 1)
	_learn("currency")
	_learn("navigation")
	assert_eq(TradeRoutes.limit(_state, _rules, _a), 3)
	assert_eq(TradeRoutes.limit(_state, _rules, _b), 0)


# The limit


func test_a_route_cannot_be_assigned_at_the_limit() -> void:
	var first: Unit = _caravan()
	var second: Unit = _caravan()
	_start()
	assert_ne(_assign(first, 0), "", "no technology yet")
	_learn("roads")
	assert_eq(_assign(first, 0), "")
	assert_eq(TradeRoutes.used(_state, _a), 1)
	assert_eq(TradeRoutes.targets(_state, _rules, second), [] as Array[City])
	assert_ne(_assign(second, 1), "")
	_learn("currency")
	assert_eq(_assign(second, 1), "")


func test_a_caravan_can_still_move_city_at_the_limit() -> void:
	var other: City = CityRules.found(_state, _rules, _a, _at(2, 8))
	var caravan: Unit = _caravan()
	_start()
	assert_eq(_submit(RelocateTradeUnitCommand.create(_a, caravan.id, other.id)), "")


func test_a_plundered_route_frees_its_slot() -> void:
	_learn("roads")
	var first: Unit = _caravan()
	var second: Unit = _caravan()
	_start()
	_assign(first, 0)
	_state.remove_entity(first.id)
	assert_eq(_assign(second, 1), "")


func test_the_ui_shows_routes_used_and_allowed() -> void:
	var caravan: Unit = _caravan()
	_caravan()
	assert_false(TurnBar.describe_gold(_state, _rules, _a).contains("Trade routes"))
	_learn("roads")
	_start()
	assert_string_contains(TurnBar.describe_gold(_state, _rules, _a), "Trade routes 0/1")
	var controller: SelectionController = _controller()
	controller.select_entity(caravan.id)
	assert_eq(controller.trade_choices()["status"], "Trade routes 0/1")
	controller.assign_route(_targets[0].id)
	assert_string_contains(TurnBar.describe_gold(_state, _rules, _a), "Trade routes 1/1")


func test_the_tree_says_what_a_technology_gives() -> void:
	var text: String = ResearchScreen.describe(_state, _rules, _a, "navigation")
	assert_string_contains(text, "Embarked movement +1")
	assert_string_contains(text, "Trade routes +1")


func test_no_line_of_the_games_tree_is_cut_off() -> void:
	var rules: Ruleset = Ruleset.load_default()
	for id: String in rules.technologies:
		for line: String in ResearchScreen.describe(_state, rules, _a, id).split("\n"):
			var width: float = ThemeDB.fallback_font.get_string_size(
				line, HORIZONTAL_ALIGNMENT_LEFT, -1, ResearchScreen.FONT_SIZE
			).x
			# Inside the margins on both sides.
			assert_lte(width, ResearchScreen.NODE_SIZE.x - 16.0, line)


# Embarked movement


func test_embarked_units_move_further() -> void:
	var afloat: Unit = _add("warrior", _a, _at(13, 4))
	var ashore: Unit = _add("warrior", _a, _at(3, 4))
	assert_eq(Embarking.movement(_state, _rules, afloat), 2)
	_learn("navigation")
	assert_eq(Embarking.movement(_state, _rules, afloat), 3)
	assert_eq(Embarking.movement(_state, _rules, ashore), 2)
	_start()
	assert_eq(Movement.route(_state, _rules, afloat, _at(16, 4)).turns(), 2, "from 2 moves")
	afloat.moves_left = 3
	assert_eq(Movement.route(_state, _rules, afloat, _at(16, 4)).turns(), 1)


func test_the_extra_movement_starts_on_the_turn_it_is_researched() -> void:
	_rules.technologies["navigation"].cost = 1
	var afloat: Unit = _add("warrior", _a, _at(13, 4))
	var ashore: Unit = _add("warrior", _a, _at(3, 4))
	_state.players[_a].research_queue.assign(["navigation"])
	# The other player needs a choice too, or their turn cannot end.
	_state.players[_b].research_queue.assign(["roads"])
	_start()
	_turn()
	assert_true(_state.players[_a].researched.has("navigation"))
	assert_eq(afloat.moves_left, 3.0)
	assert_eq(ashore.moves_left, 2.0)


func test_the_unit_panel_shows_the_longer_movement() -> void:
	var afloat: Unit = _add("warrior", _a, _at(13, 4))
	var panel: UnitPanel = add_child_autofree(UnitPanel.new())
	panel.show_unit(afloat, _rules, null, {}, _state.map.get_tile(afloat.position), 3)
	assert_eq(panel.find_children("*", "Label", true, false).filter(
		func(label: Label) -> bool: return label.text.contains("Moves 2/3")
	).size(), 1)


func test_another_players_view_does_not_give_away_the_bonus() -> void:
	var afloat: Unit = _add("warrior", _a, _at(13, 4))
	_add("warrior", _b, _at(11, 4))
	_learn("navigation")
	afloat.moves_left = 3
	_start()
	var data: Dictionary = Visibility.view_data(_state, _rules, _b)
	var view: GameState = GameState.from_dict(data, GameTypes.entities())
	assert_eq((view.get_entity(afloat.id) as Unit).moves_left, 2.0)


func _controller() -> SelectionController:
	var map_view: MapView = add_child_autofree(MapView.new())
	var session: LocalSession = LocalSession.new(_simulation, GameTypes.entities())
	var controller: SelectionController = SelectionController.new(session, _rules, map_view)
	var game: GameState = session.get_view(_a)
	map_view.show_map(game.map)
	controller.show_state(game, _a)
	session.events_received.connect(
		func(player: int, _events: Array[GameEvent]) -> void:
			if player == _a:
				controller.show_state(session.get_view(_a), _a)
	)
	return controller


func _add_technology(id: String, requires: Array, bonuses: Dictionary) -> void:
	var technology: TechnologyType = TechnologyType.new()
	technology.id = id
	technology.name = id.capitalize()
	technology.cost = 30
	technology.requires.assign(requires)
	technology.bonuses = bonuses
	_rules.technologies[id] = technology


func _caravan_type() -> UnitType:
	var type: UnitType = UnitType.new()
	type.id = "trade_caravan"
	type.name = "Trade Caravan"
	type.symbol = "C"
	type.unit_class = UnitType.UnitClass.TRADE
	type.movement = 2
	type.health = 100
	type.cost = 20
	type.can_embark = false
	return type


func _learn(id: String) -> void:
	_state.players[_a].researched.append(id)


func _caravan() -> Unit:
	return _add("trade_caravan", _a, _home.position)


func _add(type_id: String, owner: int, hex: Vector2i) -> Unit:
	return _state.add_entity(Unit.create(_rules.units[type_id], owner, hex)) as Unit


func _assign(caravan: Unit, target: int) -> String:
	return _submit(AssignRouteCommand.create(_a, caravan.id, _targets[target].id))


func _submit(command: Command) -> String:
	return _simulation.submit(command).error


func _turn() -> void:
	for player: int in _state.living_player_ids():
		TestTurns.end(_simulation, player)


func _start() -> void:
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


func _explore(player: int) -> void:
	var all: Dictionary[Vector2i, bool] = {}
	for hex: Vector2i in _state.map.tiles:
		all[hex] = true
	if not _state.explored.has(player):
		var empty: Dictionary[Vector2i, bool] = {}
		_state.explored[player] = empty
	_state.explored[player].merge(all)
	_state.memory_of(player).record(_state, all)


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
