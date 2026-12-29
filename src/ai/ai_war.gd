class_name AiWar
## What an AI does about war: when it starts one, how its army gathers and takes
## cities, how its cities and soldiers defend, and how its settlers keep away.
## Judged from the AI's own view and what it remembers.


static func is_at_war(view: GameState, player_id: int) -> bool:
	return view.living_player_ids().any(
		func(other: int) -> bool: return view.diplomacy.at_war(player_id, other)
	)


## The enemy's military units in sight.
static func enemies(view: GameState, rules: Ruleset, player_id: int) -> Array[Unit]:
	var result: Array[Unit] = []
	for entity: SimEntity in view.entities.values():
		var unit: Unit = entity as Unit
		if unit != null and rules.units[unit.type_id].unit_class == UnitType.UnitClass.MILITARY \
				and view.diplomacy.at_war(player_id, unit.owner_id):
			result.append(unit)
	return result


## The player's cities with an enemy close by.
static func threatened(view: GameState, rules: Ruleset, player_id: int) -> Array[City]:
	# One stationed in its own city is not coming.
	var foes: Array = enemies(view, rules, player_id).filter(func(foe: Unit) -> bool:
		var city: City = view.city_at(foe.position)
		return city == null or city.owner_id != foe.owner_id
	)
	return view.cities().filter(func(city: City) -> bool:
		return city.owner_id == player_id and foes.any(func(foe: Unit) -> bool:
			return view.map.distance(city.position, foe.position) <= rules.ai.threat_radius
		)
	)


## The hexes too close to an enemy for a settler.
static func danger(view: GameState, rules: Ruleset, player_id: int) -> Dictionary[Vector2i, bool]:
	var result: Dictionary[Vector2i, bool] = {}
	for foe: Unit in enemies(view, rules, player_id):
		for hex: Vector2i in view.map.hexes_in_range(foe.position, rules.ai.settler_danger):
			result[hex] = true
	return result


## For each city that can fire, a shot: at what it can destroy, and failing that
## at what is weakest.
static func city_shots(view: GameState, rules: Ruleset, player_id: int) -> Array[Command]:
	var result: Array[Command] = []
	var foes: Array[Unit] = enemies(view, rules, player_id)
	if foes.is_empty():
		return result
	# Dear, so worked out only once a city has an enemy in range, and then shared.
	var seen: Dictionary[Vector2i, bool] = {}
	for city: City in view.cities():
		if city.owner_id != player_id or city.has_fired or not foes.any(
			func(foe: Unit) -> bool:
				return view.map.distance(city.position, foe.position) <= rules.combat.city_range
		):
			continue
		if seen.is_empty():
			seen = Visibility.visible_hexes(view, rules, player_id)
		var best: Vector2i
		var best_score: int = -1000000
		for hex: Vector2i in Combat.city_targets(view, rules, city, seen):
			var unit: Unit = Combat.target_at(view, rules, hex) as Unit
			if AiPeace.suing(view, rules, player_id, unit.owner_id):
				continue
			var kills: bool = Combat.city_forecast(view, rules, city, hex).dealt_min >= unit.health
			var score: int = (1000 if kills else 0) - unit.health
			if score > best_score:
				best_score = score
				best = hex
		if best_score > -1000000:
			result.append(CityAttackCommand.create(player_id, city.id, best))
	return result


## Attacks worth making, the best first. A soldier guarding a city takes on only
## the enemy units near one. The others take on any, and cities too.
static func attacks(view: GameState, rules: Ruleset, player_id: int) -> Array[Command]:
	var foes: Array[Unit] = enemies_and_civilians(view, player_id)
	var cities: Array = view.cities().filter(
		func(city: City) -> bool: return city.owner_id == player_id
	)
	var near_home: Array = foes.filter(func(foe: Unit) -> bool:
		return cities.any(func(city: City) -> bool:
			return view.map.distance(city.position, foe.position) <= rules.ai.threat_radius
		)
	)
	var enemy_cities: Array[City] = _enemy_cities(view, player_id)
	var found: Array[Array] = []
	# Ships attack as soldiers do.
	var soldiers: Array[Unit] = _soldiers(view, rules, player_id)
	soldiers.append_array(AiShips.ships(view, rules, player_id))
	if foes.is_empty() and enemy_cities.is_empty():
		soldiers.clear()
	for unit: Unit in soldiers:
		var reach: int = maxi(1, rules.units[unit.type_id].attack_range)
		var within_reach: Callable = func(target: SimEntity) -> bool:
			var at: Vector2i = (target as Unit).position if target is Unit else (target as City).position
			return view.map.distance(unit.position, at) <= reach
		# Looking for targets is dear, so only with something in reach.
		if not foes.any(within_reach) and not enemy_cities.any(within_reach):
			continue
		var free: bool = AiUnits.post(view, rules, player_id, unit) == null
		for hex: Vector2i in Combat.targets(view, rules, unit):
			var target: SimEntity = Combat.target_at(view, rules, hex)
			if (not free and not (target is Unit and near_home.has(target))) \
					or AiPeace.suing(view, rules, player_id, target.owner_id):
				continue
			var forecast: Combat.Forecast = Combat.forecast(view, rules, unit, hex)
			var score: int = forecast.dealt_min - forecast.taken_max
			if target is City:
				var takes: bool = not Combat.is_ranged(rules.units[unit.type_id]) \
						and forecast.dealt_min >= (target as City).health
				# A wounded one rests rather than wearing at the walls.
				if not takes and (_is_wounded(rules, unit)
						or not _is_worth_besieging(view, rules, unit, target, forecast)):
					continue
				score += 2000 if takes else 0
			elif _is_worth_it(rules, unit, target as Unit, forecast):
				score += 1000 if forecast.dealt_min >= (target as Unit).health else 0
			else:
				continue
			found.append([score, found.size(), AttackCommand.create(player_id, unit.id, hex)])
	found.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] > b[0] if a[0] != b[0] else a[1] < b[1]
	)
	var result: Array[Command] = []
	for entry: Array in found:
		result.append(entry[2])
	return result


## A move toward a threatened city by a soldier with no city of its own to guard.
static func reinforcements(view: GameState, rules: Ruleset, player_id: int) -> Array[Command]:
	var cities: Array[City] = threatened(view, rules, player_id)
	if cities.is_empty():
		return []
	# Whether a hex is next to, or in, one of them.
	var by_a_city: Callable = func(hex: Vector2i) -> bool:
		return cities.any(func(city: City) -> bool: return view.map.distance(hex, city.position) <= 1)
	for unit: Unit in _soldiers(view, rules, player_id):
		if by_a_city.call(unit.position) or AiUnits.post(view, rules, player_id, unit) != null:
			continue
		var way: Array[Command] = AiUnits.go(view, rules, player_id, unit, by_a_city)
		if not way.is_empty():
			return way
	return []


## War on a player it has met and is much stronger than, if it is not at war
## already. Of those, the one with the city nearest its own.
static func declaration(view: GameState, rules: Ruleset, player_id: int) -> Array[Command]:
	if not rules.ai.starts_wars or view.turn < rules.ai.war_turn or is_at_war(view, player_id) \
			or _free_soldiers(view, rules, player_id).size() < rules.ai.war_min_soldiers:
		return []
	var own: float = strength(view, rules, player_id)
	var scout: Unit = _free_soldiers(view, rules, player_id)[0]
	for prospect: Vector3i in _prospects(view, player_id):
		if own * 100 >= reckoned(view, rules, player_id, prospect.x) \
				* rules.ai.war_strength_percent \
				and _can_reach(view, rules, player_id, scout, prospect):
			return [DeclareWarCommand.create(player_id, prospect.x)]
	return []


## Whether to build an army: at war, or old enough to start one with somebody.
static func wants_army(view: GameState, rules: Ruleset, player_id: int) -> bool:
	return is_at_war(view, player_id) or (
		rules.ai.starts_wars and view.turn >= rules.ai.war_turn and not _prospects(view, player_id).is_empty()
	)


## How strong the player's own army is.
static func strength(view: GameState, rules: Ruleset, player_id: int) -> float:
	var total: float = 0.0
	for unit: Unit in _army(view, rules, player_id):
		total += _strength(rules, unit.type_id, unit.health)
	return total


## How strong another player's army is taken to be: the soldiers remembered, and
## a defender for each city known to be theirs where none was seen, and at least
## one if no city of theirs is known.
static func reckoned(view: GameState, rules: Ruleset, player_id: int, other: int) -> float:
	var total: float = 0.0
	var held: Dictionary[Vector2i, bool] = {}
	for seen: Sighting in view.sightings_of(player_id).values():
		if seen.owner_id == other:
			total += _strength(rules, seen.type_id, seen.health)
			held[seen.position] = true
	var defender: String = rules.ai.defender_unit
	var least: float = _strength(rules, defender, rules.units[defender].health)
	var known: bool = false
	for city: City in view.cities():
		if city.owner_id == other:
			known = true
			if not held.has(city.position):
				total += least
	return total if known or total > 0.0 else least


## The enemy city to take: the one nearest any of its own. Null if none is known.
static func target_city(view: GameState, player_id: int) -> City:
	var cities: Array[City] = _nearest_first(view, player_id, _enemy_cities(view, player_id))
	return null if cities.is_empty() else cities[0]


## A move by the army on an enemy city. Soldiers with no city to guard gather at
## the player's city nearest it, and go on together once there are enough. Too
## few, and they fall back, as does a badly wounded one. With no city to go for,
## they look for one.
static func march(view: GameState, rules: Ruleset, player_id: int) -> Array[Command]:
	var target: City = target_city(view, player_id)
	# A city under threat comes first.
	if not is_at_war(view, player_id) or not threatened(view, rules, player_id).is_empty():
		return []
	if target == null:
		for unit: Unit in _free_soldiers(view, rules, player_id):
			if unit.moves_left > 0:
				var search: Array[Command] = AiUnits.explore(view, rules, player_id, unit)
				if not search.is_empty():
					return search
		return []
	var rally: City = _nearest_own(view, player_id, target.position)
	var free: Array[Unit] = _free_soldiers(view, rules, player_id)
	var gathered: Array = free.filter(func(unit: Unit) -> bool:
		return not _is_wounded(rules, unit) and (rally == null \
				or view.map.distance(unit.position, rally.position) <= rules.ai.muster_radius \
				or view.map.distance(unit.position, target.position) \
						< view.map.distance(rally.position, target.position))
	)
	var advance: bool = gathered.size() >= rules.ai.muster_soldiers
	for unit: Unit in free:
		if unit.moves_left <= 0:
			continue
		var goal: Vector2i = target.position
		var near: int = maxi(1, rules.units[unit.type_id].attack_range)
		if not (advance and gathered.has(unit)):
			if rally == null:
				continue
			goal = rally.position
			near = rules.ai.muster_radius
		# At sea it has not arrived: it cannot shoot from there, nor heal.
		if view.map.distance(unit.position, goal) <= near \
				and not Embarking.is_embarked(view, rules, unit):
			continue
		var way: Array[Command] = AiUnits.go(view, rules, player_id, unit,
			func(hex: Vector2i) -> bool:
				return view.map.distance(hex, goal) <= near and not _has_soldier(view, rules, hex) \
						and not rules.terrain.is_water(view.map.get_tile(hex))
		)
		if not way.is_empty():
			return way
	return []


## Every enemy unit in sight, of any kind.
static func enemies_and_civilians(view: GameState, player_id: int) -> Array[Unit]:
	var result: Array[Unit] = []
	for entity: SimEntity in view.entities.values():
		var unit: Unit = entity as Unit
		if unit != null and view.diplomacy.at_war(player_id, unit.owner_id):
			result.append(unit)
	return result


## The player's soldiers that can still act, whatever their orders.
static func _soldiers(view: GameState, rules: Ruleset, player_id: int) -> Array[Unit]:
	var result: Array[Unit] = []
	for entity: SimEntity in view.entities.values():
		var unit: Unit = entity as Unit
		if unit != null and unit.owner_id == player_id and unit.moves_left > 0 \
				and AiCities.is_soldier(rules.units[unit.type_id]):
			result.append(unit)
	return result


static func _enemy_cities(view: GameState, player_id: int) -> Array[City]:
	return view.cities().filter(
		func(city: City) -> bool: return view.diplomacy.at_war(player_id, city.owner_id)
	)


## Where war could be taken, as (player, hex), the nearest its own cities first:
## the known cities of those war could be declared on, and for one whose cities
## are all unseen, their land.
static func _prospects(view: GameState, player_id: int) -> Array[Vector3i]:
	var open: Callable = func(other: int) -> bool:
		return other != player_id and view.players.has(other) \
				and not view.players[other].eliminated \
				and view.diplomacy.has_met(player_id, other) \
				and view.diplomacy.truce_turns(player_id, other) == 0
	var result: Array[Vector3i] = []
	var with_city: Dictionary[int, bool] = {}
	for city: City in view.cities():
		if open.call(city.owner_id):
			with_city[city.owner_id] = true
			result.append(Vector3i(city.owner_id, city.position.x, city.position.y))
	for hex: Vector2i in view.territory:
		var other: int = view.owner_of(hex)
		if not with_city.has(other) and open.call(other):
			result.append(Vector3i(other, hex.x, hex.y))
	var distance: Callable = func(at: Vector3i) -> int:
		var hex: Vector2i = Vector2i(at.y, at.z)
		var own: City = _nearest_own(view, player_id, hex)
		return 0 if own == null else view.map.distance(own.position, hex)
	result.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		var near: int = distance.call(a)
		var far: int = distance.call(b)
		return near < far if near != far else a < b
	)
	return result


static func _nearest_first(view: GameState, player_id: int, cities: Array) -> Array[City]:
	var result: Array[City] = []
	result.assign(cities)
	var distance: Callable = func(city: City) -> int:
		var own: City = _nearest_own(view, player_id, city.position)
		return 0 if own == null else view.map.distance(own.position, city.position)
	result.sort_custom(func(a: City, b: City) -> bool:
		var near: int = distance.call(a)
		var far: int = distance.call(b)
		return near < far if near != far else a.id < b.id
	)
	return result


## The player's city nearest a hex, or null.
static func _nearest_own(view: GameState, player_id: int, hex: Vector2i) -> City:
	var result: City = null
	for city: City in view.cities():
		if city.owner_id == player_id and (result == null \
				or view.map.distance(city.position, hex) < view.map.distance(result.position, hex)):
			result = city
	return result


## Whether there is a known way to beside a prospect, its owner's borders open as
## they will be at war.
static func _can_reach(
	view: GameState, rules: Ruleset, player_id: int, unit: Unit, prospect: Vector3i
) -> bool:
	var goal: Vector2i = Vector2i(prospect.y, prospect.z)
	if view.map.distance(unit.position, goal) <= 1:
		return true
	return not AiUnits.path(view, rules, player_id, unit, func(hex: Vector2i) -> bool:
		return view.map.distance(hex, goal) <= 1
	, prospect.x).is_empty()


## The player's soldiers.
static func _army(view: GameState, rules: Ruleset, player_id: int) -> Array[Unit]:
	var result: Array[Unit] = []
	for entity: SimEntity in view.entities.values():
		var unit: Unit = entity as Unit
		if unit != null and unit.owner_id == player_id and AiCities.is_soldier(rules.units[unit.type_id]):
			result.append(unit)
	return result


## Those with no city to guard.
static func _free_soldiers(view: GameState, rules: Ruleset, player_id: int) -> Array[Unit]:
	return _army(view, rules, player_id).filter(
		func(unit: Unit) -> bool: return AiUnits.post(view, rules, player_id, unit) == null
	)


static func _has_soldier(view: GameState, rules: Ruleset, hex: Vector2i) -> bool:
	return view.units_at(hex).any(
		func(unit: Unit) -> bool: return AiCities.is_soldier(rules.units[unit.type_id])
	)


static func _is_wounded(rules: Ruleset, unit: Unit) -> bool:
	return unit.health * 100 < rules.units[unit.type_id].health * rules.ai.retreat_health


static func _strength(rules: Ruleset, type_id: String, health: int) -> float:
	var type: UnitType = rules.units[type_id]
	return maxi(type.strength, type.ranged_strength) * float(health) / type.health


## The attacker survives, and either trades well enough or has enough soldiers
## with it to wear the city down.
static func _is_worth_besieging(
	view: GameState, rules: Ruleset, attacker: Unit, city: City, forecast: Combat.Forecast
) -> bool:
	if forecast.taken_max >= attacker.health:
		return false
	if (forecast.dealt_min + forecast.dealt_max) * 100 \
			>= (forecast.taken_min + forecast.taken_max) * rules.ai.attack_trade_percent:
		return true
	var near: int = 0
	for unit: Unit in _army(view, rules, attacker.owner_id):
		if view.map.distance(unit.position, city.position) <= 2:
			near += 1
	return near >= rules.ai.siege_soldiers


## The attacker survives, and either destroys what it hits or trades well enough.
static func _is_worth_it(
	rules: Ruleset, attacker: Unit, target: Unit, forecast: Combat.Forecast
) -> bool:
	# A civilian on its own is captured without a fight.
	if forecast.dealt_max == 0:
		return true
	if forecast.taken_max >= attacker.health:
		return false
	if forecast.dealt_min >= target.health:
		return true
	return (forecast.dealt_min + forecast.dealt_max) * 100 \
			>= (forecast.taken_min + forecast.taken_max) * rules.ai.attack_trade_percent
