class_name QueuedMoves
## Carries out queued moves: the first as soon as it is queued, and the rest when
## the player ends the turn.
##
## A unit goes as far along its route as its movement allows, taking another way
## if the ground turns out to be impassable. If it cannot end where it should, its
## queue is dropped and it waits for orders. Two queued onto each other's tiles
## swap places.


## Moves every queued unit of the player. Returns what happened, ending with a
## "turn_held" event if any of them now needs orders.
static func run(state: GameState, rules: Ruleset, player_id: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var pending: Array[Unit] = []
	for entity: SimEntity in state.entities.values():
		var unit: Unit = entity as Unit
		if unit != null and unit.owner_id == player_id and unit.goal != null \
				and unit.moves_left > 0:
			pending.append(unit)
	var idle: Array[Unit] = []
	for unit: Unit in pending.duplicate():
		if not pending.has(unit):
			continue
		var partner: Unit = Swap.partner_at(state, rules, unit, unit.goal)
		if partner == null or not pending.has(partner) or partner.goal != unit.position:
			continue
		var swapped: Array[GameEvent] = Swap.perform(state, rules, unit, partner)
		if swapped.is_empty():
			continue
		events.append_array(swapped)
		for done: Unit in [unit, partner]:
			pending.erase(done)
			if done.moves_left > 0:
				idle.append(done)
	# Those behind another queued unit go after it has made room.
	var forced: bool = false
	while not pending.is_empty():
		var moved: bool = false
		for unit: Unit in pending.duplicate():
			if not forced and _is_behind(state, rules, unit, pending):
				continue
			pending.erase(unit)
			moved = true
			events.append_array(_advance(state, rules, unit))
			if unit.goal == null and unit.moves_left > 0:
				idle.append(unit)
		# Units waiting on each other: let them find out they are blocked.
		forced = not moved
	if not idle.is_empty():
		events.append(GameEvent.new("turn_held", {"unit_id": idle[0].id}, player_id))
	return events


## Walks a newly queued unit as far as it can go now. One behind another queued
## unit is left until the turn ends, when that one has made room.
static func start(state: GameState, rules: Ruleset, unit: Unit) -> Array[GameEvent]:
	var queued: Array[Unit] = []
	for entity: SimEntity in state.entities.values():
		var other: Unit = entity as Unit
		if other != null and other.owner_id == unit.owner_id and other.goal != null \
				and other.moves_left > 0:
			queued.append(other)
	if unit.moves_left <= 0 or _is_behind(state, rules, unit, queued):
		return []
	return _advance(state, rules, unit)


## Whether this turn's move would end on a tile another queued unit still holds.
static func _is_behind(
	state: GameState, rules: Ruleset, unit: Unit, pending: Array[Unit]
) -> bool:
	var route: Movement.Route = Movement.route(state, rules, unit, unit.goal)
	if route == null or route.leg().is_empty():
		return false
	var end: Vector2i = route.leg().back()
	var type: UnitType = rules.units[unit.type_id]
	return pending.any(
		func(other: Unit) -> bool:
			return other != unit and other.position == end \
					and Embarking.crowds(state, rules, type, rules.units[other.type_id], end)
	)


static func _advance(state: GameState, rules: Ruleset, unit: Unit) -> Array[GameEvent]:
	var walked: Array[Vector2i] = []
	var blocked: bool = false
	while unit.moves_left > 0 and unit.position != unit.goal:
		var route: Movement.Route = Movement.route(state, rules, unit, unit.goal)
		if route == null:
			blocked = true
			break
		var leg: Array[Vector2i] = route.leg()
		var steps: Array[Vector2i] = Movement.follow(state, rules, unit, leg)
		walked.append_array(steps)
		if unit.position == leg.back() or unit.moves_left <= 0:
			continue
		# Stopped short. Ground that was not known can be walked around.
		var rough: bool = leg.any(
			func(hex: Vector2i) -> bool:
				var tile: Tile = state.map.get_tile(hex)
				var type: UnitType = rules.units[unit.type_id]
				# Water, too: a land unit does not put to sea unawares.
				return not Movement.can_enter(state, rules, type, unit.owner_id, hex, tile) \
						or Borders.is_closed(state, unit.owner_id, state.owner_of(hex)) \
						or (not type.naval and rules.terrain.is_water(tile))
		)
		if not rough or steps.is_empty():
			blocked = true
			break
	var events: Array[GameEvent] = []
	if not walked.is_empty():
		# Moving breaks a unit's defences.
		unit.fortified = false
		events = MoveUnitCommand.movement_events(state, rules, unit, walked)
	if blocked:
		unit.goal = null
		events.append(GameEvent.new("queue_blocked", {"unit_id": unit.id}, unit.owner_id))
	elif unit.position == unit.goal:
		unit.goal = null
	return events
