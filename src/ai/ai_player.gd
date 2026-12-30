class_name AiPlayer
extends RefCounted
## Chooses what an AI player does, from that player's own view of the game.
##
## It only returns commands. The session submits them, one at a time, and asks
## again with a fresh view, until the turn has ended. AiCities chooses what to
## build, buy and research, AiCitizens which tiles are worked, AiUnits what units do, AiWorkers what workers do, AiShips
## ships, AiWar what is done about an enemy, AiPeace when to make peace, AiDeals what is traded
## at peace, and AiTrade what trade routes are run and plundered. The numbers that
## steer them are in data/rules/ai.tres, some of them changed by the player's
## personality. It uses no randomness, so the same view
## always gives the same answer.


## The commands to try, best first. The session submits the first that has not
## been refused this turn.
func commands(view: GameState, shared: Ruleset, player_id: int) -> Array[Command]:
	var rules: Ruleset = _rules_of(view, shared, player_id)
	var result: Array[Command] = []
	# The first city with something to change to: an idle one, or one on a project,
	# which may have something better to build by now.
	for city: City in view.cities():
		if city.owner_id == player_id \
				and (city.queue.is_empty() or CityRules.is_on_project(rules, city)):
			result = AiCities.production(view, rules, player_id, city)
			if not result.is_empty():
				break
	if Research.needs_choice(view, rules, player_id):
		result.append_array(AiCities.research(view, rules, player_id))
	result.append_array(AiCities.purchase(view, rules, player_id))
	result.append_array(AiCitizens.commands(view, rules, player_id))
	# War first, then fighting, coming to help and marching. These also move units
	# at rest.
	result.append_array(AiWar.declaration(view, rules, player_id))
	result.append_array(AiWar.city_shots(view, rules, player_id))
	result.append_array(AiWar.attacks(view, rules, player_id))
	result.append_array(AiWar.skirmish(view, rules, player_id))
	result.append_array(AiTrade.raids(view, rules, player_id))
	result.append_array(AiWar.reinforcements(view, rules, player_id))
	result.append_array(AiWar.march(view, rules, player_id))
	# Workers at work or asleep too, as they may be in danger or have a new job.
	result.append_array(AiWorkers.commands(view, rules, player_id))
	# Before the unit orders, which would only put an idle caravan to sleep.
	result.append_array(AiTrade.runs(view, rules, player_id))
	# Before the unit orders, so that one woken is told what to do instead.
	result.append_array(AiUnits.wake(view, rules, player_id))
	var unit: Unit = Orders.waiting_unit(view, player_id)
	if unit != null:
		result.append_array(AiUnits.commands(view, rules, player_id, unit))
	# Only once no other unit is waiting, so that escorts follow where they went. It
	# could not be chosen before, as a waiting unit can always be skipped.
	else:
		result.append_array(AiShips.sail(view, rules, player_id))
	result.append_array(AiPeace.offers(view, rules, player_id))
	result.append_array(AiDeals.endings(view, rules, player_id))
	result.append_array(AiDeals.offers(view, rules, player_id))
	result.append(EndTurnCommand.create(player_id))
	return result


## The answer to the offer another player has standing with this one.
func answer(view: GameState, shared: Ruleset, player_id: int, other_id: int) -> Command:
	var rules: Ruleset = _rules_of(view, shared, player_id)
	var offer: Deal = view.diplomacy.offer_between(player_id, other_id)
	return AnswerDealCommand.create(
		player_id, other_id, offer.id, AiDeals.accepts(view, rules, player_id, offer)
	)


## What it would take in place of the draft put to it. See AiTerms.
func suggest(
	view: GameState, own: GameState, shared: Ruleset, draft: Deal, original: Deal
) -> Deal:
	return AiTerms.suggest(view, own, _rules_of(view, shared, draft.to), draft, original)


## The rules with the numbers the player's personality steers by.
static func _rules_of(view: GameState, rules: Ruleset, player_id: int) -> Ruleset:
	return rules.for_personality(view.players[player_id].personality)
