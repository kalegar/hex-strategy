extends GutTest
## Production saved separately for each queued item (issue #90).

const SAVE_PATH: String = "user://test_progress_save.json"

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int
var _city: City


func before_each() -> void:
	_rules = TestRules.load()
	_rules.city.stale_after_turns = 5
	_rules.city.stale_loss = 1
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
	DirAccess.remove_absolute(SAVE_PATH)


# Separate progress


func test_only_the_first_item_gains_production() -> void:
	_set_queue(["settler", "warrior"])
	_run_turn()
	assert_eq([_saved("settler"), _saved("warrior")], [3, 0])


func test_moving_another_item_first_does_not_hand_it_the_production() -> void:
	_set_queue(["settler"])
	_city.saved_production["settler"] = 17
	_set_queue(["warrior", "settler"])
	assert_eq(_city.production_stored, 0)
	_run_turn()
	assert_eq([_saved("warrior"), _saved("settler")], [3, 17])


func test_a_removed_item_keeps_its_production() -> void:
	_set_queue(["settler"])
	_run_turn()
	_set_queue(["warrior"])
	_set_queue(["settler"])
	assert_eq(_city.production_stored, 3)


func test_a_finished_item_is_forgotten_and_the_excess_goes_to_the_next() -> void:
	_set_queue(["scout", "warrior"])
	_city.saved_production["scout"] = 11
	_city.saved_production["warrior"] = 4
	_run_turn()
	assert_eq(_saved("scout"), 0)
	assert_eq(_saved("warrior"), 6, "its own 4 and 2 over")


func test_the_second_of_a_kind_starts_when_the_first_is_done() -> void:
	_set_queue(["scout", "scout"])
	_city.saved_production["scout"] = 11
	_run_turn()
	assert_eq(_city.queue, ["scout"] as Array[String])
	assert_eq(_city.production_stored, 2)


func test_excess_with_nothing_next_goes_to_what_is_built_next() -> void:
	_set_queue(["scout"])
	_city.saved_production["scout"] = 11
	_run_turn()
	_set_queue(["warrior"])
	_run_turn()
	assert_eq(_saved("warrior"), 5)


func test_buying_a_building_forgets_its_production() -> void:
	_set_queue(["granary", "warrior"])
	_city.saved_production["granary"] = 12
	_city.saved_production["warrior"] = 4
	_state.players[_a].gold = 500
	assert_eq(_simulation.submit(BuyBuildingCommand.create(_a, _city.id, "granary")).error, "")
	assert_eq([_saved("granary"), _saved("warrior")], [0, 4])


func test_a_captured_city_loses_all_of_it() -> void:
	_set_queue(["settler"])
	_city.saved_production["settler"] = 7
	_city.saved_production["warrior"] = 4
	_city.idle_turns["warrior"] = 2
	_city.overflow = 2
	_city.health = 1
	_state.diplomacy.declare_war(_a, _b)
	var attacker: Unit = Unit.create(
		_rules.units["warrior"], _b, _city.position + Vector2i(1, 0)
	)
	_state.add_entity(attacker)
	_state.turns.finish(_a)
	_state.turns.start([[_b]])
	assert_eq(_simulation.submit(AttackCommand.create(_b, attacker.id, _city.position)).error, "")
	assert_eq(_city.owner_id, _b)
	assert_eq([_city.saved_production, _city.idle_turns, _city.overflow], [{}, {}, 0])


# Stale items


func test_an_item_left_more_than_five_turns_loses_one_a_turn() -> void:
	_set_queue(["warrior"])
	_city.saved_production["settler"] = 10
	for turn: int in 5:
		_run_turn()
	assert_eq(_saved("settler"), 10)
	_run_turn()
	assert_eq(_saved("settler"), 9)
	_run_turn()
	assert_eq(_saved("settler"), 8)


func test_items_waiting_in_the_queue_go_stale_too() -> void:
	_set_queue(["settler", "warrior"])
	_city.saved_production["warrior"] = 10
	for turn: int in 6:
		_run_turn()
	assert_eq(_saved("warrior"), 9)


func test_an_empty_queue_does_not_keep_items_fresh() -> void:
	_city.saved_production["settler"] = 10
	for turn: int in 6:
		_run_turn()
	assert_eq(_saved("settler"), 9)


func test_a_turn_at_the_front_starts_the_count_again() -> void:
	_set_queue(["warrior"])
	_city.saved_production["settler"] = 10
	for turn: int in 4:
		_run_turn()
	_set_queue(["settler"])
	_run_turn()
	_set_queue(["warrior"])
	for turn: int in 5:
		_run_turn()
	assert_eq(_saved("settler"), 13)


func test_reordering_within_a_turn_does_not_start_the_count_again() -> void:
	_set_queue(["warrior"])
	_city.saved_production["settler"] = 10
	for turn: int in 5:
		_run_turn()
	_set_queue(["settler"])
	_set_queue(["warrior"])
	_run_turn()
	assert_eq(_saved("settler"), 9)


func test_nothing_goes_below_zero() -> void:
	_city.saved_production["settler"] = 1
	for turn: int in 8:
		_run_turn()
	assert_eq([_city.saved_production, _city.idle_turns], [{}, {}])


func test_the_stale_numbers_come_from_data() -> void:
	var rules: Ruleset = Ruleset.load_default()
	assert_eq([rules.city.stale_after_turns, rules.city.stale_loss], [5, 1])
	_rules.city.stale_after_turns = 1
	_rules.city.stale_loss = 4
	_city.saved_production["settler"] = 10
	_run_turn()
	_run_turn()
	assert_eq(_saved("settler"), 6)


# The City Screen


func test_the_city_screen_shows_each_items_production_and_turns() -> void:
	_set_queue(["warrior", "settler"])
	_city.saved_production["warrior"] = 6
	_city.saved_production["settler"] = 9
	var warrior: int = _rules.item_cost("warrior")
	var settler: int = _rules.item_cost("settler")
	var shown: String = _screen_text()
	assert_string_contains(shown, "1. Warrior 6/%d, %d turns" % [warrior, ceili((warrior - 6) / 3.0)])
	assert_string_contains(shown, "2. Settler 9/%d, %d turns" % [settler, ceili((settler - 9) / 3.0)])


func test_the_city_screen_counts_saved_production_for_a_removed_item() -> void:
	var cost: int = _rules.item_cost("settler")
	_city.saved_production["settler"] = cost - 3
	assert_string_contains(_screen_text(), "Settler (%d, 1 turn)" % cost)


func test_the_city_screen_says_what_is_going_stale() -> void:
	_set_queue(["settler", "warrior"])
	_city.saved_production["warrior"] = 10
	assert_false(_screen_text().contains("losing"))
	for turn: int in 5:
		_run_turn()
	assert_string_contains(_screen_text(), "losing 1 a turn")


# Saving


func test_progress_is_saved_and_loaded() -> void:
	_set_queue(["warrior", "settler"])
	_city.saved_production["settler"] = 9
	_city.idle_turns["settler"] = 3
	_city.overflow = 2
	assert_eq(SaveGame.write(SAVE_PATH, _state), "")
	var loaded: SaveGame.Result = SaveGame.read(SAVE_PATH, _rules, GameTypes.entities())
	assert_eq(loaded.error, "")
	assert_eq(loaded.state.to_dict(), _state.to_dict())


func test_a_save_from_before_gives_its_production_to_the_first_item() -> void:
	_set_queue(["warrior", "settler"])
	var loaded: City = _load_old(7)
	assert_eq(loaded.saved_production, {"warrior": 7} as Dictionary[String, int])


func test_a_save_from_before_keeps_production_with_an_empty_queue() -> void:
	var loaded: City = _load_old(7)
	assert_eq([loaded.saved_production, loaded.overflow], [{}, 7])


func test_a_damaged_save_is_refused() -> void:
	for bad: Variant in [{"dragon": 3}, {"warrior": "lots"}, {"warrior": -1}, 5]:
		var data: Dictionary = _state.to_dict()
		_city_data(data)["saved_production"] = bad
		assert_eq(_read(SaveGame.VERSION, data).state, null, str(bad))


func test_other_players_do_not_see_any_of_it() -> void:
	_city.saved_production["warrior"] = 7
	_city.idle_turns["warrior"] = 2
	_city.overflow = 2
	var copy: City = _city.public_copy()
	assert_eq([copy.saved_production, copy.idle_turns, copy.overflow], [{}, {}, 0])


# Helpers


func _set_queue(items: Array) -> void:
	var queue: Array[String] = []
	queue.assign(items)
	assert_eq(_simulation.submit(SetProductionCommand.create(_a, _city.id, queue)).error, "")


## One turn of the city, which makes 3 production.
func _run_turn() -> void:
	_city.population = 1
	_city.food_stored = 0
	_city.worked.clear()
	CityRules.process_turn(_state, _rules, _city)


func _saved(item: String) -> int:
	return _city.saved_production.get(item, 0)


func _screen_text() -> String:
	var screen: CityScreen = add_child_autofree(CityScreen.new())
	screen.show_city(_state, _city, _rules)
	var texts: PackedStringArray = []
	for node: Node in screen.find_children("*", "Control", true, false):
		if node is Label or node is Button:
			texts.append(node.get("text"))
	return "\n".join(texts)


func _city_data(data: Dictionary) -> Dictionary:
	var found: Array = (data["entities"] as Array).filter(
		func(entity: Dictionary) -> bool: return entity["type"] == "city"
	)
	return found[0]["data"]


## The city as loaded from a version 4 save, which had one pool of production.
func _load_old(stored: int) -> City:
	var data: Dictionary = _state.to_dict()
	var city: Dictionary = _city_data(data)
	for key: String in ["saved_production", "idle_turns", "overflow"]:
		city.erase(key)
	city["production_stored"] = stored
	var result: SaveGame.Result = _read(4, data)
	assert_eq(result.error, "")
	return result.state.get_entity(_city.id) as City


func _read(version: int, data: Dictionary) -> SaveGame.Result:
	var file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(
		{"format": SaveGame.FORMAT, "version": version, "state": data}
	))
	file.close()
	return SaveGame.read(SAVE_PATH, _rules, GameTypes.entities())
