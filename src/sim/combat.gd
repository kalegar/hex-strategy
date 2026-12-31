class_name Combat
## Who can attack what, how much damage it does, and what happens after.
##
## Damage is a base amount scaled by the difference in strength, then by a random
## factor. A wounded fighter is weaker, down to half strength. The defender gains
## the tile's defence bonus. Only ranged attacks cross the shore, except that a
## ship can attack a city from the water, and an embarked melee unit can land and
## attack the shore, doing less damage.


const _NOTHING: String = "Nothing to attack there"


## What an attack on a hex is expected to do, without the random factor's result.
class Forecast:
	var dealt_min: int
	var dealt_max: int
	## Percent taken off the damage dealt, for an attack from the water.
	var landing_penalty: int
	## Both 0 when the defender cannot strike back.
	var taken_min: int
	var taken_max: int


## Why this unit cannot attack the hex, judging by the hexes its owner can see.
## Empty if it can.
static func check(
	state: GameState, rules: Ruleset, attacker: Unit, hex: Vector2i,
	visible: Dictionary[Vector2i, bool]
) -> String:
	var type: UnitType = rules.units[attacker.type_id]
	if type.strength <= 0 or type.unit_class != UnitType.UnitClass.MILITARY:
		return "This unit cannot attack"
	if attacker.moves_left <= 0:
		return "The unit has no movement left"
	# The same answer as for an empty hex, so that guessing reveals nothing.
	if not visible.has(hex):
		return _NOTHING
	var target: SimEntity = target_at(state, rules, hex)
	if target == null or target.owner_id == attacker.owner_id:
		return _NOTHING
	if not state.diplomacy.at_war(attacker.owner_id, target.owner_id):
		return "You are not at war with them"
	var reach: int = type.attack_range if is_ranged(type) else 1
	if state.map.distance(attacker.position, hex) > reach:
		return "Out of range"
	if not Visibility.sight_from(state.map, rules, attacker.position, reach).has(hex):
		return "Something blocks the line of fire"
	if Embarking.is_embarked(state, rules, attacker):
		if is_ranged(type) or rules.terrain.is_water(state.map.get_tile(hex)):
			return "Embarked units can only attack by landing"
	var unit: Unit = target as Unit
	if not is_ranged(type) and unit != null \
			and rules.terrain.is_water(state.map.get_tile(hex)) != type.naval:
		return "Only ranged attacks reach across the shore"
	if is_ranged(type) and unit != null \
			and rules.units[unit.type_id].unit_class == UnitType.UnitClass.CIVILIAN:
		return "Ranged units cannot attack civilians"
	if unit != null and rules.units[unit.type_id].unit_class == UnitType.UnitClass.CIVILIAN \
			and Borders.is_closed(state, attacker.owner_id, state.owner_of(hex)):
		return "Their unit is in territory closed to you"
	return ""


## The hexes this unit can attack now.
static func targets(state: GameState, rules: Ruleset, attacker: Unit) -> Array[Vector2i]:
	var visible: Dictionary[Vector2i, bool] = Visibility.visible_hexes(
		state, rules, attacker.owner_id
	)
	var type: UnitType = rules.units[attacker.type_id]
	var result: Array[Vector2i] = []
	for hex: Vector2i in state.map.hexes_in_range(attacker.position, maxi(1, type.attack_range)):
		if check(state, rules, attacker, hex, visible).is_empty():
			result.append(hex)
	return result


## The hexes a ranged unit can fire into: those in its range that it has a clear
## line to and its owner can see, along with its own. Empty for any other unit,
## and for an embarked one.
static func firing_area(state: GameState, rules: Ruleset, unit: Unit) -> Array[Vector2i]:
	var type: UnitType = rules.units[unit.type_id]
	if not is_ranged(type) or Embarking.is_embarked(state, rules, unit):
		return []
	return _area(state, rules, unit.owner_id, unit.position, type.attack_range)


## The same for a city.
static func city_firing_area(state: GameState, rules: Ruleset, city: City) -> Array[Vector2i]:
	return _area(state, rules, city.owner_id, city.position, rules.combat.city_range)


static func _area(
	state: GameState, rules: Ruleset, owner_id: int, from: Vector2i, reach: int
) -> Array[Vector2i]:
	var visible: Dictionary[Vector2i, bool] = Visibility.visible_hexes(state, rules, owner_id)
	var result: Array[Vector2i] = []
	for hex: Vector2i in Visibility.sight_from(state.map, rules, from, reach):
		if visible.has(hex) and state.map.get_tile(hex) != null:
			result.append(hex)
	return result


## What an attack on the hex would hit: a city, else a ship, else a military
## unit, else a civilian. Null if there is nothing.
static func target_at(state: GameState, rules: Ruleset, hex: Vector2i) -> SimEntity:
	var city: City = state.city_at(hex)
	if city != null:
		return city
	var military: Unit = null
	var civilian: Unit = null
	for unit: Unit in state.units_at(hex):
		var type: UnitType = rules.units[unit.type_id]
		# Trade units are not attacked, but plundered by moving onto them.
		if type.unit_class == UnitType.UnitClass.TRADE:
			continue
		# A ship shields whatever shares its tile.
		if type.naval:
			return unit
		if type.unit_class == UnitType.UnitClass.MILITARY:
			military = unit
		else:
			civilian = unit
	return military if military != null else civilian


static func is_ranged(type: UnitType) -> bool:
	return type.ranged_strength > 0


## A city's most health: the base, plus the percent its buildings add.
static func max_health(rules: Ruleset, city: City) -> int:
	var percent: int = 100
	for id: String in city.buildings:
		percent += rules.buildings[id].city_health_percent
	return rules.combat.city_health * percent / 100


## The percent its buildings add to the damage of a city's shot.
static func city_attack_percent(rules: Ruleset, city: City) -> int:
	var percent: int = 0
	for id: String in city.buildings:
		percent += rules.buildings[id].city_attack_percent
	return percent


## A city's strength grows with its population and with a unit stationed there.
static func city_strength(state: GameState, rules: Ruleset, city: City) -> float:
	var strength: float = rules.combat.city_strength + rules.combat.city_strength_per_citizen * city.population
	for unit: Unit in state.units_at(city.position):
		strength += rules.units[unit.type_id].strength / 2.0
	return strength * (1.0 + rules.terrain.defence(state.map.get_tile(city.position)) / 100.0)


static func forecast(
	state: GameState, rules: Ruleset, attacker: Unit, hex: Vector2i
) -> Forecast:
	var strengths: Vector2 = _strengths(state, rules, attacker, hex)
	var result: Forecast = Forecast.new()
	if Embarking.is_embarked(state, rules, attacker):
		result.landing_penalty = rules.embark.landing_penalty
	var target: SimEntity = target_at(state, rules, hex)
	# A civilian on its own is captured without a fight.
	if strengths.y <= 0.0:
		return result
	result.dealt_min = _dealt_by(state, rules, attacker, damage(
		rules, strengths.x, strengths.y, rules.combat.min_factor
	))
	result.dealt_max = _dealt_by(state, rules, attacker, damage(
		rules, strengths.x, strengths.y, rules.combat.max_factor
	))
	if not is_ranged(rules.units[attacker.type_id]) and _strikes_back(state, rules, target):
		result.taken_min = _returned_by(state, rules, target, damage(
			rules, strengths.y, strengths.x, rules.combat.min_factor
		))
		result.taken_max = _returned_by(state, rules, target, damage(
			rules, strengths.y, strengths.x, rules.combat.max_factor
		))
	return result


static func damage(rules: Ruleset, from: float, against: float, factor: float) -> int:
	var lead: float = (from - against) / rules.combat.strength_scale
	return maxi(1, roundi(rules.combat.base_damage * exp(lead) * factor))


## Carries out an attack that has passed check. Returns what happened.
static func resolve(
	state: GameState, rules: Ruleset, attacker: Unit, hex: Vector2i
) -> Dictionary:
	var type: UnitType = rules.units[attacker.type_id]
	var ranged: bool = is_ranged(type)
	var target: SimEntity = target_at(state, rules, hex)
	var strengths: Vector2 = _strengths(state, rules, attacker, hex)
	var outcome: Dictionary = {
		"dealt": 0, "taken": 0, "destroyed": false, "lost": false, "captured": false
	}
	attacker.moves_left = 0
	attacker.stir()

	var city: City = target as City
	var unit: Unit = target as Unit
	if unit != null and strengths.y <= 0.0:
		if _holds_post(state, rules, attacker):
			_capture_units(state, rules, attacker.owner_id, hex)
		else:
			_advance(state, rules, attacker, hex)
		outcome["captured"] = true
		return outcome

	var dealt: int = _dealt_by(
		state, rules, attacker, damage(rules, strengths.x, strengths.y, _roll(state, rules))
	)
	var taken: int = 0
	if not ranged and _strikes_back(state, rules, target):
		taken = _returned_by(
			state, rules, target, damage(rules, strengths.y, strengths.x, _roll(state, rules))
		)
	if city != null:
		# Only a melee unit can finish a city off.
		dealt = mini(dealt, city.health - (1 if ranged else 0))
		city.health -= dealt
		outcome["dealt"] = dealt
		if city.health <= 0:
			_capture_city(state, rules, city, attacker.owner_id)
			# Taking a city costs what the fight did, which the captor survives.
			attacker.health = maxi(1, attacker.health - taken)
			outcome["taken"] = taken
			_advance(state, rules, attacker, hex)
			outcome["captured"] = true
			return outcome
	else:
		outcome["dealt"] = mini(dealt, unit.health)
		unit.health -= dealt
		if unit.health <= 0:
			WarScore.unit_lost(state, rules, unit.type_id, unit.owner_id, attacker.owner_id)
			state.remove_entity(unit.id)
			outcome["destroyed"] = true
			# The winner of a fight survives it.
			attacker.health = maxi(1, attacker.health - taken)
			outcome["taken"] = taken
			# Another military unit may still hold the tile.
			if not ranged and not _holds_post(state, rules, attacker) and not _is_held(state, rules, hex):
				_advance(state, rules, attacker, hex)
			return outcome

	attacker.health -= taken
	outcome["taken"] = taken
	if attacker.health <= 0:
		WarScore.unit_lost(state, rules, attacker.type_id, attacker.owner_id, target.owner_id)
		state.remove_entity(attacker.id)
		outcome["lost"] = true
	return outcome


## Heals units that did nothing this turn, and every city. Call before movement
## is refreshed.
static func heal(state: GameState, rules: Ruleset) -> void:
	for entity: SimEntity in state.entities.values():
		var city: City = entity as City
		var unit: Unit = entity as Unit
		if city != null:
			city.health = mini(max_health(rules, city), city.health + rules.combat.city_healing)
		elif unit != null and unit.moves_left >= Embarking.movement(state, rules, unit):
			var amount: int = _healing(state, rules, unit)
			unit.health = mini(rules.units[unit.type_id].health, unit.health + amount)


## Why this city cannot fire on the hex, judging by the hexes its owner can see.
## Empty if it can. A city fires on enemy military units, not on civilians or cities.
static func city_check(
	state: GameState, rules: Ruleset, city: City, hex: Vector2i,
	visible: Dictionary[Vector2i, bool]
) -> String:
	if city.has_fired:
		return "The city has already fired"
	# The same answer as for an empty hex, so that guessing reveals nothing.
	if not visible.has(hex):
		return _NOTHING
	var unit: Unit = target_at(state, rules, hex) as Unit
	if unit == null or unit.owner_id == city.owner_id:
		return _NOTHING
	if not state.diplomacy.at_war(city.owner_id, unit.owner_id):
		return "You are not at war with them"
	if state.map.distance(city.position, hex) > rules.combat.city_range:
		return "Out of range"
	if not Visibility.sight_from(
		state.map, rules, city.position, rules.combat.city_range
	).has(hex):
		return "Something blocks the line of fire"
	if rules.units[unit.type_id].unit_class == UnitType.UnitClass.CIVILIAN:
		return "Ranged units cannot attack civilians"
	return ""


## The hexes this city can fire on now. A caller asking about several cities may
## pass what their owner can see, so that it is worked out only once.
static func city_targets(
	state: GameState, rules: Ruleset, city: City, seen: Dictionary[Vector2i, bool] = {}
) -> Array[Vector2i]:
	var visible: Dictionary[Vector2i, bool] = seen
	if visible.is_empty():
		visible = Visibility.visible_hexes(state, rules, city.owner_id)
	var result: Array[Vector2i] = []
	for hex: Vector2i in state.map.hexes_in_range(city.position, rules.combat.city_range):
		if city_check(state, rules, city, hex, visible).is_empty():
			result.append(hex)
	return result


## What a city's shot at the hex is expected to do. It takes no return fire.
static func city_forecast(
	state: GameState, rules: Ruleset, city: City, hex: Vector2i
) -> Forecast:
	var result: Forecast = Forecast.new()
	var unit: Unit = target_at(state, rules, hex) as Unit
	var attack: float = _city_attack(rules, city)
	var defence: float = _defence(state, rules, unit, hex)
	result.dealt_min = _city_damage(rules, city, damage(rules, attack, defence, rules.combat.min_factor))
	result.dealt_max = _city_damage(rules, city, damage(rules, attack, defence, rules.combat.max_factor))
	return result


## Carries out a shot that has passed city_check. Returns what happened, in the
## same form as resolve.
static func city_resolve(
	state: GameState, rules: Ruleset, city: City, hex: Vector2i
) -> Dictionary:
	var unit: Unit = target_at(state, rules, hex) as Unit
	var outcome: Dictionary = {
		"dealt": 0, "taken": 0, "destroyed": false, "lost": false, "captured": false
	}
	city.has_fired = true
	var dealt: int = _city_damage(rules, city, damage(
		rules, _city_attack(rules, city), _defence(state, rules, unit, hex), _roll(state, rules)
	))
	outcome["dealt"] = mini(dealt, unit.health)
	unit.health -= dealt
	if unit.health <= 0:
		WarScore.unit_lost(state, rules, unit.type_id, unit.owner_id, city.owner_id)
		state.remove_entity(unit.id)
		outcome["destroyed"] = true
	return outcome


## Health a resting unit regains: more in its own land, less in the land of a
## player it is at war with, and the middle amount everywhere else.
static func _healing(state: GameState, rules: Ruleset, unit: Unit) -> int:
	var owner: int = state.owner_of(unit.position)
	if owner == unit.owner_id:
		return rules.combat.healing_friendly
	# Embarked units, like ships, heal only at home.
	if Embarking.is_embarked(state, rules, unit):
		return 0
	var naval: bool = rules.units[unit.type_id].naval
	if owner != 0 and state.diplomacy.at_war(unit.owner_id, owner):
		return rules.combat.naval_healing_hostile if naval else rules.combat.healing_hostile
	return rules.combat.naval_healing_neutral if naval else rules.combat.healing_neutral


## The attacker's and defender's strength, as (x, y). The defender's is 0 for a
## civilian.
static func _strengths(
	state: GameState, rules: Ruleset, attacker: Unit, hex: Vector2i
) -> Vector2:
	var type: UnitType = rules.units[attacker.type_id]
	var attack: float = type.ranged_strength if is_ranged(type) else type.strength
	attack *= _condition(attacker.health, type.health)
	var target: SimEntity = target_at(state, rules, hex)
	var city: City = target as City
	if city != null:
		return Vector2(attack, city_strength(state, rules, city))
	var unit: Unit = target as Unit
	if unit == null:
		return Vector2(attack, 0.0)
	return Vector2(attack, _defence(state, rules, unit, hex))


## A unit's strength in defence on its hex, with cover, fortifying and wounds.
static func _defence(state: GameState, rules: Ruleset, unit: Unit, hex: Vector2i) -> float:
	var defender: UnitType = rules.units[unit.type_id]
	if Embarking.is_embarked(state, rules, unit):
		var military: bool = defender.unit_class == UnitType.UnitClass.MILITARY
		var afloat: float = rules.embark.strength if military else 0
		return afloat * _condition(unit.health, defender.health)
	var tile: Tile = state.map.get_tile(hex)
	var cover: int = rules.terrain.defence(tile) + rules.terrain.improvement_defence(tile)
	if unit.fortified:
		cover += rules.combat.fortify_bonus
	var bonus: float = 1.0 + cover / 100.0
	return defender.strength * bonus * _condition(unit.health, defender.health)


## Damage from a city's shot, with what its buildings add.
static func _city_damage(rules: Ruleset, city: City, amount: int) -> int:
	return roundi(amount * (100 + city_attack_percent(rules, city)) / 100.0)


static func _city_attack(rules: Ruleset, city: City) -> float:
	return rules.combat.city_ranged_strength * _condition(city.health, max_health(rules, city))


## Damage dealt by a military unit, less what its owner's unpaid upkeep takes off.
static func _dealt_by(state: GameState, rules: Ruleset, attacker: Unit, amount: int) -> int:
	if Embarking.is_embarked(state, rules, attacker):
		amount = maxi(1, roundi(amount * (100 - rules.embark.landing_penalty) / 100.0))
	return Economy.weakened(state, rules, attacker.owner_id, amount)


## Embarked units take what comes to them.
static func _strikes_back(state: GameState, rules: Ruleset, target: SimEntity) -> bool:
	var unit: Unit = target as Unit
	return target != null and (unit == null or not Embarking.is_embarked(state, rules, unit))


## Damage struck back by whatever was attacked. A unit's is weakened by its
## owner's unpaid upkeep, a city's is not.
static func _returned_by(state: GameState, rules: Ruleset, target: SimEntity, amount: int) -> int:
	return Economy.weakened(state, rules, target.owner_id, amount) if target is Unit else amount


static func _condition(health: int, full: int) -> float:
	return 0.5 + 0.5 * health / full


static func _roll(state: GameState, rules: Ruleset) -> float:
	return state.rng.randf_range(rules.combat.min_factor, rules.combat.max_factor)


static func _is_held(state: GameState, rules: Ruleset, hex: Vector2i) -> bool:
	return state.units_at(hex).any(func(unit: Unit) -> bool:
		return rules.units[unit.type_id].unit_class == UnitType.UnitClass.MILITARY
	)


## Whether the unit is in its own city, or on an improvement that defends it,
## such as a Fort, on anyone's land. It does not leave either by winning a fight.
static func _holds_post(state: GameState, rules: Ruleset, unit: Unit) -> bool:
	var city: City = state.city_at(unit.position)
	if city != null and city.owner_id == unit.owner_id:
		return true
	return rules.terrain.improvement_defence(state.map.get_tile(unit.position)) > 0


## Moves the attacker into a hex it has cleared, capturing any civilian there.
static func _advance(state: GameState, rules: Ruleset, attacker: Unit, hex: Vector2i) -> void:
	if Borders.is_closed(state, attacker.owner_id, state.owner_of(hex)):
		return
	_capture_units(state, rules, attacker.owner_id, hex)
	attacker.position = hex
	Visibility.reveal(state, rules, attacker.owner_id)


## Hands the units on a cleared hex to the captor. Trade units are left.
static func _capture_units(state: GameState, rules: Ruleset, captor: int, hex: Vector2i) -> void:
	for other: Unit in state.units_at(hex):
		if other.owner_id != captor and not TradeRoutes.is_trade(rules, other):
			WarScore.unit_lost(state, rules, other.type_id, other.owner_id, captor)
			other.owner_id = captor
			other.moves_left = 0
			other.stir()


## The city and its land change hands. A unit stationed there is lost.
static func _capture_city(state: GameState, rules: Ruleset, city: City, captor: int) -> void:
	WarScore.city_lost(state, rules, city, captor)
	for unit: Unit in state.units_at(city.position):
		if rules.units[unit.type_id].unit_class == UnitType.UnitClass.MILITARY:
			WarScore.unit_lost(state, rules, unit.type_id, unit.owner_id, captor)
			state.remove_entity(unit.id)
	var loser: int = city.owner_id
	# What made it a capital does not serve a captor.
	Capitals.leave(rules, city)
	city.owner_id = captor
	city.occupied = captor != city.founder
	city.resistance = 0
	# Not turned on its former owner on the turn it falls.
	city.has_fired = true
	city.health = max_health(rules, city) / 2
	city.population = maxi(1, city.population - 1)
	if city.occupied:
		city.resistance = CityRules.resistance_turns(rules, city.population)
	city.queue.clear()
	city.locked.clear()
	city.saved_production.clear()
	city.idle_turns.clear()
	city.overflow = 0
	city.border_progress = 0
	# Each captor has to settle the people for themselves.
	for id: String in city.buildings.duplicate():
		if rules.buildings[id].ends_occupation:
			city.buildings.erase(id)
	for hex: Vector2i in state.tiles_of_city(city.id):
		state.claim(hex, captor, city.id)
	Capitals.settle(state, rules, loser)
	Capitals.settle(state, rules, captor)
	CityRules.assign_workers(state, rules, city)
	# Losing the city may take away the sight of it, but not the knowledge.
	var lost: Dictionary[Vector2i, bool] = {city.position: true}
	for hex: Vector2i in state.tiles_of_city(city.id):
		lost[hex] = true
	state.memory_of(loser).record(state, lost)
