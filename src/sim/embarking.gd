class_name Embarking
## Land units on water. A unit that is not a ship is embarked while it stands on a
## water tile. The numbers are in EmbarkSettings.

## What a technology's list of unlocks calls it.
const TITLE: String = "Embarking"


static func is_embarked(state: GameState, rules: Ruleset, unit: Unit) -> bool:
	var tile: Tile = state.map.get_tile(unit.position)
	return not rules.units[unit.type_id].naval and tile != null and rules.terrain.is_water(tile)


## Whether this player's units of this type can go onto water.
static func can_embark(state: GameState, rules: Ruleset, type: UnitType, owner: int) -> bool:
	return rules.embark.enabled and type.can_embark and Research.lock_problem(
		state, rules, owner, TITLE, rules.embark.requires_technology
	).is_empty()


## The unit's movement points per turn, where it is.
static func movement(state: GameState, rules: Ruleset, unit: Unit) -> int:
	if is_embarked(state, rules, unit):
		return embarked_movement(state, rules, unit.owner_id)
	return rules.units[unit.type_id].movement


## The movement points of this player's embarked units.
static func embarked_movement(state: GameState, rules: Ruleset, owner: int) -> int:
	return rules.embark.movement \
			+ Research.bonus(state, rules, owner, Research.EMBARKED_MOVEMENT)


## Whether two units of one player are too alike to share the hex. Trade units
## never are. On water a ship
## and an embarked unit of the same class can.
static func crowds(
	state: GameState, rules: Ruleset, a: UnitType, b: UnitType, hex: Vector2i
) -> bool:
	if a.unit_class != b.unit_class or a.unit_class == UnitType.UnitClass.TRADE:
		return false
	return a.naval == b.naval or not rules.terrain.is_water(state.map.get_tile(hex))
