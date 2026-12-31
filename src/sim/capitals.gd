class_name Capitals
## Which city is each player's capital. That is their original one until a Palace
## moves it, and domination counts original capitals wherever it has gone.


## The player's capital, or null if they have none.
static func of(state: GameState, player_id: int) -> City:
	for city: City in state.cities():
		if city.owner_id == player_id and city.capital:
			return city
	return null


## Gives the player a capital if they have cities and none is: their original one
## if they hold it, and otherwise their largest, the oldest of equals.
static func settle(state: GameState, rules: Ruleset, player_id: int) -> void:
	var best: City = null
	for city: City in state.cities():
		if city.owner_id != player_id:
			continue
		if city.capital:
			return
		if best == null or city.capital_of == player_id \
				or (best.capital_of != player_id and city.population > best.population):
			best = city
	if best != null:
		_make_capital(rules, best)


## Makes this city its owner's capital, in place of any other.
static func move_to(state: GameState, rules: Ruleset, city: City) -> void:
	for other: City in state.cities():
		if other.owner_id == city.owner_id and other != city:
			leave(rules, other)
	_make_capital(rules, city)


## The city stops being a capital, and what made it one goes with that.
static func leave(rules: Ruleset, city: City) -> void:
	city.capital = false
	for id: String in city.buildings.duplicate():
		if rules.buildings[id].moves_capital:
			city.buildings.erase(id)


static func _make_capital(rules: Ruleset, city: City) -> void:
	city.capital = true
	# It has no use now for what would have made it one.
	for id: String in city.queue.duplicate():
		if rules.buildings.has(id) and rules.buildings[id].moves_capital:
			city.queue.erase(id)
