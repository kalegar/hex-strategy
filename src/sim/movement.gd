class_name Movement
## Where a unit can move this turn.
##
## A unit with any movement left can enter an adjacent tile, even one that costs
## more than it has left, which then uses up the rest. It can pass through any
## unit not at war with its owner, but cannot end on another player's unit, nor on
## one of its own of the same class.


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
			if not _can_enter(state, rules, unit, next):
				continue
			var cost: int = rules.terrain.movement_cost(state.map.get_tile(next))
			var left: int = maxi(0, moves - cost)
			if result.remaining.has(next) and result.remaining[next] >= left:
				continue
			result.remaining[next] = left
			result._previous[next] = hex
			frontier.append(next)

	for hex: Vector2i in result.remaining:
		if hex != unit.position and _can_stop(state, rules, unit, hex):
			result.destinations.append(hex)
	return result


static func _can_enter(state: GameState, rules: Ruleset, unit: Unit, hex: Vector2i) -> bool:
	var tile: Tile = state.map.get_tile(hex)
	if tile == null or not rules.terrain.is_passable(tile):
		return false
	for other: Unit in state.units_at(hex):
		if state.diplomacy.at_war(unit.owner_id, other.owner_id):
			return false
	return true


static func _can_stop(state: GameState, rules: Ruleset, unit: Unit, hex: Vector2i) -> bool:
	var unit_class: UnitType.UnitClass = rules.units[unit.type_id].unit_class
	for other: Unit in state.units_at(hex):
		if other.owner_id != unit.owner_id or rules.units[other.type_id].unit_class == unit_class:
			return false
	return true
