class_name AiPeace
## When an AI sues for peace, and what it takes to buy it. Judged from the AI's
## own view and what it remembers.


## Whether the player's army is well short of what it reckons the other has.
static func outmatched(view: GameState, rules: Ruleset, player_id: int, other: int) -> bool:
	return AiWar.strength(view, rules, player_id) * 100 \
			< AiWar.reckoned(view, rules, player_id, other) * rules.ai.peace_outmatched_percent


## Whether the war has gone badly enough for the player to give in.
static func beaten(view: GameState, rules: Ruleset, player_id: int, other: int) -> bool:
	return view.diplomacy.war_score(player_id, other) <= -rules.ai.war_score_give_in


## Whether the player's people have had enough of war.
static func weary(view: GameState, rules: Ruleset, player_id: int) -> bool:
	return WarScore.weariness(view, rules, player_id) >= rules.ai.war_weariness_give_in


## Whether the player would end the war for nothing.
static func yielding(view: GameState, rules: Ruleset, player_id: int, other: int) -> bool:
	return outmatched(view, rules, player_id, other) or beaten(view, rules, player_id, other) \
			or weary(view, rules, player_id)


## The most the player will pay the other to end the war, in gold: nothing unless
## it is giving in and behind, and then what it would ask in their place.
static func concession(view: GameState, rules: Ruleset, player_id: int, other: int) -> int:
	var score: int = view.diplomacy.war_score(player_id, other)
	if score >= 0 or not yielding(view, rules, player_id, other):
		return 0
	return int(AiWorth.cities(view, rules, player_id) * rules.ai.peace_price_percent / 100.0
			+ -score * rules.combat.war_score_gold_per_point * rules.ai.war_score_price_percent / 100.0)


## The gold it can part with and still keep a reserve.
static func _spare_gold(view: GameState, rules: Ruleset, player_id: int) -> int:
	return maxi(0, view.players[player_id].gold - rules.ai.buy_gold_reserve)


## What a losing player puts up with its offer of peace: gold, then some of its
## gold each turn, then resources and luxuries to spare, until they come to what it
## will pay.
static func _payment(
	view: GameState, rules: Ruleset, player_id: int, other: int
) -> Array[DealItem]:
	var left: int = concession(view, rules, player_id, other)
	var result: Array[DealItem] = []
	var gold: int = mini(left, _spare_gold(view, rules, player_id))
	if gold > 0:
		result.append(GoldItem.new(gold))
		left -= gold
	# Half of what it gains, so that it is not left with nothing coming in.
	@warning_ignore("integer_division")
	var each_turn: int = mini(
		ceili(float(left) / rules.trade.peace_turns), Economy.gain(view, rules, player_id) / 2
	)
	if each_turn > 0:
		result.append(GoldPerTurnItem.new(each_turn))
		left -= each_turn * rules.trade.peace_turns
	for id: String in rules.terrain.resources:
		if left <= 0:
			break
		var item: DealItem = ResourceItem.new(id, 1)
		if rules.terrain.resources[id].kind == ResourceType.Kind.LUXURY:
			if Resources.supply(view, rules, player_id, id) < 2:
				continue
			item = LuxuryItem.new(id)
		elif Resources.spare(view, rules, player_id, id) < 1:
			continue
		if item.problem(view, rules, player_id, other).is_empty():
			result.append(item)
			left -= value(view, rules, player_id, item)
	return result


## Whether this is a turn on which the player offers the other peace, and so
## leaves them be: fighting would take the offer back.
static func suing(view: GameState, rules: Ruleset, player_id: int, other: int) -> bool:
	return view.diplomacy.at_war(player_id, other) \
			and view.turn % rules.ai.peace_offer_interval == 0 \
			and yielding(view, rules, player_id, other)


## A peace treaty for each player to be offered one, plain unless it is losing and
## pays for it. An AI answers at once, so one that has had an offer this turn is
## not asked again.
static func offers(view: GameState, rules: Ruleset, player_id: int) -> Array[Command]:
	var result: Array[Command] = []
	for other: int in view.living_player_ids():
		if suing(view, rules, player_id, other) \
				and not view.diplomacy.has_offered(player_id, other) \
				and view.diplomacy.offered_on(player_id, other) != view.turn:
			result.append(OfferDealCommand.create(
				player_id, other,
				[PeaceItem.new()] as Array[DealItem] + _payment(view, rules, player_id, other),
				[PeaceItem.new()] as Array[DealItem]
			))
	return result


## Whether to take a peace that has been offered: when giving in, unless it costs
## more than it will pay, and otherwise only for enough in return.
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
	if yielding(view, rules, player_id, other):
		return balance >= 0 or _can_concede(view, rules, player_id, other, offer, -balance)
	# The price is a share of what the payer's cities are worth, rises with how much
	# the stronger it is, and moves with how the war has gone.
	var percent: float = AiWar.strength(view, rules, player_id) * 100.0 \
			/ AiWar.reckoned(view, rules, player_id, other)
	var price: float = AiWorth.cities(view, rules, other) * rules.ai.peace_price_percent \
			* percent / (100.0 * rules.ai.war_strength_percent)
	price += view.diplomacy.war_score(player_id, other) * rules.combat.war_score_gold_per_point \
			* rules.ai.war_score_price_percent / 100.0
	# Once the war can be won no further, holding out for payment loses its point.
	var faded: float = float(view.diplomacy.turns_maxed(player_id, other)) \
			/ maxi(1, rules.ai.war_price_fade_turns)
	return balance >= maxf(0.0, price) * maxf(0.0, 1.0 - faded)


## Whether it can pay this much on balance: within what it will, keeping its
## reserve, and with no city among what is asked.
static func _can_concede(
	view: GameState, rules: Ruleset, player_id: int, other: int, offer: Deal, cost: int
) -> bool:
	if cost > concession(view, rules, player_id, other):
		return false
	for item: DealItem in offer.asks:
		if item is CityItem:
			return false
		if item is GoldItem and (item as GoldItem).amount > _spare_gold(view, rules, player_id):
			return false
		@warning_ignore("integer_division")
		if item is GoldPerTurnItem \
				and (item as GoldPerTurnItem).amount > Economy.gain(view, rules, player_id) / 2:
			return false
	return true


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
