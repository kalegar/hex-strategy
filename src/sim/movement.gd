class_name Movement
## Where a unit can move this turn.
##
## A unit with any movement left can enter an adjacent tile, even one that costs
## more than it has left, which then uses up the rest. It can pass through any
## unit not at war with its owner, but cannot end on another player's unit, nor on
## one of its own of the same class.
##
## A search uses only what the unit's owner knows: units they cannot see are
## ignored, and unexplored tiles count as open ground. So a move order can be
## refused without giving anything away, and the unit may be stopped on the way.


class Search:
	## Movement left on arrival, for every hex the unit can pass through.
	var remaining: Dictionary[Vector2i, int] = {}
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


static func search(state: GameState, rules: Ruleset, unit: Unit) -> Search:
	var visible: Dictionary[Vector2i, bool] = Visibility.visible_hexes(state, rules, unit.owner_id)
	var explored: Dictionary = state.explored.get(unit.owner_id, {})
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
		var moves: int = result.remaining[hex]
		if moves <= 0:
			continue
		for next: Vector2i in Hex.neighbors(hex):
			var tile: Tile = state.map.get_tile(next)
			if tile == null:
				continue
			var cost: int = 1
			if visible.has(next) or explored.has(next):
				if not rules.terrain.is_passable(tile):
					continue
				cost = rules.terrain.movement_cost(tile)
			if visible.has(next) and _is_hostile(state, unit, next):
				continue
			var left: int = maxi(0, moves - cost)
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
	var moves: int = unit.moves_left
	var steps: int = 0
	var moves_after: int = moves
	for i: int in path.size():
		var tile: Tile = state.map.get_tile(path[i])
		if moves <= 0 or not rules.terrain.is_passable(tile) or _is_hostile(state, unit, path[i]):
			break
		moves = maxi(0, moves - rules.terrain.movement_cost(tile))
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


## Whether the hex holds a unit or city of a player at war with this one's owner.
static func _is_hostile(state: GameState, unit: Unit, hex: Vector2i) -> bool:
	var city: City = state.city_at(hex)
	if city != null and state.diplomacy.at_war(unit.owner_id, city.owner_id):
		return true
	for other: Unit in state.units_at(hex):
		if state.diplomacy.at_war(unit.owner_id, other.owner_id):
			return true
	return false


static func _can_stop(state: GameState, rules: Ruleset, unit: Unit, hex: Vector2i) -> bool:
	var city: City = state.city_at(hex)
	if city != null and city.owner_id != unit.owner_id:
		return false
	var unit_class: UnitType.UnitClass = rules.units[unit.type_id].unit_class
	for other: Unit in state.units_at(hex):
		if other.owner_id != unit.owner_id or rules.units[other.type_id].unit_class == unit_class:
			return false
	return true
