extends GutTest
## Buildings make Faith, which adds up for their owner (#188).

const MODS: String = "user://test_faith_mods"

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int
var _city: City


func before_each() -> void:
	_rules = TestRules.load()
	var burial_site: BuildingType = BuildingType.new()
	burial_site.id = "burial_site"
	burial_site.name = "Burial Site"
	burial_site.cost = 20
	burial_site.set("faith", 1)
	_rules.buildings["burial_site"] = burial_site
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
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


func after_all() -> void:
	DirAccess.remove_absolute(MODS + "/rites/buildings/shrine.json")
	DirAccess.remove_absolute(MODS + "/rites/buildings")
	DirAccess.remove_absolute(MODS + "/rites")
	DirAccess.remove_absolute(MODS)


func test_the_game_has_a_burial_site_from_the_start() -> void:
	var rules: Ruleset = Ruleset.load_from("res://data/")
	assert_has(rules.buildings, "burial_site")
	if not rules.buildings.has("burial_site"):
		return
	var site: BuildingType = rules.buildings["burial_site"]
	assert_eq(
		[site.name, site.cost, site.faith, site.requires_technology, site.requires],
		["Burial Site", 20, 1, "", ""]
	)


func test_every_personality_builds_it_right_after_the_monument() -> void:
	var rules: Ruleset = Ruleset.load_from("res://data/")
	for id: String in rules.personalities:
		var order: Array[String] = rules.for_personality(id).ai.build_order
		assert_eq(order.find("burial_site"), order.find("monument") + 1, id)


func test_a_city_makes_faith_from_its_buildings_alone() -> void:
	_city.population = 3
	assert_eq(CityRules.faith(_rules, _city), 0)
	_city.buildings.append("burial_site")
	assert_eq(CityRules.faith(_rules, _city), 1)


func test_a_mods_building_can_give_faith() -> void:
	DirAccess.make_dir_recursive_absolute(MODS + "/rites/buildings")
	var file: FileAccess = FileAccess.open(MODS + "/rites/buildings/shrine.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"id": "shrine", "name": "Shrine", "cost": 30, "faith": 3}))
	file.close()
	var rules: Ruleset = Ruleset.load_from(TestRules.DIR, MODS)
	assert_eq(rules.problems, [] as Array[String])
	_city.buildings.append("shrine")
	assert_eq(CityRules.faith(rules, _city), 3)


func test_the_faith_of_all_a_players_cities_adds_up() -> void:
	var other: City = CityRules.found(_state, _rules, _a, Hex.from_offset(Vector2i(9, 4)))
	_city.buildings.append("burial_site")
	other.buildings.append("burial_site")
	_next_turn()
	_next_turn()
	assert_eq([_state.players[_a].faith, _state.players[_b].faith], [4, 0])


func test_the_total_is_private() -> void:
	_state.players[_a].faith = 12
	_state.players[_b].faith = 7
	_state.diplomacy.meet(_a, _b)
	var view: GameState = LocalSession.new(_simulation, GameTypes.entities()).get_view(_a)
	assert_eq([view.players[_a].faith, view.players[_b].faith], [12, 0])


func test_the_total_is_saved() -> void:
	_state.players[_a].faith = 12
	assert_eq(PlayerState.from_dict(_state.players[_a].to_dict()).faith, 12)


func test_a_save_from_before_faith_loads_with_none() -> void:
	var data: Dictionary = _state.players[_a].to_dict()
	data.erase("faith")
	var player: PlayerState = PlayerState.from_dict(data)
	assert_not_null(player)
	if player != null:
		assert_eq(player.faith, 0)


func test_the_city_screen_shows_it() -> void:
	_city.buildings.append("burial_site")
	assert_string_contains(CityScreen.describe_stats(_state, _city, _rules), "Faith +1 a turn")
	assert_eq(CityScreen.describe_effects(_rules.buildings["burial_site"]), "+1 Faith")


func test_the_turn_bar_shows_the_total_and_what_comes_in() -> void:
	_city.buildings.append("burial_site")
	_state.players[_a].faith = 5
	assert_eq(_faith_shown(), ["Faith 5 (+1 a turn)"])


func test_the_turn_bar_says_nothing_of_faith_to_a_player_with_none() -> void:
	assert_eq(_faith_shown(), [])


func test_the_ai_builds_it() -> void:
	_rules.ai.build_order.assign(["monument", "burial_site"])
	_rules.ai.explorers = 0
	_rules.ai.min_cities = 1
	_rules.ai.max_cities = 1
	_rules.ai.workers_per_city = 0
	_city.buildings.append("monument")
	_state.add_entity(Unit.create(_rules.units["warrior"], _a, _city.position))
	var first: Command = AiCities.production(_state, _rules, _a, _city)[0]
	assert_eq((first as SetProductionCommand).queue, ["burial_site"] as Array[String])


func _faith_shown() -> Array:
	var bar: TurnBar = TurnBar.new()
	add_child_autofree(bar)
	bar.show_state(_state, _rules, _a)
	return bar.find_children("*", "Label", true, false).filter(
		func(label: Label) -> bool: return label.visible and label.text.contains("Faith")
	).map(func(label: Label) -> String: return label.text)


func _next_turn() -> void:
	for player_id: int in [_a, _b]:
		assert_eq(TestTurns.end(_simulation, player_id).error, "")
