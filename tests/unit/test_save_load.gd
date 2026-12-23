extends GutTest

const MAIN_SCENE: PackedScene = preload("res://src/ui/main.tscn")
const DIR: String = "user://test_saves"
const SETTINGS_PATH: String = "user://test_save_settings.cfg"

var _rules: Ruleset


func before_all() -> void:
	_rules = TestRules.load()


func before_each() -> void:
	_clear()


func after_all() -> void:
	_clear()


func test_a_game_in_progress_survives_a_save() -> void:
	var simulation: Simulation = _busy_game()
	var path: String = SaveGame.path_for(DIR, "one")
	assert_eq(SaveGame.write(path, simulation.state), "")
	var loaded: SaveGame.Result = SaveGame.read(path, _rules, GameTypes.entities())
	assert_eq(loaded.error, "")
	assert_eq(loaded.state.to_dict(), simulation.state.to_dict())


func test_a_loaded_game_plays_out_the_same() -> void:
	var original: Simulation = _busy_game()
	var path: String = SaveGame.path_for(DIR, "one")
	SaveGame.write(path, original.state)
	var copy: Simulation = Simulation.new(
		SaveGame.read(path, _rules, GameTypes.entities()).state, GameTypes.commands(), original.rules
	)
	# The fight draws on the random generator, and the turn on everything else.
	var a: int = original.state.living_player_ids()[0]
	var attacker: Unit = _unit(original.state, a, "warrior")
	var target: Vector2i = Combat.targets(original.state, _rules, attacker)[0]
	for simulation: Simulation in [original, copy]:
		assert_true(simulation.submit(AttackCommand.create(a, attacker.id, target)).is_ok())
		for player: int in simulation.state.living_player_ids():
			TestTurns.end(simulation, player)
	assert_eq(copy.state.to_dict(), original.state.to_dict())


func test_saving_again_replaces_the_save() -> void:
	var simulation: Simulation = _busy_game()
	var path: String = SaveGame.path_for(DIR, "one")
	SaveGame.write(path, simulation.state)
	simulation.state.turn = 9
	assert_eq(SaveGame.write(path, simulation.state), "")
	assert_eq(SaveGame.read(path, _rules, GameTypes.entities()).state.turn, 9)
	assert_eq(SaveGame.list(DIR), ["one"] as Array[String])


func test_bad_files_are_refused() -> void:
	var state: GameState = _busy_game().state
	assert_eq(_read_text("not json {").error, "The save is damaged")
	assert_eq(_read_text("{}").error, "Not a saved game")
	assert_eq(
		_read_text(_file(99, state.to_dict())).error,
		"This save is from a different version of the game"
	)
	assert_eq(_read_text(_file(SaveGame.VERSION, {})).error, "The save is damaged")
	assert_eq(
		SaveGame.read(DIR.path_join("none.json"), _rules, GameTypes.entities()).error,
		"Could not open the save"
	)


func test_only_the_current_and_last_versions_load() -> void:
	assert_eq(SaveGame.VERSION, 10)
	var data: Dictionary = _busy_game().state.to_dict()
	assert_eq(_read_text(_file(SaveGame.VERSION, data)).error, "")
	for version: int in [0, 1, 2, 3, 11]:
		assert_eq(
			_read_text(_file(version, data)).error,
			"This save is from a different version of the game",
			"version %d" % version
		)


func test_a_unit_missing_a_field_is_refused() -> void:
	for field: String in ["building", "goal"]:
		var data: Dictionary = _busy_game().state.to_dict()
		for entity: Dictionary in data["entities"]:
			(entity["data"] as Dictionary).erase(field)
		assert_eq(_read_text(_file(SaveGame.VERSION, data)).error, "The save is damaged", field)


func test_things_the_rules_or_map_do_not_have_are_refused() -> void:
	var breakages: Array[Callable] = [
		func(state: GameState) -> void: _unit(state, 0, "warrior").type_id = "dragon",
		func(state: GameState) -> void: _unit(state, 0, "warrior").position = Vector2i(500, 0),
		func(state: GameState) -> void: state.cities()[0].queue.append("wonder"),
		func(state: GameState) -> void: state.sightings_of(1).merge({99: Sighting.new(99, 1, "dragon")}),
		func(state: GameState) -> void: state.cities()[0].buildings.append("wonder"),
		func(state: GameState) -> void: state.map.tiles.values()[0].terrain_id = "lava",
		func(state: GameState) -> void: state.winner = 999,
	]
	for breakage: Callable in breakages:
		var state: GameState = _busy_game().state
		breakage.call(state)
		assert_eq(_read_text(_file(SaveGame.VERSION, state.to_dict())).state, null)


func test_names_that_could_leave_the_folder_are_refused() -> void:
	assert_eq(SaveGame.check_name("My game_2-b"), "")
	for bad: String in ["", "  ", "../up", "a/b", "a\\b", "c:d", "x".repeat(41)]:
		assert_ne(SaveGame.check_name(bad), "", bad)


func test_saving_and_loading_from_the_screen() -> void:
	var main: Node = _open_main()
	main.start_game(["Ada", "Bo"] as Array[String])
	var handover: HandoverScreen = main.get_node("Hud/Handover")
	var menu: SaveMenu = main.get_node("Hud/SaveMenu")
	var bar: TurnBar = main.get_node("Hud/TurnBar")
	var panel: UnitPanel = main.get_node("Hud/UnitPanel")
	var title: Label = bar.get_child(0)
	handover.dismiss()
	TestTurns.press_end(main)
	handover.dismiss()

	(main.get_node("Hud/SaveButton") as Button).pressed.emit()
	menu.save_chosen.emit("duel")
	assert_false(menu.visible)
	TestTurns.press_end(main)
	handover.dismiss()
	assert_eq(title.text, "Turn 2: Ada")

	(main.get_node("Hud/LoadButton") as Button).pressed.emit()
	var entry: Button = _button(menu, "duel")
	entry.pressed.emit()
	assert_eq(title.text, "Turn 2: Ada", "asks again first")
	entry.pressed.emit()
	assert_false(menu.visible)
	assert_true(handover.visible)
	assert_eq(title.text, "Turn 1: Bo")

	# The loaded game answers to the same controls.
	handover.dismiss()
	assert_true(panel.visible)
	var selected: int = main.get("_selection").selected_id
	panel.order_pressed.emit(Unit.Order.SKIP)
	assert_ne(main.get("_selection").selected_id, selected)


func test_loading_from_the_start_screen() -> void:
	SaveGame.write(SaveGame.path_for(DIR, "one"), _busy_game().state)
	var main: Node = _open_main()
	var start: StartScreen = main.get_node("Hud/Start")
	var menu: SaveMenu = main.get_node("Hud/SaveMenu")
	start.load_pressed.emit()
	_button(menu, "one").pressed.emit()
	assert_false(start.visible)
	assert_true((main.get_node("Hud/Handover") as HandoverScreen).visible)


func test_the_menu_asks_before_overwriting_and_swallows_keys() -> void:
	var main: Node = _open_main()
	main.start_game()
	main.get_node("Hud/Handover").dismiss()
	var menu: SaveMenu = main.get_node("Hud/SaveMenu")
	main.save_game("one")
	menu.open_to_save(DIR)
	watch_signals(menu)
	var field: LineEdit = menu.find_children("*", "LineEdit", true, false)[0]
	field.text = "one"
	var save: Button = _button(menu, "Save")
	save.pressed.emit()
	assert_signal_not_emitted(menu, "save_chosen")
	assert_eq(save.text, "Overwrite 'one'?")
	save.pressed.emit()
	assert_signal_emitted(menu, "save_chosen")

	menu.open_to_load(DIR, true)
	var selected: int = main.get("_selection").selected_id
	_press(KEY_SPACE)
	assert_eq(main.get("_selection").selected_id, selected, "Space did not skip")
	_press(KEY_ESCAPE)
	assert_false(menu.visible)


## Two players at war, with a city each and units side by side.
func _busy_game() -> Simulation:
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G")
	var map_text: String = JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	})
	var state: GameState = GameState.new(11)
	state.map = MapLoader.parse(map_text, _rules.terrain).map
	var a: int = state.add_player("A").id
	var b: int = state.add_player("B").id
	var city: City = CityRules.found(state, _rules, a, Hex.from_offset(Vector2i(2, 4)))
	city.queue.assign(["warrior", "granary"])
	CityRules.found(state, _rules, b, Hex.from_offset(Vector2i(9, 4))).queue.assign(["scout"])
	var mine: Unit = Unit.create(_rules.units["warrior"], a, Hex.from_offset(Vector2i(5, 4)))
	state.add_entity(mine)
	state.add_entity(
		Unit.create(_rules.units["warrior"], b, Hex.neighbor(mine.position, 0))
	)
	state.diplomacy.declare_war(a, b)
	var rules: Ruleset = TestRules.load()
	return Simulation.new(state, GameTypes.commands(), rules)


func _unit(state: GameState, owner: int, type_id: String) -> Unit:
	for entity: SimEntity in state.entities.values():
		var unit: Unit = entity as Unit
		if unit != null and unit.type_id == type_id and (owner == 0 or unit.owner_id == owner):
			return unit
	return null


func _file(version: int, state: Dictionary) -> String:
	return JSON.stringify({"format": SaveGame.FORMAT, "version": version, "state": state})


func _read_text(text: String) -> SaveGame.Result:
	DirAccess.make_dir_recursive_absolute(DIR)
	var path: String = SaveGame.path_for(DIR, "bad")
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	return SaveGame.read(path, _rules, GameTypes.entities())


func _open_main() -> Node:
	var main: Node = MAIN_SCENE.instantiate()
	main.set("settings_path", SETTINGS_PATH)
	main.set("data_dir", TestRules.DIR)
	main.set("mods_dir", "")
	main.set("saves_dir", DIR)
	add_child_autofree(main)
	return main


func _button(menu: SaveMenu, text: String) -> Button:
	for button: Button in menu.find_children("*", "Button", true, false):
		if button.text == text:
			return button
	fail_test("No button: " + text)
	return null


func _press(code: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.pressed = true
	get_viewport().push_input(event)


func _clear() -> void:
	DirAccess.remove_absolute(SETTINGS_PATH)
	if DirAccess.dir_exists_absolute(DIR):
		for file: String in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
