extends GutTest
## Numbers and looks that non-programmers can change in data/.

var _rules: Ruleset


func before_each() -> void:
	_rules = TestRules.load()
	# Loaded resources are shared, so each test changes its own copies.
	_rules.combat = _rules.combat.duplicate()
	_rules.city = _rules.city.duplicate()
	_rules.setup = _rules.setup.duplicate()


func test_the_shipped_data_has_no_problems() -> void:
	assert_eq(Ruleset.load_default().problems, [] as Array[String])


func test_the_fixtures_have_no_problems() -> void:
	assert_eq(_rules.problems, [] as Array[String])


func test_combat_numbers_come_from_data() -> void:
	_rules.combat.base_damage = 60.0
	assert_eq(Combat.damage(_rules, 20.0, 20.0, 1.0), 60)
	_rules.combat.city_health = 40
	_rules.combat.fortify_bonus = 100
	_rules.combat.healing_neutral = 7
	var state: GameState = _state()
	var city: City = CityRules.found(state, _rules, 1, Hex.from_offset(Vector2i(2, 2)))
	assert_eq(city.health, 40)
	var attacker: Unit = _add(state, "warrior", 2, Vector2i(8, 4))
	var defender: Unit = _add(state, "warrior", 1, Vector2i(7, 4))
	var open: int = Combat.forecast(state, _rules, attacker, defender.position).dealt_max
	defender.fortified = true
	assert_lt(Combat.forecast(state, _rules, attacker, defender.position).dealt_max, open)
	defender.health = 50
	Combat.heal(state, _rules)
	assert_eq(defender.health, 57)


func test_city_numbers_come_from_data() -> void:
	_rules.city.growth_cost_base = 100
	_rules.city.growth_cost_per_citizen = 50
	_rules.city.center_gold = 9
	_rules.city.max_queue = 1
	_rules.city.min_distance = 8
	assert_eq(CityRules.growth_cost(_rules, 3), 200)
	var state: GameState = _state()
	var city: City = CityRules.found(state, _rules, 1, Hex.from_offset(Vector2i(2, 2)))
	assert_eq(CityRules.yields(state, _rules, city).gold, 9)
	var queue: Array[String] = ["warrior", "scout"]
	assert_eq(
		SetProductionCommand.create(1, city.id, queue).validate(state, _rules),
		"The queue is full"
	)
	var settler: Unit = _add(state, "settler", 1, Vector2i(8, 2))
	assert_eq(
		FoundCityCommand.create(1, settler.id).validate(state, _rules),
		"Too close to another city"
	)


func test_starting_units_and_map_come_from_data() -> void:
	_rules.setup.starting_units = ["scout"]
	var names: Array[String] = ["A", "B"]
	var game: GameSetup.Result = GameSetup.new_local_game(_rules.setup.map_path, names, 1, _rules)
	var view: GameState = game.session.get_view(game.session.local_player_ids()[0])
	var types: Array = view.entities.values().map(func(unit: Unit) -> String: return unit.type_id)
	assert_eq(types, ["scout"])


func test_a_new_terrain_is_drawn_in_its_own_color() -> void:
	var lava: TerrainType = TerrainType.new()
	lava.id = "lava"
	lava.color = Color.ORANGE_RED
	_rules.terrain.terrains["lava"] = lava
	assert_eq(MapView.terrain_color(_rules.terrain, "lava"), Color.ORANGE_RED)


func test_what_is_drawn_on_a_tile_comes_from_data() -> void:
	assert_eq(_rules.terrain.terrains["mountain"].decoration, TerrainType.Decoration.PEAK)
	assert_eq(_rules.terrain.features["hills"].decoration, TerrainType.Decoration.HILLS)
	assert_eq(_rules.terrain.features["forest"].decoration, TerrainType.Decoration.TREES)


func test_player_colors_come_from_data() -> void:
	_rules.setup.player_colors = [Color.RED, Color.BLUE]
	var state: GameState = _state()
	assert_eq(TurnBar.player_color(state, _rules, 2), Color.BLUE)


func test_a_bad_definition_is_named_in_a_clear_message() -> void:
	var rules: Ruleset = Ruleset.load_from("res://tests/fixtures/bad_data/")
	var report: String = "\n".join(rules.problems)
	assert_string_contains(report, "warrior.tres: the id is 'worrier'")
	assert_string_contains(report, "warrior.tres: cost must be more than 0")


func test_broken_settings_are_reported() -> void:
	_rules.setup.starting_units = ["dragon"]
	_rules.setup.map_path = "res://maps/none.json"
	_rules.city.food_per_citizen = 0
	var report: String = "\n".join(_rules.check())
	assert_string_contains(report, "dragon")
	assert_string_contains(report, "none.json")
	assert_string_contains(report, "food_per_citizen")


func _state() -> GameState:
	var rows: Array[String] = []
	for row: int in 7:
		rows.append("G G G G G G G G G G G G")
	var map_text: String = JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	})
	var state: GameState = GameState.new(1)
	state.map = MapLoader.parse(map_text, _rules.terrain).map
	state.add_player("A")
	state.add_player("B")
	return state


func _add(state: GameState, type_id: String, owner: int, offset: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, Hex.from_offset(offset))
	state.add_entity(unit)
	return unit


func test_bad_data_is_shown_on_the_start_screen_and_no_game_starts() -> void:
	var main: Node = (load("res://src/ui/main.tscn") as PackedScene).instantiate()
	main.set("data_dir", "res://tests/fixtures/bad_data/")
	main.set("mods_dir", "")
	add_child_autofree(main)
	main.start_game()
	assert_null(main.get("_session"))
	var start: StartScreen = main.get_node("Hud/Start")
	assert_true(start.visible)
	var shown: String = "\n".join(start.find_children("*", "Label", true, false).map(
		func(label: Label) -> String: return label.text
	))
	assert_string_contains(shown, "warrior.tres")
	assert_push_error("warrior.tres")
