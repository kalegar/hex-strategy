class_name AiWorth
## What an AI reckons a city is worth in gold, its own or another's, from what it
## has seen of it. The numbers are in data/rules/ai.tres.


## The city's worth as the AI has seen it. One never seen, given as null, counts
## as the smallest there could be.
static func city(view: GameState, rules: Ruleset, known: City) -> int:
	return smallest(rules) if known == null else CityWorth.of(view, rules, known)


## The city's worth to this player, as theirs to have or to give up: less the
## gold its distance from their capital would cost over some turns. Never less
## than nothing.
static func to(view: GameState, rules: Ruleset, player_id: int, known: City) -> int:
	var total: int = city(view, rules, known)
	var capital: City = Capitals.of(view, player_id)
	if known == null or capital == null:
		return total
	var upkeep: int = Economy.cost_at_distance(
		rules, view.map.distance(capital.position, known.position)
	)
	return maxi(0, total - upkeep * rules.ai.city_value_upkeep_turns)


## All the cities the AI knows the player to have. They have one somewhere, even
## with none known.
static func cities(view: GameState, rules: Ruleset, player_id: int) -> int:
	var total: int = 0
	for known: City in view.cities():
		if known.owner_id == player_id:
			total += city(view, rules, known)
	return maxi(total, smallest(rules))


static func smallest(rules: Ruleset) -> int:
	return CityWorth.smallest(rules)
