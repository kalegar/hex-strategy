class_name AiShips
## What an AI does with ships: which it wants, and where they sail. AiWar makes
## their attacks, as it does its soldiers'. Judged from the AI's own view.


static func is_ship(type: UnitType) -> bool:
	return type.unit_class == UnitType.UnitClass.MILITARY and type.naval


## The player's ships that can still act, whatever their orders.
static func ships(view: GameState, rules: Ruleset, player_id: int) -> Array[Unit]:
	return Economy.military_units(view, rules, player_id).filter(
		func(unit: Unit) -> bool: return unit.moves_left > 0 and is_ship(rules.units[unit.type_id])
	)


## The next ship of the fleet, if this city should build it now: there is an enemy
## off the player's coasts, or a coastal city to fight, that a ship from here
## could sail to. `coming` names the units it has or is building.
static func wanted(
	view: GameState, rules: Ruleset, player_id: int, city: City, coming: Array[String]
) -> Array[String]:
	var ship: String = _next_of_fleet(view, rules, player_id, coming)
	if ship.is_empty() or not CityRules.is_coastal(view, rules, city.position):
		return []
	var raiders: Array[Vector2i] = _raiders(view, rules, player_id)
	var coasts: Array[City] = _coasts_to_fight(view, rules, player_id)
	if raiders.is_empty() and coasts.is_empty():
		return []
	# One search for all of them, from where the ship would start.
	var built: Unit = Unit.create(rules.units[ship], player_id, city.position)
	var found: Callable = func(hex: Vector2i) -> bool:
		return raiders.has(hex) or coasts.any(
			func(other: City) -> bool: return view.map.distance(hex, other.position) <= 1
		)
	if AiUnits.path(view, rules, player_id, built, found).is_empty():
		return []
	return [ship]


## A move by a ship: after enemies off the player's coasts first, then to cover
## the unit it escorts, then to the coastal enemy city nearest its own, or failing
## that any it can get to. A badly damaged one, or one with none of these, makes
## for home waters, where alone it heals.
static func sail(view: GameState, rules: Ruleset, player_id: int) -> Array[Command]:
	var fleet: Array[Unit] = ships(view, rules, player_id)
	if fleet.is_empty():
		return []
	var raiders: Array[Vector2i] = _raiders(view, rules, player_id)
	var escorted: Dictionary[int, Vector2i] = _escorts(view, rules, player_id)
	var cities: Array[Vector2i] = []
	for city: City in AiWar._nearest_first(
		view, player_id, _coastal(view, rules, AiWar._enemy_cities(view, player_id))
	):
		cities.append(city.position)
	for unit: Unit in fleet:
		if not AiWar._needs_rest(view, rules, unit):
			var reach: int = maxi(1, rules.units[unit.type_id].attack_range)
			# Where to be, and how near, best first. Each is searched for in turn, so
			# there are only a few.
			var goals: Array[Array] = [[raiders, reach]]
			if escorted.has(unit.id):
				var charge: Array[Vector2i] = [escorted[unit.id]]
				# On top of it, which shields it, or else beside it.
				goals.append([charge, 0])
				goals.append([charge, 1])
			goals.append([cities.slice(0, 1), reach])
			goals.append([cities.slice(1), reach])
			var busy: bool = false
			for goal: Array in goals:
				var targets: Array[Vector2i] = goal[0]
				var near: int = goal[1]
				if targets.is_empty():
					continue
				var within: Callable = func(hex: Vector2i) -> bool:
					return targets.any(
						func(at: Vector2i) -> bool: return view.map.distance(hex, at) <= near
					)
				busy = within.call(unit.position)
				if busy:
					break
				var way: Array[Command] = AiUnits.go(view, rules, player_id, unit,
					func(hex: Vector2i) -> bool:
						return not _has_ship(view, rules, hex) and within.call(hex)
				)
				if not way.is_empty():
					return way
			if busy:
				continue
		if view.owner_of(unit.position) == player_id:
			continue
		var home: Array[Command] = AiUnits.go(view, rules, player_id, unit,
			func(hex: Vector2i) -> bool:
				return view.owner_of(hex) == player_id and not _has_ship(view, rules, hex)
		)
		if not home.is_empty():
			return home
	return []


## The hex each escorting ship is to cover, by the ship's ID: that of one of the
## player's embarked units, settlers first and then soldiers, each taking the
## nearest healthy ship left. Nothing at peace, as nobody can attack then.
static func _escorts(
	view: GameState, rules: Ruleset, player_id: int
) -> Dictionary[int, Vector2i]:
	var result: Dictionary[int, Vector2i] = {}
	if not AiWar.is_at_war(view, player_id):
		return result
	var spare: Array = []
	var afloat: Array[Array] = []
	for entity: SimEntity in view.entities.values():
		var unit: Unit = entity as Unit
		if unit == null or unit.owner_id != player_id:
			continue
		var type: UnitType = rules.units[unit.type_id]
		if is_ship(type):
			if not AiWar._needs_rest(view, rules, unit):
				spare.append(unit)
		elif Embarking.is_embarked(view, rules, unit):
			var rank: int = 0 if type.founds_cities else (1 if AiCities.is_soldier(type) else 2)
			afloat.append([rank, unit.id, unit.position])
	afloat.sort()
	for charge: Array in afloat:
		var at: Vector2i = charge[2]
		# One ship covers all that share a hex.
		if spare.is_empty() or result.values().has(at):
			continue
		var nearest: Unit = spare[0]
		for ship: Unit in spare:
			var nearer: int = view.map.distance(ship.position, at) \
					- view.map.distance(nearest.position, at)
			if nearer < 0 or (nearer == 0 and ship.id < nearest.id):
				nearest = ship
		result[nearest.id] = at
		spare.erase(nearest)
	return result


## The first ship the fleet still lacks of those the player can build, or an empty
## string.
static func _next_of_fleet(
	view: GameState, rules: Ruleset, player_id: int, coming: Array[String]
) -> String:
	var spare: Array[String] = coming.duplicate()
	for id: String in rules.ai.fleet:
		if not rules.units.has(id) or not is_ship(rules.units[id]):
			continue
		if spare.has(id):
			spare.erase(id)
		elif Research.item_lock_problem(view, rules, player_id, id).is_empty():
			return id
	return ""


## Where enemy soldiers and ships are on the water near the player's coastal
## cities.
static func _raiders(view: GameState, rules: Ruleset, player_id: int) -> Array[Vector2i]:
	var own: Array = view.cities().filter(
		func(city: City) -> bool: return city.owner_id == player_id
	)
	var coasts: Array[City] = _coastal(view, rules, own)
	var result: Array[Vector2i] = []
	for foe: Unit in AiWar.enemies(view, rules, player_id):
		var afloat: bool = rules.units[foe.type_id].naval \
				or Embarking.is_embarked(view, rules, foe)
		# One in its own port is not out raiding.
		if afloat and view.city_at(foe.position) == null and coasts.any(
			func(city: City) -> bool:
				return view.map.distance(city.position, foe.position) <= rules.ai.threat_radius
		):
			result.append(foe.position)
	return result


## The coastal cities of those it is at war with, or else is building an army
## against.
static func _coasts_to_fight(view: GameState, rules: Ruleset, player_id: int) -> Array[City]:
	var cities: Array[City] = AiWar._enemy_cities(view, player_id)
	if cities.is_empty() and AiWar.wants_army(view, rules, player_id):
		var others: Array = AiWar._prospects(view, player_id).map(
			func(prospect: Vector3i) -> int: return prospect.x
		)
		cities = view.cities().filter(
			func(city: City) -> bool: return others.has(city.owner_id)
		)
	return _coastal(view, rules, cities)


static func _coastal(view: GameState, rules: Ruleset, cities: Array) -> Array[City]:
	var result: Array[City] = []
	result.assign(cities.filter(
		func(city: City) -> bool: return CityRules.is_coastal(view, rules, city.position)
	))
	return result


static func _has_ship(view: GameState, rules: Ruleset, hex: Vector2i) -> bool:
	return view.units_at(hex).any(
		func(unit: Unit) -> bool: return is_ship(rules.units[unit.type_id])
	)
