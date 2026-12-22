class_name Borders
## A unit may not be in another player's territory unless the two are at war, or
## the owner has opened their borders to it.


## Whether a visitor's units are kept out of land this player owns. 0 is nobody.
static func is_closed(state: GameState, visitor: int, land_owner: int) -> bool:
	return land_owner != 0 and land_owner != visitor \
			and not state.diplomacy.at_war(visitor, land_owner) \
			and not state.diplomacy.has_open_borders(land_owner, visitor)


## Moves every unit that is somewhere it may no longer be. Trade units ignore
## borders.
static func expel(state: GameState, rules: Ruleset) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var ids: Array[int] = state.entities.keys()
	ids.sort()
	for id: int in ids:
		var unit: Unit = state.entities[id] as Unit
		if unit == null or TradeRoutes.is_trade(rules, unit) \
				or not is_closed(state, unit.owner_id, state.owner_of(unit.position)):
			continue
		if move_out(state, rules, unit):
			events.append(GameEvent.new("unit_expelled", {"unit_id": id}, unit.owner_id))
	return events


## Puts a unit on the nearest free tile it may be on, preferring at equal distance
## to stay on land or on water. False if there is none anywhere.
static func move_out(state: GameState, rules: Ruleset, unit: Unit) -> bool:
	var type: UnitType = rules.units[unit.type_id]
	var afloat: bool = rules.terrain.is_water(state.map.get_tile(unit.position))
	var seen: Dictionary[Vector2i, bool] = {unit.position: true}
	var ring: Array[Vector2i] = [unit.position]
	while not ring.is_empty():
		var next_ring: Array[Vector2i] = []
		for hex: Vector2i in ring:
			for next: Vector2i in state.map.neighbors(hex):
				if state.map.get_tile(next) != null and not seen.has(next):
					seen[next] = true
					next_ring.append(next)
		next_ring.sort()
		var other_kind: Variant = null
		for hex: Vector2i in next_ring:
			if not _is_free(state, rules, unit, type, hex):
				continue
			if rules.terrain.is_water(state.map.get_tile(hex)) == afloat:
				_place(unit, hex)
				return true
			if other_kind == null:
				other_kind = hex
		if other_kind != null:
			_place(unit, other_kind)
			return true
		ring = next_ring
	return false


static func _is_free(
	state: GameState, rules: Ruleset, unit: Unit, type: UnitType, hex: Vector2i
) -> bool:
	if is_closed(state, unit.owner_id, state.owner_of(hex)) \
			or not Movement.can_enter(state, rules, type, unit.owner_id, hex, state.map.get_tile(hex)):
		return false
	var city: City = state.city_at(hex)
	if city != null and city.owner_id != unit.owner_id:
		return false
	return state.units_at(hex).all(func(other: Unit) -> bool:
		return TradeRoutes.is_trade(rules, other) or other.owner_id == unit.owner_id \
				and not Embarking.crowds(state, rules, type, rules.units[other.type_id], hex)
	)


static func _place(unit: Unit, hex: Vector2i) -> void:
	unit.position = hex
	unit.goal = null
	unit.stir()
