class_name GameSetup
## Creates new games. The UI gets a GameSession from here and uses only that.


class Result:
	## Null if the game could not be created.
	var session: GameSession
	var error: String


## ai_seats holds the players, numbered from 1 in name order, the computer plays.
static func new_local_game(
	map_path: String, player_names: Array[String], rng_seed: int, rules: Ruleset,
	ai_seats: Array[int] = []
) -> Result:
	var result: Result = Result.new()
	var loaded: MapLoader.Result = MapLoader.load_file(map_path, rules.terrain)
	if loaded.map == null:
		result.error = loaded.error
		return result
	if player_names.size() > loaded.map.starts.size():
		result.error = "The map supports only %d players" % loaded.map.starts.size()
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
