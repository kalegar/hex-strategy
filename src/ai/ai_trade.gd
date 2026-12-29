class_name AiTrade
## What an AI does about trade routes: which its caravans run, where they go when
## there is none, and which of the enemy's its soldiers plunder. Judged from the
## AI's own view.
##
## It trades with anyone it is at peace with. It keeps a route clear of the enemy
## soldiers it can see when the route starts, as one cannot be changed after that.


## A route for each idle caravan, or failing that a move to a city with one.
static func runs(view: GameState, rules: Ruleset, player_id: int) -> Array[Command]:
	var result: Array[Command] = []
	var idle: Array[Unit] = []
	var ids: Array[int] = view.entities.keys()
	ids.sort()
	for id: int in ids:
		var unit: Unit = view.entities[id] as Unit
		if unit != null and unit.owner_id == player_id and TradeRoutes.is_trade(rules, unit) \
				and TradeRoutes.idle_problem(view, rules, unit).is_empty():
			idle.append(unit)
	if idle.is_empty():
		return result
	var danger: Dictionary[Vector2i, bool] = AiWar.danger(view, rules, player_id)
	for caravan: Unit in idle:
		var home: City = TradeRoutes.home_of(view, caravan)
		var target: City = _best_target(view, rules, caravan, danger)
		if target != null:
			result.append(AssignRouteCommand.create(player_id, caravan.id, target.id))
			continue
		var type: UnitType = rules.units[caravan.type_id]
		var base: City = _best_base(view, rules, player_id, type, home, danger)
		if base != null:
			result.append(RelocateTradeUnitCommand.create(player_id, caravan.id, base.id))
	return result


## Whether a caravan of this kind could be given a route from any of its cities.
static func has_partner(view: GameState, rules: Ruleset, player_id: int, type_id: String) -> bool:
	var danger: Dictionary[Vector2i, bool] = AiWar.danger(view, rules, player_id)
	return _best_base(view, rules, player_id, rules.units[type_id], null, danger) != null


## Moves by soldiers onto enemy caravans, where no enemy soldier is near enough to
## make them pay for it. A soldier guarding a city only goes for one near home.
static func raids(view: GameState, rules: Ruleset, player_id: int) -> Array[Command]:
	var result: Array[Command] = []
	var prizes: Array[Unit] = _prizes(view, rules, player_id)
	if prizes.is_empty():
		return result
	for unit: Unit in Economy.military_units(view, rules, player_id):
		if unit.moves_left <= 0 or not AiCities.is_soldier(rules.units[unit.type_id]):
			continue
		var free: bool = AiUnits.post(view, rules, player_id, unit) == null
		var reachable: Array[Vector2i] = Movement.search(view, rules, unit).destinations
		for prize: Unit in prizes:
			if reachable.has(prize.position) \
					and (free or _near_home(view, rules, player_id, prize.position)):
				result.append(MoveUnitCommand.create(player_id, unit.id, prize.position))
	return result


static func _near_home(view: GameState, rules: Ruleset, player_id: int, hex: Vector2i) -> bool:
	return view.cities().any(func(city: City) -> bool:
		return city.owner_id == player_id \
				and view.map.distance(city.position, hex) <= rules.ai.threat_radius
	)


## The enemy caravans in sight that can be had without a fight.
static func _prizes(view: GameState, rules: Ruleset, player_id: int) -> Array[Unit]:
	var foes: Array[Unit] = AiWar.enemies(view, rules, player_id)
	var result: Array[Unit] = []
	for unit: Unit in AiWar.enemies_and_civilians(view, player_id):
		# A city or a soldier with it protects it, and the soldier is near enough.
		if TradeRoutes.is_trade(rules, unit) and view.city_at(unit.position) == null \
				and not AiPeace.suing(view, rules, player_id, unit.owner_id) \
				and not _any_within(view, foes, unit.position, rules.ai.plunder_danger):
			result.append(unit)
	return result


static func _any_within(view: GameState, units: Array[Unit], hex: Vector2i, reach: int) -> bool:
	return units.any(
		func(unit: Unit) -> bool: return view.map.distance(unit.position, hex) <= reach
	)


## Where the caravan's most profitable safe route from where it is would go, or
## null. Of equals, the city founded first.
static func _best_target(
	view: GameState, rules: Ruleset, caravan: Unit, danger: Dictionary[Vector2i, bool]
) -> City:
	var home: City = TradeRoutes.home_of(view, caravan)
	var best: City = null
	var best_rate: int = 0
	for city: City in TradeRoutes.targets(view, rules, caravan):
		var rate: int = TradeRoutes.rate(view, rules, home, city)
		if rate > best_rate and not TradeRoutes.path(view, rules, caravan, city).any(
			func(hex: Vector2i) -> bool: return danger.has(hex)
		):
			best = city
			best_rate = rate
	return best


## Whether there is a city to trade with near enough to be worth looking for a
## way to, which is dear. No way is shorter than the distance.
static func _is_near_a_partner(
	view: GameState, rules: Ruleset, player_id: int, type: UnitType, from: City
) -> bool:
	@warning_ignore("integer_division")
	var reach: int = rules.trade.route_turns * type.movement / 2
	return view.cities().any(func(city: City) -> bool:
		return city.owner_id != player_id \
				and view.diplomacy.has_met(player_id, city.owner_id) \
				and not view.diplomacy.at_war(player_id, city.owner_id) \
				and view.map.distance(from.position, city.position) <= reach
	)


## The player's city, other than `except`, with the most profitable safe route for
## a caravan of this type, or null.
static func _best_base(
	view: GameState, rules: Ruleset, player_id: int, type: UnitType, except: City,
	danger: Dictionary[Vector2i, bool]
) -> City:
	var best: City = null
	var best_rate: int = 0
	for city: City in view.cities():
		if city.owner_id != player_id or city == except \
				or not _is_near_a_partner(view, rules, player_id, type, city):
			continue
		# Not in the game: only to ask what one here could do.
		var probe: Unit = Unit.create(type, player_id, city.position)
		var target: City = _best_target(view, rules, probe, danger)
		if target != null and TradeRoutes.rate(view, rules, city, target) > best_rate:
			best = city
			best_rate = TradeRoutes.rate(view, rules, city, target)
	return best
