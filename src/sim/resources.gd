class_name Resources
## The resources on the map: who can see them, and who has them connected.
##
## A player's totals are worked out from the map each time, so that they follow a
## tile that changes hands.


## Whether the player can see this resource and make use of it.
static func is_known(state: GameState, rules: Ruleset, player_id: int, id: String) -> bool:
	var technology: String = rules.terrain.resources[id].revealed_by
	return technology.is_empty() or (state.players.has(player_id)
			and state.players[player_id].researched.has(technology))


## The tile as the player knows it: without a resource they cannot see yet. The
## tile itself if there is nothing to hide, and otherwise a copy.
static func known_tile(state: GameState, rules: Ruleset, tile: Tile, player_id: int) -> Tile:
	if tile.resource_id.is_empty() or is_known(state, rules, player_id, tile.resource_id):
		return tile
	var hidden: Tile = tile.copy()
	hidden.resource_id = ""
	hidden.amount = 0
	return hidden


## Whether the hex's owner has its resource: by the improvement for it, or a city.
static func connected(state: GameState, rules: Ruleset, hex: Vector2i) -> bool:
	var tile: Tile = state.map.get_tile(hex)
	var owner: int = state.owner_of(hex)
	if tile == null or tile.resource_id.is_empty() or owner == 0 \
			or not is_known(state, rules, owner, tile.resource_id):
		return false
	return tile.improvement_id == rules.terrain.resources[tile.resource_id].improvement \
			or state.city_at(hex) != null


## How much of a resource the player has connected. A luxury counts one a tile.
static func total(state: GameState, rules: Ruleset, player_id: int, id: String) -> int:
	var sum: int = 0
	var strategic: bool = rules.terrain.resources[id].kind == ResourceType.Kind.STRATEGIC
	for hex: Vector2i in state.territory:
		var tile: Tile = state.map.get_tile(hex)
		if state.owner_of(hex) == player_id and tile.resource_id == id \
				and connected(state, rules, hex):
			sum += tile.amount if strategic else 1
	return sum


## Gives each strategic resource whose amount the map left open one from its range.
static func roll_amounts(state: GameState, rules: Ruleset) -> void:
	for hex: Vector2i in state.map.tiles:
		var tile: Tile = state.map.tiles[hex]
		if tile.resource_id.is_empty() or tile.amount > 0:
			continue
		var type: ResourceType = rules.terrain.resources[tile.resource_id]
		if type.kind == ResourceType.Kind.STRATEGIC:
			tile.amount = state.rng.randi_range(type.amount_min, type.amount_max)
