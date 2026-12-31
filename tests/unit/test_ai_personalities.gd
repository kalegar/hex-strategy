extends GutTest
## The personalities AI players differ by (#149).

const SHIPPED: String = "res://data/"
const MODS: String = "user://test_personality_mods/"
const PATH: String = "user://test_personalities.json"
const IDS: Array[String] = ["aggressive", "defensive", "neutral", "wary"]

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _session: LocalSession
var _home: City


func before_each() -> void:
	_rules = TestRules.load()
	# The fixtures have none, so the game's own are used with the fixtures.
	_rules.personalities = Ruleset.load_from(SHIPPED).personalities.duplicate()
	_remove(MODS)


func after_all() -> void:
	_remove(MODS)
	DirAccess.remove_absolute(PATH)


func test_the_games_data_has_four() -> void:
	var rules: Ruleset = Ruleset.load_from(SHIPPED)
	assert_eq(rules.problems, [] as Array[String])
	var ids: Array = rules.personalities.keys()
	ids.sort()
	assert_eq(ids, IDS as Array)
	var found: Dictionary = {}
	for id: String in IDS:
		var ai: AiSettings = rules.for_personality(id).ai
		found[id] = [
			ai.starts_wars, ai.war_turn, ai.war_strength_percent, ai.war_min_soldiers,
			ai.peace_outmatched_percent, ai.peace_price_percent, ai.defenders_per_city,
		]
	assert_eq(found["aggressive"], [true, 15, 110, 3, 50, 40, 1])
	assert_eq(found["neutral"], [true, 30, 150, 4, 67, 25, 1])
	assert_eq(found["wary"], [true, 50, 200, 4, 90, 20, 1])
	assert_eq(found["defensive"].slice(0, 1), [false])
	assert_eq(found["defensive"].slice(2, 3) + found["defensive"].slice(4), [150, 80, 50, 2])
	assert_eq(rules.ai.war_turn, 30, "the shared numbers are untouched")


func test_no_or_an_unknown_personality_changes_nothing() -> void:
	assert_same(_rules.for_personality(""), _rules)
	assert_same(_rules.for_personality("no_such"), _rules)


func test_a_personality_keeps_the_numbers_it_does_not_set() -> void:
	_rules.ai.war_soldiers = 9
	assert_eq(_rules.for_personality("aggressive").ai.war_soldiers, 9)


func test_a_mod_adds_a_personality() -> void:
	_write("raiders/personalities/raider.json", {
		"id": "raider", "name": "Raider",
		"overrides": {"war_turn": 10, "starts_wars": true, "build_order": ["walls"]},
	})
	var rules: Ruleset = Ruleset.load_from(TestRules.DIR, MODS)
	assert_eq(rules.problems, [] as Array[String])
	var ai: AiSettings = rules.for_personality("raider").ai
	assert_eq(ai.war_turn, 10)
	assert_eq(ai.build_order, ["walls"] as Array[String])


func test_bad_overrides_are_reported() -> void:
	var cases: Dictionary = {
		"typo": {"war_tunr": 10},
		"text": {"war_turn": "soon"},
		"half": {"war_turn": 1.5},
		"negative": {"war_turn": -1},
		"zero": {"peace_offer_interval": 0},
		"switch": {"starts_wars": 1},
		"list": {"build_order": [1]},
		"memory": {"memory_turns": 5},
	}
	for id: String in cases:
		_write("bad/personalities/%s.json" % id, {"id": id, "name": id, "overrides": cases[id]})
	var report: String = "\n".join(Ruleset.load_from(TestRules.DIR, MODS).problems)
	for id: String in cases:
		assert_string_contains(report, "bad/personalities/%s.json" % id)
		assert_string_contains(report, (cases[id] as Dictionary).keys()[0])


func test_each_starts_wars_from_its_own_turn() -> void:
	for entry: Array in [["aggressive", 15], ["neutral", 30], ["wary", 50]]:
		var id: String = entry[0]
		var turn: int = entry[1]
		assert_false(_declares(id, turn - 1, 5, 0), id + " before its turn")
		assert_true(_declares(id, turn, 5, 0), id + " from its turn")


func test_each_needs_its_own_lead_in_strength() -> void:
	# Seven warriors against what it reckons of theirs: a defender and these seen.
	assert_true(_declares("aggressive", 60, 5, 5), "aggressive at 117%")
	assert_false(_declares("neutral", 60, 5, 5), "neutral at 117%")
	assert_true(_declares("neutral", 60, 5, 3), "neutral at 175%")
	assert_false(_declares("wary", 60, 5, 3), "wary at 175%")
	assert_true(_declares("wary", 60, 5, 2), "wary at 233%")


func test_each_needs_its_own_size_of_army() -> void:
	assert_true(_declares("aggressive", 60, 2, 0))
	assert_false(_declares("neutral", 60, 2, 0))


func test_a_defensive_ai_never_starts_a_war() -> void:
	assert_false(_declares("defensive", 200, 8, 0))
	var rules: Ruleset = _rules.for_personality("defensive")
	assert_false(AiWar.wants_army(_view(), rules, 2), "nor builds up to")
	assert_true(AiWar.wants_army(_view(), _rules.for_personality("neutral"), 2))


func test_each_accepts_peace_when_outmatched_enough_for_it() -> void:
	# Own strength as a percent of theirs, by soldiers beyond the guard and seen.
	var cases: Array[Array] = [
		[0, 4, ["aggressive", "defensive", "neutral", "wary"]], # 40%
		[1, 4, ["defensive", "neutral", "wary"]], # 60%
		[1, 3, ["defensive", "wary"]], # 75%
		[3, 5, ["wary"]], # 83%
	]
	for case: Array in cases:
		for id: String in IDS:
			_war(id, case[0], case[1])
			assert_eq(_is_accepted(0), (case[2] as Array).has(id), "%s %s" % [id, case])


func test_each_asks_its_own_price_for_peace() -> void:
	# At equal strength.
	for entry: Array in [["aggressive", 146], ["neutral", 67], ["wary", 40], ["defensive", 134]]:
		var id: String = entry[0]
		var price: int = entry[1]
		_war(id, 3, 4)
		_cities_worth_400()
		assert_false(_is_accepted(price - 1), id)
		assert_true(_is_accepted(price), id)


func test_each_offers_peace_when_outmatched_enough_for_it() -> void:
	for id: String in IDS:
		# A turn on which peace may be offered.
		_war(id, 1, 3, 100)
		_play()
		assert_eq(_state.diplomacy.has_offered(2, 1), id in ["defensive", "wary"], id)


func test_a_defensive_ai_keeps_two_guards_in_a_city() -> void:
	_rules.ai.explorers = 0
	_rules.ai.min_cities = 1
	_rules.ai.max_cities = 1
	_rules.ai.workers_per_city = 0
	for entry: Array in [["defensive", true], ["neutral", false]]:
		_new_game(entry[0])
		_home.queue.clear()
		_unit(2, "warrior", 4, 4)
		_play()
		assert_eq(_home.queue.has("warrior"), entry[1], entry[0])


func test_each_builds_in_its_own_order() -> void:
	var cases: Array[Array] = [
		[["monument", "burial_site"], {"aggressive": "workshop", "neutral": "granary", "wary": "granary", "defensive": "walls"}],
		[["monument", "burial_site", "granary"], {"aggressive": "workshop", "neutral": "workshop", "wary": "library", "defensive": "walls"}],
	]
	for case: Array in cases:
		for id: String in IDS:
			_new_shipped_game(id)
			_home.buildings.assign(case[0])
			_state.players[2].researched.assign(_rules.technologies.keys())
			_play()
			assert_eq(_home.queue, [case[1][id]] as Array[String], "%s %s" % [id, case[0]])


func test_each_researches_in_its_own_order() -> void:
	var expected: Dictionary = {
		"aggressive": "iron_working", "neutral": "agriculture", "wary": "agriculture",
		"defensive": "masonry",
	}
	for id: String in IDS:
		_new_shipped_game(id)
		_state.players[2].researched.assign(["mining"])
		_play()
		assert_eq(_state.players[2].research_queue.slice(0, 1), [expected[id]] as Array, id)


func test_the_seed_picks_each_ai_a_personality() -> void:
	var rules: Ruleset = Ruleset.load_from(SHIPPED)
	var picked: Dictionary = {}
	for rng_seed: int in 20:
		var state: GameState = _set_up(rules, rng_seed)
		assert_eq(state.players[1].personality, "", "a human has none")
		assert_has(IDS, state.players[2].personality)
		assert_eq(_set_up(rules, rng_seed).players[2].personality, state.players[2].personality)
		picked[state.players[2].personality] = true
	assert_eq(picked.size(), IDS.size(), "every one turns up")


func test_picking_one_leaves_the_games_rolls_alone() -> void:
	var rules: Ruleset = Ruleset.load_from(SHIPPED)
	var without: Ruleset = Ruleset.load_from(SHIPPED)
	without.personalities.clear()
	var state: GameState = _set_up(without, 3)
	assert_eq(state.players[2].personality, "")
	assert_eq(_set_up(rules, 3).rng.state, state.rng.state)


func test_it_is_saved_with_the_game() -> void:
	_new_game("wary")
	assert_eq(SaveGame.write(PATH, _state), "")
	var loaded: SaveGame.Result = SaveGame.read(PATH, _rules, GameTypes.entities())
	assert_eq(loaded.error, "")
	assert_eq(loaded.state.players[2].personality, "wary")


func test_an_older_save_loads_without_one() -> void:
	_new_game("wary")
	var data: Dictionary = _state.to_dict()
	for player: Dictionary in data["players"]:
		player.erase("personality")
	_write_save(10, data)
	var loaded: SaveGame.Result = SaveGame.read(PATH, _rules, GameTypes.entities())
	assert_eq(loaded.error, "")
	assert_eq(loaded.state.players[2].personality, "")


func test_a_save_naming_an_unknown_personality_is_refused() -> void:
	_new_game("no_such")
	_write_save(SaveGame.VERSION, _state.to_dict())
	assert_null(SaveGame.read(PATH, _rules, GameTypes.entities()).state)


func test_other_players_are_not_told() -> void:
	_new_game("wary")
	assert_eq(_session.get_view(1).players[2].personality, "")
	assert_eq(_view().players[2].personality, "wary")


## A game between a human, with a city in the east, and an AI, with one in the
## west, that has met them and knows the whole map.
func _new_game(personality: String) -> void:
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G G G G G G G G G G G G G")
	_state = GameState.new(7)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_state.add_player("Human")
	var computer: PlayerState = _state.add_player("Computer")
	computer.ai = true
	computer.personality = personality
	_state.diplomacy.meet(1, 2)
	var theirs: City = CityRules.found(_state, _rules, 1, _at(18, 4))
	theirs.queue.append("warrior")
	_home = CityRules.found(_state, _rules, 2, _at(4, 4))
	_home.queue.append("warrior")
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)
	_session = LocalSession.new(_simulation, GameTypes.entities())
	var seen: Dictionary = _state.explored.get_or_add(2, {})
	for hex: Vector2i in _state.map.tiles:
		seen[hex] = true
	_state.memory_of(2).record(_state, seen)


## The same with the game's own data, and nothing being built.
func _new_shipped_game(personality: String) -> void:
	_rules = Ruleset.load_from(SHIPPED)
	_rules.ai = _rules.ai.duplicate(true)
	_rules.ai.explorers = 0
	_rules.ai.min_cities = 1
	_rules.ai.max_cities = 1
	_rules.ai.workers_per_city = 0
	_new_game(personality)
	_home.queue.clear()
	# Nothing left for the human to choose before ending a turn.
	_state.players[1].researched.assign(_rules.technologies.keys())
	# Enough guards for any of them.
	_unit(2, "warrior", 4, 4)
	_unit(2, "warrior", 4, 3)


## A guard at home, one more soldier, and `free` besides, against a city and
## `seen` warriors remembered.
func _soldiers(free: int, seen: int) -> void:
	_unit(2, "warrior", 4, 4)
	_unit(2, "warrior", 1, 0)
	var placed: int = 0
	for hex: Vector2i in _state.map.hexes_in_range(_home.position, 2):
		if placed < free and hex != _home.position:
			var offset: Vector2i = Hex.to_offset(hex)
			_unit(2, "warrior", offset.x, offset.y)
			placed += 1
	for i: int in seen:
		var sighting: Sighting = Sighting.new(100 + i, 1, "warrior", 100, _at(20, i), _state.turn)
		sighting.in_sight = false
		_state.sightings_of(2)[100 + i] = sighting


func _declares(personality: String, turn: int, free: int, seen: int) -> bool:
	_new_game(personality)
	_state.turn = turn
	_soldiers(free, seen)
	_play()
	return _state.diplomacy.at_war(1, 2)


func _war(personality: String, free: int, seen: int, turn: int = 1) -> void:
	_new_game(personality)
	_state.turn = turn
	_state.diplomacy.declare_war(1, 2)
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)
	_session = LocalSession.new(_simulation, GameTypes.entities())
	_state.players[1].gold = 1000
	_soldiers(free, seen)


## Whether the AI takes a peace the human offers, with this much gold.
func _is_accepted(gold: int) -> bool:
	var given: Array[DealItem] = [PeaceItem.new()]
	if gold > 0:
		given.append(GoldItem.new(gold))
	if not _state.diplomacy.at_war(1, 2):
		_state.diplomacy.declare_war(1, 2)
	_session.submit(OfferDealCommand.create(1, 2, given, [PeaceItem.new()] as Array[DealItem]))
	assert_null(_state.diplomacy.offer_between(1, 2), "it answers at once")
	return not _state.diplomacy.at_war(1, 2)


## Makes a city of one citizen worth 400, so that a quarter of it, the neutral
## share, is 100 gold.
func _cities_worth_400() -> void:
	_rules.ai.city_value_per_citizen = 400 - Economy.price(_rules, "settler")


## The human ends a turn and the AI takes its own.
func _play() -> void:
	for player: int in [1, 2]:
		Visibility.reveal(_state, _rules, player)
	if _state.turns.can_act(1):
		assert_eq(TestTurns.end(_simulation, 1).error, "")
	_session.play_ai_turn()


func _view() -> GameState:
	return GameState.from_dict(Visibility.view_data(_state, _rules, 2), GameTypes.entities())


func _set_up(rules: Ruleset, rng_seed: int) -> GameState:
	var game: GameSetup.Result = GameSetup.new_local_game(
		rules.setup.map_path, ["A", "B"] as Array[String], rng_seed, rules, [2] as Array[int]
	)
	return (game.session.get("_simulation") as Simulation).state


func _unit(owner: int, type_id: String, column: int, row: int) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, _at(column, row))
	_state.add_entity(unit)
	return unit


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))


func _write_save(version: int, data: Dictionary) -> void:
	var file: FileAccess = FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify({"format": SaveGame.FORMAT, "version": version, "state": data}))
	file.close()


func _write(path: String, data: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute((MODS + path).get_base_dir())
	var file: FileAccess = FileAccess.open(MODS + path, FileAccess.WRITE)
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
