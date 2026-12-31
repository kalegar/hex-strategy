class_name AiPeace
## When an AI sues for peace, and what it takes to buy it. Judged from the AI's
## own view and what it remembers.


## Whether the player's army is well short of what it reckons the other has.
static func outmatched(view: GameState, rules: Ruleset, player_id: int, other: int) -> bool:
	return AiWar.strength(view, rules, player_id) * 100 \
			< AiWar.reckoned(view, rules, player_id, other) * rules.ai.peace_outmatched_percent


## Whether this is a turn on which the player offers the other peace, and so
## leaves them be: fighting would take the offer back.
static func suing(view: GameState, rules: Ruleset, player_id: int, other: int) -> bool:
	# Only a human is offered it. An AI answers at once, and would be asked again.
	return view.diplomacy.at_war(player_id, other) and not view.players[other].ai \
			and view.turn % rules.ai.peace_offer_interval == 0 \
			and outmatched(view, rules, player_id, other)


## A plain peace treaty for each player to be offered one.
static func offers(view: GameState, rules: Ruleset, player_id: int) -> Array[Command]:
	var result: Array[Command] = []
	for other: int in view.living_player_ids():
		if suing(view, rules, player_id, other) \
				and not view.diplomacy.has_offered(player_id, other):
			result.append(OfferDealCommand.create(
				player_id, other, [PeaceItem.new()] as Array[DealItem],
				[PeaceItem.new()] as Array[DealItem]
			))
	return result


## Whether to take a peace that has been offered: when outmatched, unless it costs
## something on balance, and otherwise only for enough in return.
static func accepts(view: GameState, rules: Ruleset, player_id: int, offer: Deal) -> bool:
	var other: int = offer.from
	if not view.diplomacy.at_war(player_id, other) \
			or not offer.gives.any(func(item: DealItem) -> bool: return item is PeaceItem):
		return false
	# It cannot agree to give what it has not got.
	if not DealItem.problem_with_side(view, rules, player_id, other, offer.asks).is_empty():
		return false
	var balance: int = 0
	for item: DealItem in offer.gives:
		balance += value(view, rules, player_id, item)
	for item: DealItem in offer.asks:
		balance -= value(view, rules, player_id, item)
	if outmatched(view, rules, player_id, other):
		return balance >= 0
	# The price is a share of what the payer's cities are worth, and rises with how
	# much the stronger it is.
	var percent: float = AiWar.strength(view, rules, player_id) * 100.0 \
			/ AiWar.reckoned(view, rules, player_id, other)
	return balance >= AiWorth.cities(view, rules, other) * rules.ai.peace_price_percent \
			* percent / (100.0 * rules.ai.war_strength_percent)


## What an item is worth to the player in gold. Peace itself counts for nothing.
static func value(view: GameState, rules: Ruleset, player_id: int, item: DealItem) -> int:
	# Payments stop if war breaks out again, so only the turns peace is sure to
	# last are counted.
	var turns: int = rules.trade.peace_turns
	if item is GoldItem:
		return (item as GoldItem).amount
	if item is GoldPerTurnItem:
		return (item as GoldPerTurnItem).amount * turns
	if item is ResourceItem:
		return (item as ResourceItem).amount * rules.ai.peace_resource_value * turns
	if item is LuxuryItem:
		return rules.ai.peace_luxury_value * turns
	if item is CityItem:
		var city: City = view.get_entity((item as CityItem).city_id) as City
		return AiWorth.to(view, rules, player_id, city)
	if item is OpenBordersItem:
		return rules.ai.peace_borders_value
	return 0
