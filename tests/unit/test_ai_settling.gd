extends GutTest
## An AI builds settlers only with somewhere for them to go (#140).

var _rules: Ruleset
var _state: GameState


func before_each() -> void:
	_rules = TestRules.load()
	_rules.ai.min_cities = 3
	_rules.ai.max_cities = 3
	_rules.ai.explorers = 0
	# Embarking needs a technology, as in the game.
	var sailing: TechnologyType = TechnologyType.new()
	sailing.id = "sailing"
	sailing.name = "Sailing"
	sailing.cost = 30
	_rules.technologies["sailing"] = sailing
	_rules.embark.requires_technology = "sailing"
	_rules.embark.enabled = true
	var mining: TechnologyType = sailing.duplicate()
	mining.id = "mining"
	_rules.technologies["mining"] = mining


func test_no_settler_is_built_with_nowhere_to_put_one() -> void:
	var city: City = _island()
	_see_everything()

	assert_does_not_have(_production(city), "settler")


func test_a_settler_is_built_while_there_is_ground_to_explore() -> void:
	_new_map(_plain(20, 10))
	var city: City = _city(4, 5)
	# It knows only what is around the city, which is too close to settle.
	_rules.city.min_distance = 12
	Visibility.reveal(_state, _rules, 2)

	assert_has(_production(city), "settler")


func test_a_settler_is_built_for_a_site_across_water_it_can_cross() -> void:
	var city: City = _island()
	_state.players[2].researched.append(_rules.embark.requires_technology)
	_see_everything()

	assert_has(_production(city), "settler")


func test_a_settler_with_nowhere_to_go_is_only_skipped() -> void:
	_island()
	var settler: Unit = _unit("settler", 3, 4)
	_see_everything()

	assert_eq(_settler_commands(settler), ["set_order"] as Array[String])


func test_a_settler_that_was_stuck_sets_out_once_it_can_cross() -> void:
	_island()
	var settler: Unit = _unit("settler", 3, 4)
	_state.players[2].researched.append(_rules.embark.requires_technology)
	_see_everything()

	assert_eq(_settler_commands(settler)[0], "move_unit")


func test_looking_for_a_site_searches_the_map_only_a_few_times() -> void:
	# Many sites, every one of them across water it cannot cross.
	_island()
	var settler: Unit = _unit("settler", 3, 4)
	_see_everything()
	var before: int = AiUnits.paths_searched

	_settler_commands(settler)

	assert_lte(AiUnits.paths_searched - before, 2)


func test_a_boxed_in_ai_researches_embarking_first() -> void:
	_island()
	_see_everything()
	_rules.ai.research_order.assign(["mining"])

	assert_eq(_first_research(), _rules.embark.requires_technology)


func test_an_ai_with_room_to_settle_keeps_to_its_research_order() -> void:
	_new_map(_plain(20, 10))
	_city(4, 5)
	_see_everything()
	_rules.ai.research_order.assign(["mining"])

	assert_eq(_first_research(), "mining")


## A city on a small island with no room for another, and much land over the sea.
func _island() -> City:
	var rows: Array[String] = []
	for row: int in 10:
		var cells: PackedStringArray = []
		for column: int in 24:
			var home: bool = column >= 2 and column < 5 and row >= 3 and row < 6
			var far: bool = column >= 10 and column < 22 and row >= 1 and row < 9
			cells.append("G" if home or far else "W")
		rows.append(" ".join(cells))
	_new_map(rows)
	return _city(3, 4)


func _plain(width: int, height: int) -> Array[String]:
	var rows: Array[String] = []
	for row: int in height:
		rows.append(" ".join(range(width).map(func(_column: int) -> String: return "G")))
	return rows


func _new_map(rows: Array[String]) -> void:
	_state = GameState.new(7)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland", "W": "water"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_state.add_player("Human")
	_state.add_player("Computer").ai = true


func _see_everything() -> void:
	var all: Dictionary[Vector2i, bool] = {}
	for hex: Vector2i in _state.map.tiles:
		all[hex] = true
	_state.memory_of(2).record(_state, all)
	_state.explored.get_or_add(2, {}).merge(all)


func _view() -> GameState:
	return GameState.from_dict(Visibility.view_data(_state, _rules, 2), GameTypes.entities())


## What the AI would queue in the city, best first.
func _production(city: City) -> Array[String]:
	# Guarded, so that soldiers are not wanted first.
	_unit("warrior", Hex.to_offset(city.position).x, Hex.to_offset(city.position).y)
	var view: GameState = _view()
	var result: Array[String] = []
	for command: Command in AiCities.production(view, _rules, 2, view.get_entity(city.id) as City):
		result.append((command as SetProductionCommand).queue[0])
	return result


func _settler_commands(settler: Unit) -> Array[String]:
	var view: GameState = _view()
	var result: Array[String] = []
	for command: Command in AiUnits.commands(view, _rules, 2, view.get_entity(settler.id) as Unit):
		result.append(command.type_name())
	return result


func _first_research() -> String:
	var commands: Array[Command] = AiCities.research(_view(), _rules, 2)
	return (commands[0] as ResearchCommand).technology_id


func _city(column: int, row: int) -> City:
	return CityRules.found(_state, _rules, 2, Hex.from_offset(Vector2i(column, row)))


func _unit(type_id: String, column: int, row: int) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], 2, Hex.from_offset(Vector2i(column, row)))
	_state.add_entity(unit)
	return unit
