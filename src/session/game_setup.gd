class_name GameSetup
## Creates new games. The UI gets a GameSession from here and uses only that.


class Result:
	## Null if the game could not be created.
	var session: GameSession
	var error: String


static func new_local_game(
	map_path: String, player_names: Array[String], rng_seed: int, catalog: TerrainCatalog
) -> Result:
	var result: Result = Result.new()
	var loaded: MapLoader.Result = MapLoader.load_file(map_path, catalog)
	if loaded.map == null:
		result.error = loaded.error
		return result
	if player_names.size() > loaded.map.starts.size():
		result.error = "The map supports only %d players" % loaded.map.starts.size()
		return result

	var state: GameState = GameState.new(rng_seed)
	state.map = loaded.map
	for player_name: String in player_names:
		state.add_player(player_name)
	# No game commands or entities exist yet; register them here as they are added.
	var command_types: TypeRegistry = TypeRegistry.new()
	var entity_types: TypeRegistry = TypeRegistry.new()
	result.session = LocalSession.new(Simulation.new(state, command_types), entity_types)
	return result
