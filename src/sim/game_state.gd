class_name GameState
extends RefCounted
## Everything about a game in progress. Changed only by applying commands, apart
## from initial setup.

var turn: int = 1
## The winning player, or 0 while the game goes on.
var winner: int = 0
var turns: TurnState = TurnState.new()
var diplomacy: Diplomacy = Diplomacy.new()
## Per player, every hex they have ever seen.
var explored: Dictionary[int, Dictionary] = {}
## Per player, what they last saw on the hexes they have explored.
var memory: Dictionary[int, PlayerMemory] = {}
## Per AI player, the soldiers of others they remember, by unit ID.
var sightings: Dictionary[int, Dictionary] = {}
## Claimed hexes, each as (owning player, city). The city is 0 in a view that does
## not include it.
var territory: Dictionary[Vector2i, Vector2i] = {}
var map: GameMap = GameMap.new()
var players: Dictionary[int, PlayerState] = {}
var entities: Dictionary[int, SimEntity] = {}
## The only source of randomness in the simulation.
var rng: RandomNumberGenerator = RandomNumberGenerator.new()

## Set on a snapshot that nothing will change, such as a player's view, so that
## what a player can see is worked out once. See Visibility.visible_hexes.
var keeps_sight: bool = false
## What Connections has worked out about each player's explored water, by player
## ID. A session shares it with the views it makes.
var water_bodies: Dictionary[int, Array] = {}
## What has been worked out, by player.
var kept_sight: Dictionary[int, Dictionary] = {}
## The tiles each city would work left to the rules, by city ID, kept likewise.
## See AiCitizens.usual_tiles.
var kept_tiles: Dictionary[int, Array] = {}
## Each player's Happiness, by ID, kept likewise. See Happiness.of.
var kept_happiness: Dictionary[int, int] = {}

## The next entity ID. IDs are never reused. 0 means "none".
var _next_id: int = 1


func _init(rng_seed: int = 0) -> void:
	rng.seed = rng_seed
	turns.players = players


func add_player(player_name: String) -> PlayerState:
	var player: PlayerState = PlayerState.new(_free_player_id(), player_name)
	players[player.id] = player
	return player


## Gives the entity an ID and stores it.
func add_entity(entity: SimEntity) -> SimEntity:
	assert(entity.id == 0, "Entity was already added")
	entity.id = _take_id()
	entities[entity.id] = entity
	return entity


## The players still in the game, in ID order.
func living_player_ids() -> Array[int]:
	var ids: Array[int] = []
	for id: int in players:
		if not players[id].eliminated:
			ids.append(id)
	ids.sort()
	return ids


## The players who know all of these: each has met them, or is one of them.
func players_knowing(subjects: Array[int]) -> Array[int]:
	var result: Array[int] = []
	for id: int in players:
		if subjects.all(
			func(other: int) -> bool: return other == id or diplomacy.has_met(id, other)
		):
			result.append(id)
	result.sort()
	return result


## Every city, in the order founded.
func cities() -> Array[City]:
	var result: Array[City] = []
	var ids: Array[int] = entities.keys()
	ids.sort()
	for id: int in ids:
		var city: City = entities[id] as City
		if city != null:
			result.append(city)
	return result


## The player's memory, empty if they have seen nothing yet.
func memory_of(player_id: int) -> PlayerMemory:
	if not memory.has(player_id):
		memory[player_id] = PlayerMemory.new()
	return memory[player_id]


## The soldiers this player remembers, by unit ID, empty if none.
func sightings_of(player_id: int) -> Dictionary:
	if not sightings.has(player_id):
		sightings[player_id] = {}
	return sightings[player_id]


## The city on a hex, or null.
func city_at(hex: Vector2i) -> City:
	for city: City in cities():
		if city.position == hex:
			return city
	return null


func claim(hex: Vector2i, player_id: int, city_id: int) -> void:
	territory[hex] = Vector2i(player_id, city_id)


## The player who owns a hex, or 0.
func owner_of(hex: Vector2i) -> int:
	return territory.get(hex, Vector2i.ZERO).x


## The city a hex belongs to, or 0.
func city_of(hex: Vector2i) -> int:
	return territory.get(hex, Vector2i.ZERO).y


func tiles_of_city(city_id: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for hex: Vector2i in territory:
		if territory[hex].y == city_id:
			result.append(hex)
	result.sort()
	return result


## The units on a hex.
func units_at(hex: Vector2i) -> Array[Unit]:
	var result: Array[Unit] = []
	for entity: SimEntity in entities.values():
		var unit: Unit = entity as Unit
		if unit != null and unit.position == hex:
			result.append(unit)
	return result


## The entity with this ID, or null.
func get_entity(id: int) -> SimEntity:
	return entities.get(id)


func remove_entity(id: int) -> void:
	entities.erase(id)


func to_dict() -> Dictionary:
	var player_list: Array[Dictionary] = []
	var player_ids: Array[int] = players.keys()
	player_ids.sort()
	for id: int in player_ids:
		player_list.append(players[id].to_dict())
	var entity_list: Array[Dictionary] = []
	var entity_ids: Array[int] = entities.keys()
	entity_ids.sort()
	for id: int in entity_ids:
		entity_list.append(entities[id].to_dict())
	var result: Dictionary = {
		"turn": turn,
		"winner": winner,
		"turns": turns.to_dict(),
		"explored": _explored_data(),
		"territory": territory_to_data(territory),
		"memory": _memory_data(),
		"sightings": _sightings_data(),
		"next_id": _next_id,
		# Strings, because these use all 64 bits and JSON numbers cannot.
		"rng_seed": str(rng.seed),
		"rng_state": str(rng.state),
		"players": player_list,
		"entities": entity_list,
		"map": map.to_dict(),
	}
	diplomacy.write_data(result)
	return result


## The decoded state, or null if the input is malformed.
## `of_view` is for a view, which nothing changes: see GameMap.from_dict.
static func from_dict(
	input: Variant, entity_types: TypeRegistry, of_view: bool = false
) -> GameState:
	if typeof(input) != TYPE_DICTIONARY:
		return null
	var dictionary: Dictionary = input
	var turn_number: Variant = PlainData.read_int(dictionary, "turn")
	var winner_id: Variant = PlainData.read_int(dictionary, "winner")
	var next_id: Variant = PlainData.read_int(dictionary, "next_id")
	var seed_text: Variant = PlainData.read_string(dictionary, "rng_seed")
	var state_text: Variant = PlainData.read_string(dictionary, "rng_state")
	var player_list: Variant = PlainData.read_array(dictionary, "players")
	var entity_list: Variant = PlainData.read_array(dictionary, "entities")
	var decoded_map: GameMap = GameMap.from_dict(dictionary.get("map"), of_view)
	if winner_id == null or turn_number == null or next_id == null or seed_text == null \
			or state_text == null \
			or player_list == null or entity_list == null or decoded_map == null:
		return null
	var seed_string: String = seed_text
	var state_string: String = state_text
	if not seed_string.is_valid_int() or not state_string.is_valid_int():
		return null

	var state: GameState = GameState.new()
	state.turn = turn_number
	state.winner = winner_id
	state.map = decoded_map
	state._next_id = next_id
	# Setting the seed resets the generator's state, so the seed goes first.
	state.rng.seed = seed_string.to_int()
	state.rng.state = state_string.to_int()

	var used_ids: Dictionary[int, bool] = {}
	var player_inputs: Array = player_list
	for player_input: Variant in player_inputs:
		var player: PlayerState = PlayerState.from_dict(player_input)
		if player == null or player.id <= 0 or state.players.has(player.id):
			return null
		state.players[player.id] = player
	state.turns = TurnState.from_dict(dictionary.get("turns"), state.players)
	state.diplomacy = Diplomacy.from_data(dictionary, state.players)
	if state.turns == null or state.diplomacy == null:
		return null
	var held: Variant = territory_from_data(dictionary.get("territory"), state.players)
	if held == null or not state._read_explored(dictionary.get("explored")) \
			or not state._read_memory(dictionary.get("memory"), entity_types) \
			# Older saves have none.
			or not state._read_sightings(dictionary.get("sightings", [])):
		return null
	state.territory = held
	var entity_inputs: Array = entity_list
	for entity_input: Variant in entity_inputs:
		var entity: SimEntity = SimEntity.from_dict(entity_input, entity_types)
		if entity == null or not state._claim_id(entity.id, used_ids):
			return null
		if entity.owner_id != 0 and not state.players.has(entity.owner_id):
			return null
		state.entities[entity.id] = entity
	return state


func _explored_data() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var player_ids: Array[int] = explored.keys()
	player_ids.sort()
	for id: int in player_ids:
		var hexes: Array = explored[id].keys()
		hexes.sort()
		result.append({"player_id": id, "hexes": hexes.map(PlainData.hex_to_data)})
	return result


func _read_explored(input: Variant) -> bool:
	if typeof(input) != TYPE_ARRAY:
		return false
	var entries: Array = input
	for entry_input: Variant in entries:
		if typeof(entry_input) != TYPE_DICTIONARY:
			return false
		var entry: Dictionary = entry_input
		var id: Variant = PlainData.read_int(entry, "player_id")
		var hex_list: Variant = PlainData.read_array(entry, "hexes")
		if id == null or hex_list == null or not players.has(id):
			return false
		var hexes: Dictionary[Vector2i, bool] = {}
		var inputs: Array = hex_list
		for hex_input: Variant in inputs:
			var hex: Variant = PlainData.read_hex({"hex": hex_input}, "hex")
			if hex == null:
				return false
			var coordinates: Vector2i = hex
			hexes[coordinates] = true
		var player_id: int = id
		explored[player_id] = hexes
	return true


func _memory_data() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var player_ids: Array[int] = memory.keys()
	player_ids.sort()
	for id: int in player_ids:
		var entry: Dictionary = memory[id].to_dict()
		entry["player_id"] = id
		result.append(entry)
	return result


func _read_memory(input: Variant, entity_types: TypeRegistry) -> bool:
	if typeof(input) != TYPE_ARRAY:
		return false
	var entries: Array = input
	for entry_input: Variant in entries:
		if typeof(entry_input) != TYPE_DICTIONARY:
			return false
		var entry: Dictionary = entry_input
		var id: Variant = PlainData.read_int(entry, "player_id")
		if id == null or not players.has(id):
			return false
		var player_id: int = id
		var remembered: PlayerMemory = PlayerMemory.from_dict(entry, players, entity_types)
		if remembered == null:
			return false
		memory[player_id] = remembered
	return true


func _sightings_data() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var player_ids: Array[int] = sightings.keys()
	player_ids.sort()
	for id: int in player_ids:
		var unit_ids: Array = sightings[id].keys()
		unit_ids.sort()
		result.append({"player_id": id, "units": unit_ids.map(
			func(unit_id: int) -> Array: return (sightings[id][unit_id] as Sighting).to_data()
		)})
	return result


func _read_sightings(input: Variant) -> bool:
	if typeof(input) != TYPE_ARRAY:
		return false
	var entries: Array = input
	for entry_input: Variant in entries:
		if typeof(entry_input) != TYPE_DICTIONARY:
			return false
		var entry: Dictionary = entry_input
		var id: Variant = PlainData.read_int(entry, "player_id")
		var units: Variant = PlainData.read_array(entry, "units")
		if id == null or units == null or not players.has(id):
			return false
		var unit_inputs: Array = units
		for unit_input: Variant in unit_inputs:
			var seen: Sighting = Sighting.from_data(unit_input)
			if seen == null or not players.has(seen.owner_id):
				return false
			sightings_of(id)[seen.unit_id] = seen
	return true


static func territory_to_data(claims: Dictionary[Vector2i, Vector2i]) -> Array[Array]:
	var hexes: Array[Vector2i] = claims.keys()
	hexes.sort()
	var result: Array[Array] = []
	for hex: Vector2i in hexes:
		result.append([hex.x, hex.y, claims[hex].x, claims[hex].y])
	return result


## The decoded claims, or null if the input is malformed or names unknown players.
static func territory_from_data(
	input: Variant, known_players: Dictionary[int, PlayerState]
) -> Variant:
	if typeof(input) != TYPE_ARRAY:
		return null
	var result: Dictionary[Vector2i, Vector2i] = {}
	var entries: Array = input
	for entry_input: Variant in entries:
		if typeof(entry_input) != TYPE_ARRAY:
			return null
		var entry: Array = entry_input
		if entry.size() != 4:
			return null
		var hex: Variant = PlainData.read_hex({"v": entry.slice(0, 2)}, "v")
		var holder: Variant = PlainData.read_hex({"v": entry.slice(2, 4)}, "v")
		if hex == null or holder == null:
			return null
		var coordinates: Vector2i = hex
		var owner_and_city: Vector2i = holder
		if not known_players.has(owner_and_city.x):
			return null
		result[coordinates] = owner_and_city
	return result


## Players are numbered separately from entities, from 1.
func _free_player_id() -> int:
	var id: int = 1
	while players.has(id):
		id += 1
	return id


func _take_id() -> int:
	var id: int = _next_id
	_next_id += 1
	return id


func _claim_id(id: int, used_ids: Dictionary[int, bool]) -> bool:
	if id <= 0 or id >= _next_id or used_ids.has(id):
		return false
	used_ids[id] = true
	return true
