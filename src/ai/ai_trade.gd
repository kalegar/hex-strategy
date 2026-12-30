class_name AiTrade
## What an AI does about trade routes: which its caravans and ships run, where
## they go when there is none, and which of the enemy's its soldiers and warships
## plunder. Judged from the
## AI's own view.
##
## Unless it is losing gold, it first supplies a much smaller city of its own, then
## has a caravan lay a missing road to one, and only then trades abroad. It trades
## with anyone it is at peace with. It keeps a route clear of the enemy
## units it can see that could plunder it when the route starts, as one cannot be
## changed after that.


## What a route is for, in the order an AI that is not losing gold takes them.
enum Aim { SUPPLY, ROAD, GOLD }


## A route for each idle trade unit, or failing that a move to a city with one.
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
	var aims: Array[Aim] = _aims(view, rules, player_id)
	for unit: Unit in idle:
		var command: Command = _run(view, rules, player_id, unit, aims)
		if command != null:
			result.append(command)
	return result


## The most a route of a trade unit of this type could earn from any of the
## player's cities, or 0 if it could be given none.
static func best_rate(view: GameState, rules: Ruleset, player_id: int, type_id: String) -> int:
	var type: UnitType = rules.units[type_id]
	var danger: Dictionary[Vector2i, bool] = _danger(view, rules, player_id, type)
	var base: City = _best_base(view, rules, player_id, type, null, danger)
	if base == null:
		return 0
	var probe: Unit = Unit.create(type, player_id, base.position)
	var target: City = _best_target(view, rules, probe, danger)
	return TradeRoutes.rate(view, rules, base, target, type.naval)


## Whether a trade unit of this type could supply a city, or lay a road to one,
## from any of the player's.
static func has_errand(view: GameState, rules: Ruleset, player_id: int, type_id: String) -> bool:
	var type: UnitType = rules.units[type_id]
	var danger: Dictionary[Vector2i, bool] = _danger(view, rules, player_id, type)
	return [Aim.SUPPLY, Aim.ROAD].any(func(aim: Aim) -> bool:
		return _errand_base(view, rules, player_id, type, null, danger, aim) != null
	)


static func _aims(view: GameState, rules: Ruleset, player_id: int) -> Array[Aim]:
	if AiCities.is_losing_gold(view, rules, player_id):
		return [Aim.GOLD, Aim.SUPPLY, Aim.ROAD]
	return [Aim.SUPPLY, Aim.ROAD, Aim.GOLD]


## For the first aim it can serve, from where it is or else by moving: the command,
## or null.
static func _run(
	view: GameState, rules: Ruleset, player_id: int, unit: Unit, aims: Array[Aim]
) -> Command:
	var home: City = TradeRoutes.home_of(view, unit)
	var type: UnitType = rules.units[unit.type_id]
	var danger: Dictionary[Vector2i, bool] = _danger(view, rules, player_id, type)
	for aim: Aim in aims:
		var target: City = _best_target(view, rules, unit, danger) if aim == Aim.GOLD \
				else _errand(view, rules, unit, danger, aim)
		if target != null:
			return AssignRouteCommand.create(player_id, unit.id, target.id)
		# A road is not worth leaving for.
		if aim == Aim.ROAD:
			continue
		var base: City = _best_base(view, rules, player_id, type, home, danger) if aim == Aim.GOLD \
				else _errand_base(view, rules, player_id, type, home, danger, aim)
		if base != null:
			return RelocateTradeUnitCommand.create(player_id, unit.id, base.id)
	return null


## The city of its owner's that a domestic route from where the unit is would do
## this for, or null. The smallest to supply, or the nearest to lay a road to.
static func _errand(
	view: GameState, rules: Ruleset, unit: Unit, danger: Dictionary[Vector2i, bool], aim: Aim
) -> City:
	var type: UnitType = rules.units[unit.type_id]
	# Ships lay no road.
	if aim == Aim.ROAD and type.naval:
		return null
	var home: City = TradeRoutes.home_of(view, unit)
	# Looking for ways is dear, so not where there can be nothing to find.
	if home == null or not TradeRoutes.supplies(rules, home) or not view.cities().any(
		func(city: City) -> bool: return _is_wanted(view, rules, home, city, aim)
	):
		return null
	var best: City = null
	var best_score: int = 0
	for city: City in TradeRoutes.targets(view, rules, unit):
		if not _is_wanted(view, rules, home, city, aim):
			continue
		var way: Array[Vector2i] = TradeRoutes.path(view, rules, unit, city)
		if way.any(func(hex: Vector2i) -> bool: return danger.has(hex)):
			continue
		var score: int = city.population if aim == Aim.SUPPLY else way.size()
		if best == null or score < best_score:
			best = city
			best_score = score
	return best


static func _is_wanted(
	view: GameState, rules: Ruleset, home: City, city: City, aim: Aim
) -> bool:
	if city.owner_id != home.owner_id or city == home:
		return false
	if aim == Aim.SUPPLY:
		return home.population - city.population >= rules.ai.supply_size_gap
	return not _is_joined(view, home, city) \
			and AiCities.can_keep_road(view, rules, home.owner_id, rules.city.road)


## Whether there is road all the way between the two, as far as is known.
static func _is_joined(view: GameState, from: City, to: City) -> bool:
	var reached: Dictionary[Vector2i, bool] = {from.position: true}
	var open: Array[Vector2i] = [from.position]
	while not open.is_empty():
		for next: Vector2i in view.map.neighbors(open.pop_back()):
			var tile: Tile = view.map.get_tile(next)
			if tile != null and not tile.road_id.is_empty() and not reached.has(next):
				reached[next] = true
				open.append(next)
	return reached.has(to.position)


## The player's first city, other than `except`, from which a unit of this type
## could serve the aim, or null.
static func _errand_base(
	view: GameState, rules: Ruleset, player_id: int, type: UnitType, except: City,
	danger: Dictionary[Vector2i, bool], aim: Aim
) -> City:
	for city: City in view.cities():
		if city.owner_id != player_id or city == except \
				or not CityRules.coast_problem(view, rules, city, type.id).is_empty():
			continue
		# Not in the game: only to ask what one here could do.
		if _errand(view, rules, Unit.create(type, player_id, city.position), danger, aim) != null:
			return city
	return null


## Moves by soldiers and warships onto enemy trade units, where no enemy soldier is
## near enough to make them pay for it. A soldier guarding a city only goes for one
## near home, and a warship covering an embarked unit stays with it.
static func raids(view: GameState, rules: Ruleset, player_id: int) -> Array[Command]:
	var result: Array[Command] = []
	var prizes: Array[Unit] = _prizes(view, rules, player_id)
	if prizes.is_empty():
		return result
	for unit: Unit in Economy.military_units(view, rules, player_id):
		var type: UnitType = rules.units[unit.type_id]
		if unit.moves_left <= 0 or (type.naval and _is_covering(view, rules, unit)):
			continue
		var free: bool = type.naval or AiUnits.post(view, rules, player_id, unit) == null
		var reachable: Array[Vector2i] = Movement.search(view, rules, unit).destinations
		for prize: Unit in prizes:
			if TradeRoutes.can_plunder(rules, unit, prize) and reachable.has(prize.position) \
					and (free or _near_home(view, rules, player_id, prize.position)):
				result.append(MoveUnitCommand.create(player_id, unit.id, prize.position))
	return result


static func _is_covering(view: GameState, rules: Ruleset, ship: Unit) -> bool:
	return view.units_at(ship.position).any(func(other: Unit) -> bool:
		return other.owner_id == ship.owner_id and Embarking.is_embarked(view, rules, other)
	)


## The hexes too close to an enemy that could plunder a trade unit of this type.
static func _danger(
	view: GameState, rules: Ruleset, player_id: int, type: UnitType
) -> Dictionary[Vector2i, bool]:
	return AiWar.danger_around(view, rules, AiWar.enemies(view, rules, player_id).filter(
		func(foe: Unit) -> bool: return rules.units[foe.type_id].naval == type.naval
	))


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
		var rate: int = TradeRoutes.rate(
			view, rules, home, city, rules.units[caravan.type_id].naval
		)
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
				or not CityRules.coast_problem(view, rules, city, type.id).is_empty() \
				or not _is_near_a_partner(view, rules, player_id, type, city):
			continue
		# Not in the game: only to ask what one here could do.
		var probe: Unit = Unit.create(type, player_id, city.position)
		var target: City = _best_target(view, rules, probe, danger)
		if target == null:
			continue
		var rate: int = TradeRoutes.rate(view, rules, city, target, type.naval)
		if rate > best_rate:
			best = city
			best_rate = rate
	return best
