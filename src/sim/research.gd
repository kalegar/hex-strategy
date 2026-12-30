class_name Research
## Science, and the technologies it is spent on.
##
## Science waits in the player's store until the turn starts, and then goes into
## the current technology. So changing the choice during a turn never strands what
## was carried over.

## The kinds of bonus a technology can give, and what each is called.
const TRADE_ROUTES: String = "trade_routes"
const EMBARKED_MOVEMENT: String = "embarked_movement"
const BONUS_NAMES: Dictionary[String, String] = {
	TRADE_ROUTES: "Trade routes",
	EMBARKED_MOVEMENT: "Embarked movement",
}


static func city_science(rules: Ruleset, city: City) -> int:
	var total: int = rules.city.science
	for id: String in city.buildings:
		total += rules.buildings[id].science
	return total


## The science the city makes this turn, its project's included.
static func city_science_made(state: GameState, rules: Ruleset, city: City) -> int:
	return city_science(rules, city) + CityRules.project_yields(state, rules, city).science


## Science a turn from all the player's cities.
static func income(state: GameState, rules: Ruleset, player_id: int) -> int:
	var total: int = 0
	for city: City in state.cities():
		if city.owner_id == player_id:
			total += city_science_made(state, rules, city)
	return total


## The technology being researched, or an empty string.
static func current(state: GameState, player_id: int) -> String:
	var queue: Array[String] = state.players[player_id].research_queue
	return "" if queue.is_empty() else queue[0]


## Science toward a technology. The current one also has what is stored.
static func progress(state: GameState, player_id: int, id: String) -> int:
	var player: PlayerState = state.players[player_id]
	var points: int = player.research_points.get(id, 0)
	return points + player.science_stored if id == current(state, player_id) else points


## Turns it would take if researched from now on. 0 with no science coming in.
static func turns_left(state: GameState, rules: Ruleset, player_id: int, id: String) -> int:
	var per_turn: int = income(state, rules, player_id)
	if per_turn <= 0:
		return 0
	var player: PlayerState = state.players[player_id]
	var points: int = player.research_points.get(id, 0)
	var needed: int = rules.technologies[id].cost - points - player.science_stored
	return maxi(1, ceili(float(needed) / per_turn))


## The unresearched technologies leading to the target, and the target, in the
## order to research them: the cheapest available first, then by ID.
static func path_to(rules: Ruleset, player: PlayerState, target: String) -> Array[String]:
	var waiting: Array[String] = []
	var unchecked: Array[String] = [target]
	while not unchecked.is_empty():
		var id: String = unchecked.pop_back()
		if player.researched.has(id) or waiting.has(id):
			continue
		waiting.append(id)
		unchecked.append_array(rules.technologies[id].requires)
	waiting.sort_custom(func(a: String, b: String) -> bool:
		var cost_a: int = rules.technologies[a].cost
		var cost_b: int = rules.technologies[b].cost
		return cost_a < cost_b if cost_a != cost_b else a < b
	)
	var path: Array[String] = []
	while not waiting.is_empty():
		for id: String in waiting:
			var ready: bool = rules.technologies[id].requires.all(
				func(needed: String) -> bool:
					return player.researched.has(needed) or path.has(needed)
			)
			if ready:
				path.append(id)
				waiting.erase(id)
				break
	return path


static func has_city(state: GameState, player_id: int) -> bool:
	return state.cities().any(func(city: City) -> bool: return city.owner_id == player_id)


## Whether the player must choose something before ending the turn.
static func needs_choice(state: GameState, rules: Ruleset, player_id: int) -> bool:
	var player: PlayerState = state.players[player_id]
	return player.research_queue.is_empty() and has_city(state, player_id) \
			and rules.technologies.keys().any(
				func(id: String) -> bool: return not player.researched.has(id)
			)


## Run as a turn starts: adds the science, and finishes the current technology if
## it has reached its cost. What is left over stays in the store.
static func advance(state: GameState, rules: Ruleset, player_id: int) -> Array[GameEvent]:
	var events: Array[GameEvent] = []
	var player: PlayerState = state.players[player_id]
	player.science_stored += income(state, rules, player_id)
	var id: String = current(state, player_id)
	if id.is_empty():
		return events
	var points: int = player.research_points.get(id, 0)
	var needed: int = rules.technologies[id].cost - points
	if player.science_stored < needed:
		player.research_points[id] = points + player.science_stored
		player.science_stored = 0
		return events
	player.science_stored -= maxi(0, needed)
	player.research_points.erase(id)
	player.research_queue.pop_front()
	player.researched.append(id)
	_extend_movement(state, rules, player_id, rules.technologies[id])
	events.append(GameEvent.new("technology_researched", {"technology_id": id}, player_id))
	return events


## What the player's technologies add up to, for one kind of bonus.
static func bonus(state: GameState, rules: Ruleset, player_id: int, kind: String) -> int:
	var total: int = 0
	for id: String in state.players[player_id].researched:
		total += int(rules.technologies[id].bonuses.get(kind, 0))
	return total


## What a technology adds to, a line for each.
static func bonus_lines(rules: Ruleset, technology: String) -> PackedStringArray:
	var lines: PackedStringArray = []
	var bonuses: Dictionary = rules.technologies[technology].bonuses
	for kind: String in bonuses:
		lines.append("%s +%d" % [BONUS_NAMES[kind], bonuses[kind]])
	return lines


## Units have already been given their movement for the turn when research
## finishes, so those on the water get the extra now.
static func _extend_movement(
	state: GameState, rules: Ruleset, player_id: int, technology: TechnologyType
) -> void:
	var gained: int = int(technology.bonuses.get(EMBARKED_MOVEMENT, 0))
	if gained == 0:
		return
	for entity: SimEntity in state.entities.values():
		var unit: Unit = entity as Unit
		if unit != null and unit.owner_id == player_id \
				and Embarking.is_embarked(state, rules, unit):
			unit.moves_left += gained


## Why the player cannot have something that needs this technology, or an empty
## string.
static func lock_problem(
	state: GameState, rules: Ruleset, player_id: int, title: String, technology: String
) -> String:
	if technology.is_empty() or state.players[player_id].researched.has(technology):
		return ""
	return "%s needs %s researched" % [title, rules.technologies[technology].name]


## The same for a unit, building or project ID.
static func item_lock_problem(
	state: GameState, rules: Ruleset, player_id: int, item: String
) -> String:
	var definitions: Dictionary = rules.units
	if rules.buildings.has(item):
		definitions = rules.buildings
	elif rules.projects.has(item):
		definitions = rules.projects
	var technology: String = definitions[item].get("requires_technology")
	return lock_problem(state, rules, player_id, rules.item_name(item), technology)


## The names of what a technology unlocks: units, buildings, projects, then
## improvements.
static func unlocks(rules: Ruleset, technology: String) -> PackedStringArray:
	var names: PackedStringArray = []
	for definitions: Dictionary in [
		rules.units, rules.buildings, rules.projects, rules.terrain.improvements
	]:
		for id: String in definitions:
			if definitions[id].get("requires_technology") == technology:
				names.append(definitions[id].get("name"))
	if rules.embark.enabled and rules.embark.requires_technology == technology:
		names.append(Embarking.TITLE)
	return names


## Turns until the technology would be done, counting what has to come first: its
## place in the queue, or else the path that choosing it would queue. 0 with no
## science coming in, or once researched.
static func turns_until(state: GameState, rules: Ruleset, player_id: int, id: String) -> int:
	var per_turn: int = income(state, rules, player_id)
	var player: PlayerState = state.players[player_id]
	if per_turn <= 0 or player.researched.has(id):
		return 0
	var place: int = player.research_queue.find(id)
	var ahead: Array[String] = player.research_queue.slice(0, place + 1) if place >= 0 \
			else path_to(rules, player, id)
	var needed: int = -player.science_stored
	for next: String in ahead:
		needed += rules.technologies[next].cost - player.research_points.get(next, 0)
	# No more than one is finished in a turn.
	return maxi(ahead.size(), ceili(float(needed) / per_turn))
