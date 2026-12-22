class_name Movement
## Where a unit can move this turn.
##
## A unit with any movement left can enter an adjacent tile, even one that costs
## more than it has left, which then uses up the rest. It can pass through any
## unit not at war with its owner, but cannot end on another player's unit, nor on
## one of its own of the same class, except that on water a ship and an embarked
## unit can share. Entering a tile next to a military unit of a
## player at war with its owner uses up the rest of its movement. A step from one
## road to another costs what
## the road says instead of what the ground does.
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


## The quickest way to a hex by what the unit's owner knows, or null if they know
## of none. Unexplored tiles count as open ground, and units the unit could pass
## are not avoided.
static func route(
	state: GameState, rules: Ruleset, unit: Unit, destination: Vector2i
) -> Route:
	if destination == unit.position or state.map.get_tile(destination) == null:
		return null
	var visible: Dictionary[Vector2i, bool] = Visibility.visible_hexes(state, rules, unit.owner_id)
	var explored: Dictionary = state.explored.get(unit.owner_id, {})
	var memory: PlayerMemory = state.memory.get(unit.owner_id, PlayerMemory.new())
	var type: UnitType = rules.units[unit.type_id]
	# Per hex, the turn it is reached on and the movement left then.
	var turn: Dictionary[Vector2i, int] = {unit.position: 1}
	var remaining: Dictionary[Vector2i, float] = {unit.position: unit.moves_left}
	var previous: Dictionary[Vector2i, Vector2i] = {}
	var frontier: Array[Vector2i] = [unit.position]
	while not frontier.is_empty():
		var best: int = 0
		for i: int in range(1, frontier.size()):
			var other: Vector2i = frontier[i]
			if _sooner(turn[other], remaining[other], turn[frontier[best]], remaining[frontier[best]]):
				best = i
		var hex: Vector2i = frontier.pop_at(best)
		if hex == destination:
			break
		var moves: float = remaining[hex]
		var at: int = turn[hex]
		var from: Tile = _known_tile(state, memory, visible, explored, hex)
		if moves <= 0:
			var afloat: bool = not type.naval and from != null and rules.terrain.is_water(from)
			moves = rules.embark.movement if afloat else type.movement
			at += 1
		for next: Vector2i in state.map.neighbors(hex):
			if state.map.get_tile(next) == null:
				continue
			var cost: float = 1.0
			var tile: Tile = _known_tile(state, memory, visible, explored, next)
			if tile != null:
				if not can_enter(state, rules, type, unit.owner_id, next, tile):
					continue
				cost = _step_cost(rules, type, from, tile)
			if visible.has(next) and _is_hostile(state, unit, next):
				continue
			var left: float = 0.0 if _crosses_shore(rules, type, from, tile) else _spend(moves, cost)
			if _in_enemy_zone(state, rules, unit, next, tile, visible):
				left = 0.0
			if turn.has(next) and not _sooner(at, left, turn[next], remaining[next]):
				continue
			turn[next] = at
			remaining[next] = left
			previous[next] = hex
			if not frontier.has(next):
				frontier.append(next)
	if not previous.has(destination):
		return null
	var result: Route = Route.new()
	var step: Vector2i = destination
	while step != unit.position:
		result.path.append(step)
		result.turn_of.append(turn[step])
		step = previous[step]
	result.path.reverse()
	result.turn_of.reverse()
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


static func search(state: GameState, rules: Ruleset, unit: Unit) -> Search:
	var visible: Dictionary[Vector2i, bool] = Visibility.visible_hexes(state, rules, unit.owner_id)
	var explored: Dictionary = state.explored.get(unit.owner_id, {})
	var memory: PlayerMemory = state.memory.get(unit.owner_id, PlayerMemory.new())
	var type: UnitType = rules.units[unit.type_id]
	var result: Search = Search.new()
	result._start = unit.position
	result.remaining[unit.position] = unit.moves_left
	var frontier: Array[Vector2i] = [unit.position]
	while not frontier.is_empty():
		# Expanding the hex with the most movement left first finds the cheapest paths.
		var best: int = 0
		for i: int in range(1, frontier.size()):
			if result.remaining[frontier[i]] > result.remaining[frontier[best]]:
				best = i
		var hex: Vector2i = frontier.pop_at(best)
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
				cost = _step_cost(rules, type, from, tile)
			if visible.has(next) and _is_hostile(state, unit, next):
				continue
			var left: float = 0.0 if _crosses_shore(rules, type, from, tile) else _spend(moves, cost)
			if _in_enemy_zone(state, rules, unit, next, tile, visible):
				left = 0.0
			if result.remaining.has(next) and result.remaining[next] >= left:
				continue
			result.remaining[next] = left
			result._previous[next] = hex
			frontier.append(next)

	for hex: Vector2i in result.remaining:
		if hex != unit.position and (not visible.has(hex) or _can_stop(state, rules, unit, hex)):
			result.destinations.append(hex)
	return result


## Moves the unit along a path from a search, as far as the real state allows: it
## ends on the last free hex before anything in the way, keeping the movement it
## has not used. Returns the hexes it entered.
static func follow(
	state: GameState, rules: Ruleset, unit: Unit, path: Array[Vector2i]
) -> Array[Vector2i]:
	var moves: float = unit.moves_left
	var steps: int = 0
	var moves_after: float = moves
	var previous: Vector2i = unit.position
	var type: UnitType = rules.units[unit.type_id]
	var known: Dictionary = state.explored.get(unit.owner_id, {}).duplicate()
	for i: int in path.size():
		var tile: Tile = state.map.get_tile(path[i])
		if moves <= 0 or not can_enter(state, rules, type, unit.owner_id, path[i], tile) \
				or _is_hostile(state, unit, path[i]):
			break
		var from: Tile = state.map.get_tile(previous)
		var crossing: bool = _crosses_shore(rules, type, from, tile)
		# Nobody puts to sea on finding that unexplored ground is water.
		if crossing and rules.terrain.is_water(tile) and not known.has(path[i]):
			break
		moves = 0.0 if crossing else _spend(moves, _step_cost(rules, type, from, tile))
		# Judged on what is really there, so an enemy not yet seen still stops it.
		if _in_enemy_zone(state, rules, unit, path[i], tile):
			moves = 0.0
		previous = path[i]
		if _can_stop(state, rules, unit, path[i]):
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


## Whether a unit of this type and owner can be on the hex, whose tile is given.
## Other units are not considered.
static func can_enter(
	state: GameState, rules: Ruleset, type: UnitType, owner: int, hex: Vector2i, tile: Tile
) -> bool:
	if rules.terrain.is_water(tile):
		return type.naval or Embarking.can_embark(state, rules, type, owner)
	if not type.naval:
		return rules.terrain.is_passable(tile)
	var city: City = state.city_at(hex)
	return city != null and city.owner_id == owner


## The movement a step costs. `from` is null if nothing is known of it.
static func _step_cost(rules: Ruleset, type: UnitType, from: Tile, to: Tile) -> float:
	# Putting into port is a step like any other on the water.
	if type.naval and not rules.terrain.is_water(to):
		return 1.0
	if from != null and not from.road_id.is_empty() and not to.road_id.is_empty():
		return rules.terrain.improvements[to.road_id].movement_cost
	return rules.terrain.movement_cost(to)


## Whether a step takes a land unit onto the water or off it.
static func _crosses_shore(rules: Ruleset, type: UnitType, from: Tile, to: Tile) -> bool:
	return not type.naval and from != null and to != null \
			and rules.terrain.is_water(from) != rules.terrain.is_water(to)


## The movement left after a step, ignoring what rounding leaves behind.
static func _spend(moves: float, cost: float) -> float:
	var left: float = moves - cost
	return left if left > 0.001 else 0.0


## Whether the hex holds a unit or city of a player at war with this one's owner.
static func _is_hostile(state: GameState, unit: Unit, hex: Vector2i) -> bool:
	var city: City = state.city_at(hex)
	if city != null and state.diplomacy.at_war(unit.owner_id, city.owner_id):
		return true
	for other: Unit in state.units_at(hex):
		if state.diplomacy.at_war(unit.owner_id, other.owner_id):
			return true
	return false


## Whether a hex is next to a military unit of a player at war with this unit's
## owner, on the same side of the shore. `tile` is the hex's, or null if unknown.
## Only the units the owner can see count, if `seen` is given.
static func _in_enemy_zone(
	state: GameState, rules: Ruleset, unit: Unit, hex: Vector2i, tile: Tile,
	seen: Variant = null
) -> bool:
	var naval: bool = rules.units[unit.type_id].naval
	var on_water: bool = rules.terrain.is_water(tile) if tile != null else naval
	# A ship putting into port is out of reach of anything on land.
	if naval and not on_water:
		return false
	for next: Vector2i in state.map.neighbors(hex):
		if seen != null:
			var visible: Dictionary[Vector2i, bool] = seen
			if not visible.has(next):
				continue
		for other: Unit in state.units_at(next):
			var type: UnitType = rules.units[other.type_id]
			if type.unit_class == UnitType.UnitClass.MILITARY and type.naval == on_water \
					and not Embarking.is_embarked(state, rules, other) \
					and state.diplomacy.at_war(unit.owner_id, other.owner_id):
				return true
	return false


static func _can_stop(state: GameState, rules: Ruleset, unit: Unit, hex: Vector2i) -> bool:
	var city: City = state.city_at(hex)
	if city != null and city.owner_id != unit.owner_id:
		return false
	var type: UnitType = rules.units[unit.type_id]
	for other: Unit in state.units_at(hex):
		if other.owner_id != unit.owner_id \
				or Embarking.crowds(state, rules, type, rules.units[other.type_id], hex):
			return false
	return true
