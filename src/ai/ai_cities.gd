class_name AiCities
## What an AI builds in its cities, and what it researches. Judged from the AI's
## own view.


## How many cities the AI wants on this map.
static func target(view: GameState, rules: Ruleset) -> int:
	@warning_ignore("integer_division")
	var by_size: int = view.map.width * view.map.height / rules.ai.hexes_per_city
	return clampi(by_size, rules.ai.min_cities, rules.ai.max_cities)


## What to queue in a city that is idle or on a project, best first. With nothing
## worth building it takes a project. Empty if there is neither, and for a city
## already on the right project.
static func production(
	view: GameState, rules: Ruleset, player_id: int, city: City
) -> Array[Command]:
	var cities: int = 0
	var soldiers: int = 0
	var settlers: int = 0
	var ranged: int = 0
	var workers: int = 0
	var caravans: int = 0
	var ships: int = 0
	var coming: Array[String] = []
	for other: City in view.cities():
		if other.owner_id == player_id:
			cities += 1
			coming.append_array(other.queue)
	for entity: SimEntity in view.entities.values():
		var unit: Unit = entity as Unit
		if unit != null and unit.owner_id == player_id:
			coming.append(unit.type_id)
	for id: String in coming:
		if not rules.units.has(id):
			continue
		if rules.units[id].founds_cities:
			settlers += 1
		elif AiWorkers.is_worker(rules.units[id]):
			workers += 1
		elif rules.units[id].unit_class == UnitType.UnitClass.TRADE:
			caravans += 1
		elif AiShips.is_ship(rules.units[id]):
			ships += 1
		elif is_soldier(rules.units[id]):
			soldiers += 1
			if Combat.is_ranged(rules.units[id]):
				ranged += 1

	var guards: int = cities * rules.ai.defenders_per_city + rules.ai.explorers
	var army: Array[String] = _soldiers(rules)
	var affordable: bool = _can_pay_another(view, rules, player_id, soldiers + ships)
	var founders: Array[String] = _units(rules, func(type: UnitType) -> bool: return type.founds_cities)
	var buildings: Array[String] = _buildings(view, rules, player_id)
	# What settles a captured city is for those alone.
	var settling: Array[String] = buildings.filter(
		func(id: String) -> bool: return rules.buildings[id].ends_occupation
	)
	buildings = buildings.filter(
		func(id: String) -> bool: return not rules.buildings[id].ends_occupation
	)
	# A Lighthouse only where it would connect somewhere.
	buildings = buildings.filter(func(id: String) -> bool:
		return not rules.buildings[id].sea_link or Connections.would_link(view, rules, city)
	)

	var wanted: Array[String] = []
	# A captured city is settled first, and then an unhappy people.
	if Happiness.is_unsettled(rules, city):
		wanted.append_array(settling)
	var happiness: int = Happiness.of(view, rules, player_id)
	if happiness < 0:
		wanted.append_array(buildings.filter(
			func(id: String) -> bool: return rules.buildings[id].happiness > 0
		))
	if affordable and soldiers < guards:
		wanted.append_array(army)
	# At war, or ready to start one, more soldiers come before growing. With enough
	# to take a city, some that can wear it down from a distance are wanted too.
	if affordable and AiWar.wants_army(view, rules, player_id):
		if soldiers - ranged > rules.ai.war_ranged and ranged < rules.ai.war_ranged:
			wanted.append_array(army.filter(
				func(id: String) -> bool: return Combat.is_ranged(rules.units[id])
			))
		if soldiers < guards + rules.ai.war_soldiers:
			wanted.append_array(army)
	if affordable:
		wanted.append_array(AiShips.wanted(view, rules, player_id, city, coming))
	# A settler only with somewhere for it to go.
	if cities + settlers < target(view, rules) and settlers < rules.ai.max_settlers \
			and not founders.is_empty() \
			and _can_bear_another(rules, happiness, settlers + 1) \
			and AiUnits.has_room(view, rules, player_id, founders[0], city):
		wanted.append_array(founders)
	# A worker only while there is a job that none of them could be doing.
	if workers < mini(cities * rules.ai.workers_per_city, rules.ai.max_workers) \
			and AiWorkers.jobs(view, rules, player_id).size() > workers:
		wanted.append_array(_units(rules, AiWorkers.is_worker))
	# A caravan for each route it may run, once there is somebody to trade with.
	if caravans < TradeRoutes.limit(view, rules, player_id):
		wanted.append_array(_caravans(view, rules, player_id))
	wanted.append_array(_palace(view, rules, player_id, city, coming))
	wanted.append_array(buildings)
	if affordable and soldiers < guards + rules.ai.spare_military:
		wanted.append_array(army)

	var result: Array[Command] = _orders(view, rules, player_id, city, wanted)
	if not result.is_empty():
		return result
	var projects: Array[Command] = _orders(
		view, rules, player_id, city, _projects(view, rules, player_id)
	)
	if projects.is_empty() or city.queue == (projects[0] as SetProductionCommand).queue:
		return result
	return projects.slice(0, 1)


## What would make this city the capital, if it is the city where that would
## leave most gold, by enough, and nothing of the kind is on the way. None is
## started under threat.
static func _palace(
	view: GameState, rules: Ruleset, player_id: int, city: City, coming: Array[String]
) -> Array[String]:
	var moving: Callable = func(id: String) -> bool:
		return rules.buildings.has(id) and rules.buildings[id].moves_capital
	if coming.any(moving):
		return []
	# Weighing every city is dear, so only with something to build.
	var palaces: Array[String] = _ordered(rules.buildings, []).filter(func(id: String) -> bool:
		return moving.call(id) and Research.item_lock_problem(view, rules, player_id, id).is_empty()
	)
	if palaces.is_empty():
		return []
	var best: City = null
	var most: int = 0
	var now: int = _capital_worth(view, rules, player_id, Capitals.of(view, player_id))
	for other: City in view.cities():
		if other.owner_id != player_id or other.capital:
			continue
		var gain: int = _capital_worth(view, rules, player_id, other) - now
		if gain > most:
			best = other
			most = gain
	if best != city or most < rules.ai.palace_min_gain * 100 \
			or AiWar.threatened(view, rules, player_id).has(city):
		return []
	return palaces


## What the gold that hangs on where the capital is comes to with it here, in
## hundredths a turn: what connections earn, less what distance costs.
static func _capital_worth(view: GameState, rules: Ruleset, player_id: int, capital: City) -> int:
	return Connections.total(view, rules, player_id, capital) \
			- 100 * Economy.distance_upkeep(view, rules, player_id, capital)


## The orders for each of these the city could be given.
static func _orders(
	view: GameState, rules: Ruleset, player_id: int, city: City, items: Array[String]
) -> Array[Command]:
	var result: Array[Command] = []
	for id: String in items:
		var command: SetProductionCommand = SetProductionCommand.create(
			player_id, city.id, [id] as Array[String]
		)
		if command.validate(view, rules).is_empty():
			result.append(command)
	return result


## Projects, best first: gold while short of it, and otherwise science.
static func _projects(view: GameState, rules: Ruleset, player_id: int) -> Array[String]:
	var short: bool = view.players[player_id].gold < rules.ai.buy_gold_reserve \
			or is_losing_gold(view, rules, player_id)
	var ids: Array[String] = []
	ids.assign(rules.projects.keys())
	ids.sort()
	var earning: Callable = func(id: String) -> bool:
		return (rules.projects[id].gold_percent > 0) == short
	return ids.filter(earning) + ids.filter(
		func(id: String) -> bool: return not earning.call(id)
	)


## Whether it would not be very unhappy with this many more cities, each of one
## citizen.
static func _can_bear_another(rules: Ruleset, happiness: int, more: int) -> bool:
	var each: int = rules.city.happiness_per_city + rules.city.happiness_per_citizen
	return happiness - more * each > rules.city.very_unhappy


## The trade units it can build and has a route for. Unless it is losing gold, those
## that could supply a city or lay a road come first. Then the one that would earn
## most, and of equals the cheapest.
static func _caravans(view: GameState, rules: Ruleset, player_id: int) -> Array[String]:
	var trade: Callable = func(type: UnitType) -> bool:
		return type.unit_class == UnitType.UnitClass.TRADE
	var rates: Dictionary[String, int] = {}
	var errands: Dictionary[String, bool] = {}
	var short: bool = is_losing_gold(view, rules, player_id)
	var result: Array[String] = []
	for id: String in _units(rules, trade):
		# Looking for a route is dear, so only for what has been researched.
		if not Research.item_lock_problem(view, rules, player_id, id).is_empty():
			continue
		var rate: int = AiTrade.best_rate(view, rules, player_id, id)
		var errand: bool = AiTrade.has_errand(view, rules, player_id, id)
		if rate > 0 or errand:
			rates[id] = rate
			errands[id] = errand and not short
			result.append(id)
	result.sort_custom(func(a: String, b: String) -> bool:
		if errands[a] != errands[b]:
			return errands[a]
		if rates[a] != rates[b]:
			return rates[a] > rates[b]
		if rules.units[a].cost != rules.units[b].cost:
			return rules.units[a].cost < rules.units[b].cost
		return a < b
	)
	return result


## The building to buy now, if any: defences for a city under threat first, then
## what settles a captured
## city, or earns gold while losing it, then the next in the order of building, the
## larger city first. It saves up for that one rather than buy something after it.
static func purchase(view: GameState, rules: Ruleset, player_id: int) -> Array[Command]:
	var loss: int = maxi(0, Economy.upkeep(view, rules, player_id)
			- Economy.income(view, rules, player_id) - Economy.trade_balance(view, player_id))
	var spare: int = view.players[player_id].gold - rules.ai.buy_gold_reserve \
			- rules.ai.buy_reserve_turns * loss
	# Looking at every city is dear, so not with too little for anything.
	if not rules.buildings.keys().any(
		func(id: String) -> bool: return Economy.price(rules, id) <= spare
	):
		return []
	var order: Array[String] = _ordered(rules.buildings, rules.ai.build_order)
	var threatened: Array[City] = AiWar.threatened(view, rules, player_id)
	var losing: bool = is_losing_gold(view, rules, player_id)
	var best: BuyBuildingCommand = null
	var best_rank: Array = []
	for city: City in view.cities():
		if city.owner_id != player_id:
			continue
		for id: String in order:
			var command: BuyBuildingCommand = BuyBuildingCommand.create(player_id, city.id, id)
			if not command.problem_apart_from_gold(view, rules).is_empty() \
					or _is_nearly_built(view, rules, city, id):
				continue
			var building: BuildingType = rules.buildings[id]
			if building.sea_link and not Connections.would_link(view, rules, city):
				continue
			if building.ends_occupation and not Happiness.is_unsettled(rules, city):
				continue
			var tier: int = 2
			if threatened.has(city) \
					and (building.city_health_percent > 0 or building.city_attack_percent > 0):
				tier = 0
			elif building.ends_occupation or (losing and building.gold > 0):
				tier = 1
			var rank: Array = [tier, order.find(id), -city.population, city.id]
			if best == null or rank < best_rank:
				best = command
				best_rank = rank
	if best == null or Economy.price(rules, best.building_id) > spare:
		return []
	return [best]


static func _is_nearly_built(view: GameState, rules: Ruleset, city: City, id: String) -> bool:
	return not city.queue.is_empty() and city.queue[0] == id \
			and CityRules.turns_to_finish(view, rules, city) <= rules.ai.buy_skip_turns


## Every technology still unknown: those the data asks for first, then the
## cheapest. Choosing one also queues what it rests on. With cities still wanted
## and nowhere to settle them, the one that lets units cross water goes first.
static func research(view: GameState, rules: Ruleset, player_id: int) -> Array[Command]:
	var ids: Array[String] = _ordered(rules.technologies, rules.ai.research_order)
	var crossing: String = rules.embark.requires_technology
	if rules.embark.enabled and ids.has(crossing) and _is_boxed_in(view, rules, player_id):
		ids.erase(crossing)
		ids.push_front(crossing)
	var result: Array[Command] = []
	for id: String in ids:
		if not view.players[player_id].researched.has(id):
			result.append(ResearchCommand.create(player_id, id))
	return result


## Whether it wants more cities and none it has could send a settler anywhere.
static func _is_boxed_in(view: GameState, rules: Ruleset, player_id: int) -> bool:
	var founders: Array[String] = _units(rules, func(type: UnitType) -> bool: return type.founds_cities)
	var own: Array = view.cities().filter(
		func(city: City) -> bool: return city.owner_id == player_id
	)
	if founders.is_empty() or own.is_empty() or own.size() >= target(view, rules):
		return false
	# Land it cannot pay for yet is still land, so money does not come into it.
	return not own.any(func(city: City) -> bool:
		return AiUnits.has_room(view, rules, player_id, founders[0], city, false)
	)


## A unit that fights on land. Ships are AiShips' concern.
static func is_soldier(type: UnitType) -> bool:
	return type.unit_class == UnitType.UnitClass.MILITARY and not type.naval


## The strongest first.
static func _soldiers(rules: Ruleset) -> Array[String]:
	var result: Array[String] = _units(rules, is_soldier)
	result.sort_custom(func(a: String, b: String) -> bool:
		var first: UnitType = rules.units[a]
		var second: UnitType = rules.units[b]
		var strength_a: int = maxi(first.strength, first.ranged_strength)
		var strength_b: int = maxi(second.strength, second.ranged_strength)
		if strength_a != strength_b:
			return strength_a > strength_b
		return first.cost < second.cost if first.cost != second.cost else a < b
	)
	return result


## The units that pass the test, cheapest first.
static func _units(rules: Ruleset, wanted: Callable) -> Array[String]:
	return _ordered(rules.units, []).filter(
		func(id: String) -> bool: return wanted.call(rules.units[id])
	)


## Buildings in the order to build them. Those that earn gold go first while the
## AI is losing it.
static func _buildings(view: GameState, rules: Ruleset, player_id: int) -> Array[String]:
	# Whether to move the capital is judged apart. See _palace.
	var result: Array[String] = _ordered(rules.buildings, rules.ai.build_order).filter(
		func(id: String) -> bool: return not rules.buildings[id].moves_capital
	)
	if is_losing_gold(view, rules, player_id):
		var earning: Callable = func(id: String) -> bool: return rules.buildings[id].gold > 0
		return result.filter(earning) + result.filter(
			func(id: String) -> bool: return not earning.call(id)
		)
	return result


## The IDs named in `first` that exist, then the rest by cost and ID.
static func _ordered(definitions: Dictionary, first: Array[String]) -> Array[String]:
	var rest: Array[String] = []
	rest.assign(definitions.keys())
	rest.sort_custom(func(a: String, b: String) -> bool:
		var cost_a: int = definitions[a].cost
		var cost_b: int = definitions[b].cost
		return cost_a < cost_b if cost_a != cost_b else a < b
	)
	var result: Array[String] = []
	for id: String in first:
		if definitions.has(id) and not result.has(id):
			result.append(id)
	for id: String in rest:
		if not result.has(id):
			result.append(id)
	return result


## Whether the player's upkeep is more than what comes in.
static func is_losing_gold(view: GameState, rules: Ruleset, player_id: int) -> bool:
	return _income(view, rules, player_id) < Economy.upkeep(view, rules, player_id)


## Whether what comes in covers the upkeep with one more tile of this road.
static func can_keep_road(view: GameState, rules: Ruleset, player_id: int, road: String) -> bool:
	var cost: int = rules.terrain.improvements[road].upkeep
	return cost == 0 or _income(view, rules, player_id) - Economy.upkeep(view, rules, player_id) \
			- cost >= rules.ai.min_gold_per_turn


## Whether connecting the city would pay for this much more road upkeep, and what
## comes in would then cover all of it.
static func is_worth_connecting(
	view: GameState, rules: Ruleset, player_id: int, city: City, capital: City, upkeep: int
) -> bool:
	var earned: int = Connections.amount(rules, city, capital)
	return earned > 0 and earned >= upkeep * 100 \
			and _income(view, rules, player_id) + Connections.whole(earned) \
					- Economy.upkeep(view, rules, player_id) - upkeep >= rules.ai.min_gold_per_turn


## Gold a turn coming in with every city on its usual tiles, and no project. Not
## as things are, or working for gold would hide the need for it.
static func _income(view: GameState, rules: Ruleset, player_id: int) -> int:
	var total: int = Economy.trade_balance(view, player_id) \
			+ Connections.whole(Connections.total(view, rules, player_id))
	for city: City in view.cities():
		if city.owner_id == player_id:
			var tiles: Array[Vector2i] = AiCitizens.usual_tiles(view, rules, city)
			total += CityRules.yields(view, rules, city, tiles).gold \
					- CityRules.project_yields(view, rules, city, tiles).gold
	return total


## How far from its capital the AI can pay for another city, counting what that
## city's own tile would bring in. One that costs nothing is always within it.
static func settle_range(view: GameState, rules: Ruleset, player_id: int) -> int:
	var per: int = rules.economy.distance_per_gold
	if per <= 0:
		return Economy.UNLIMITED_DISTANCE
	var spare: int = _income(view, rules, player_id) + rules.city.center_gold \
			- Economy.upkeep(view, rules, player_id) - rules.ai.min_gold_per_turn
	return rules.economy.capital_free_distance + maxi(0, spare) * per


## Whether the treasury can carry one military unit more than `military`.
static func _can_pay_another(
	view: GameState, rules: Ruleset, player_id: int, military: int
) -> bool:
	var paid: int = military + 1 - rules.economy.free_military_units
	if paid <= 0:
		return true
	var left: int = _income(view, rules, player_id) - paid * rules.economy.military_upkeep \
			- Economy.road_upkeep(view, rules, player_id) \
			- Economy.distance_upkeep(view, rules, player_id)
	return left >= rules.ai.min_gold_per_turn
