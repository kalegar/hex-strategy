extends GutTest
## Each civilization's leaders, and what players are called (#185).

const MAIN_SCENE: PackedScene = preload("res://src/ui/main.tscn")
const MODS: String = "user://test_leader_mods/"
const SETTINGS_PATH: String = "user://test_leaders.cfg"
const SAVE_PATH: String = "user://test_leaders.json"
## Leader ID to civilization and personality, as the issue lists them.
const LEADERS: Dictionary = {
	"astophon": ["humans", "aggressive"], "lyria": ["humans", "neutral"],
	"galand": ["elves", "neutral"], "dorenthil": ["elves", "wary"],
	"grimforge": ["dwarves", "aggressive"], "steelbeard": ["dwarves", "defensive"],
	"zogthom": ["orcs", "aggressive"], "varok": ["orcs", "wary"],
}

## The game's own data, as the leaders are part of what is asked for.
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

func test_the_game_has_the_eight_leaders() -> void:
	assert_eq(_rules.problems, [] as Array[String])
	assert_eq(_rules.leaders.size(), LEADERS.size())
	for id: String in LEADERS:
		var leader: LeaderType = _rules.leaders[id]
		assert_eq([leader.civilization, leader.personality], LEADERS[id], id)
	assert_eq(_rules.leaders["dorenthil"].name, "Dor'enthil")


func test_a_mod_adds_a_leader() -> void:
	_write("folk/leaders/brenna.json", {
		"id": "brenna", "name": "Brenna", "civilization": "humans", "personality": "wary",
	})
	var rules: Ruleset = Ruleset.load_from(Ruleset.DIR, MODS)
	assert_eq(rules.problems, [] as Array[String])
	var state: GameState = _whole(_new_game(1, [2], ["elves", "humans"], ["", "brenna"], rules))
	assert_eq([state.players[2].leader, state.players[2].personality], ["brenna", "wary"])


func test_mistakes_in_a_mods_leader_are_reported() -> void:
	_write("bad/leaders/a.json", {"id": "a", "civilization": "humans", "personality": "wary"})
	_write("bad/leaders/b.json", {"id": "b", "name": "B", "civilization": "goblins", "personality": "wary"})
	_write("bad/leaders/c.json", {"id": "c", "name": "C", "civilization": "humans", "personality": "sly"})
	var report: String = "\n".join(Ruleset.load_from(Ruleset.DIR, MODS).problems)
	for expected: String in [
		"bad/leaders/a.json: the name is missing",
		"bad/leaders/b.json: there is no civilization 'goblins'",
		"bad/leaders/c.json: there is no personality 'sly'",
	]:
		assert_string_contains(report, expected)


# Choosing.

func test_a_chosen_leader_is_the_players() -> void:
	var state: GameState = _whole(_new_game(1, [], ["orcs", "elves"], ["varok", "galand"]))
	assert_eq([state.players[1].leader, state.players[2].leader], ["varok", "galand"])


func test_a_random_leader_is_one_of_the_civilizations_and_decided_by_the_seed() -> void:
	var seen: Dictionary = {}
	for rng_seed: int in 60:
		var first: GameState = _whole(_new_game(rng_seed, [2]))
		var again: GameState = _whole(_new_game(rng_seed, [2]))
		for id: int in [1, 2]:
			var leader: String = first.players[id].leader
			assert_eq(leader, again.players[id].leader)
			assert_eq(_rules.leaders[leader].civilization, first.players[id].civilization)
			seen[leader] = true
	assert_eq(seen.size(), LEADERS.size(), "every one of them comes up")


func test_a_leader_of_another_civilization_is_refused() -> void:
	assert_null(_setup(1, [], ["orcs", "elves"], ["galand", ""]).session)
	assert_null(_setup(1, [], ["orcs", "elves"], ["nobody", ""]).session)


func test_an_ai_has_its_leaders_personality_and_a_human_none() -> void:
	for id: String in LEADERS:
		var other: String = "elves" if LEADERS[id][0] != "elves" else "orcs"
		var state: GameState = _whole(_new_game(3, [2], [other, LEADERS[id][0]], ["", id]))
		assert_eq(state.players[2].personality, LEADERS[id][1], id)
		assert_eq(state.players[1].personality, "")


## A civilization a mod adds may have no leader.
func test_an_ai_without_a_leader_still_has_a_personality() -> void:
	_write("folk/civilizations/gnomes.json", {"id": "gnomes", "name": "Gnomes"})
	var rules: Ruleset = Ruleset.load_from(Ruleset.DIR, MODS)
	var state: GameState = _whole(_new_game(1, [2], ["", "gnomes"], [], rules))
	assert_eq(state.players[2].leader, "")
	assert_true(rules.personalities.has(state.players[2].personality))


# What players are called.

func test_a_person_is_called_by_their_civilization_and_typed_name() -> void:
	var names: Array[String] = ["Ada", ""]
	var state: GameState = _whole(
		_new_game(1, [], ["dwarves", "elves"], ["grimforge", "galand"], null, names)
	)
	assert_eq(
		[state.players[1].name, state.players[2].name], ["Dwarves (Ada)", "Elves (Galand)"]
	)


func test_a_computer_player_is_called_by_its_civilization_and_leader() -> void:
	var names: Array[String] = ["", "Deep"]
	var state: GameState = _whole(
		_new_game(1, [2], ["dwarves", "orcs"], ["steelbeard", "varok"], null, names)
	)
	assert_eq(
		[state.players[1].name, state.players[2].name],
		["Dwarves (Steelbeard)", "Orcs (Varok)"]
	)


func test_without_a_leader_the_civilization_is_enough() -> void:
	_write("folk/civilizations/gnomes.json", {"id": "gnomes", "name": "Gnomes"})
	var rules: Ruleset = Ruleset.load_from(Ruleset.DIR, MODS)
	var state: GameState = _whole(_new_game(1, [2], ["elves", "gnomes"], [], rules))
	assert_eq(state.players[2].name, "Gnomes")


func test_without_civilizations_players_keep_plain_names() -> void:
	var rules: Ruleset = Ruleset.load_default()
	rules.civilizations.clear()
	rules.leaders.clear()
	var blank: Array[String] = ["", ""]
	var state: GameState = _whole(_new_game(1, [2], [], [], rules, blank))
	assert_eq([state.players[1].name, state.players[2].name], ["Player 1", "Computer"])


# What they are called in a sentence.

func test_a_sentence_uses_the_leader_or_typed_name_alone() -> void:
	var names: Array[String] = ["Ada", ""]
	var state: GameState = _whole(
		_new_game(1, [2], ["dwarves", "elves"], ["grimforge", "galand"], null, names)
	)
	assert_eq([state.players[1].called(), state.players[2].called()], ["Ada", "Galand"])


func test_without_a_short_name_the_whole_name_is_used() -> void:
	assert_eq(PlayerState.new(1, "Ada").called(), "Ada")


func test_messages_use_the_short_name() -> void:
	var state: GameState = _state_with([["orcs", "varok"], ["elves", "galand"]])
	state.players[2].name = "Elves (Galand)"
	state.players[2].short_name = "Galand"
	var agreement: Agreement = Agreement.new()
	agreement.kind = Agreement.OPEN_BORDERS
	agreement.from = 2
	agreement.to = 1
	agreement.turns_left = 5
	assert_eq(
		DiplomacyScreen.describe(state, 1, agreement), "Galand's borders are open to you (5 turns left)"
	)
	state.diplomacy.meet(1, 2)
	var data: Dictionary = Visibility.view_data(state, _rules, 1)
	var view: GameState = GameState.from_dict(data, GameTypes.entities())
	assert_eq(view.players[2].called(), "Galand", "a met player's view has it")


# Knowing who leads.

func test_the_view_tells_a_met_players_leader_but_not_their_personality() -> void:
	var state: GameState = _state_with([["orcs", "varok"], ["elves", "galand"]])
	state.players[2].personality = "neutral"
	state.diplomacy.meet(1, 2)
	var data: Dictionary = Visibility.view_data(state, _rules, 1)
	var view: GameState = GameState.from_dict(data, GameTypes.entities())
	assert_eq(view.players[2].leader, "galand")
	assert_eq(view.players[2].personality, "")


func test_the_diplomacy_screen_names_the_civilization_and_leader() -> void:
	var state: GameState = _state_with([["orcs", "varok"], ["elves", "galand"]])
	state.players[2].name = "Elves (Bo)"
	state.diplomacy.meet(1, 2)
	var screen: DiplomacyScreen = DiplomacyScreen.new()
	screen.rules = _rules
	add_child_autofree(screen)
	screen.open_for(state, 1, 2)
	var shown: Array = screen.find_children("*", "Label", true, false).map(
		func(label: Label) -> String: return label.text
	)
	assert_eq(shown[0], "Elves (Bo)", "the civilization is not said twice")
	assert_has(shown, "Led by Galand")
	# Not said again where the name already has it.
	state.players[2].name = "Elves (Galand)"
	screen.show_state(state, 1)
	assert_false(screen.find_children("*", "Label", true, false).any(
		func(label: Label) -> bool: return label.visible and label.text == "Led by Galand"
	))


# Saved games.

func test_a_saved_game_keeps_the_leaders() -> void:
	var session: GameSession = _new_game(1, [], ["orcs", "elves"], ["varok", "galand"])
	assert_eq(session.save_game(SAVE_PATH), "")
	var loaded: GameSetup.Result = GameSetup.load_local_game(SAVE_PATH, _rules)
	assert_eq(loaded.error, "")
	assert_eq(loaded.session.get_view(2).players[2].leader, "galand")


func test_a_game_saved_before_leaders_still_loads() -> void:
	var data: Dictionary = PlayerState.new(1, "Ada").to_dict()
	data.erase("leader")
	var player: PlayerState = PlayerState.from_dict(data)
	assert_not_null(player)
	assert_eq(player.leader, "")


func test_a_save_with_a_leader_that_does_not_fit_is_refused() -> void:
	for chosen: Array in [["orcs", "nobody"], ["orcs", "galand"], ["", "galand"]]:
		assert_eq(SaveGame.write(SAVE_PATH, _state_with([chosen])), "")
		assert_null(SaveGame.read(SAVE_PATH, _rules, GameTypes.entities()).state, str(chosen))


# The setup screen.

func test_a_seats_leaders_are_those_of_its_civilization() -> void:
	var main: Node = _main_screen()
	_press(main.get_node("Hud/Start"), "New two-player game")
	var choices: Array[Node] = _choices(main)
	assert_eq(choices.size(), 4, "a civilization and a leader for each seat")
	var leader: OptionButton = choices[1]
	assert_eq(_offered(leader), ["Random"])
	assert_true(leader.disabled, "nothing to choose until a civilization is")
	_choose(choices[0], "Dwarves")
	assert_eq(_offered(leader), ["Random", "Grimforge", "Steelbeard"])
	assert_false(leader.disabled)
	_choose(leader, "Steelbeard")
	_choose(choices[0], "Elves")
	assert_eq(_offered(leader), ["Random", "Dor'enthil", "Galand"])
	assert_eq(leader.selected, 0)


func test_the_game_starts_with_the_leader_and_name_chosen() -> void:
	var main: Node = _main_screen()
	var start: Node = main.get_node("Hud/Start")
	(start.find_children("*", "LineEdit", true, false)[0] as LineEdit).text = "Ada"
	_press(start, "New game against the computer")
	var choices: Array[Node] = _choices(main)
	_choose(choices[0], "Dwarves")
	_choose(choices[1], "Steelbeard")
	_choose(choices[2], "Elves")
	_press(main.get_node("Hud/Setup"), "Start game")
	var view: GameState = main.get("_view")
	assert_eq([view.players[1].leader, view.players[1].name], ["steelbeard", "Dwarves (Ada)"])


# Helpers.

func _setup(
	rng_seed: int, ai_seats: Array, civilizations: Array = [], leaders: Array = [],
	rules: Ruleset = null, names: Array[String] = ["", ""]
) -> GameSetup.Result:
	var used: Ruleset = _rules if rules == null else rules
	var seats: Array[int] = []
	seats.assign(ai_seats)
	var peoples: Array[String] = []
	peoples.assign(civilizations)
	var chosen: Array[String] = []
	chosen.assign(leaders)
	return GameSetup.new_local_game(
		used.setup.map_path, names, rng_seed, used, seats, peoples, chosen
	)


func _new_game(
	rng_seed: int, ai_seats: Array, civilizations: Array = [], leaders: Array = [],
	rules: Ruleset = null, names: Array[String] = ["", ""]
) -> GameSession:
	var result: GameSetup.Result = _setup(rng_seed, ai_seats, civilizations, leaders, rules, names)
	assert_eq(result.error, "")
	return result.session


func _whole(session: GameSession) -> GameState:
	var simulation: Simulation = session.get("_simulation")
	return simulation.state


## Players with these civilization and leader IDs.
func _state_with(players: Array) -> GameState:
	var state: GameState = GameState.new(1)
	state.map = MapLoader.load_file(_rules.setup.map_path, _rules.terrain).map
	for i: int in players.size():
		var player: PlayerState = state.add_player("P%d" % (i + 1))
		player.civilization = players[i][0]
		player.leader = players[i][1]
	return state


func _main_screen() -> Node:
	var main: Node = MAIN_SCENE.instantiate()
	DirAccess.remove_absolute(SETTINGS_PATH)
	main.set("settings_path", SETTINGS_PATH)
	main.set("mods_dir", "")
	add_child_autofree(main)
	return main


func _choices(main: Node) -> Array[Node]:
	return main.get_node("Hud/Setup").find_children("*", "OptionButton", true, false)


func _offered(choice: OptionButton) -> Array:
	var offered: Array = []
	for i: int in choice.item_count:
		offered.append(choice.get_item_text(i))
	return offered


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
