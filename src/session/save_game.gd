class_name SaveGame
## Writes and reads saved games: a versioned JSON file holding the whole state as
## plain data.
##
## A file may have been edited or come from elsewhere, so it is checked before it
## is used, and nothing in it can choose what code runs.

const FORMAT: String = "hex-strategy-save"
## Raise this when the state's data changes. Only this version loads, and any
## older one that is still read.
const VERSION: int = 11
## Older versions that the state can still be read from.
const ALSO_LOADS: Array[int] = [4, 5, 6, 7, 8, 9, 10]
const DIR: String = "user://saves"
const EXTENSION: String = ".json"
## Far above any real game, to leave room for mods: the largest map with 8
## players, fully explored, is 19 MB. It stops a huge file from being read in.
const MAX_BYTES: int = 256 * 1024 * 1024


class Result:
	## Null if the file could not be loaded.
	var state: GameState
	var error: String


## Why the name cannot be used for a save, or an empty string if it can.
static func check_name(save_name: String) -> String:
	if save_name.strip_edges().is_empty():
		return "Enter a name"
	var allowed: RegEx = RegEx.create_from_string("^[A-Za-z0-9 _-]{1,40}$")
	if allowed.search(save_name) == null:
		return "Use up to 40 letters, numbers, spaces, - and _"
	return ""


static func path_for(dir: String, save_name: String) -> String:
	return dir.path_join(save_name.strip_edges() + EXTENSION)


## The saved games in a folder, newest first.
static func list(dir: String) -> Array[String]:
	var names: Array[String] = []
	var times: Dictionary[String, int] = {}
	if not DirAccess.dir_exists_absolute(dir):
		return names
	for file: String in DirAccess.get_files_at(dir):
		if file.ends_with(EXTENSION):
			var save_name: String = file.trim_suffix(EXTENSION)
			names.append(save_name)
			times[save_name] = FileAccess.get_modified_time(dir.path_join(file))
	names.sort_custom(func(a: String, b: String) -> bool:
		return times[a] > times[b] if times[a] != times[b] else a < b
	)
	return names


## Returns why it failed, or an empty string. A failure leaves any earlier save
## of the same name as it was. A game too large to load is not written.
static func write(path: String, state: GameState, max_bytes: int = MAX_BYTES) -> String:
	var text: String = JSON.stringify(
		{"format": FORMAT, "version": VERSION, "state": state.to_dict()}
	)
	if text.to_utf8_buffer().size() > max_bytes:
		return "The game is too large to save"
	var made: Error = DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if made != OK:
		return "Could not create the save folder: " + error_string(made)
	var partial: String = path + ".tmp"
	var file: FileAccess = FileAccess.open(partial, FileAccess.WRITE)
	if file == null:
		return "Could not write the save: " + error_string(FileAccess.get_open_error())
	var stored: bool = file.store_string(text)
	file.close()
	if not stored:
		DirAccess.remove_absolute(partial)
		return "Could not write the save"
	var renamed: Error = DirAccess.rename_absolute(partial, path)
	if renamed != OK:
		return "Could not write the save: " + error_string(renamed)
	return ""


static func read(path: String, rules: Ruleset, entity_types: TypeRegistry) -> Result:
	var result: Result = Result.new()
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		result.error = "Could not open the save"
		return result
	if file.get_length() > MAX_BYTES:
		result.error = "The file is too large to be a save"
		return result
	# Not parse_string, which reports bad input as an engine error.
	var json: JSON = JSON.new()
	if json.parse(file.get_as_text()) != OK or typeof(json.data) != TYPE_DICTIONARY:
		result.error = "The save is damaged"
		return result
	var data: Dictionary = json.data
	if PlainData.read_string(data, "format") != FORMAT:
		result.error = "Not a saved game"
		return result
	var version: Variant = PlainData.read_int(data, "version")
	if version == null or (version != VERSION and not ALSO_LOADS.has(version)):
		result.error = "This save is from a different version of the game"
		return result
	var state: GameState = GameState.from_dict(data.get("state"), entity_types)
	if state == null or not _fits(state, rules):
		result.error = "The save is damaged"
		return result
	# A save from before capitals could move may leave a player without one.
	for player_id: int in state.players:
		Capitals.settle(state, rules, player_id)
	result.state = state
	return result


## Whether everything the state refers to exists, in the rules, on its map or in
## the game, and every amount is one that play could have led to.
static func _fits(state: GameState, rules: Ruleset) -> bool:
	if state.players.is_empty() or (state.winner != 0 and not state.players.has(state.winner)):
		return false
	if state.map.tiles.is_empty() or not state.map.validate(rules.terrain).is_empty():
		return false
	if state.turn < 1 or not _diplomacy_fits(state, rules):
		return false
	for remembered: Dictionary in state.sightings.values():
		for seen: Sighting in remembered.values():
			if not rules.units.has(seen.type_id):
				return false
	for entity: SimEntity in state.entities.values():
		var unit: Unit = entity as Unit
		var city: City = entity as City
		if not state.players.has(entity.owner_id):
			return false
		if unit != null:
			if not rules.units.has(unit.type_id) or not state.map.tiles.has(unit.position):
				return false
			if unit.health < 1 or unit.moves_left < 0:
				return false
			if unit.route != null and not _route_fits(unit.route, state):
				return false
			if unit.goal != null and not state.map.tiles.has(unit.goal):
				return false
			if unit.order == Unit.Order.BUILD \
					and not rules.terrain.improvements.has(unit.building):
				return false
		elif city != null:
			if not state.map.tiles.has(city.position):
				return false
			if city.population < 1 or city.health < 1 or city.food_stored < 0 \
					or city.border_progress < 0:
				return false
			# Either may be 0, for none.
			for player_id: int in [city.founder, city.capital_of]:
				if player_id != 0 and not state.players.has(player_id):
					return false
			if not city.holding.is_empty() and not rules.is_item(city.holding):
				return false
			for item: String in city.queue + city.saved_production.keys():
				if not rules.is_item(item):
					return false
			for building: String in city.buildings:
				if not rules.buildings.has(building):
					return false
			for hex: Vector2i in city.worked + city.locked:
				if not state.map.tiles.has(hex):
					return false
	for hex: Vector2i in state.territory:
		if not state.map.tiles.has(hex):
			return false
	for memory: PlayerMemory in state.memory.values():
		if not _memory_fits(memory, state, rules):
			return false
	var taken: Dictionary[String, bool] = {}
	for player: PlayerState in state.players.values():
		if not player.civilization.is_empty():
			if not rules.civilizations.has(player.civilization) or taken.has(player.civilization):
				return false
			taken[player.civilization] = true
		if not player.leader.is_empty() and (not rules.leaders.has(player.leader)
				or rules.leaders[player.leader].civilization != player.civilization):
			return false
		var amounts: Array = [
			player.gold, player.trade_fraction, player.unpaid_turns, player.culture,
			player.faith, player.science_stored,
		] + player.research_points.values()
		if amounts.any(func(amount: int) -> bool: return amount < 0):
			return false
		if not player.personality.is_empty() and not rules.personalities.has(player.personality):
			return false
		var named: Array = player.researched + player.research_queue + player.research_points.keys()
		if not named.all(func(id: String) -> bool: return rules.technologies.has(id)):
			return false
		if player.research_queue.any(func(id: String) -> bool: return player.researched.has(id)):
			return false
	return true


static func _route_fits(route: TradeRoute, state: GameState) -> bool:
	return state.get_entity(route.home_id) is City and state.get_entity(route.target_id) is City \
			and route.turns_left > 0 and route.rate >= 0 and route.food >= 0 \
			and route.production >= 0 \
			and route.path.all(func(hex: Vector2i) -> bool: return state.map.tiles.has(hex))


static func _diplomacy_fits(state: GameState, rules: Ruleset) -> bool:
	for agreement: Agreement in state.diplomacy.agreements():
		if agreement.amount < 0 or agreement.turns_left < 1:
			return false
		if agreement.kind.begins_with(Agreement.RESOURCE_PREFIX) and not rules.terrain.resources.has(
			agreement.kind.trim_prefix(Agreement.RESOURCE_PREFIX)
		):
			return false
	for a: int in state.players:
		for b: int in state.players:
			var offer: Deal = state.diplomacy.offer_between(a, b) if a < b else null
			if offer != null and not (offer.gives + offer.asks).all(
				func(item: DealItem) -> bool: return item.fits(state, rules)
			):
				return false
	return true


static func _memory_fits(memory: PlayerMemory, state: GameState, rules: Ruleset) -> bool:
	for hex: Vector2i in memory.tiles:
		if not state.map.tiles.has(hex) or not rules.terrain.check_tile(memory.tiles[hex]).is_empty():
			return false
	for hex: Vector2i in memory.territory:
		if not state.map.tiles.has(hex):
			return false
	return memory.cities.values().all(
		func(city: City) -> bool: return state.map.tiles.has(city.position) and city.population >= 1
	)
