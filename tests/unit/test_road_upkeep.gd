extends GutTest
## Road maintenance and removing roads (issue #220).

const MAIN_SCENE: PackedScene = preload("res://src/ui/main.tscn")
const SETTINGS_PATH: String = "user://test_road_upkeep.cfg"

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int
var _mine: City
var _theirs: City


func before_each() -> void:
	_rules = TestRules.load()
	_rules.terrain.improvements["road"].upkeep = 1
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G ".repeat(20).strip_edges())
	_state = GameState.new(1)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_a = _state.add_player("Ada").id
	_b = _state.add_player("Bo").id
	_mine = CityRules.found(_state, _rules, _a, _at(3, 4))
	_theirs = CityRules.found(_state, _rules, _b, _at(15, 4))
	_state.diplomacy.meet(_a, _b)
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


func after_all() -> void:
	DirAccess.remove_absolute(SETTINGS_PATH)


func test_the_shipped_road_costs_a_gold_and_takes_a_turn_to_remove() -> void:
	var road: ImprovementType = Ruleset.load_from("res://data/").terrain.improvements["road"]
	assert_eq([road.upkeep, road.removal_turns], [1, 1])


func test_each_road_costs_its_upkeep_but_not_under_a_city() -> void:
	assert_eq(Economy.road_upkeep(_state, _rules, _a), 0)
	_road(_at(4, 4), _a)
	_road(_at(8, 4), _a)
	assert_eq(Economy.road_upkeep(_state, _rules, _a), 2)
	_rules.terrain.improvements["road"].upkeep = 3
	assert_eq(Economy.road_upkeep(_state, _rules, _a), 6)


func test_the_land_owner_pays_and_on_unowned_land_the_builder() -> void:
	_road(_at(4, 4), _b)
	assert_eq(_costs(), [1, 0], "their road on my land")
	_road(_at(8, 4), _b)
	assert_eq(_costs(), [1, 1], "their road on nobody's")
	_state.claim(_at(8, 4), _a, _mine.id)
	assert_eq(_costs(), [2, 0], "claimed since")


func test_road_upkeep_is_paid_and_counts_when_it_cannot_be() -> void:
	_road(_at(4, 4), _a)
	_state.players[_a].gold = 5
	Economy.pay_upkeep(_state, _rules, _a)
	assert_eq(_state.players[_a].gold, 4)
	_state.players[_a].gold = 0
	Economy.pay_upkeep(_state, _rules, _a)
	assert_eq(_state.players[_a].unpaid_turns, 1)


func test_a_worker_records_who_built_the_road() -> void:
	_rules.terrain.improvements["road"].turns = 1
	_rules.terrain.improvements["road"].requires_technology = ""
	var worker: Unit = _add("worker", _a, _at(8, 4))
	assert_eq(_simulation.submit(BuildCommand.create(_a, worker.id, "road")).error, "")
	BuildCommand.advance(_state, _rules)
	assert_eq(_tile(_at(8, 4)).road_builder, _a)


func test_the_builder_is_saved() -> void:
	_road(_at(8, 4), _b)
	var loaded: GameState = GameState.from_dict(_state.to_dict(), GameTypes.entities())
	assert_eq(loaded.map.get_tile(_at(8, 4)).road_builder, _b)
	assert_eq(_tile(_at(8, 4)).copy().road_builder, _b)
	_tile(_at(8, 4)).resource_id = "iron"
	_tile(_at(8, 4)).amount = 2
	var again: Tile = Tile.from_data(_tile(_at(8, 4)).to_data())
	assert_eq([again.road_builder, again.resource_id, again.amount], [_b, "iron", 2])


func test_a_trade_unit_lays_road_once_and_is_its_builder() -> void:
	var far: City = CityRules.found(_state, _rules, _a, _at(9, 4))
	_see_all()
	var caravan: Unit = _send(far)
	var between: Vector2i = caravan.route.path[3]
	_travel(3)
	assert_eq([_tile(between).road_id, _tile(between).road_builder], ["road", _a])
	_tile(between).road_id = ""
	_travel(5)
	assert_eq(_tile(between).road_id, "", "not laid again")


func test_a_worker_removes_a_road_in_a_turn() -> void:
	_road(_at(4, 4), _b)
	var worker: Unit = _add("worker", _a, _at(4, 4))
	assert_eq(_simulation.submit(RemoveRoadCommand.create(_a, worker.id)).error, "")
	assert_eq(worker.order, Unit.Order.REMOVE_ROAD)
	BuildCommand.advance(_state, _rules)
	assert_eq([_tile(_at(4, 4)).road_id, _tile(_at(4, 4)).road_builder], ["", 0])
	assert_eq(worker.order, Unit.Order.NONE)


func test_removal_takes_the_turns_in_the_data() -> void:
	_rules.terrain.improvements["road"].removal_turns = 2
	_road(_at(4, 4), _a)
	var worker: Unit = _add("worker", _a, _at(4, 4))
	_simulation.submit(RemoveRoadCommand.create(_a, worker.id))
	BuildCommand.advance(_state, _rules)
	assert_eq(_tile(_at(4, 4)).road_id, "road")
	BuildCommand.advance(_state, _rules)
	assert_eq(_tile(_at(4, 4)).road_id, "")


func test_only_your_own_roads_can_be_removed() -> void:
	var worker: Unit = _add("worker", _a, _at(8, 4))
	assert_ne(_problem(worker), "", "no road")
	_road(_at(8, 4), _b)
	assert_ne(_problem(worker), "", "another's, on nobody's land")
	_road(_at(8, 4), _a)
	assert_eq(_problem(worker), "", "mine, on nobody's land")
	_state.claim(_at(8, 4), _b, _theirs.id)
	assert_ne(_problem(worker), "", "their land")
	worker.position = _mine.position
	assert_ne(_problem(worker), "", "under a city")
	worker = _add("warrior", _a, _at(4, 4))
	_road(_at(4, 4), _a)
	assert_ne(_problem(worker), "", "not a worker")


func test_the_unit_panel_offers_to_remove_a_road_in_both_views() -> void:
	for solid: bool in [false, true]:
		before_each()
		_road(_at(4, 4), _a)
		var worker: Unit = _add("worker", _a, _at(4, 4))
		_state.players[_b].ai = true
		_see_all()
		var main: Node = MAIN_SCENE.instantiate()
		main.set("settings_path", SETTINGS_PATH)
		add_child_autofree(main)
		main.set("_rules", _rules)
		var settings: UserSettings = main.get("_settings")
		settings.set_on(UserSettings.VIEW_3D, solid)
		main.call("_begin", LocalSession.new(_simulation, GameTypes.entities()))
		var selection: SelectionController = main.get("_selection")
		selection.select_entity(worker.id)
		var button: Button = null
		for node: Node in main.find_children("*", "Button", true, false):
			if (node as Button).text == "Remove road" and not node.is_queued_for_deletion():
				button = node
		assert_not_null(button, "3D" if solid else "2D")
		if button != null:
			button.pressed.emit()
			assert_eq(_state.get_entity(worker.id).get("order"), Unit.Order.REMOVE_ROAD)


func test_the_tile_panel_says_who_pays() -> void:
	_road(_at(8, 4), _b)
	assert_string_contains(TilePanel.upkeep_line(_state, _rules, _at(8, 4)), "1 gold a turn, paid by Bo")
	_state.claim(_at(8, 4), _a, _mine.id)
	assert_string_contains(TilePanel.upkeep_line(_state, _rules, _at(8, 4)), "paid by Ada")
	assert_eq(TilePanel.upkeep_line(_state, _rules, _mine.position), "")
	assert_eq(TilePanel.upkeep_line(_state, _rules, _at(9, 4)), "")


func test_an_ai_builds_roads_only_if_it_can_keep_them() -> void:
	CityRules.found(_state, _rules, _a, _at(9, 4))
	_rules.terrain.improvements["road"].requires_technology = ""
	_see_all()
	_rules.terrain.improvements["road"].upkeep = 0
	assert_true(_road_jobs() > 0)
	_rules.terrain.improvements["road"].upkeep = 100
	assert_eq(_road_jobs(), 0)


func test_an_ai_losing_gold_removes_roads_it_does_not_use() -> void:
	_rules.terrain.improvements["road"].upkeep = 100
	_road(_at(8, 1), _a)
	_add("worker", _a, _at(8, 1))
	_see_all()
	var commands: Array[Command] = AiWorkers.commands(_state, _rules, _a)
	assert_eq(commands.size(), 1)
	if commands.size() == 1:
		assert_true(commands[0] is RemoveRoadCommand)


func test_an_ai_keeps_the_road_between_its_cities() -> void:
	var far: City = CityRules.found(_state, _rules, _a, _at(9, 4))
	_rules.terrain.improvements["road"].upkeep = 100
	for column: int in range(4, 9):
		_road(_at(column, 4), _a)
	_see_all()
	assert_not_null(far)
	for job: AiWorkers.Job in AiWorkers.jobs(_state, _rules, _a):
		assert_ne(job.improvement, AiWorkers.REMOVE_ROAD)


## Or an AI near breaking even would switch projects for ever.
func test_an_ais_income_is_the_same_whatever_project_is_set() -> void:
	var project: ProjectType = load("res://data/projects/gold_production.tres").duplicate()
	project.gold_percent = 100
	_rules.projects[project.id] = project
	for hex: Vector2i in _state.tiles_of_city(_mine.id):
		_tile(hex).features.assign(["forest"])
	# Working other tiles than the ones it usually would.
	_mine.worked.clear()
	var without: int = AiCities._income(_state, _rules, _a)
	_mine.queue.assign([project.id])
	assert_eq(AiCities._income(_state, _rules, _a), without)


# Helpers


func _road(hex: Vector2i, builder: int) -> void:
	_tile(hex).road_id = "road"
	_tile(hex).road_builder = builder


func _tile(hex: Vector2i) -> Tile:
	return _state.map.get_tile(hex)


func _costs() -> Array:
	return [Economy.road_upkeep(_state, _rules, _a), Economy.road_upkeep(_state, _rules, _b)]


func _problem(unit: Unit) -> String:
	return RemoveRoadCommand.check(_state, _rules, unit)


func _road_jobs() -> int:
	return AiWorkers.jobs(_state, _rules, _a).filter(
		func(job: AiWorkers.Job) -> bool: return job.improvement == "road"
	).size()


## Sends a new caravan from my first city to another, with a domestic route.
func _send(to: City) -> Unit:
	_rules.units["caravan"] = _rules.units["worker"].duplicate(true)
	var type: UnitType = _rules.units["caravan"]
	type.id = "caravan"
	type.unit_class = UnitType.UnitClass.TRADE
	type.builds_improvements = false
	type.requires_technology = ""
	_rules.buildings["granary"].supplies = "food"
	_mine.buildings.append("granary")
	var caravan: Unit = _add("caravan", _a, _mine.position)
	assert_eq(_simulation.submit(AssignRouteCommand.create(_a, caravan.id, to.id)).error, "")
	return caravan


func _travel(turns: int) -> void:
	for turn: int in turns:
		TradeRoutes.advance(_state, _rules)


func _add(type_id: String, owner: int, hex: Vector2i) -> Unit:
	return _state.add_entity(Unit.create(_rules.units[type_id], owner, hex)) as Unit


func _see_all() -> void:
	var all: Dictionary[Vector2i, bool] = {}
	for hex: Vector2i in _state.map.tiles:
		all[hex] = true
	for player: int in [_a, _b]:
		_state.explored.get_or_add(player, {}).merge(all)
		_state.memory_of(player).record(_state, all)


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
