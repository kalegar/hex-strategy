class_name AiWar
## What an AI does about an enemy: its cities fire, its soldiers take the fights
## worth taking and come to a city under threat, and its settlers keep away.
## Judged from the AI's own view.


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
	var foes: Array[Unit] = enemies(view, rules, player_id)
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
	if enemies(view, rules, player_id).is_empty():
		return result
	for city: City in view.cities():
		if city.owner_id != player_id or city.has_fired:
			continue
		var best: Vector2i
		var best_score: int = -1000000
		for hex: Vector2i in Combat.city_targets(view, rules, city):
			var unit: Unit = Combat.target_at(view, rules, hex) as Unit
			var kills: bool = Combat.city_forecast(view, rules, city, hex).dealt_min >= unit.health
			var score: int = (1000 if kills else 0) - unit.health
			if score > best_score:
				best_score = score
				best = hex
		if best_score > -1000000:
			result.append(CityAttackCommand.create(player_id, city.id, best))
	return result


## Attacks worth making on enemy units near the player's cities, the best first.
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
	var found: Array[Array] = []
	for unit: Unit in _soldiers(view, rules, player_id):
		var reach: int = maxi(1, rules.units[unit.type_id].attack_range)
		# Looking for targets is dear, so only with something in reach.
		if not near_home.any(func(foe: Unit) -> bool:
			return view.map.distance(unit.position, foe.position) <= reach
		):
			continue
		for hex: Vector2i in Combat.targets(view, rules, unit):
			var target: Unit = Combat.target_at(view, rules, hex) as Unit
			if target == null or not near_home.has(target):
				continue
			var forecast: Combat.Forecast = Combat.forecast(view, rules, unit, hex)
			if _is_worth_it(rules, unit, target, forecast):
				var kills: bool = forecast.dealt_min >= target.health
				var score: int = (1000 if kills else 0) + forecast.dealt_min - forecast.taken_max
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
