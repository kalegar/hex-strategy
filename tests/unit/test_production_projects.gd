extends GutTest
## A city can turn its production into gold or science (#127).

const MODS: String = "user://test_project_mods"
const GOLD: String = "gold_production"
const SCIENCE: String = "science_production"

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int
var _city: City


func before_each() -> void:
	_rules = TestRules.load()
	for id: String in ["writing", "currency", "roads", "mining"]:
		var technology: TechnologyType = TechnologyType.new()
		technology.id = id
		technology.name = id.capitalize()
		technology.cost = 50
		_rules.technologies[id] = technology
	_add_project(GOLD, "currency", 50, 0)
	_add_project(SCIENCE, "writing", 0, 50)
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G")
	_state = GameState.new(1)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_a = _state.add_player("A").id
	_b = _state.add_player("B").id
	_city = CityRules.found(_state, _rules, _a, Hex.from_offset(Vector2i(4, 4)))
	_state.players[_a].researched.assign(["writing", "roads", "currency"])
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


func after_all() -> void:
	DirAccess.remove_absolute(MODS + "/fair/projects/feast.json")
	DirAccess.remove_absolute(MODS + "/fair/projects")
	DirAccess.remove_absolute(MODS + "/fair")
	DirAccess.remove_absolute(MODS)


func test_the_games_two_projects() -> void:
	var rules: Ruleset = Ruleset.load_from("res://data/")
	assert_eq(rules.problems, [] as Array[String])
	var gold: ProjectType = rules.projects[GOLD]
	var science: ProjectType = rules.projects[SCIENCE]
	assert_eq(
		[gold.name, gold.requires_technology, gold.gold_percent, gold.science_percent],
		["Gold Production", "currency", 50, 0]
	)
	assert_eq(
		[science.name, science.requires_technology, science.gold_percent, science.science_percent],
		["Science Production", "writing", 0, 50]
	)


func test_a_mod_can_add_one() -> void:
	DirAccess.make_dir_recursive_absolute(MODS + "/fair/projects")
	var file: FileAccess = FileAccess.open(MODS + "/fair/projects/feast.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"id": "feast", "name": "Feast", "gold_percent": 100}))
	file.close()
	var rules: Ruleset = Ruleset.load_from(TestRules.DIR, MODS)
	assert_eq(rules.problems, [] as Array[String])
	_city.queue.assign(["feast"])
	assert_eq(
		CityRules.yields(_state, rules, _city).gold - _plain_gold(),
		CityRules.yields(_state, rules, _city).production
	)


func test_each_needs_its_technology() -> void:
	_state.players[_a].researched.clear()
	assert_string_contains(_queue_error([GOLD]), "Currency")
	assert_string_contains(_queue_error([SCIENCE]), "Writing")


func test_half_the_production_becomes_gold_rounded_down() -> void:
	var gold: int = _plain_gold()
	assert_eq(CityRules.yields(_state, _rules, _city).production, 3)
	assert_eq(_queue_error([GOLD]), "")
	assert_eq(CityRules.yields(_state, _rules, _city).gold, gold + 1)
	CityRules.process_turn(_state, _rules, _city)
	assert_eq(_state.players[_a].gold, gold + 1)


func test_any_production_gives_at_least_one() -> void:
	_rules.projects[GOLD].gold_percent = 10
	var gold: int = _plain_gold()
	_queue_error([GOLD])
	assert_eq(CityRules.yields(_state, _rules, _city).gold, gold + 1)


func test_half_the_production_becomes_science() -> void:
	var science: int = Research.income(_state, _rules, _a)
	_queue_error([SCIENCE])
	assert_eq(Research.income(_state, _rules, _a), science + 1)


func test_it_never_finishes_and_saves_nothing() -> void:
	_queue_error([GOLD])
	_city.overflow = 4
	for turn: int in 30:
		CityRules.process_turn(_state, _rules, _city)
	assert_eq(_city.queue, [GOLD] as Array[String])
	assert_false(_city.saved_production.has(GOLD))
	assert_eq(_city.overflow, 4, "kept for the next real item")


func test_what_is_left_over_waits_for_a_real_item() -> void:
	_queue_error(["warrior", GOLD])
	_city.production_stored = _rules.item_cost("warrior") - 1
	CityRules.process_turn(_state, _rules, _city)
	assert_eq(_city.queue, [GOLD] as Array[String])
	assert_eq(_city.overflow, 2)


func test_saved_work_is_kept_and_goes_stale() -> void:
	_queue_error(["warrior"])
	_city.production_stored = 10
	_queue_error([GOLD])
	for turn: int in _rules.city.stale_after_turns:
		CityRules.process_turn(_state, _rules, _city)
	assert_eq(_city.saved_production["warrior"], 10)
	CityRules.process_turn(_state, _rules, _city)
	assert_eq(_city.saved_production["warrior"], 10 - _rules.city.stale_loss)


func test_it_can_only_be_last() -> void:
	assert_eq(_queue_error(["warrior", GOLD]), "")
	assert_eq(_queue_error([GOLD, "warrior"]), "Gold Production can only be last")
	assert_eq(_queue_error([GOLD, SCIENCE]), "Gold Production can only be last")


func test_the_city_screen_adds_ahead_of_it() -> void:
	_queue_error([GOLD])
	assert_eq(_after_choosing("warrior"), ["warrior", GOLD] as Array[String])
	assert_eq(_after_choosing(SCIENCE), [SCIENCE] as Array[String], "one takes the other's place")


func test_it_counts_as_something_to_build() -> void:
	_queue_error([GOLD])
	assert_null(Orders.waiting_city(_state, _a))


func test_it_cannot_be_bought() -> void:
	_state.players[_a].gold = 1000
	assert_ne(BuyBuildingCommand.create(_a, _city.id, GOLD).validate(_state, _rules), "")


func test_resistance_stops_it() -> void:
	var gold: int = _plain_gold()
	_queue_error([GOLD])
	_city.resistance = 2
	assert_eq(CityRules.yields(_state, _rules, _city).gold, gold)


func test_it_is_shown_with_no_turns() -> void:
	_queue_error([GOLD])
	assert_eq(CityRules.turns_to_finish(_state, _rules, _city), 0)
	var layer: CityLayer = autofree(CityLayer.new())
	layer.set("_state", _state)
	layer.set("_rules", _rules)
	layer.viewer_id = _a
	assert_eq(layer.production_text(_city), "Gold Production: +1 gold")
	var screen: CityScreen = CityScreen.new()
	add_child_autofree(screen)
	screen.show_city(_state, _city, _rules)
	var texts: Array = screen.find_children("*", "Label", true, false).map(
		func(label: Label) -> String: return label.text
	)
	assert_has(texts, "1. Gold Production: +1 gold a turn")


func test_its_technology_lists_it() -> void:
	assert_has(Array(Research.unlocks(_rules, "currency")), "Gold Production")


func test_a_saved_game_keeps_it() -> void:
	_queue_error([GOLD])
	var path: String = SaveGame.path_for("user://test_project_saves/", "one")
	assert_eq(SaveGame.write(path, _state), "")
	var loaded: SaveGame.Result = SaveGame.read(path, _rules, GameTypes.entities())
	DirAccess.remove_absolute(path)
	assert_not_null(loaded.state, loaded.error)


func test_an_ai_with_nothing_else_makes_science() -> void:
	_calm_ai()
	_state.players[_a].gold = 1000
	assert_eq(_choices(), [SCIENCE])


func test_an_ai_short_of_gold_makes_gold() -> void:
	_calm_ai()
	_state.players[_a].gold = 0
	assert_eq(_choices(), [GOLD])


func test_an_ai_does_not_swap_back_and_forth() -> void:
	_calm_ai()
	_rules.economy.free_military_units = 0
	_state.add_entity(Unit.create(_rules.units["warrior"], _a, _city.position))
	_rules.ai.explorers = 1
	_state.players[_a].gold = 1000
	_city.queue.assign([GOLD])
	assert_true(AiCities.is_losing_gold(_state, _rules, _a) == (_plain_gold() < 1))
	for turn: int in 2:
		for command: Command in AiCities.production(_state, _rules, _a, _city):
			assert_eq(_simulation.submit(command).error, "")
			break
	assert_eq(AiCities.production(_state, _rules, _a, _city), [] as Array[Command])


func test_an_ai_leaves_the_project_for_a_real_item() -> void:
	_calm_ai()
	_city.queue.assign([SCIENCE])
	_rules.ai.build_order.assign(["monument"])
	_rules.buildings["monument"] = _building("monument")
	assert_eq(_choices(), ["monument"])


func test_an_ai_with_neither_may_leave_a_city_idle() -> void:
	_calm_ai()
	_state.players[_a].researched.clear()
	_state.players[_a].ai = true
	_state.players[_a].research_queue.assign(["mining"])
	for unit: Unit in _state.units_at(_city.position):
		_state.remove_entity(unit.id)
	assert_eq(_choices(), [])
	assert_eq(EndTurnCommand.create(_a).validate(_state, _rules), "")


func test_an_ai_cannot_end_its_turn_with_an_idle_city() -> void:
	_state.players[_a].ai = true
	_state.players[_a].research_queue.assign(["mining"])
	for unit: Unit in _state.units_at(_city.position):
		_state.remove_entity(unit.id)
	assert_string_contains(EndTurnCommand.create(_a).validate(_state, _rules), "nothing to build")


func _add_project(id: String, technology: String, gold: int, science: int) -> void:
	var project: ProjectType = ProjectType.new()
	project.id = id
	project.name = id.capitalize()
	project.requires_technology = technology
	project.gold_percent = gold
	project.science_percent = science
	_rules.projects[id] = project


## Wants no units, and has no building left to put up.
func _calm_ai() -> void:
	_rules.buildings.clear()
	_rules.ai.explorers = 0
	_rules.ai.defenders_per_city = 0
	_rules.ai.min_cities = 1
	_rules.ai.max_cities = 1
	_rules.ai.workers_per_city = 0
	_rules.ai.spare_military = 0


func _building(id: String) -> BuildingType:
	var building: BuildingType = BuildingType.new()
	building.id = id
	building.name = id.capitalize()
	building.cost = 20
	return building


func _choices() -> Array:
	return AiCities.production(_state, _rules, _a, _city).map(
		func(command: SetProductionCommand) -> String: return command.queue[0]
	)


func _queue_error(items: Array) -> String:
	var queue: Array[String] = []
	queue.assign(items)
	return _simulation.submit(SetProductionCommand.create(_a, _city.id, queue)).error


## What the City Screen asks for when this is chosen.
func _after_choosing(item: String) -> Array[String]:
	var screen: CityScreen = CityScreen.new()
	add_child_autofree(screen)
	screen.show_city(_state, _city, _rules)
	watch_signals(screen)
	screen.call("_append", _city, item)
	return get_signal_parameters(screen, "queue_changed")[1]


## The city's gold with nothing queued.
func _plain_gold() -> int:
	var queue: Array[String] = _city.queue.duplicate()
	_city.queue.clear()
	var gold: int = CityRules.yields(_state, _rules, _city).gold
	_city.queue.assign(queue)
	return gold
