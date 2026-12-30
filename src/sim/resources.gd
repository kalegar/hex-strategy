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


## Whether the player can connect it: they can see it, and have what its
## improvement takes to build.
static func is_usable(state: GameState, rules: Ruleset, player_id: int, id: String) -> bool:
	var improvement: String = rules.terrain.resources[id].improvement
	var type: ImprovementType = rules.terrain.improvements.get(improvement)
	if type == null:
		return false
	var needed: String = type.requires_technology
	return is_known(state, rules, player_id, id) and (needed.is_empty()
			or (state.players.has(player_id) and state.players[player_id].researched.has(needed)))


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
			or not is_usable(state, rules, owner, tile.resource_id):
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


# What a player has to use, and what uses it. Each unit and building that needs a
# resource holds its amount, and so does a city's current item once the city has
# claimed it.


## What the player has to use: connected, and received, less given away.
static func supply(state: GameState, rules: Ruleset, player_id: int, id: String) -> int:
	return total(state, rules, player_id, id) + traded(state, player_id, id, false) \
			- traded(state, player_id, id, true)


static func used(state: GameState, rules: Ruleset, player_id: int, id: String) -> int:
	var sum: int = 0
	for entity: SimEntity in state.entities.values():
		if entity.owner_id != player_id:
			continue
		var unit: Unit = entity as Unit
		var city: City = entity as City
		if unit != null:
			sum += _needed(rules, unit.type_id, id)
		elif city != null:
			for building: String in city.buildings:
				sum += _needed(rules, building, id)
			sum += _held(rules, city, id)
	return sum


## Negative once more is in use than there is.
static func remaining(state: GameState, rules: Ruleset, player_id: int, id: String) -> int:
	return supply(state, rules, player_id, id) - used(state, rules, player_id, id)


## What the player can give away: of their own, and not in use.
static func spare(state: GameState, rules: Ruleset, player_id: int, id: String) -> int:
	var own: int = total(state, rules, player_id, id) - traded(state, player_id, id, true)
	return maxi(0, mini(own, remaining(state, rules, player_id, id)))


## The resources a unit or building needs, as amounts by ID.
static func requirements(rules: Ruleset, item: String) -> Dictionary:
	if rules.units.has(item):
		return rules.units[item].requires_resources
	return rules.buildings[item].requires_resources if rules.buildings.has(item) else {}


## The names and amounts an item needs, as a player reads them, or an empty string.
static func describe_needs(rules: Ruleset, item: String) -> String:
	var parts: PackedStringArray = []
	var needs: Dictionary = requirements(rules, item)
	for id: String in needs:
		parts.append("%d %s" % [needs[id], rules.terrain.resources[id].name])
	return ", ".join(parts)


## The name of the first resource the city lacks for this item, counting what it
## already holds for its current one. Empty if it has enough of each.
static func lacking(state: GameState, rules: Ruleset, city: City, item: String) -> String:
	var needs: Dictionary = requirements(rules, item)
	for id: String in needs:
		if needs[id] > remaining(state, rules, city.owner_id, id) + _held(rules, city, id):
			return rules.terrain.resources[id].name
	return ""


## Takes what the city's current item needs, if it has not and there is enough.
static func claim(state: GameState, rules: Ruleset, city: City) -> void:
	if not city.queue.is_empty() and city.holding != city.queue[0] \
			and lacking(state, rules, city, city.queue[0]).is_empty():
		city.holding = city.queue[0]


## The name of the resource the city's current item waits for, or an empty string.
## One that holds its share still waits while more is in use than there is.
static func waiting_for(state: GameState, rules: Ruleset, city: City) -> String:
	if city.queue.is_empty():
		return ""
	return lacking(state, rules, city, city.queue[0])


static func _needed(rules: Ruleset, item: String, id: String) -> int:
	return int(requirements(rules, item).get(id, 0))


## What the city holds for its current item.
static func _held(rules: Ruleset, city: City, id: String) -> int:
	if city.queue.is_empty() or city.holding != city.queue[0]:
		return 0
	return _needed(rules, city.holding, id)


## What agreements bring the player, or with `given` take from them.
static func traded(state: GameState, player_id: int, id: String, given: bool) -> int:
	var sum: int = 0
	for agreement: Agreement in state.diplomacy.agreements():
		if agreement.kind != Agreement.RESOURCE_PREFIX + id:
			continue
		var mine: int = agreement.from if given else agreement.to
		var other: int = agreement.to if given else agreement.from
		if mine == player_id and not state.players[other].eliminated:
			sum += agreement.amount
	return sum
