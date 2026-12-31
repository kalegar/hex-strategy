class_name AiWar
## What an AI does about war: when it starts one, how its army gathers and takes
## cities, how its cities and soldiers defend, and how its settlers keep away.
## Judged from the AI's own view and what it remembers.


## An attack that could be made.
class Chance:
	var attacker: Unit
	var hex: Vector2i
	var target: SimEntity
	var forecast: Combat.Forecast
	## Whether the attacker is on its way out of the fight.
	var leaving: bool

	func _init(
		by: Unit, at: Vector2i, on: SimEntity, expected: Combat.Forecast, going: bool
	) -> void:
		attacker = by
		hex = at
		target = on
		forecast = expected
		leaving = going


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
	return danger_around(view, rules, enemies(view, rules, player_id))


## The hexes that close to any of these.
static func danger_around(
	view: GameState, rules: Ruleset, foes: Array
) -> Dictionary[Vector2i, bool]:
	var result: Dictionary[Vector2i, bool] = {}
	for foe: Unit in foes:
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
## the enemy units near one. The others take on any, and cities too. A unit that
## several can destroy between them is worth attacking even at a bad trade, and
## the weakened are picked on. A badly wounded soldier with no city to guard
## stays only for what it is sure to destroy or capture.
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
	# Ships attack as soldiers do.
	var soldiers: Array[Unit] = _soldiers(view, rules, player_id)
	soldiers.append_array(AiShips.ships(view, rules, player_id))
	if foes.is_empty() and enemy_cities.is_empty():
		soldiers.clear()
	var chances: Array[Chance] = []
	# The least the attackers that would live through it can do to each unit.
	var together: Dictionary[int, int] = {}
	for unit: Unit in soldiers:
		var reach: int = maxi(1, rules.units[unit.type_id].attack_range)
		var within_reach: Callable = func(target: SimEntity) -> bool:
			var at: Vector2i = (target as Unit).position if target is Unit else (target as City).position
			return view.map.distance(unit.position, at) <= reach
		# Looking for targets is dear, so only with something in reach.
		if not foes.any(within_reach) and not enemy_cities.any(within_reach):
			continue
		var free: bool = AiUnits.post(view, rules, player_id, unit) == null
		var leaving: bool = free and AiCities.is_soldier(rules.units[unit.type_id]) \
				and _is_wounded(rules, unit)
		for hex: Vector2i in Combat.targets(view, rules, unit):
			var target: SimEntity = Combat.target_at(view, rules, hex)
			if (not free and not (target is Unit and near_home.has(target))) \
					or AiPeace.suing(view, rules, player_id, target.owner_id):
				continue
			var chance: Chance = Chance.new(
				unit, hex, target, Combat.forecast(view, rules, unit, hex), leaving
			)
			chances.append(chance)
			if target is Unit and not leaving and chance.forecast.taken_max < unit.health:
				together[target.id] = together.get(target.id, 0) + chance.forecast.dealt_min
	var found: Array[Array] = []
	for chance: Chance in chances:
		var unit: Unit = chance.attacker
		var forecast: Combat.Forecast = chance.forecast
		var score: int = forecast.dealt_min - forecast.taken_max
		if chance.target is City:
			var city: City = chance.target
			var takes: bool = not Combat.is_ranged(rules.units[unit.type_id]) \
					and forecast.dealt_min >= city.health
			# A wounded one rests rather than wearing at the walls.
			if not takes and (_is_wounded(rules, unit)
					or not _is_worth_besieging(view, rules, unit, city, forecast)):
				continue
			score += 2000 if takes else 0
		else:
			var target: Unit = chance.target
			var kills: bool = forecast.dealt_min >= target.health
			# A civilian on its own is captured.
			var sure: bool = kills or forecast.dealt_max == 0
			var finished: bool = together.get(target.id, 0) >= target.health \
					and forecast.taken_max < unit.health
			if chance.leaving:
				if not sure or forecast.taken_max >= unit.health:
					continue
			elif not finished and not _is_worth_it(rules, unit, target, forecast):
				continue
			score += 1000 if kills else 0
			score += 500 if finished else 0
			score += rules.units[target.type_id].health - target.health
		found.append([score, found.size(), AttackCommand.create(player_id, unit.id, chance.hex)])
	found.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] > b[0] if a[0] != b[0] else a[1] < b[1]
	)
	var result: Array[Command] = []
	for entry: Array in found:
		result.append(entry[2])
	return result


## A move by a ranged soldier with nothing in reach to where it can still fire on
## an enemy unit this turn, without going into the reach of the enemy's soldiers.
## It goes only with another of the player's soldiers close by, or to destroy
## what it fires on. Of the places it could go, the best defended, and of those
## the furthest from the enemy.
static func skirmish(view: GameState, rules: Ruleset, player_id: int) -> Array[Command]:
	var foes: Array[Unit] = enemies(view, rules, player_id).filter(
		func(foe: Unit) -> bool: return not AiPeace.suing(view, rules, player_id, foe.owner_id)
	)
	if foes.is_empty():
		return []
	for unit: Unit in _soldiers(view, rules, player_id):
		var type: UnitType = rules.units[unit.type_id]
		if not Combat.is_ranged(type) or _needs_rest(view, rules, unit) \
				or Embarking.is_embarked(view, rules, unit):
			continue
		# No further than it could get by road, and then fire.
		var far: int = type.attack_range + type.movement * 2
		if not foes.any(func(foe: Unit) -> bool:
			return view.map.distance(unit.position, foe.position) <= far
		) or AiUnits.post(view, rules, player_id, unit) != null \
				or not Combat.targets(view, rules, unit).is_empty():
			continue
		var moves: Movement.Search = Movement.search(view, rules, unit)
		var best: Array = []
		for hex: Vector2i in moves.destinations:
			# With no movement left it could not fire.
			if moves.remaining[hex] <= 0 or not _can_fire_from(view, rules, player_id, unit, hex, foes):
				continue
			var nearest: int = 1000000
			for foe: Unit in foes:
				nearest = mini(nearest, view.map.distance(hex, foe.position))
			var rank: Array = [_cover(view, rules, hex), nearest, -hex.x, -hex.y]
			if best.is_empty() or rank > best[0]:
				best = [rank, hex]
		if not best.is_empty():
			return [MoveUnitCommand.create(player_id, unit.id, best[1])]
	return []


## A move by a badly wounded soldier with no city to guard back to its own land,
## out of the enemy's reach. There it stays until it is well enough again.
static func withdraw(view: GameState, rules: Ruleset, player_id: int) -> Array[Command]:
	if not is_at_war(view, player_id):
		return []
	var unsafe: Dictionary[Vector2i, bool] = danger(view, rules, player_id)
	var safe: Callable = func(hex: Vector2i) -> bool:
		return view.owner_of(hex) == player_id and not unsafe.has(hex) \
				and not rules.terrain.is_water(view.map.get_tile(hex))
	for unit: Unit in _free_soldiers(view, rules, player_id):
		if unit.moves_left <= 0 or not _is_wounded(rules, unit) or safe.call(unit.position):
			continue
		var way: Array[Command] = AiUnits.go(view, rules, player_id, unit,
			func(hex: Vector2i) -> bool: return safe.call(hex) and not _has_soldier(view, rules, hex)
		)
		if not way.is_empty():
			return way
	return []


## A move toward a threatened city by a soldier with no city of its own to guard,
## to wait next to it or in a Fort near it.
static func reinforcements(view: GameState, rules: Ruleset, player_id: int) -> Array[Command]:
	var cities: Array[City] = threatened(view, rules, player_id)
	if cities.is_empty():
		return []
	# Whether a hex is next to, or in, one of them, or has a Fort close by one.
	var by_a_city: Callable = func(hex: Vector2i) -> bool:
		var tile: Tile = view.map.get_tile(hex)
		var near: int = 2 if rules.terrain.improvement_defence(tile) > 0 \
				and not rules.terrain.is_water(tile) else 1
		return cities.any(
			func(city: City) -> bool: return view.map.distance(hex, city.position) <= near
		)
	for unit: Unit in _soldiers(view, rules, player_id):
		if by_a_city.call(unit.position) or _needs_rest(view, rules, unit) \
				or AiUnits.post(view, rules, player_id, unit) != null:
			continue
		var way: Array[Command] = AiUnits.go(view, rules, player_id, unit,
			func(hex: Vector2i) -> bool: return by_a_city.call(hex) and not _has_soldier(view, rules, hex),
			{}, true
		)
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
## few, and they fall back. A badly wounded one withdraws first of all, and those
## resting are left be. With no city to go for, they look for one.
static func march(view: GameState, rules: Ruleset, player_id: int) -> Array[Command]:
	var back: Array[Command] = withdraw(view, rules, player_id)
	if not back.is_empty():
		return back
	var target: City = target_city(view, player_id)
	# A city under threat comes first.
	if not is_at_war(view, player_id) or not threatened(view, rules, player_id).is_empty():
		return []
	if target == null:
		for unit: Unit in _free_soldiers(view, rules, player_id):
			if unit.moves_left > 0 and not _needs_rest(view, rules, unit):
				var search: Array[Command] = AiUnits.explore(view, rules, player_id, unit)
				if not search.is_empty():
					return search
		return []
	var rally: City = _nearest_own(view, player_id, target.position)
	var free: Array[Unit] = _free_soldiers(view, rules, player_id)
	var gathered: Array = free.filter(func(unit: Unit) -> bool:
		return not _needs_rest(view, rules, unit) and (rally == null \
				or view.map.distance(unit.position, rally.position) <= rules.ai.muster_radius \
				or view.map.distance(unit.position, target.position) \
						< view.map.distance(rally.position, target.position))
	)
	var advance: bool = gathered.size() >= rules.ai.muster_soldiers
	for unit: Unit in free:
		if unit.moves_left <= 0 or _needs_rest(view, rules, unit):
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
		, {}, true)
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


## Badly wounded, or not yet well again and in its own land, where it heals.
static func _needs_rest(view: GameState, rules: Ruleset, unit: Unit) -> bool:
	return _is_wounded(rules, unit) or (view.owner_of(unit.position) == unit.owner_id \
			and unit.health * 100 < rules.units[unit.type_id].health * rules.ai.return_health)


## How well a hex defends whoever stands on it.
static func _cover(view: GameState, rules: Ruleset, hex: Vector2i) -> int:
	var tile: Tile = view.map.get_tile(hex)
	return rules.terrain.defence(tile) + rules.terrain.improvement_defence(tile)


## Whether a ranged unit that moved here could see and fire on a foe, and should.
static func _can_fire_from(
	view: GameState, rules: Ruleset, player_id: int, unit: Unit, hex: Vector2i, foes: Array[Unit]
) -> bool:
	if not view.explored.get(player_id, {}).has(hex) \
			or rules.terrain.is_water(view.map.get_tile(hex)):
		return false
	var type: UnitType = rules.units[unit.type_id]
	# The unit as it would be there.
	var there: Unit = Unit.create(type, player_id, hex)
	there.health = unit.health
	var sight: Dictionary[Vector2i, bool] = {}
	for foe: Unit in foes:
		if view.map.distance(hex, foe.position) > type.attack_range:
			continue
		if sight.is_empty():
			sight = Visibility.sight_from(view.map, rules, hex, type.attack_range)
		if not sight.has(foe.position):
			continue
		if Combat.forecast(view, rules, there, foe.position).dealt_min >= foe.health:
			return true
		var backed: bool = _army(view, rules, player_id).any(
			func(other: Unit) -> bool: return other != unit and view.map.distance(other.position, hex) <= 2
		)
		if backed:
			return true
	return false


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
