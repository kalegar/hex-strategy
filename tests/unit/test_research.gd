extends GutTest
## Science and technologies (issue #79).
##
## The technologies and the Library are made here, so that editing the game's tree
## does not break these tests.

const MAIN_SCENE: PackedScene = preload("res://src/ui/main.tscn")
const SETTINGS_PATH: String = "user://test_research.cfg"
const MODS: String = "user://test_research_mods/"
const SAVE_PATH: String = "user://test_research_save.json"

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int
var _city: City


func before_each() -> void:
	_rules = TestRules.load()
	_add_tree(_rules)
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


func after_all() -> void:
	DirAccess.remove_absolute(SETTINGS_PATH)
	DirAccess.remove_absolute(SAVE_PATH)
	DirAccess.remove_absolute(MODS + "lore/technologies/alchemy.json")
	DirAccess.remove_absolute(MODS + "lore/technologies")
	DirAccess.remove_absolute(MODS + "lore")
	DirAccess.remove_absolute(MODS)


# Science

func test_each_city_makes_science() -> void:
	assert_eq(Research.city_science(_rules, _city), 3)
	assert_eq(Research.income(_state, _rules, _a), 3)
	CityRules.found(_state, _rules, _a, Hex.from_offset(Vector2i(10, 4)))
	assert_eq(Research.income(_state, _rules, _a), 6)
	assert_eq(Research.income(_state, _rules, _b), 0)


func test_a_library_adds_science_in_its_city() -> void:
	_city.buildings.append("library")
	assert_eq(Research.city_science(_rules, _city), 5)


func test_both_amounts_come_from_the_games_data() -> void:
	var rules: Ruleset = Ruleset.load_default()
	assert_eq(rules.problems, [] as Array[String])
	assert_eq(rules.city.science, 3)
	assert_eq(rules.buildings["library"].science, 2)
	assert_string_contains(CityScreen.describe_effects(rules.buildings["library"]), "+2 science")
	assert_string_contains(CityScreen.describe_stats(_state, _city, _rules), "Science 3 a turn")


# Technologies

func test_the_game_has_technologies_where_later_ones_cost_more() -> void:
	var rules: Ruleset = Ruleset.load_default()
	assert_false(rules.technologies.is_empty())
	for id: String in rules.technologies:
		var technology: TechnologyType = rules.technologies[id]
		for needed: String in technology.requires:
			assert_gt(technology.cost, rules.technologies[needed].cost, "%s after %s" % [id, needed])


func test_a_mod_can_add_a_technology() -> void:
	_write_mod({"id": "alchemy", "name": "Alchemy", "cost": 90, "requires": ["writing"]})
	var rules: Ruleset = Ruleset.load_from(Ruleset.DIR, MODS)
	assert_eq(rules.problems, [] as Array[String])
	assert_eq(rules.technologies["alchemy"].cost, 90)
	assert_eq(rules.technologies["alchemy"].requires, ["writing"] as Array[String])


func test_bad_technologies_are_reported() -> void:
	_rules.technologies["masonry"].requires.assign(["moat"])
	assert_string_contains("\n".join(_rules.check()), "moat")
	_rules.technologies["masonry"].requires.assign(["mining"])
	_rules.technologies["mining"].requires.assign(["masonry"])
	assert_string_contains("\n".join(_rules.check()), "lead back")
	_rules.technologies["mining"].requires.clear()
	_rules.technologies["mining"].cost = 0
	assert_string_contains("\n".join(_rules.check()), "cost")


func test_a_technology_can_be_chosen_only_with_a_city() -> void:
	assert_ne(_research(_b, "mining"), "")
	assert_eq(_research(_a, "mining"), "")
	assert_eq(Research.current(_state, _a), "mining")


func test_science_is_added_to_the_current_technology_each_turn() -> void:
	_research(_a, "mining")
	_next_turn()
	assert_eq(Research.progress(_state, _a, "mining"), 3)
	_next_turn()
	assert_eq(Research.progress(_state, _a, "mining"), 6)


func test_a_technology_that_reaches_its_cost_is_researched_as_the_turn_starts() -> void:
	_rules.technologies["mining"].cost = 6
	_research(_a, "mining")
	_next_turn()
	assert_does_not_have(_state.players[_a].researched, "mining")
	var events: Array[GameEvent] = _next_turn()
	assert_has(_state.players[_a].researched, "mining")
	assert_eq(Research.current(_state, _a), "")
	var told: Array[GameEvent] = events.filter(
		func(event: GameEvent) -> bool: return event.type == "technology_researched"
	)
	assert_eq(told.size(), 1)
	assert_eq(told[0].audience, _a)
	assert_eq(told[0].data["technology_id"], "mining")


func test_science_beyond_the_cost_carries_over() -> void:
	_rules.technologies["mining"].cost = 4
	_research(_a, "mining")
	_next_turn()
	_next_turn()
	# 6 earned, 4 spent.
	_research(_a, "writing")
	assert_eq(Research.progress(_state, _a, "writing"), 2)
	_next_turn()
	assert_eq(Research.progress(_state, _a, "writing"), 5)


func test_science_earned_with_nothing_chosen_carries_over() -> void:
	_next_turn()
	_next_turn()
	_research(_a, "writing")
	assert_eq(Research.progress(_state, _a, "writing"), 6)


func test_switching_keeps_each_technologys_points() -> void:
	_research(_a, "mining")
	_next_turn()
	_research(_a, "writing")
	assert_eq(Research.progress(_state, _a, "writing"), 0)
	_next_turn()
	_research(_a, "mining")
	assert_eq(Research.progress(_state, _a, "mining"), 3)
	assert_eq(Research.progress(_state, _a, "writing"), 3)


func test_changing_ones_mind_before_the_turn_ends_loses_no_carried_science() -> void:
	_next_turn()
	_research(_a, "mining")
	_research(_a, "writing")
	assert_eq(Research.progress(_state, _a, "writing"), 3)
	assert_eq(Research.progress(_state, _a, "mining"), 0)


func test_turns_left() -> void:
	_research(_a, "mining")
	assert_eq(Research.turns_left(_state, _rules, _a, "mining"), 10)
	_next_turn()
	assert_eq(Research.turns_left(_state, _rules, _a, "mining"), 9)


# Choosing

func test_the_turn_cannot_end_until_something_is_chosen() -> void:
	_city.queue.assign(["warrior"])
	assert_true(Research.needs_choice(_state, _rules, _a))
	assert_string_contains(_end(_a).error, "research")
	_research(_a, "mining")
	assert_eq(_end(_a).error, "")


func test_nothing_is_asked_of_a_player_without_a_city() -> void:
	assert_false(Research.needs_choice(_state, _rules, _b))
	assert_eq(_end(_b).error, "")


func test_nothing_is_asked_once_everything_is_researched() -> void:
	_city.queue.assign(["warrior"])
	_state.players[_a].researched.assign(_rules.technologies.keys())
	assert_false(Research.needs_choice(_state, _rules, _a))
	assert_eq(_end(_a).error, "")


func test_choosing_past_prerequisites_queues_the_path_cheapest_first() -> void:
	_rules.technologies["writing"].cost = 20
	_research(_a, "engineering")
	assert_eq(
		_state.players[_a].research_queue,
		["writing", "mining", "roads", "currency", "masonry", "engineering"] as Array[String]
	)


func test_the_queue_is_researched_in_order_without_asking_again() -> void:
	_rules.technologies["mining"].cost = 4
	_research(_a, "masonry")
	_next_turn()
	_next_turn()
	assert_has(_state.players[_a].researched, "mining")
	assert_eq(Research.current(_state, _a), "masonry")
	assert_eq(Research.progress(_state, _a, "masonry"), 2, "the excess went on")
	assert_false(Research.needs_choice(_state, _rules, _a))


func test_what_is_already_researched_is_not_queued() -> void:
	_state.players[_a].researched.assign(["mining"])
	_research(_a, "masonry")
	assert_eq(_state.players[_a].research_queue, ["masonry"] as Array[String])


func test_choosing_something_else_replaces_the_queue() -> void:
	_research(_a, "engineering")
	_research(_a, "writing")
	assert_eq(_state.players[_a].research_queue, ["writing"] as Array[String])


func test_the_rules_reject_invalid_choices() -> void:
	assert_ne(_research(_a, "alchemy"), "", "no such technology")
	_state.players[_a].researched.assign(["mining"])
	assert_ne(_research(_a, "mining"), "", "already researched")
	assert_eq(_state.players[_a].research_queue, [] as Array[String])


func test_the_command_survives_being_sent() -> void:
	var data: Dictionary = ResearchCommand.create(_a, "mining").to_dict()
	assert_eq(_simulation.submit_data(data).error, "")
	assert_eq(Research.current(_state, _a), "mining")


# Privacy and saving

func test_a_view_does_not_reveal_others_research() -> void:
	_state.diplomacy.meet(_a, _b)
	_research(_a, "masonry")
	_next_turn()
	_state.players[_a].researched.assign(["archery"])
	_state.players[_a].science_stored = 4
	var session: LocalSession = LocalSession.new(_simulation, GameTypes.entities())
	var theirs: PlayerState = session.get_view(_b).players[_a]
	assert_eq(theirs.researched, [] as Array[String])
	assert_eq(theirs.research_queue, [] as Array[String])
	assert_eq(theirs.research_points.size(), 0)
	assert_eq(theirs.science_stored, 0)
	var mine: PlayerState = session.get_view(_a).players[_a]
	assert_eq(mine.research_queue, ["mining", "masonry"] as Array[String])
	assert_eq(mine.science_stored, 4)


func test_research_is_saved_and_loaded() -> void:
	_research(_a, "masonry")
	_next_turn()
	var player: PlayerState = _state.players[_a]
	player.researched.assign(["archery"])
	player.science_stored = 4
	assert_eq(SaveGame.write(SAVE_PATH, _state), "")
	var result: SaveGame.Result = SaveGame.read(SAVE_PATH, _rules, GameTypes.entities())
	assert_eq(result.error, "")
	if result.state == null:
		return
	var loaded: PlayerState = result.state.players[_a]
	assert_eq(loaded.researched, player.researched)
	assert_eq(loaded.research_queue, player.research_queue)
	assert_eq(loaded.research_points, player.research_points)
	assert_eq(loaded.science_stored, 4)


func test_a_save_naming_an_unknown_technology_is_refused() -> void:
	_state.players[_a].research_queue.assign(["alchemy"])
	SaveGame.write(SAVE_PATH, _state)
	assert_ne(SaveGame.read(SAVE_PATH, _rules, GameTypes.entities()).error, "")


# The screen

func test_the_turn_bar_shows_the_current_research() -> void:
	var bar: TurnBar = add_child_autofree(TurnBar.new())
	bar.show_state(_state, _rules, _a)
	assert_string_contains(_labels(bar), "Science +3 a turn")
	_research(_a, "mining")
	_next_turn()
	bar.show_state(_state, _rules, _a)
	var text: String = _labels(bar)
	for part: String in ["Mining", "3/30", "+3 a turn", "9 turns"]:
		assert_string_contains(text, part)


func test_the_list_shows_every_technology_and_chooses_one() -> void:
	var screen: ResearchScreen = add_child_autofree(ResearchScreen.new())
	screen.hide()
	watch_signals(screen)
	_state.players[_a].researched.assign(["archery"])
	screen.open_for(_state, _rules, _a)
	await wait_process_frames(1)
	assert_true(screen.visible)
	assert_true(_button(screen, "Archery").disabled, "already researched")
	assert_string_contains(_button(screen, "Masonry").text, "Mining")
	_button(screen, "Mining").pressed.emit()
	assert_signal_emitted_with_parameters(screen, "research_chosen", ["mining"])


func test_the_end_turn_button_asks_for_research() -> void:
	var main: Node = MAIN_SCENE.instantiate()
	DirAccess.remove_absolute(SETTINGS_PATH)
	main.set("settings_path", SETTINGS_PATH)
	main.set("data_dir", TestRules.DIR)
	main.set("mods_dir", "")
	add_child_autofree(main)
	_add_tree(main.get("_rules"))
	main.start_game()
	(main.get_node("Hud/Handover") as HandoverScreen).dismiss()
	var selection: SelectionController = main.get("_selection")
	var view: GameState = main.get("_view")
	var viewer: int = main.get("_viewer_id")
	var settler: Unit = Orders.waiting_unit(view, viewer)
	while settler.type_id != "settler":
		selection.select_entity(settler.id)
		selection.give_order(Unit.Order.SKIP)
		settler = Orders.waiting_unit(main.get("_view"), viewer)
	selection.select_entity(settler.id)
	selection.found_city()
	view = main.get("_view")
	selection.set_queue(Orders.waiting_city(view, viewer).id, ["warrior"] as Array[String])

	var bar: TurnBar = main.get_node("Hud/TurnBar")
	var screen: ResearchScreen = main.get_node("Hud/Research")
	assert_false(screen.visible)
	assert_not_null(_button(bar, "Choose research"))
	bar.end_turn_pressed.emit()
	assert_true(screen.visible)
	await wait_process_frames(1)
	_button(screen, "Mining").pressed.emit()
	assert_false(screen.visible)
	assert_eq(Research.current(main.get("_view"), viewer), "mining")
	assert_null(_button(bar, "Choose research"))
	# The taller turn bar stays clear of the City Screen.
	var city_screen: CityScreen = main.get_node("Hud/CityScreen")
	for entity: SimEntity in (main.get("_view") as GameState).entities.values():
		if entity is City:
			selection.select_entity(entity.id)
	await wait_process_frames(2)
	assert_true(city_screen.visible)
	assert_lte(city_screen.get_global_rect().end.y, bar.get_global_rect().position.y)


# Helpers

func _add_tree(rules: Ruleset) -> void:
	rules.technologies.clear()
	_add_technology(rules, "mining", "Mining", 30, [])
	_add_technology(rules, "archery", "Archery", 30, [])
	_add_technology(rules, "roads", "Roads", 30, [])
	_add_technology(rules, "writing", "Writing", 30, [])
	_add_technology(rules, "masonry", "Masonry", 60, ["mining"])
	_add_technology(rules, "currency", "Currency", 60, ["roads", "writing"])
	_add_technology(rules, "engineering", "Engineering", 120, ["masonry", "currency"])
	var library: BuildingType = BuildingType.new()
	library.id = "library"
	library.name = "Library"
	library.cost = 30
	library.science = 2
	rules.buildings["library"] = library


func _add_technology(
	rules: Ruleset, id: String, title: String, cost: int, requires: Array
) -> void:
	var technology: TechnologyType = TechnologyType.new()
	technology.id = id
	technology.name = title
	technology.cost = cost
	technology.requires.assign(requires)
	rules.technologies[id] = technology


func _research(player_id: int, id: String) -> String:
	return _simulation.submit(ResearchCommand.create(player_id, id)).error


func _end(player_id: int) -> CommandResult:
	for unit: Unit in Economy.military_units(_state, _rules, player_id):
		unit.order = Unit.Order.SLEEP
	return _simulation.submit(EndTurnCommand.create(player_id))


## Ends a turn for both players, leaving the city's production and any choice of
## research as they were. Returns the events of the last command.
func _next_turn() -> Array[GameEvent]:
	_city.queue.assign(["warrior"])
	_city.production_stored = 0
	var turn: int = _state.turn
	var events: Array[GameEvent] = []
	var player: PlayerState = _state.players[_a]
	var idle: bool = player.research_queue.is_empty()
	# Stands in for a choice without one being made: nothing can be put into it.
	var held: Array[String] = []
	if idle:
		held.assign(player.researched)
		player.researched.assign(_rules.technologies.keys())
	while _state.turn == turn:
		for player_id: int in _state.living_player_ids():
			var result: CommandResult = TestTurns.end(_simulation, player_id)
			assert_eq(result.error, "")
			events = result.events
			if not result.is_ok():
				return events
	if idle:
		player.researched.assign(held)
	return events


func _write_mod(data: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(MODS + "lore/technologies")
	var file: FileAccess = FileAccess.open(
		MODS + "lore/technologies/%s.json" % data["id"], FileAccess.WRITE
	)
	file.store_string(JSON.stringify(data))


func _labels(node: Node) -> String:
	var lines: PackedStringArray = []
	for child: Node in node.find_children("*", "Label", true, false):
		lines.append((child as Label).text)
	return "\n".join(lines)


## The first button whose text starts like this, or null.
func _button(node: Node, prefix: String) -> Button:
	for child: Node in node.find_children("*", "Button", true, false):
		if not child.is_queued_for_deletion() and (child as Button).text.begins_with(prefix):
			return child as Button
	return null
