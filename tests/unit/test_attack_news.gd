extends GutTest
## Players are told when they are attacked or lose something (issue #133).

const ScriptedAi = preload("res://tests/support/scripted_ai.gd")
const MAIN_SCENE: PackedScene = preload("res://src/ui/main.tscn")
const SETTINGS_PATH: String = "user://test_attack_news.cfg"
const MAP_PATH: String = "user://test_attack_news_map.json"
const NAMES: Dictionary[int, String] = {1: "Ada", 2: "Bob", 3: "Cy"}

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int


func before_each() -> void:
	_rules = TestRules.load()
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G G G G G")
	_state = GameState.new(3)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_a = _state.add_player("Ada").id
	_b = _state.add_player("Bob").id
	_state.diplomacy.declare_war(_a, _b)
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


func after_all() -> void:
	DirAccess.remove_absolute(MAP_PATH)
	DirAccess.remove_absolute(SETTINGS_PATH)


# What the defender is told

func test_a_damaged_unit_is_named() -> void:
	var target: Unit = _add("warrior", _b, _at(5, 4))
	var data: Dictionary = _attack(_add("warrior", _a, _at(4, 4)), target.position)
	assert_eq(data["hit"], {"id": target.id, "unit": "warrior"})
	assert_eq([data["destroyed_units"], data["captured_units"]], [[], []])


func test_a_destroyed_unit_is_listed() -> void:
	var target: Unit = _add("warrior", _b, _at(5, 4))
	target.health = 1
	var data: Dictionary = _attack(_add("warrior", _a, _at(4, 4)), target.position)
	assert_eq(data["destroyed_units"], [{"id": target.id, "unit": "warrior"}])


func test_a_captured_civilian_is_listed() -> void:
	var settler: Unit = _add("settler", _b, _at(5, 4))
	var data: Dictionary = _attack(_add("warrior", _a, _at(4, 4)), settler.position)
	assert_eq(data["captured_units"], [{"id": settler.id, "unit": "settler"}])


func test_a_civilian_taken_with_its_escort_is_listed() -> void:
	var escort: Unit = _add("warrior", _b, _at(5, 4))
	escort.health = 1
	var worker: Unit = _add("worker", _b, escort.position)
	_add("settler", _b, _at(14, 4))
	var data: Dictionary = _attack(_add("warrior", _a, _at(4, 4)), escort.position)
	assert_eq(data["destroyed_units"], [{"id": escort.id, "unit": "warrior"}])
	assert_eq(data["captured_units"], [{"id": worker.id, "unit": "worker"}])


func test_a_damaged_city_is_named() -> void:
	var city: City = CityRules.found(_state, _rules, _b, _at(5, 4))
	var data: Dictionary = _attack(_add("warrior", _a, _at(4, 4)), city.position)
	assert_eq(data["hit"], {"id": city.id, "city": city.name})
	assert_false(data["captured"])


func test_a_captured_city_is_told_with_what_was_lost_in_it() -> void:
	var city: City = CityRules.found(_state, _rules, _b, _at(5, 4))
	city.health = 1
	var guard: Unit = _add("warrior", _b, city.position)
	_add("settler", _b, _at(14, 4))
	var data: Dictionary = _attack(_add("warrior", _a, _at(4, 4)), city.position)
	assert_true(data["captured"])
	assert_eq(data["destroyed_units"], [{"id": guard.id, "unit": "warrior"}])


func test_a_city_firing_tells_the_owner_of_the_unit() -> void:
	var city: City = CityRules.found(_state, _rules, _a, _at(4, 4))
	var target: Unit = _add("warrior", _b, _at(5, 4))
	var result: CommandResult = _simulation.submit(
		CityAttackCommand.create(_a, city.id, target.position)
	)
	assert_eq(result.error, "")
	assert_eq(_combat(result, _b)["hit"], {"id": target.id, "unit": "warrior"})


func test_nobody_else_is_told_what_was_hit() -> void:
	var c: int = _state.add_player("Cy").id
	_add("warrior", c, _at(5, 6))
	var target: Unit = _add("warrior", _b, _at(5, 4))
	var attacker: Unit = _add("warrior", _a, _at(4, 4))
	var result: CommandResult = _simulation.submit(
		AttackCommand.create(_a, attacker.id, target.position)
	)
	for player: int in [_a, c]:
		for key: String in ["hit", "destroyed_units", "captured_units"]:
			assert_false(_combat(result, player).has(key), "%d %s" % [player, key])


# How it is worded

func test_one_attack_names_what_was_hit_and_by_whom() -> void:
	assert_eq(_say([_report(1, {"id": 7, "unit": "warrior"}, 23)]),
			"Ada attacked your Warrior (23 damage)")
	assert_eq(_say([_report(1, {"id": 7, "city": "London"}, 12)]),
			"Ada attacked London (12 damage)")


func test_one_attack_with_losses_says_what_was_lost() -> void:
	var report: Dictionary = _report(1, {"id": 7, "city": "London"}, 30)
	report["captured"] = true
	report["destroyed_units"] = [{"id": 8, "unit": "archer"}]
	assert_eq(_say([report]), "Ada attacked: you lost London and an Archer")


func test_several_attacks_are_summed_up() -> void:
	var first: Dictionary = _report(1, {"id": 7, "unit": "warrior"}, 40)
	first["destroyed_units"] = [{"id": 7, "unit": "warrior"}]
	var second: Dictionary = _report(1, {"id": 8, "unit": "warrior"}, 40)
	second["destroyed_units"] = [{"id": 8, "unit": "warrior"}]
	second["captured_units"] = [{"id": 9, "unit": "worker"}]
	var third: Dictionary = _report(1, {"id": 10, "unit": "archer"}, 5)
	var again: Dictionary = _report(1, {"id": 10, "unit": "archer"}, 5)
	assert_eq(_say([first, second, third, again]),
			"Ada attacked you 4 times: you lost Warrior x2 and a Worker. Also hit: an Archer")


func test_several_attacks_without_losses_name_what_was_hit() -> void:
	assert_eq(_say([
		_report(1, {"id": 7, "city": "London"}, 5), _report(1, {"id": 8, "unit": "warrior"}, 5),
	]), "Ada attacked you 2 times: hit London and a Warrior")


func test_each_attacker_is_told_apart() -> void:
	assert_eq(_say([
		_report(1, {"id": 7, "unit": "warrior"}, 5), _report(3, {"id": 7, "unit": "warrior"}, 6),
	]), "Ada attacked your Warrior (5 damage). Cy attacked your Warrior (6 damage)")


# Starving

func test_a_city_losing_a_citizen_to_hunger_tells_its_owner() -> void:
	var city: City = CityRules.found(_state, _rules, _a, _at(4, 4))
	_rules.city.food_per_citizen = 50
	city.population = 2
	var events: Array[GameEvent] = CityRules.process_turn(_state, _rules, city)
	assert_eq(city.population, 1)
	var starved: Array = events.filter(
		func(event: GameEvent) -> bool: return event.type == "city_starved"
	)
	assert_eq(starved.size(), 1)
	assert_eq([starved[0].audience, starved[0].data["city"]], [_a, city.name])
	events = CityRules.process_turn(_state, _rules, city)
	assert_eq(events.filter(
		func(event: GameEvent) -> bool: return event.type == "city_starved"
	).size(), 0, "nobody left to lose")


# On screen

func test_in_hotseat_the_news_waits_for_the_defenders_turn() -> void:
	for solid: bool in [false, true]:
		var main: Node = _main(["Ada", "Bob"], [], solid)
		_dismiss(main)
		var state: GameState = _state_of(main)
		var target: Unit = _place(main, "warrior", 2, _at(5, 4))
		var first: Unit = _place(main, "warrior", 1, _at(4, 4))
		var second: Unit = _place(main, "warrior", 1, _at(6, 4))
		_start_war(main, 1, 2)
		var session: LocalSession = main.get("_session")
		session.submit(AttackCommand.create(1, first.id, target.position))
		session.submit(AttackCommand.create(1, second.id, target.position))
		assert_eq(state.get_entity(target.id), target, "still standing")
		assert_false(_message(main).contains("attacked"), "not for Ada")

		TestTurns.press_end(main)
		_dismiss(main)

		assert_string_contains(_message(main), "Ada attacked you 2 times: hit a Warrior")


func test_attacks_in_the_computers_turn_are_summed_up() -> void:
	var main: Node = _main(["Ada", "Bot"], [2])
	_dismiss(main)
	var target: Unit = _place(main, "warrior", 1, _at(5, 4))
	_place(main, "warrior", 2, _at(4, 4))
	_place(main, "warrior", 2, _at(6, 4))
	_start_war(main, 1, 2)
	_attack_with_everything(main, 2, target.position)

	TestTurns.press_end(main)
	await _turn_two(main)

	assert_string_contains(_message(main), "Bot attacked you 2 times: hit a Warrior")


func test_the_last_human_of_a_round_is_still_told_at_their_next_turn() -> void:
	var main: Node = _main(["Ada", "Cy", "Bot"], [3])
	_dismiss(main)
	var target: Unit = _place(main, "warrior", 2, _at(5, 4))
	_place(main, "warrior", 1, _at(12, 8))
	_place(main, "warrior", 3, _at(4, 4))
	_start_war(main, 2, 3)
	_attack_with_everything(main, 3, target.position)
	TestTurns.press_end(main)
	_dismiss(main)
	TestTurns.press_end(main)
	await _turn_two(main)

	_dismiss(main)
	assert_false(_message(main).contains("attacked"), "Ada was not attacked")
	TestTurns.press_end(main)
	_dismiss(main)

	assert_string_contains(_message(main), "Bot attacked your Warrior")


func test_old_news_is_gone_after_the_next_action() -> void:
	var main: Node = _main(["Ada", "Bot"], [2])
	_dismiss(main)
	var target: Unit = _place(main, "warrior", 1, _at(5, 4))
	_place(main, "warrior", 2, _at(4, 4))
	_start_war(main, 1, 2)
	_attack_with_everything(main, 2, target.position)
	TestTurns.press_end(main)
	await _turn_two(main)
	assert_string_contains(_message(main), "attacked")

	(main.get("_session") as LocalSession).submit(
		SetOrderCommand.create(1, target.id, Unit.Order.SKIP)
	)

	assert_false(_message(main).contains("attacked"))


func test_a_long_message_wraps_above_the_forecast() -> void:
	var main: Node = _main(["Ada", "Bot"], [2])
	var label: Label = main.get_node("Hud/Error")
	var forecast: Label = main.get_node("Hud/Forecast")
	label.text = "Ada attacked you 12 times: you lost London, Paris and Warrior x6. ".repeat(3)
	await wait_process_frames(3)
	assert_gt(label.get_line_count(), 1)
	assert_gte(forecast.position.y, label.position.y + label.get_minimum_size().y)


# Helpers

func _add(type_id: String, owner: int, hex: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, hex)
	_state.add_entity(unit)
	return unit


func _attack(attacker: Unit, hex: Vector2i) -> Dictionary:
	var result: CommandResult = _simulation.submit(
		AttackCommand.create(attacker.owner_id, attacker.id, hex)
	)
	assert_eq(result.error, "")
	return _combat(result, _b)


## The data of the combat event this player was sent.
func _combat(result: CommandResult, player: int) -> Dictionary:
	for event: GameEvent in result.events:
		if event.type == "combat" and event.audience == player:
			return event.data
	fail_test("No combat event for %d" % player)
	return {}


func _report(attacker: int, hit: Dictionary, dealt: int) -> Dictionary:
	return {
		"attacker": attacker, "hit": hit, "dealt": dealt, "captured": false,
		"destroyed_units": [], "captured_units": [],
	}


func _say(reports: Array) -> String:
	var typed: Array[Dictionary] = []
	typed.assign(reports)
	return AttackReport.summarize(typed, _rules, NAMES)


## The main screen of a new game, with every unit taken off the map.
func _main(names: Array, ai_seats: Array, solid: bool = false) -> Node:
	DirAccess.remove_absolute(SETTINGS_PATH)
	UserSettings.new(SETTINGS_PATH).set_on(UserSettings.VIEW_3D, solid)
	var main: Node = MAIN_SCENE.instantiate()
	main.set("settings_path", SETTINGS_PATH)
	main.set("data_dir", TestRules.DIR)
	main.set("mods_dir", "")
	add_child_autofree(main)
	if names.size() > 2:
		_use_a_map_for_three(main)
	var typed_names: Array[String] = []
	typed_names.assign(names)
	var seats: Array[int] = []
	seats.assign(ai_seats)
	main.call("start_game", typed_names, seats)
	var state: GameState = _state_of(main)
	for id: int in state.entities.keys():
		state.remove_entity(id)
	return main


## The usual maps have room for two.
func _use_a_map_for_three(main: Node) -> void:
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G G G G G")
	var file: FileAccess = FileAccess.open(MAP_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows,
		"starts": [[0, 0], [8, 4], [15, 8]],
	}))
	file.close()
	var rules: Ruleset = main.get("_rules")
	rules.setup = rules.setup.duplicate(true)
	rules.setup.map_path = MAP_PATH


func _state_of(main: Node) -> GameState:
	return main.get("_session").get("_simulation").state


func _place(main: Node, type_id: String, owner: int, hex: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, hex)
	_state_of(main).add_entity(unit)
	return unit


func _start_war(main: Node, first: int, second: int) -> void:
	_state_of(main).diplomacy.declare_war(first, second)
	var simulation: Simulation = main.get("_session").get("_simulation")
	for player: int in simulation.state.players:
		Visibility.reveal(simulation.state, simulation.rules, player)
	main.call("_refresh")


func _attack_with_everything(main: Node, attacker: int, hex: Vector2i) -> void:
	var ai: ScriptedAi = ScriptedAi.new()
	ai.script_commands = func(view: GameState, player_id: int) -> Array:
		var commands: Array = []
		for entity: SimEntity in view.entities.values():
			var unit: Unit = entity as Unit
			if player_id == attacker and unit != null and unit.owner_id == attacker \
					and unit.moves_left > 0:
				commands.append(AttackCommand.create(attacker, unit.id, hex))
		return commands
	(main.get("_session") as LocalSession).ai = ai


func _dismiss(main: Node) -> void:
	var handover: HandoverScreen = main.get_node("Hud/Handover")
	if handover.visible:
		handover.dismiss()


func _message(main: Node) -> String:
	return (main.get_node("Hud/Error") as Label).text


func _turn_two(main: Node) -> void:
	var state: GameState = _state_of(main)
	await wait_until(func() -> bool: return state.turn == 2, 5.0)


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
