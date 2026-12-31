extends GutTest
## Choosing a civilization, and knowing who plays which (#184).

const MAIN_SCENE: PackedScene = preload("res://src/ui/main.tscn")
const MODS: String = "user://test_civilization_mods/"
const SETTINGS_PATH: String = "user://test_civilizations.cfg"
const SAVE_PATH: String = "user://test_civilizations.json"
const IDS: Array[String] = ["dwarves", "elves", "humans", "orcs"]
const NAMES: Array[String] = ["Ada", "Bo"]

## The game's own data, as the civilizations are part of what is asked for.
var _rules: Ruleset


func before_all() -> void:
	_rules = Ruleset.load_default()


func before_each() -> void:
	_remove(MODS)


func after_all() -> void:
	_remove(MODS)
	DirAccess.remove_absolute(SETTINGS_PATH)
	DirAccess.remove_absolute(SAVE_PATH)


# The definitions.

func test_the_game_has_four_civilizations() -> void:
	assert_eq(_rules.problems, [] as Array[String])
	var ids: Array = _rules.civilizations.keys()
	ids.sort()
	assert_eq(ids, IDS)


func test_each_has_its_own_name_color_and_city_names() -> void:
	var names: Dictionary = {}
	var colors: Dictionary = {}
	var cities: Dictionary = {}
	for id: String in _rules.civilizations:
		var civilization: CivilizationType = _rules.civilizations[id]
		names[civilization.name] = true
		colors[civilization.color] = true
		assert_gte(civilization.city_names.size(), 10, id)
		for city: String in civilization.city_names:
			assert_false(cities.has(city), "%s is named twice" % city)
			cities[city] = true
	assert_eq([names.size(), colors.size()], [4, 4])


func test_a_mod_adds_a_civilization() -> void:
	_write("folk/civilizations/gnomes.json", {
		"id": "gnomes", "name": "Gnomes", "color": "#10a0f0", "city_names": ["Cogwheel"],
	})
	var rules: Ruleset = Ruleset.load_from(Ruleset.DIR, MODS)
	assert_eq(rules.problems, [] as Array[String])
	assert_eq(rules.civilizations["gnomes"].color, Color("#10a0f0"))
	var session: GameSession = _new_game(1, [] as Array[int], ["gnomes", ""], rules)
	assert_eq(session.get_view(1).players[1].civilization, "gnomes")


func test_a_mod_civilization_needs_a_name() -> void:
	_write("folk/civilizations/nameless.json", {"id": "nameless"})
	var report: String = "\n".join(Ruleset.load_from(Ruleset.DIR, MODS).problems)
	assert_string_contains(report, "folk/civilizations/nameless.json: the name is missing")


func test_a_city_name_in_a_mod_cannot_be_blank() -> void:
	_write("folk/civilizations/blank.json", {"id": "blank", "name": "Blank", "city_names": [" "]})
	var report: String = "\n".join(Ruleset.load_from(Ruleset.DIR, MODS).problems)
	assert_string_contains(report, "folk/civilizations/blank.json: a city name is blank")


# Choosing.

func test_a_chosen_civilization_is_the_players() -> void:
	var session: GameSession = _new_game(1, [] as Array[int], ["orcs", "elves"])
	var state: GameState = _whole(session)
	assert_eq([state.players[1].civilization, state.players[2].civilization], ["orcs", "elves"])


func test_random_never_takes_one_in_use() -> void:
	for rng_seed: int in 40:
		var state: GameState = _whole(_new_game(rng_seed, [] as Array[int], ["", "elves"]))
		assert_ne(state.players[1].civilization, "elves", "seed %d" % rng_seed)
		assert_has(IDS, state.players[1].civilization)


func test_an_ai_takes_one_not_in_use() -> void:
	for rng_seed: int in 40:
		var state: GameState = _whole(_new_game(rng_seed, [2] as Array[int], ["humans", ""]))
		assert_ne(state.players[2].civilization, "humans", "seed %d" % rng_seed)
		assert_has(IDS, state.players[2].civilization)


func test_the_seed_decides_what_is_random() -> void:
	var seen: Dictionary = {}
	for rng_seed: int in 40:
		var first: GameState = _whole(_new_game(rng_seed, [2] as Array[int]))
		var again: GameState = _whole(_new_game(rng_seed, [2] as Array[int]))
		for id: int in [1, 2]:
			assert_eq(first.players[id].civilization, again.players[id].civilization)
		seen[first.players[1].civilization] = true
	assert_eq(seen.size(), 4, "every one of them comes up")


func test_two_players_cannot_choose_the_same() -> void:
	var result: GameSetup.Result = _setup(1, [] as Array[int], ["orcs", "orcs"])
	assert_null(result.session)
	assert_string_contains(result.error, "Orcs")


func test_an_unknown_civilization_is_refused() -> void:
	assert_null(_setup(1, [] as Array[int], ["goblins", ""]).session)


func test_more_players_than_civilizations_is_refused() -> void:
	var rules: Ruleset = Ruleset.load_default()
	for id: String in ["dwarves", "elves", "orcs"]:
		rules.civilizations.erase(id)
	var result: GameSetup.Result = _setup(1, [] as Array[int], [], rules)
	assert_null(result.session)
	assert_string_contains(result.error, "civilization")


# What it changes.

func test_cities_take_their_civilizations_names_in_order() -> void:
	var state: GameState = _state_with(["elves", "orcs"])
	var first: City = CityRules.found(state, _rules, 1, _at(3, 3))
	var second: City = CityRules.found(state, _rules, 1, _at(9, 3))
	var other: City = CityRules.found(state, _rules, 2, _at(15, 3))
	var elves: Array[String] = _rules.civilizations["elves"].city_names
	assert_eq([first.name, second.name], [elves[0], elves[1]])
	assert_eq(other.name, _rules.civilizations["orcs"].city_names[0])


func test_cities_are_numbered_once_the_names_run_out() -> void:
	var rules: Ruleset = Ruleset.load_default()
	rules.civilizations["elves"] = rules.civilizations["elves"].duplicate()
	rules.civilizations["elves"].city_names = ["Only"] as Array[String]
	var state: GameState = _state_with(["elves"])
	assert_eq(CityRules.found(state, rules, 1, _at(3, 3)).name, "Only")
	assert_eq(CityRules.found(state, rules, 1, _at(9, 3)).name, "P1 city 1")


func test_a_player_is_drawn_in_their_civilizations_color() -> void:
	var state: GameState = _state_with(["orcs", "elves"])
	assert_eq(UnitLayer.owner_color(state, _rules, 1), _rules.civilizations["orcs"].color)
	assert_eq(UnitLayer.owner_color(state, _rules, 2), _rules.civilizations["elves"].color)


func test_a_player_without_one_is_drawn_in_the_color_of_their_seat() -> void:
	var state: GameState = _state_with(["", ""])
	assert_eq(UnitLayer.owner_color(state, _rules, 2), _rules.setup.player_colors[1])


# Knowing who plays which.

func test_the_view_tells_the_civilization_of_a_met_player_only() -> void:
	var state: GameState = _state_with(["orcs", "elves"])
	var unmet: GameState = _view(state)
	assert_false(unmet.players.has(2))
	state.diplomacy.meet(1, 2)
	var met: GameState = _view(state)
	assert_eq(met.players[2].civilization, "elves")


## A border in sight shows without its owner having been met, and in their color.
func test_an_unmet_players_border_is_in_their_color() -> void:
	var state: GameState = _state_with(["orcs", "elves"])
	state.claim(_at(4, 4), 2, 0)
	state.explored[1] = {_at(4, 4): true} as Dictionary[Vector2i, bool]
	state.add_entity(Unit.create(_rules.units["warrior"], 1, _at(3, 4)))
	var view: GameState = _view(state)
	assert_eq(view.players[2].name, "", "still not met")
	assert_eq(UnitLayer.owner_color(view, _rules, 2), _rules.civilizations["elves"].color)
	var copy: GameState = GameState.from_dict(view.to_dict(), GameTypes.entities())
	assert_eq(UnitLayer.owner_color(copy, _rules, 2), _rules.civilizations["elves"].color)


func test_the_diplomacy_screen_names_the_civilization() -> void:
	var state: GameState = _state_with(["orcs", "elves"])
	state.diplomacy.meet(1, 2)
	var screen: DiplomacyScreen = DiplomacyScreen.new()
	screen.rules = _rules
	add_child_autofree(screen)
	screen.open_for(state, 1, 2)
	assert_eq((screen.find_children("*", "Label", true, false)[0] as Label).text, "P2 (Elves)")


# Saved games.

func test_a_saved_game_keeps_the_civilizations() -> void:
	var session: GameSession = _new_game(1, [] as Array[int], ["orcs", "elves"])
	assert_eq(session.save_game(SAVE_PATH), "")
	var loaded: GameSetup.Result = GameSetup.load_local_game(SAVE_PATH, _rules)
	assert_eq(loaded.error, "")
	assert_eq(loaded.session.get_view(2).players[2].civilization, "elves")


func test_a_game_saved_before_civilizations_still_loads() -> void:
	var data: Dictionary = PlayerState.new(1, "Ada").to_dict()
	data.erase("civilization")
	var player: PlayerState = PlayerState.from_dict(data)
	assert_not_null(player)
	assert_eq(player.civilization, "")


func test_a_save_naming_an_unknown_or_shared_civilization_is_refused() -> void:
	for chosen: Array in [["goblins", ""], ["orcs", "orcs"]]:
		var list: Array[String] = []
		list.assign(chosen)
		assert_eq(SaveGame.write(SAVE_PATH, _state_with(list)), "")
		assert_null(SaveGame.read(SAVE_PATH, _rules, GameTypes.entities()).state, str(chosen))


# The setup screen.

func test_the_start_screen_leads_to_the_setup_screen() -> void:
	var main: Node = _main_screen()
	var start: StartScreen = main.get_node("Hud/Start")
	var setup: SetupScreen = main.get_node("Hud/Setup")
	assert_false(setup.visible)
	_press(start, "New two-player game")
	assert_true(setup.visible)
	_press(setup, "Back")
	assert_false(setup.visible)
	assert_true(start.visible)


func test_every_seat_offers_random_and_each_civilization() -> void:
	var main: Node = _main_screen()
	_press(main.get_node("Hud/Start"), "New two-player game")
	var choices: Array[Node] = _civilization_choices(main.get_node("Hud/Setup"))
	assert_eq(choices.size(), 2)
	for node: Node in choices:
		var choice: OptionButton = node as OptionButton
		var offered: Array = []
		for i: int in choice.item_count:
			offered.append(choice.get_item_text(i))
		assert_eq(offered, ["Random", "Dwarves", "Elves", "Humans", "Orcs"])
		assert_eq(choice.selected, 0, "Random to begin with")


func test_a_civilization_chosen_for_one_seat_is_not_offered_to_the_other() -> void:
	var main: Node = _main_screen()
	_press(main.get_node("Hud/Start"), "New two-player game")
	var choices: Array[Node] = _civilization_choices(main.get_node("Hud/Setup"))
	_choose(choices[0], "Orcs")
	assert_true((choices[1] as OptionButton).is_item_disabled(4))
	_choose(choices[0], "Random")
	assert_false((choices[1] as OptionButton).is_item_disabled(4))


func test_the_game_starts_with_what_was_chosen() -> void:
	var main: Node = _main_screen()
	_press(main.get_node("Hud/Start"), "New game against the computer")
	var setup: Node = main.get_node("Hud/Setup")
	var choices: Array[Node] = _civilization_choices(setup)
	_choose(choices[0], "Dwarves")
	_choose(choices[1], "Elves")
	_press(setup, "Start game")
	assert_false((setup as SetupScreen).visible)
	var view: GameState = main.get("_view")
	assert_eq(view.players[1].civilization, "dwarves")


# Helpers.

func _setup(
	rng_seed: int, ai_seats: Array[int], chosen: Array = [], rules: Ruleset = null
) -> GameSetup.Result:
	var used: Ruleset = _rules if rules == null else rules
	var civilizations: Array[String] = []
	civilizations.assign(chosen)
	return GameSetup.new_local_game(
		used.setup.map_path, NAMES, rng_seed, used, ai_seats, civilizations
	)


func _new_game(
	rng_seed: int, ai_seats: Array[int], chosen: Array = [], rules: Ruleset = null
) -> GameSession:
	var result: GameSetup.Result = _setup(rng_seed, ai_seats, chosen, rules)
	assert_eq(result.error, "")
	return result.session


## The whole state, as only a test may see it.
func _whole(session: GameSession) -> GameState:
	var simulation: Simulation = session.get("_simulation")
	return simulation.state


## The state as player 1 is told it.
func _view(state: GameState) -> GameState:
	var data: Dictionary = Visibility.view_data(state, _rules, 1)
	return GameState.from_dict(data, GameTypes.entities())


func _state_with(civilizations: Array) -> GameState:
	var state: GameState = GameState.new(1)
	state.map = MapLoader.load_file(_rules.setup.map_path, _rules.terrain).map
	for i: int in civilizations.size():
		state.add_player("P%d" % (i + 1)).civilization = civilizations[i]
	return state


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))


func _main_screen() -> Node:
	var main: Node = MAIN_SCENE.instantiate()
	DirAccess.remove_absolute(SETTINGS_PATH)
	main.set("settings_path", SETTINGS_PATH)
	main.set("mods_dir", "")
	add_child_autofree(main)
	return main


## Each seat lists its civilization, then its leader.
func _civilization_choices(setup: Node) -> Array[Node]:
	var all: Array[Node] = setup.find_children("*", "OptionButton", true, false)
	var found: Array[Node] = []
	for i: int in range(0, all.size(), 2):
		found.append(all[i])
	return found


func _press(screen: Node, text: String) -> void:
	for node: Node in screen.find_children("*", "Button", true, false):
		if (node as Button).text == text:
			(node as Button).pressed.emit()
			return
	fail_test("No button '%s'" % text)


func _choose(node: Node, text: String) -> void:
	var choice: OptionButton = node as OptionButton
	for i: int in choice.item_count:
		if choice.get_item_text(i) == text:
			choice.select(i)
			choice.item_selected.emit(i)
			return
	fail_test("No choice '%s'" % text)


func _write(path: String, data: Dictionary) -> void:
	var full: String = MODS + path
	DirAccess.make_dir_recursive_absolute(full.get_base_dir())
	var file: FileAccess = FileAccess.open(full, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()


func _remove(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for folder: String in DirAccess.get_directories_at(dir):
		_remove(dir.path_join(folder))
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
