extends GutTest
## Cities make Culture, which grows their borders and adds up for their owner
## (#187).

const MODS: String = "user://test_culture_mods"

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
	DirAccess.remove_absolute(MODS + "/arts/buildings/theatre.json")
	DirAccess.remove_absolute(MODS + "/arts/buildings")
	DirAccess.remove_absolute(MODS + "/arts")
	DirAccess.remove_absolute(MODS)


func test_the_games_data_gives_culture() -> void:
	var rules: Ruleset = Ruleset.load_from("res://data/")
	assert_eq([rules.city.culture_base, rules.city.culture_per_citizen], [1, 1])
	assert_eq(rules.buildings["monument"].culture, 2)


func test_a_city_makes_culture_from_its_people_and_buildings() -> void:
	_city.population = 3
	assert_eq(CityRules.culture(_rules, _city), 4)
	_city.buildings.append("monument")
	assert_eq(CityRules.culture(_rules, _city), 6)


func test_a_mods_building_can_give_culture() -> void:
	DirAccess.make_dir_recursive_absolute(MODS + "/arts/buildings")
	var file: FileAccess = FileAccess.open(MODS + "/arts/buildings/theatre.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"id": "theatre", "name": "Theatre", "cost": 30, "culture": 3}))
	file.close()
	var rules: Ruleset = Ruleset.load_from(TestRules.DIR, MODS)
	assert_eq(rules.problems, [] as Array[String])
	_city.buildings.append("theatre")
	assert_eq(CityRules.culture(rules, _city), 5)


func test_a_citys_culture_goes_to_its_borders_and_its_owners_total() -> void:
	CityRules.found(_state, _rules, _a, Hex.from_offset(Vector2i(9, 4)))
	_next_turn()
	assert_eq(_city.border_progress, 2)
	assert_eq(_state.players[_a].culture, 4, "from both cities")
	assert_eq(_state.players[_b].culture, 0)
	_next_turn()
	assert_eq(_state.players[_a].culture, 8)


func test_the_total_is_private() -> void:
	_state.players[_a].culture = 12
	_state.players[_b].culture = 7
	_state.diplomacy.meet(_a, _b)
	var view: GameState = LocalSession.new(_simulation, GameTypes.entities()).get_view(_a)
	assert_eq([view.players[_a].culture, view.players[_b].culture], [12, 0])


func test_the_total_is_saved() -> void:
	_state.players[_a].culture = 12
	assert_eq(PlayerState.from_dict(_state.players[_a].to_dict()).culture, 12)


func test_a_save_from_before_culture_loads_with_none() -> void:
	var data: Dictionary = _state.players[_a].to_dict()
	data.erase("culture")
	var player: PlayerState = PlayerState.from_dict(data)
	assert_not_null(player)
	if player != null:
		assert_eq(player.culture, 0)


func test_a_captured_city_loses_its_progress() -> void:
	_city.border_progress = 8
	_city.health = 1
	_state.players[_a].culture = 8
	_state.diplomacy.meet(_a, _b)
	_state.diplomacy.declare_war(_a, _b)
	var warrior: Unit = Unit.create(
		_rules.units["warrior"], _b, _state.map.neighbors(_city.position)[0]
	)
	_state.add_entity(warrior)
	Visibility.reveal(_state, _rules, _b)
	var result: CommandResult = _simulation.submit(
		AttackCommand.create(_b, warrior.id, _city.position)
	)
	assert_eq(result.error, "")
	assert_eq(_city.owner_id, _b)
	assert_eq(_city.border_progress, 0)
	assert_eq(_state.players[_a].culture, 8, "the total is kept")


func test_a_traded_city_keeps_its_progress() -> void:
	_city.border_progress = 8
	var item: CityItem = CityItem.new()
	item.city_id = _city.id
	item.apply(_state, _rules, _a, _b)
	assert_eq(_city.border_progress, 8)


func test_the_city_screen_says_when_the_border_grows() -> void:
	_city.border_progress = 3
	var text: String = CityScreen.describe_stats(_state, _city, _rules)
	assert_string_contains(text, "Culture +2 a turn")
	assert_string_contains(text, "Borders %d/%d, grows in %d turns" % [
		3, CityRules.border_cost(_state, _rules, _city),
		ceili((CityRules.border_cost(_state, _rules, _city) - 3) / 2.0),
	])


func test_the_city_screen_says_when_there_is_no_land_left() -> void:
	for hex: Vector2i in _state.map.hexes_in_range(_city.position, _rules.city.max_radius):
		if _state.owner_of(hex) == 0:
			_state.claim(hex, _a, _city.id)
	assert_string_contains(
		CityScreen.describe_stats(_state, _city, _rules), "no land left to claim"
	)


func test_the_turn_bar_shows_the_total_and_what_comes_in() -> void:
	_state.players[_a].culture = 12
	var bar: TurnBar = TurnBar.new()
	add_child_autofree(bar)
	bar.show_state(_state, _rules, _a)
	var shown: Array = bar.find_children("*", "Label", true, false).filter(
		func(label: Label) -> bool: return label.visible and label.text.contains("Culture")
	)
	assert_eq(shown.size(), 1)
	if shown.size() == 1:
		assert_eq((shown[0] as Label).text, "Culture 12 (+2 a turn)")


func _next_turn() -> void:
	for player_id: int in [_a, _b]:
		assert_eq(TestTurns.end(_simulation, player_id).error, "")
