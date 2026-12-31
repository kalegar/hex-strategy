class_name Movement
## Where a unit can move this turn.
##
## A unit with any movement left can enter an adjacent tile, even one that costs
## more than it has left, which then uses up the rest. It can pass through any
## unit not at war with its owner, but cannot end on another player's unit, nor on
## one of its own of the same class, except that on water a ship and an embarked
## unit can share. Two military units can change places; see Swap. Entering a tile next to a military unit of a
## player at war with its owner uses up the rest of its movement. A step from one
## road to another costs what
## the road says instead of what the ground does.
##
## Another player's territory is closed unless they are at war with the unit's
## owner or have opened their borders to it.
##
## Ships move on water and into their owner's cities beside it. Land units cross
## water embarked, at another speed, and getting on or off the water uses up the
## rest of their movement. Zone of control does not cross the shore: ships, in
## port or not, control water, and land units control land. Embarked units control
## nothing.
##
## A search uses only what the unit's owner knows: units they cannot see are
## ignored, tiles out of sight are as last seen, and unexplored tiles count as open
## ground. So a move order can be
## refused without giving anything away, and the unit may be stopped on the way.


## The enemies that bar a unit's way or control the hexes around them, gathered
## once, so that a search does not look through every unit at every step.
class Threats:
	## Hexes holding a unit or city of a player at war with the unit's owner.
	var held: Dictionary[Vector2i, bool] = {}
	## Where their military units control the land, and the water.
	var on_land: Dictionary[Vector2i, bool] = {}
	var at_sea: Dictionary[Vector2i, bool] = {}


class Search:
	## Movement left on arrival, for every hex the unit can pass through.
	var remaining: Dictionary[Vector2i, float] = {}
	## The hexes the unit can end its move on, excluding where it is.
	var destinations: Array[Vector2i] = []
	var _previous: Dictionary[Vector2i, Vector2i] = {}
	var _start: Vector2i

	## The hexes entered on the way to a destination, ending with it. Empty if the
	## hex is not a destination.
	func path_to(hex: Vector2i) -> Array[Vector2i]:
		var path: Array[Vector2i] = []
		if not destinations.has(hex):
			return path
		while hex != _start:
			path.append(hex)
			hex = _previous[hex]
		path.reverse()
		return path


## The way to a hex that may take several turns.
class Route:
	## The hexes entered, ending with the destination.
	var path: Array[Vector2i] = []
	## For each, the turn it is entered on. This turn is 1.
	var turn_of: Array[int] = []

	func turns() -> int:
		return turn_of.back()

	## The part to be walked this turn.
	func leg() -> Array[Vector2i]:
		return path.slice(0, turn_of.count(1))


## The quickest ways from where a unit stands, over as many turns as it takes.
class Routes:
	var _turn: Dictionary[Vector2i, int] = {}
	var _previous: Dictionary[Vector2i, Vector2i] = {}
	var _start: Vector2i

	## The way to a hex, or null if none is known.
	func to(destination: Vector2i) -> Route:
		if not _previous.has(destination):
			return null
		var result: Route = Route.new()
		var step: Vector2i = destination
		while step != _start:
			result.path.append(step)
			result.turn_of.append(_turn[step])
			step = _previous[step]
		result.path.reverse()
		result.turn_of.reverse()
		return result


## How often a search over turns has run, so that tests can tell.
static var routes_searched: int = 0


## The quickest way to a hex by what the unit's owner knows, or null if they know
## of none. Unexplored tiles count as open ground, and units the unit could pass
## are not avoided.
static func route(
	state: GameState, rules: Ruleset, unit: Unit, destination: Vector2i
) -> Route:
	if destination == unit.position or state.map.get_tile(destination) == null \
			or TradeRoutes.is_trade(rules, unit):
		return null
	var visible: Dictionary[Vector2i, bool] = Visibility.visible_hexes(state, rules, unit.owner_id)
	var explored: Dictionary = state.explored.get(unit.owner_id, {})
	var memory: PlayerMemory = state.memory.get(unit.owner_id, PlayerMemory.new())
	var type: UnitType = rules.units[unit.type_id]
	# No need to search the whole map for a way onto ground it cannot enter.
	var goal: Tile = _known_tile(state, memory, visible, explored, destination)
	if goal != null and (not can_enter(state, rules, type, unit.owner_id, destination, goal)
			or _is_closed_as_known(state, unit, memory, visible, explored, destination)):
		return null
	var threats: Threats = _threats(state, rules, unit, visible)
	if threats.held.has(destination):
		return null
	return _spread(state, rules, unit, visible, threats, destination).to(destination)


## The ways to every hex, from one search. Much quicker than a search for each
## when many are wanted, as when the mouse moves over the map.
static func routes(state: GameState, rules: Ruleset, unit: Unit) -> Routes:
	if TradeRoutes.is_trade(rules, unit):
		return Routes.new()
	var visible: Dictionary[Vector2i, bool] = Visibility.visible_hexes(state, rules, unit.owner_id)
	return _spread(state, rules, unit, visible, _threats(state, rules, unit, visible))


## Searches outward from the unit, stopping at `until` if a Vector2i is given.
static func _spread(
	state: GameState, rules: Ruleset, unit: Unit, visible: Dictionary[Vector2i, bool],
	threats: Threats, until: Variant = null
) -> Routes:
	routes_searched += 1
	var explored: Dictionary = state.explored.get(unit.owner_id, {})
	var memory: PlayerMemory = state.memory.get(unit.owner_id, PlayerMemory.new())
	var type: UnitType = rules.units[unit.type_id]
	# Per hex, the turn it is reached on and the movement left then.
	var turn: Dictionary[Vector2i, int] = {unit.position: 1}
	var remaining: Dictionary[Vector2i, float] = {unit.position: unit.moves_left}
	var previous: Dictionary[Vector2i, Vector2i] = {}
	var frontier: HexQueue = HexQueue.new()
	frontier.push(unit.position, 1, unit.moves_left)
	while not frontier.is_empty():
		var entry: Array = frontier.pop()
		var hex: Vector2i = entry[3]
		# Passed over if a better way here has been found since.
		if entry[0] != turn[hex] or entry[1] != remaining[hex]:
			continue
		if until != null and hex == until:
			break
		var moves: float = remaining[hex]
		var at: int = turn[hex]
		var from: Tile = _known_tile(state, memory, visible, explored, hex)
		if moves <= 0:
			var afloat: bool = not type.naval and from != null and rules.terrain.is_water(from)
			moves = Embarking.embarked_movement(state, rules, unit.owner_id) if afloat \
					else type.movement
			at += 1
		for next: Vector2i in state.map.neighbors(hex):
			if state.map.get_tile(next) == null:
				continue
			var cost: float = 1.0
			var tile: Tile = _known_tile(state, memory, visible, explored, next)
			if tile != null:
				if not can_enter(state, rules, type, unit.owner_id, next, tile):
					continue
				cost = _step_cost(
					state, rules, unit, from, tile,
					_known_owner(state, memory, visible, explored, next)
				)
			if threats.held.has(next) \
					or _is_closed_as_known(state, unit, memory, visible, explored, next):
				continue
			var left: float = 0.0 if _crosses_shore(rules, type, from, tile) else _spend(moves, cost)
			if _in_enemy_zone(state, rules, unit, threats, next, tile):
				left = 0.0
			if turn.has(next) and not _sooner(at, left, turn[next], remaining[next]):
				continue
			turn[next] = at
			remaining[next] = left
			previous[next] = hex
			frontier.push(next, at, left)
	var result: Routes = Routes.new()
	result._turn = turn
	result._previous = previous
	result._start = unit.position
	return result


## How many turns it takes to get to a hex, counting this one, or 0 if no way is
## known.
static func turns_to(
	state: GameState, rules: Ruleset, unit: Unit, destination: Vector2i
) -> int:
	var way: Route = route(state, rules, unit, destination)
	return way.turns() if way != null else 0


static func _sooner(turn: int, left: float, other_turn: int, other_left: float) -> bool:
	return turn < other_turn or (turn == other_turn and left > other_left)


## With a `partner`, the unit may end where that one stands, as when they swap.
static func search(state: GameState, rules: Ruleset, unit: Unit, partner: Unit = null) -> Search:
	var visible: Dictionary[Vector2i, bool] = Visibility.visible_hexes(state, rules, unit.owner_id)
	var explored: Dictionary = state.explored.get(unit.owner_id, {})
	var memory: PlayerMemory = state.memory.get(unit.owner_id, PlayerMemory.new())
	var type: UnitType = rules.units[unit.type_id]
	var threats: Threats = _threats(state, rules, unit, visible)
	var result: Search = Search.new()
	result._start = unit.position
	result.remaining[unit.position] = unit.moves_left
	# Trade units travel only along their routes.
	if TradeRoutes.is_trade(rules, unit):
		return result
	# Expanding the hex with the most movement left first finds the cheapest paths.
	var frontier: HexQueue = HexQueue.new()
	frontier.push(unit.position, 1, unit.moves_left)
	while not frontier.is_empty():
		var entry: Array = frontier.pop()
		var hex: Vector2i = entry[3]
		if entry[1] != result.remaining[hex]:
			continue
		var moves: float = result.remaining[hex]
		var from: Tile = _known_tile(state, memory, visible, explored, hex)
		if moves <= 0:
			continue
		for next: Vector2i in state.map.neighbors(hex):
			if state.map.get_tile(next) == null:
				continue
			var cost: float = 1.0
			var tile: Tile = _known_tile(state, memory, visible, explored, next)
			if tile != null:
				if not can_enter(state, rules, type, unit.owner_id, next, tile):
					continue
				cost = _step_cost(
					state, rules, unit, from, tile,
					_known_owner(state, memory, visible, explored, next)
				)
			if threats.held.has(next) \
					or _is_closed_as_known(state, unit, memory, visible, explored, next):
				continue
			var left: float = 0.0 if _crosses_shore(rules, type, from, tile) else _spend(moves, cost)
			if _in_enemy_zone(state, rules, unit, threats, next, tile):
				left = 0.0
			if result.remaining.has(next) and result.remaining[next] >= left:
				continue
			result.remaining[next] = left
			result._previous[next] = hex
			frontier.push(next, 1, left)

	for hex: Vector2i in result.remaining:
		if hex != unit.position and (not visible.has(hex) or _can_stop(state, rules, unit, hex, partner)):
			result.destinations.append(hex)
	return result


## Moves the unit along a path from a search, as far as the real state allows: it
## ends on the last free hex before anything in the way, keeping the movement it
## has not used. Returns the hexes it entered.
static func follow(
	state: GameState, rules: Ruleset, unit: Unit, path: Array[Vector2i], partner: Unit = null
) -> Array[Vector2i]:
	var moves: float = unit.moves_left
	var steps: int = 0
	var moves_after: float = moves
	var previous: Vector2i = unit.position
	var type: UnitType = rules.units[unit.type_id]
	var known: Dictionary = state.explored.get(unit.owner_id, {}).duplicate()
	var threats: Threats = _threats(state, rules, unit)
	for i: int in path.size():
		var tile: Tile = state.map.get_tile(path[i])
		if moves <= 0 or not can_enter(state, rules, type, unit.owner_id, path[i], tile) \
				or threats.held.has(path[i]) \
				or Borders.is_closed(state, unit.owner_id, state.owner_of(path[i])):
			break
		var from: Tile = state.map.get_tile(previous)
		var crossing: bool = _crosses_shore(rules, type, from, tile)
		# Nobody puts to sea on finding that unexplored ground is water.
		if crossing and rules.terrain.is_water(tile) and not known.has(path[i]):
			break
		moves = 0.0 if crossing else _spend(
			moves, _step_cost(state, rules, unit, from, tile, state.owner_of(path[i]))
		)
		# Judged on what is really there, so an enemy not yet seen still stops it.
		if _in_enemy_zone(state, rules, unit, threats, path[i], tile):
			moves = 0.0
		previous = path[i]
		if _can_stop(state, rules, unit, path[i], partner):
			steps = i + 1
			moves_after = moves
	var walked: Array[Vector2i] = path.slice(0, steps)
	for hex: Vector2i in walked:
		# Each step can bring new tiles into view.
		unit.position = hex
		Visibility.reveal(state, rules, unit.owner_id)
	unit.moves_left = moves_after
	return walked


## The tile as the unit's owner knows it, or null if it is unexplored.
static func _known_tile(
	state: GameState, memory: PlayerMemory, visible: Dictionary[Vector2i, bool],
	explored: Dictionary, hex: Vector2i
) -> Tile:
	if visible.has(hex):
		return state.map.get_tile(hex)
	if explored.has(hex):
		# A player's view holds no memory: its tiles already are what was seen.
		return memory.tiles.get(hex, state.map.get_tile(hex))
	return null


## Whether the hex is closed to the unit, going by who its owner knows to hold it.
static func _is_closed_as_known(
	state: GameState, unit: Unit, memory: PlayerMemory, visible: Dictionary[Vector2i, bool],
	explored: Dictionary, hex: Vector2i
) -> bool:
	return Borders.is_closed(
		state, unit.owner_id, _known_owner(state, memory, visible, explored, hex)
	)


## Who the unit's owner knows to hold the hex, or 0.
static func _known_owner(
	state: GameState, memory: PlayerMemory, visible: Dictionary[Vector2i, bool],
	explored: Dictionary, hex: Vector2i
) -> int:
	var land_owner: int = 0
	if visible.has(hex):
		land_owner = state.owner_of(hex)
	elif explored.has(hex):
		# A player's view holds no memory: its borders already are what was seen.
		land_owner = memory.territory.get(hex, Vector2i.ZERO).x if memory.tiles.has(hex) \
				else state.owner_of(hex)
	return land_owner


## Whether a unit of this type and owner can be on the hex, whose tile is given.
## Other units and borders are not considered.
static func can_enter(
	state: GameState, rules: Ruleset, type: UnitType, owner: int, hex: Vector2i, tile: Tile
) -> bool:
	if rules.terrain.is_water(tile):
		return type.naval or Embarking.can_embark(state, rules, type, owner)
	if not type.naval:
		return rules.terrain.is_passable(tile)
	var city: City = state.city_at(hex)
	return city != null and city.owner_id == owner


## The movement a step costs. `from` is null if nothing is known of it, and
## `land_owner` holds the tile entered.
static func _step_cost(
	state: GameState, rules: Ruleset, unit: Unit, from: Tile, to: Tile, land_owner: int
) -> float:
	var type: UnitType = rules.units[unit.type_id]
	# Putting into port is a step like any other on the water.
	if type.naval and not rules.terrain.is_water(to):
		return 1.0
	if from != null and not from.road_id.is_empty() and not to.road_id.is_empty():
		var road: ImprovementType = rules.terrain.improvements[to.road_id]
		var cost: float = road.neutral_movement_cost
		if land_owner == unit.owner_id:
			cost = road.movement_cost
		elif land_owner != 0 and state.diplomacy.at_war(unit.owner_id, land_owner):
			cost = road.enemy_movement_cost
		if cost > 0.0:
			return cost
	return rules.terrain.movement_cost(to)


## Whether a step takes a land unit onto the water or off it.
static func _crosses_shore(rules: Ruleset, type: UnitType, from: Tile, to: Tile) -> bool:
	return not type.naval and from != null and to != null \
			and rules.terrain.is_water(from) != rules.terrain.is_water(to)


## The movement left after a step, ignoring what rounding leaves behind.
static func _spend(moves: float, cost: float) -> float:
	var left: float = moves - cost
	return left if left > 0.001 else 0.0


## Where the enemies of the unit's owner are. If `seen` is given, only those on
## hexes in it count, along with the cities remembered elsewhere.
static func _threats(
	state: GameState, rules: Ruleset, unit: Unit, seen: Variant = null
) -> Threats:
	var result: Threats = Threats.new()
	for entity: SimEntity in state.entities.values():
		if not state.diplomacy.at_war(unit.owner_id, entity.owner_id):
			continue
		var city: City = entity as City
		var other: Unit = entity as Unit
		# Enemy trade units are moved onto, to plunder them.
		if other != null and TradeRoutes.is_trade(rules, other):
			continue
		var hex: Vector2i = city.position if city != null else other.position
		if seen != null:
			var visible: Dictionary[Vector2i, bool] = seen
			if not visible.has(hex):
				continue
		result.held[hex] = true
		if other == null:
			continue
		var type: UnitType = rules.units[other.type_id]
		if type.unit_class != UnitType.UnitClass.MILITARY:
			continue
		if type.naval:
			result.at_sea[hex] = true
		elif not Embarking.is_embarked(state, rules, other):
			result.on_land[hex] = true
	if seen != null:
		var visible: Dictionary[Vector2i, bool] = seen
		_add_remembered_cities(state, unit, visible, result)
	return result


## Bars the enemy cities the unit's owner remembers out of sight, going by who
## held them then. Units are not remembered.
static func _add_remembered_cities(
	state: GameState, unit: Unit, visible: Dictionary[Vector2i, bool], result: Threats
) -> void:
	# A player's view holds no memory: its cities out of sight already are as last seen.
	var known: Array = state.memory[unit.owner_id].cities.values() \
			if state.memory.has(unit.owner_id) else state.cities()
	for city: City in known:
		if not visible.has(city.position) and state.diplomacy.at_war(unit.owner_id, city.owner_id):
			result.held[city.position] = true


## Whether a hex is next to a military unit of a player at war with this unit's
## owner, on the same side of the shore. `tile` is the hex's, or null if unknown.
static func _in_enemy_zone(
	state: GameState, rules: Ruleset, unit: Unit, threats: Threats, hex: Vector2i, tile: Tile
) -> bool:
	var naval: bool = rules.units[unit.type_id].naval
	var on_water: bool = rules.terrain.is_water(tile) if tile != null else naval
	# A ship putting into port is out of reach of anything on land.
	if naval and not on_water:
		return false
	var controllers: Dictionary[Vector2i, bool] = threats.at_sea if on_water else threats.on_land
	if controllers.is_empty():
		return false
	return state.map.neighbors(hex).any(func(next: Vector2i) -> bool: return controllers.has(next))


static func _can_stop(
	state: GameState, rules: Ruleset, unit: Unit, hex: Vector2i, partner: Unit = null
) -> bool:
	var city: City = state.city_at(hex)
	if city != null and city.owner_id != unit.owner_id:
		return false
	var type: UnitType = rules.units[unit.type_id]
	for other: Unit in state.units_at(hex):
		if TradeRoutes.is_trade(rules, other) or other == partner:
			continue
		if other.owner_id != unit.owner_id \
				or Embarking.crowds(state, rules, type, rules.units[other.type_id], hex):
			return false
	return true
