class_name Swap
## Two military units of one player changing places, as they cannot share a tile.
## Each pays for its own way, and both must be able to make the trip this turn.


## The player's own military unit on the hex that this one cannot share it with,
## or null. Civilians and trade units share, so never swap.
static func partner_at(state: GameState, rules: Ruleset, unit: Unit, hex: Vector2i) -> Unit:
	var type: UnitType = rules.units[unit.type_id]
	if hex == unit.position or type.unit_class != UnitType.UnitClass.MILITARY:
		return null
	for other: Unit in state.units_at(hex):
		if other.owner_id == unit.owner_id \
				and Embarking.crowds(state, rules, type, rules.units[other.type_id], hex):
			return other
	return null


## The way the unit would take to swap with its partner, ending on the partner's
## hex. Empty if either of them cannot make the trip.
static func path(
	state: GameState, rules: Ruleset, unit: Unit, partner: Unit
) -> Array[Vector2i]:
	var none: Array[Vector2i] = []
	if unit.moves_left <= 0 or partner.moves_left <= 0:
		return none
	var there: Array[Vector2i] = Movement.search(state, rules, unit, partner).path_to(partner.position)
	if there.is_empty() \
			or Movement.search(state, rules, partner, unit).path_to(unit.position).is_empty():
		return none
	return there


## The hexes holding a unit this one could swap with now.
static func hexes(state: GameState, rules: Ruleset, unit: Unit) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for other: SimEntity in state.entities.values():
		var friend: Unit = other as Unit
		# Too far to be worth a search.
		if friend == null or friend == unit or friend.owner_id != unit.owner_id:
			continue
		if partner_at(state, rules, unit, friend.position) == friend \
				and not path(state, rules, unit, friend).is_empty():
			result.append(friend.position)
	return result


## Moves both, and ends what the partner was doing. Returns what happened, the
## unit's own move first. Nothing, and no change, if something its owner could not
## see would stop either of them short.
static func perform(
	state: GameState, rules: Ruleset, unit: Unit, partner: Unit
) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	if path(state, rules, unit, partner).is_empty():
		return events
	# Tried on a copy first, so that neither is left sharing a tile.
	var trial: GameState = GameState.from_dict(state.to_dict(), GameTypes.entities())
	var tried: Unit = trial.get_entity(unit.id) as Unit
	var other: Unit = trial.get_entity(partner.id) as Unit
	var start: Vector2i = unit.position
	var end: Vector2i = partner.position
	var there: Array[Vector2i] = Movement.search(trial, rules, tried, other).path_to(end)
	var back: Array[Vector2i] = Movement.search(trial, rules, other, tried).path_to(start)
	Movement.follow(trial, rules, tried, there, other)
	Movement.follow(trial, rules, other, back, tried)
	if tried.position != end or other.position != start:
		return events
	# Both ways are found before either moves.
	there = Movement.search(state, rules, unit, partner).path_to(end)
	back = Movement.search(state, rules, partner, unit).path_to(start)
	unit.stir()
	partner.stir()
	var walked: Array[Vector2i] = Movement.follow(state, rules, unit, there, partner)
	var returned: Array[Vector2i] = Movement.follow(state, rules, partner, back, unit)
	events = MoveUnitCommand.movement_events(state, rules, unit, walked)
	events.append_array(MoveUnitCommand.movement_events(state, rules, partner, returned))
	return events
