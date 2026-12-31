class_name GameSetup
## Creates new games. The UI gets a GameSession from here and uses only that.


class Result:
	## Null if the game could not be created.
	var session: GameSession
	var error: String


## ai_seats holds the players, numbered from 1 in name order, the computer plays.
## civilizations holds the ID each player chose, in the same order. A player left
## out, or with an empty one, gets one at random that no other player has.
static func new_local_game(
	map_path: String, player_names: Array[String], rng_seed: int, rules: Ruleset,
	ai_seats: Array[int] = [], civilizations: Array[String] = []
) -> Result:
	var result: Result = Result.new()
	var loaded: MapLoader.Result = MapLoader.load_file(map_path, rules.terrain)
	if loaded.map == null:
		result.error = loaded.error
		return result
	if player_names.size() > loaded.map.starts.size():
		result.error = "The map supports only %d players" % loaded.map.starts.size()
		return result
	var chosen: Array[String] = []
	result.error = _choose_civilizations(
		rules, civilizations, player_names.size(), rng_seed, chosen
	)
	if not result.error.is_empty():
		return result

	var state: GameState = GameState.new(rng_seed)
	state.map = loaded.map
	Resources.roll_amounts(state, rules)
	var personalities: Array[String] = []
	personalities.assign(rules.personalities.keys())
	personalities.sort()
	# Its own generator, so that the rest of the game rolls as it would without.
	var picker: RandomNumberGenerator = RandomNumberGenerator.new()
	picker.seed = hash(["personality", rng_seed])
	for i: int in player_names.size():
		var player: PlayerState = state.add_player(player_names[i])
		player.ai = ai_seats.has(player.id)
		player.civilization = chosen[i]
		if player.ai and not personalities.is_empty():
			player.personality = personalities[picker.randi() % personalities.size()]
		# On the start position, or next to it.
		for type_id: String in rules.setup.starting_units:
			if not _place_unit(state, rules, rules.units[type_id], player.id, state.map.starts[i]):
				result.error = "No room for the units of " + player.name
				return result
	var simulation: Simulation = Simulation.new(state, GameTypes.commands(), rules)
	result.session = LocalSession.new(simulation, GameTypes.entities())
	return result


## Fills `into` with a civilization ID for each player, all different, or with
## empty ones if the rules have none. Returns why it cannot be done, or an empty
## string.
static func _choose_civilizations(
	rules: Ruleset, wanted: Array[String], players: int, rng_seed: int, into: Array[String]
) -> String:
	into.assign(wanted)
	into.resize(players)
	var free: Array[String] = []
	free.assign(rules.civilizations.keys())
	free.sort()
	for id: String in into:
		if id.is_empty():
			continue
		if not rules.civilizations.has(id):
			return "There is no civilization '%s'" % id
		if not free.has(id):
			return "Two players cannot both play %s" % rules.civilizations[id].name
		free.erase(id)
	if rules.civilizations.is_empty():
		return ""
	var picker: RandomNumberGenerator = RandomNumberGenerator.new()
	picker.seed = hash(["civilization", rng_seed])
	for i: int in players:
		if not into[i].is_empty():
			continue
		if free.is_empty():
			return "There is no civilization left for every player"
		into[i] = free.pop_at(picker.randi() % free.size())
	return ""


## Continues a saved game.
static func load_local_game(path: String, rules: Ruleset) -> Result:
	var result: Result = Result.new()
	var saved: SaveGame.Result = SaveGame.read(path, rules, GameTypes.entities())
	if saved.state == null:
		result.error = saved.error
		return result
	var simulation: Simulation = Simulation.new(saved.state, GameTypes.commands(), rules)
	result.session = LocalSession.new(simulation, GameTypes.entities())
	return result


## Puts a unit on the start position, or the first free tile next to it.
static func _place_unit(
	state: GameState, rules: Ruleset, unit_type: UnitType, owner: int, start: Vector2i
) -> bool:
	var hex: Variant = Placement.free_hex(state, rules, unit_type, owner, start)
	if hex == null:
		return false
	var coordinates: Vector2i = hex
	state.add_entity(Unit.create(unit_type, owner, coordinates))
	return true
