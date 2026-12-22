class_name Placement
## Finds room for a new unit.


## The center, or the first tile next to it, where a new unit of this type can
## stand. Null if there is none.
static func free_hex(
	state: GameState, rules: Ruleset, unit_type: UnitType, owner: int, center: Vector2i
) -> Variant:
	var candidates: Array[Vector2i] = [center]
	candidates.append_array(state.map.neighbors(center))
	for hex: Vector2i in candidates:
		var tile: Tile = state.map.get_tile(hex)
		if tile == null or not Movement.can_enter(state, rules, unit_type, owner, hex, tile) \
				or (not unit_type.naval and rules.terrain.is_water(tile)):
			continue
		if Borders.is_closed(state, owner, state.owner_of(hex)):
			continue
		var city: City = state.city_at(hex)
		if city != null and city.owner_id != owner:
			continue
		var free: bool = state.units_at(hex).all(func(other: Unit) -> bool:
			# Trade units share with anyone.
			if unit_type.unit_class == UnitType.UnitClass.TRADE \
					or TradeRoutes.is_trade(rules, other):
				return true
			return other.owner_id == owner \
					and not Embarking.crowds(state, rules, unit_type, rules.units[other.type_id], hex)
		)
		if free:
			return hex
	return null
