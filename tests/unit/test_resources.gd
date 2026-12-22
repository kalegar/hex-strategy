extends GutTest
## Resources on the map, and connecting them (issue #101, first part).

const SAVE_PATH: String = "user://test_resources_save.json"
const MODS: String = "user://test_resource_mods/"
const MAPS: Array[String] = ["res://maps/twin_shores.json", "res://maps/wide_seas.json"]

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int


func before_each() -> void:
	_rules = TestRules.load()
	_add_technology("mining")
	_add_technology("animal_husbandry")
	_rules.terrain.improvements["mine"] = _rules.terrain.improvements["mine"].duplicate()
	_rules.terrain.improvements["mine"].requires_technology = "mining"
	var pasture: ImprovementType = ImprovementType.new()
	pasture.id = "pasture"
	pasture.name = "Pasture"
	pasture.symbol = "Ps"
	pasture.turns = 3
	pasture.production = 1
	pasture.requires_technology = "animal_husbandry"
	_rules.terrain.improvements["pasture"] = pasture
	_add_resource("iron", ResourceType.Kind.STRATEGIC, "mine", "mining")
	_add_resource("horses", ResourceType.Kind.STRATEGIC, "pasture", "animal_husbandry")
	_add_resource("gems", ResourceType.Kind.LUXURY, "mine", "")
	_rules.terrain.resources["gems"].production = 0
	_rules.terrain.resources["gems"].gold = 2

	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G G G G G")
	_state = GameState.new(1)
	_state.map = MapLoader.parse(_map_text(rows), _rules.terrain).map
	_a = _state.add_player("Ada").id
	_b = _state.add_player("Bo").id
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


func after_all() -> void:
	DirAccess.remove_absolute(SAVE_PATH)
	DirAccess.remove_absolute(MODS + "lore/resources/amber.json")
	DirAccess.remove_absolute(MODS + "lore/resources")
	DirAccess.remove_absolute(MODS + "lore")
	DirAccess.remove_absolute(MODS)


# Definitions


func test_the_games_resources_and_pasture_are_as_agreed() -> void:
	var rules: Ruleset = Ruleset.load_default()
	assert_eq(rules.problems, [] as Array[String])
	for case: Array in [["iron", "mine", "mining"], ["horses", "pasture", "animal_husbandry"]]:
		var type: ResourceType = rules.terrain.resources[case[0]]
		assert_eq(type.kind, ResourceType.Kind.STRATEGIC, case[0])
		assert_eq([type.food, type.production, type.gold], [0, 1, 0], case[0])
		assert_eq([type.improvement, type.revealed_by], [case[1], case[2]])
		assert_eq([type.amount_min, type.amount_max], [2, 4], case[0])
	var pasture: ImprovementType = rules.terrain.improvements["pasture"]
	assert_eq([pasture.turns, pasture.food, pasture.production, pasture.gold], [3, 0, 1, 0])
	assert_eq(pasture.requires_technology, "animal_husbandry")
	assert_eq([pasture.anywhere, pasture.terrains, pasture.features], [false, [], []])
	assert_eq(rules.technologies["animal_husbandry"].cost, 30)
	assert_eq(rules.technologies["animal_husbandry"].requires, [] as Array[String])


func test_a_mod_can_add_a_resource() -> void:
	DirAccess.make_dir_recursive_absolute(MODS + "lore/resources")
	var file: FileAccess = FileAccess.open(MODS + "lore/resources/amber.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({
		"id": "amber", "name": "Amber", "symbol": "Am", "kind": "luxury", "gold": 2,
		"improvement": "mine",
	}))
	file.close()
	var rules: Ruleset = Ruleset.load_from(TestRules.DIR, MODS)
	assert_eq(rules.problems, [] as Array[String])
	assert_eq(rules.terrain.resources["amber"].kind, ResourceType.Kind.LUXURY)
	assert_eq(rules.terrain.resources["amber"].gold, 2)


func test_bad_resources_are_reported() -> void:
	for wrong: Array in [
		["name", ""], ["improvement", "windmill"], ["improvement", "road"],
		["revealed_by", "alchemy"], ["amount_min", 0], ["amount_max", 1],
	]:
		var type: ResourceType = _rules.terrain.resources["iron"].duplicate()
		type.set(wrong[0], wrong[1])
		var good: ResourceType = _rules.terrain.resources["iron"]
		_rules.terrain.resources["iron"] = type
		var found: Array = _rules.check().filter(
			func(problem: String) -> bool: return problem.begins_with("iron:")
		)
		assert_eq(found.size(), 1, str(wrong))
		_rules.terrain.resources["iron"] = good


# Maps


func test_a_map_places_resources_with_or_without_an_amount() -> void:
	var loaded: MapLoader.Result = MapLoader.parse(_map_text(["G G G"], [
		{"at": [0, 0], "id": "iron", "amount": 3}, {"at": [2, 0], "id": "horses"},
	]), _rules.terrain)
	assert_eq(loaded.error, "")
	var first: Tile = loaded.map.get_tile(_at(0, 0))
	var last: Tile = loaded.map.get_tile(_at(2, 0))
	assert_eq([first.resource_id, first.amount], ["iron", 3])
	assert_eq([last.resource_id, last.amount], ["horses", 0])


func test_a_map_with_a_misplaced_resource_is_refused() -> void:
	for bad: Array in [
		[{"at": [0, 0], "id": "dragons"}],
		[{"at": [1, 0], "id": "iron"}],
		[{"at": [2, 0], "id": "iron"}],
		[{"at": [9, 0], "id": "iron"}],
		[{"at": [0, 0], "id": "iron", "amount": -1}],
		[{"at": [0, 0], "id": "iron"}, {"at": [0, 0], "id": "horses"}],
		[{"id": "iron"}],
	]:
		var loaded: MapLoader.Result = MapLoader.parse(
			_map_text(["G W M"], bad), _rules.terrain
		)
		assert_null(loaded.map, str(bad))


func test_amounts_left_open_are_rolled_when_the_game_starts() -> void:
	_tile(_at(2, 2)).resource_id = "iron"
	_tile(_at(4, 2)).resource_id = "iron"
	_tile(_at(4, 2)).amount = 7
	_tile(_at(6, 2)).resource_id = "gems"
	Resources.roll_amounts(_state, _rules)
	assert_between(_tile(_at(2, 2)).amount, 2, 4)
	assert_eq(_tile(_at(4, 2)).amount, 7, "fixed by the map")
	assert_eq(_tile(_at(6, 2)).amount, 0, "luxuries have no amount")


func test_the_games_maps_have_iron_and_horses_near_each_start() -> void:
	var rules: Ruleset = Ruleset.load_default()
	var names: Array[String] = ["A", "B"]
	for path: String in MAPS:
		var game: GameSetup.Result = GameSetup.new_local_game(path, names, 1, rules)
		assert_eq(game.error, "", path)
		var state: GameState = game.session.get("_simulation").get("state")
		for start: Vector2i in state.map.starts:
			var near: Dictionary[String, int] = {}
			for hex: Vector2i in state.map.hexes_in_range(start, 4):
				var tile: Tile = state.map.get_tile(hex)
				if tile != null and not tile.resource_id.is_empty():
					near[tile.resource_id] = tile.amount
			for id: String in ["iron", "horses"]:
				assert_between(near.get(id, 0), 2, 4, "%s %s %s" % [path, start, id])


# Yields


func test_a_hidden_resource_adds_nothing_until_its_owner_can_see_it() -> void:
	var city: City = _city(_a, _at(3, 3))
	var hex: Vector2i = _at(4, 3)
	city.worked.assign([hex])
	var before: int = CityRules.yields(_state, _rules, city).production
	_place(hex, "iron", 3)
	assert_eq(CityRules.yields(_state, _rules, city).production, before)
	_learn(_a, "mining")
	assert_eq(CityRules.yields(_state, _rules, city).production, before + 1)
	_tile(hex).improvement_id = "mine"
	assert_eq(CityRules.yields(_state, _rules, city).production, before + 2, "mine on top")


func test_a_luxury_adds_its_bonus_from_the_start() -> void:
	var city: City = _city(_a, _at(3, 3))
	city.worked.assign([_at(4, 3)])
	var before: int = CityRules.yields(_state, _rules, city).gold
	_place(_at(4, 3), "gems")
	assert_eq(CityRules.yields(_state, _rules, city).gold, before + 2)


# Improvements


func test_a_resource_allows_its_improvement_on_any_ground() -> void:
	_city(_a, _at(3, 3))
	var hex: Vector2i = _at(4, 3)
	_learn(_a, "mining")
	_learn(_a, "animal_husbandry")
	assert_ne(BuildCommand.site_problem(_state, _rules, _a, hex, "mine"), "", "grassland")
	_place(hex, "iron", 3)
	assert_eq(BuildCommand.site_problem(_state, _rules, _a, hex, "mine"), "")
	assert_ne(BuildCommand.site_problem(_state, _rules, _a, hex, "pasture"), "", "not horses")
	_place(hex, "horses", 3)
	assert_eq(BuildCommand.site_problem(_state, _rules, _a, hex, "pasture"), "")


func test_a_hidden_resource_allows_nothing() -> void:
	_city(_a, _at(3, 3))
	_place(_at(4, 3), "horses", 3)
	_add_resource("oil", ResourceType.Kind.STRATEGIC, "mine", "animal_husbandry")
	_place(_at(2, 3), "oil", 3)
	_learn(_a, "mining")
	assert_ne(BuildCommand.site_problem(_state, _rules, _a, _at(2, 3), "mine"), "")


# Connecting


func test_a_mine_on_iron_connects_it() -> void:
	_city(_a, _at(3, 3))
	_place(_at(4, 3), "iron", 3)
	_learn(_a, "mining")
	assert_eq(Resources.total(_state, _rules, _a, "iron"), 0)
	var worker: Unit = _add("worker", _a, _at(4, 3))
	assert_eq(_simulation.submit(BuildCommand.create(_a, worker.id, "mine")).error, "")
	for turn: int in 4:
		BuildCommand.advance(_state, _rules)
	assert_eq(_tile(_at(4, 3)).improvement_id, "mine")
	assert_true(Resources.connected(_state, _rules, _at(4, 3)))
	assert_eq(Resources.total(_state, _rules, _a, "iron"), 3)
	assert_eq(Resources.total(_state, _rules, _b, "iron"), 0)
	_tile(_at(4, 3)).improvement_id = ""
	assert_eq(Resources.total(_state, _rules, _a, "iron"), 0, "no longer connected")


func test_connected_tiles_add_up() -> void:
	_city(_a, _at(3, 3))
	_learn(_a, "animal_husbandry")
	for case: Array in [[_at(4, 3), 2], [_at(2, 3), 4]]:
		_place(case[0], "horses", case[1])
		_tile(case[0]).improvement_id = "pasture"
	assert_eq(Resources.total(_state, _rules, _a, "horses"), 6)


func test_the_wrong_improvement_or_unowned_land_connects_nothing() -> void:
	_city(_a, _at(3, 3))
	_learn(_a, "mining")
	_learn(_a, "animal_husbandry")
	_place(_at(4, 3), "iron", 3)
	_tile(_at(4, 3)).improvement_id = "pasture"
	_place(_at(12, 3), "iron", 3)
	_tile(_at(12, 3)).improvement_id = "mine"
	assert_eq(Resources.total(_state, _rules, _a, "iron"), 0)


func test_a_city_on_a_resource_connects_it_once_researched() -> void:
	_place(_at(3, 3), "iron", 4)
	_place(_at(10, 3), "gems")
	_city(_a, _at(3, 3))
	_city(_a, _at(10, 3))
	assert_eq(Resources.total(_state, _rules, _a, "gems"), 0, "needs what a Mine does")
	assert_eq(Resources.total(_state, _rules, _a, "iron"), 0)
	_learn(_a, "mining")
	assert_eq(Resources.total(_state, _rules, _a, "gems"), 1)
	assert_eq(Resources.total(_state, _rules, _a, "iron"), 4)


func test_a_captured_city_takes_its_resources_with_it() -> void:
	_place(_at(3, 3), "iron", 4)
	var city: City = _city(_a, _at(3, 3))
	_learn(_a, "mining")
	_learn(_b, "mining")
	city.owner_id = _b
	for hex: Vector2i in _state.tiles_of_city(city.id):
		_state.claim(hex, _b, city.id)
	assert_eq(Resources.total(_state, _rules, _a, "iron"), 0)
	assert_eq(Resources.total(_state, _rules, _b, "iron"), 4)


# Views


func test_a_view_hides_what_the_player_cannot_see_yet() -> void:
	_add("warrior", _a, _at(3, 3))
	_place(_at(4, 3), "iron", 3)
	_place(_at(2, 3), "gems")
	var view: GameState = _view(_a)
	var hidden: Tile = view.map.get_tile(_at(4, 3))
	assert_eq([hidden.resource_id, hidden.amount], ["", 0])
	assert_eq(view.map.get_tile(_at(2, 3)).resource_id, "gems", "luxuries always show")
	assert_eq(_tile(_at(4, 3)).resource_id, "iron", "the real map is untouched")
	_learn(_a, "mining")
	assert_eq(_view(_a).map.get_tile(_at(4, 3)).amount, 3)


func test_remembered_tiles_hide_it_too() -> void:
	var scout: Unit = _add("warrior", _a, _at(3, 3))
	_place(_at(4, 3), "iron", 3)
	Visibility.reveal(_state, _rules, _a)
	_state.remove_entity(scout.id)
	assert_eq(_view(_a).map.get_tile(_at(4, 3)).resource_id, "")
	_learn(_a, "mining")
	assert_eq(_view(_a).map.get_tile(_at(4, 3)).resource_id, "iron")


func test_a_view_does_not_count_other_players_resources_for_this_one() -> void:
	_place(_at(3, 3), "iron", 4)
	_city(_b, _at(3, 3))
	_learn(_b, "mining")
	_add("warrior", _a, _at(4, 3))
	var view: GameState = _view(_a)
	assert_eq(view.map.get_tile(_at(3, 3)).resource_id, "")
	assert_eq(Resources.total(view, _rules, _b, "iron"), 0)


# Saving


func test_resources_are_saved_and_loaded() -> void:
	_add("warrior", _a, _at(3, 3))
	_place(_at(4, 3), "iron", 3)
	Visibility.reveal(_state, _rules, _a)
	assert_eq(SaveGame.write(SAVE_PATH, _state), "")
	var loaded: SaveGame.Result = SaveGame.read(SAVE_PATH, _rules, GameTypes.entities())
	assert_eq(loaded.error, "")
	assert_eq(loaded.state.to_dict(), _state.to_dict())
	assert_eq(loaded.state.map.get_tile(_at(4, 3)).amount, 3)


func test_a_save_with_an_unknown_resource_is_refused() -> void:
	_place(_at(4, 3), "iron", 3)
	_rules.terrain.resources.erase("iron")
	assert_eq(SaveGame.write(SAVE_PATH, _state), "")
	assert_null(SaveGame.read(SAVE_PATH, _rules, GameTypes.entities()).state)


# What is shown


func test_the_tile_panel_names_the_resource_and_whether_it_is_connected() -> void:
	_city(_a, _at(3, 3))
	_place(_at(4, 3), "iron", 3)
	_learn(_a, "mining")
	var main: Node = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	main.set("settings_path", "user://test_resources.cfg")
	add_child_autofree(main)
	var panel: TilePanel = main.get_node("Hud/TilePanel")
	var label: Label = panel.get_node("Margin/Label")
	panel.show_hex(_state, _at(4, 3), _rules)
	assert_string_contains(label.text, "Iron 3")
	assert_string_contains(label.text, "Production 1")
	assert_false(label.text.contains("connected"))
	_tile(_at(4, 3)).improvement_id = "mine"
	panel.show_hex(_state, _at(4, 3), _rules)
	assert_string_contains(label.text, "Iron 3, connected")


func test_the_turn_bar_shows_connected_strategic_resources() -> void:
	_place(_at(3, 3), "iron", 4)
	_city(_a, _at(3, 3))
	assert_false(TurnBar.describe_gold(_state, _rules, _a).contains("Iron"))
	_learn(_a, "mining")
	assert_string_contains(TurnBar.describe_gold(_state, _rules, _a), "Iron 4")


func test_the_tree_says_what_a_technology_reveals() -> void:
	assert_string_contains(ResearchScreen.describe(_state, _rules, _a, "mining"), "Reveals Iron")


func test_the_2d_view_draws_a_tile_again_when_its_resource_appears() -> void:
	var map_view: MapView = add_child_autofree(MapView.new())
	map_view.catalog = _rules.terrain
	map_view.show_map(_state.map)
	map_view.update_map(_state.map, {})
	assert_eq(map_view.tiles_redrawn(), 0)
	_place(_at(4, 3), "iron", 3)
	map_view.update_map(_state.map, {})
	assert_gt(map_view.tiles_redrawn(), 0)


func test_the_3d_view_has_a_model_for_each_resource() -> void:
	var meshes: ViewMeshes = ViewMeshes.load_default()
	var rules: Ruleset = Ruleset.load_default()
	for id: String in rules.terrain.resources:
		assert_ne(meshes.path_of("resource/" + id), "", id)
		var node: Node3D = autofree(meshes.create("resource/" + id))
		assert_false(ViewMeshes.is_placeholder(node), id)


# Helpers


func _map_text(rows: Array, resources: Array = []) -> String:
	return JSON.stringify({
		"terrain": {"G": "grassland", "W": "water", "M": "mountain"}, "features": {},
		"rows": rows, "starts": [], "resources": resources,
	})


func _add_technology(id: String) -> void:
	var technology: TechnologyType = TechnologyType.new()
	technology.id = id
	technology.name = id.capitalize()
	technology.cost = 30
	_rules.technologies[id] = technology


func _add_resource(id: String, kind: ResourceType.Kind, improvement: String, tech: String) -> void:
	var type: ResourceType = ResourceType.new()
	type.id = id
	type.name = id.capitalize()
	type.symbol = id.left(2).capitalize()
	type.kind = kind
	type.production = 1
	type.improvement = improvement
	type.revealed_by = tech
	type.amount_min = 2
	type.amount_max = 4
	_rules.terrain.resources[id] = type


func _place(hex: Vector2i, id: String, amount: int = 0) -> void:
	_tile(hex).resource_id = id
	_tile(hex).amount = amount


func _tile(hex: Vector2i) -> Tile:
	return _state.map.get_tile(hex)


func _learn(player: int, technology: String) -> void:
	_state.players[player].researched.append(technology)


func _city(owner: int, hex: Vector2i) -> City:
	return CityRules.found(_state, _rules, owner, hex)


func _add(type_id: String, owner: int, hex: Vector2i) -> Unit:
	return _state.add_entity(Unit.create(_rules.units[type_id], owner, hex)) as Unit


func _view(player: int) -> GameState:
	var data: Dictionary = Visibility.view_data(_state, _rules, player)
	return GameState.from_dict(data, GameTypes.entities())


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
