extends GutTest
## Technologies lock units, buildings and improvements (issue #81).

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int
var _city: City


func before_each() -> void:
	# A fresh set of definitions, on the fixtures so that only the locks matter.
	_rules = TestRules.load()
	_add_technology("lore", [])
	_lock(_rules.units, "archer", "lore")
	_lock(_rules.buildings, "granary", "lore")
	_lock(_rules.terrain.improvements, "farm", "lore")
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
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)
	_city = CityRules.found(_state, _rules, _a, Hex.from_offset(Vector2i(3, 4)))


# The rules

func test_a_locked_unit_or_building_cannot_be_queued() -> void:
	for item: String in ["archer", "granary"]:
		assert_string_contains(_set_queue([item]), "Lore", item)
		assert_string_contains(_set_queue(["warrior", item]), "Lore", item)
	assert_eq(_city.queue, [] as Array[String])
	_learn(_a, "lore")
	assert_eq(_set_queue(["archer", "granary"]), "")


func test_a_locked_building_cannot_be_bought() -> void:
	_state.players[_a].gold = 5000
	var command: BuyBuildingCommand = BuyBuildingCommand.create(_a, _city.id, "granary")
	assert_string_contains(_simulation.submit(command).error, "Lore")
	assert_eq(_state.players[_a].gold, 5000)
	_learn(_a, "lore")
	assert_eq(_simulation.submit(command).error, "")


func test_a_locked_improvement_cannot_be_built() -> void:
	var worker: Unit = _worker()
	var command: BuildCommand = BuildCommand.create(_a, worker.id, "farm")
	assert_string_contains(_simulation.submit(command).error, "Lore")
	_learn(_a, "lore")
	assert_eq(_simulation.submit(command).error, "")


func test_research_is_each_players_own() -> void:
	_learn(_b, "lore")
	assert_ne(_set_queue(["archer"]), "")


func test_a_captured_city_keeps_buildings_its_new_owner_has_not_researched() -> void:
	_learn(_a, "lore")
	_city.buildings.append("granary")
	_state.diplomacy.declare_war(_a, _b)
	_city.health = 1
	var warrior: Unit = Unit.create(_rules.units["warrior"], _b, _city.position - Vector2i(1, 0))
	_state.add_entity(warrior)
	assert_eq(_simulation.submit(AttackCommand.create(_b, warrior.id, _city.position)).error, "")
	assert_eq(_city.owner_id, _b)
	assert_has(_city.buildings, "granary")


func test_a_requirement_must_name_a_technology() -> void:
	for definitions: Dictionary in [_rules.units, _rules.buildings, _rules.terrain.improvements]:
		var id: String = definitions.keys()[0]
		_lock(definitions, id, "alchemy")
		assert_string_contains("\n".join(_rules.check()), "alchemy", id)
		_lock(definitions, id, "")
	assert_eq(_rules.check(), [] as Array[String])


# The screens

func test_the_city_screen_hides_what_is_locked() -> void:
	var screen: CityScreen = add_child_autofree(CityScreen.new())
	screen.show_city(_state, _city, _rules)
	await wait_process_frames(1)
	assert_null(_button(screen, "Archer"))
	assert_null(_button(screen, "Granary"))
	assert_not_null(_button(screen, "Warrior"))
	_learn(_a, "lore")
	screen.show_city(_state, _city, _rules)
	await wait_process_frames(1)
	assert_not_null(_button(screen, "Archer"))
	assert_not_null(_button(screen, "Granary"))


func test_locked_improvements_are_not_offered_to_workers() -> void:
	var worker: Unit = _worker()
	var map_view: MapView = add_child_autofree(MapView.new())
	map_view.show_map(_state.map)
	var session: LocalSession = LocalSession.new(_simulation, GameTypes.entities())
	var controller: SelectionController = SelectionController.new(session, _rules, map_view)
	controller.show_state(session.get_view(_a), _a)
	controller.select_entity(worker.id)
	assert_does_not_have(controller.build_choices().keys(), "farm")
	assert_has(controller.build_choices().keys(), "mine")
	_learn(_a, "lore")
	controller.show_state(session.get_view(_a), _a)
	assert_has(controller.build_choices().keys(), "farm")


func test_the_research_list_says_what_each_technology_unlocks() -> void:
	assert_eq(Research.unlocks(_rules, "lore"), PackedStringArray(["Archer", "Granary", "Farm"]))
	assert_string_contains(
		ResearchScreen.describe(_state, _rules, _a, "lore"), "Unlocks Archer, Granary, Farm"
	)


# The game's tree

func test_the_games_technologies_match_the_first_tree() -> void:
	var rules: Ruleset = Ruleset.load_default()
	assert_eq(rules.problems, [] as Array[String])
	# Cost, requirements and what is unlocked.
	var tree: Dictionary = {
		"agriculture": [30, [], ["Granary", "Farm"]],
		"mining": [30, [], ["Workshop", "Mine"]],
		"archery": [30, [], ["Archer"]],
		"sailing": [30, [], ["Trireme", "Embarking"]],
		"navigation": [60, ["sailing"], ["Galley", "Trade Ship", "Lighthouse"]],
		"roads": [30, [], ["Trade Caravan", "Road"]],
		"writing": [30, [], ["Library", "Science Production"]],
		"masonry": [60, ["mining"], ["Palace", "Walls", "Fort"]],
		"currency": [60, ["roads", "writing"], ["Market", "Gold Production"]],
		"engineering": [120, ["masonry", "currency"], ["Castle"]],
	}
	for id: String in tree:
		var technology: TechnologyType = rules.technologies[id]
		assert_eq(technology.cost, tree[id][0], id)
		assert_eq(Array(technology.requires), tree[id][1], id)
		assert_eq(Array(Research.unlocks(rules, id)), tree[id][2], id)


func test_only_the_basics_can_be_built_before_researching_anything() -> void:
	var rules: Ruleset = Ruleset.load_default()
	var open: Array[String] = []
	for definitions: Dictionary in [rules.units, rules.buildings, rules.terrain.improvements]:
		for id: String in definitions:
			if (definitions[id].get("requires_technology") as String).is_empty():
				open.append(id)
	open.sort()
	assert_eq(open, [
		"alehouse", "burial_site", "courthouse", "hunting_lodge", "monument", "palisade", "settler",
		"trading_post", "warrior", "watchtower", "well", "worker",
	] as Array[String])


func test_players_start_with_a_settler_a_warrior_and_a_worker() -> void:
	var rules: Ruleset = Ruleset.load_default()
	var names: Array[String] = ["A", "B"]
	var game: GameSetup.Result = GameSetup.new_local_game(rules.setup.map_path, names, 1, rules)
	assert_eq(game.error, "")
	for player_id: int in game.session.local_player_ids():
		var owned: Array[String] = []
		for entity: SimEntity in game.session.get_view(player_id).entities.values():
			if entity is Unit and entity.owner_id == player_id:
				owned.append((entity as Unit).type_id)
		owned.sort()
		assert_eq(owned, ["settler", "warrior", "worker"] as Array[String])


# Helpers

func _add_technology(id: String, requires: Array) -> void:
	var technology: TechnologyType = TechnologyType.new()
	technology.id = id
	technology.name = id.capitalize()
	technology.cost = 30
	technology.requires.assign(requires)
	_rules.technologies[id] = technology


## Locks a definition behind a technology, on a copy, because loads share them.
func _lock(definitions: Dictionary, id: String, technology: String) -> void:
	var copy: Resource = (definitions[id] as Resource).duplicate()
	copy.set("requires_technology", technology)
	definitions[id] = copy


func _learn(player_id: int, id: String) -> void:
	_state.players[player_id].researched.append(id)


func _set_queue(items: Array[String]) -> String:
	return _simulation.submit(SetProductionCommand.create(_a, _city.id, items)).error


func _worker() -> Unit:
	var worker: Unit = Unit.create(_rules.units["worker"], _a, _city.position + Vector2i(1, 0))
	_state.add_entity(worker)
	return worker


func _button(node: Node, prefix: String) -> Button:
	for child: Node in node.find_children("*", "Button", true, false):
		if not child.is_queued_for_deletion() and (child as Button).text.begins_with(prefix):
			return child as Button
	return null
