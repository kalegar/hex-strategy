class_name AiDeals
## Which deals an AI takes and offers at peace, and which it ends. Judged from the
## AI's own view and what it remembers. Deals made at war are AiPeace's.

## The offers an AI makes of its own, taken in turn.
enum Kind { SELL, BUY, SWAP, BORDERS }


## Whether to take the offer standing with this player.
static func accepts(view: GameState, rules: Ruleset, player_id: int, offer: Deal) -> bool:
	if view.diplomacy.at_war(player_id, offer.from):
		return AiPeace.accepts(view, rules, player_id, offer)
	return agrees(view, rules, player_id, offer.from, offer.gives, offer.asks)


## Whether the AI would get `receives` from the other for `gives`, at peace.
static func agrees(
	view: GameState, rules: Ruleset, player_id: int, other: int,
	receives: Array[DealItem], gives: Array[DealItem]
) -> bool:
	# It cannot agree to give what it has not got.
	if not DealItem.problem_with_side(view, rules, player_id, other, gives).is_empty():
		return false
	var borders_returned: bool = gives.any(
		func(item: DealItem) -> bool: return item is OpenBordersItem
	)
	var balance: int = 0
	for item: DealItem in receives:
		balance += _worth(view, rules, player_id, item, borders_returned)
	for item: DealItem in gives:
		if item is CityItem:
			return false
		if item is OpenBordersItem and AiPeace.outmatched(view, rules, player_id, other):
			return false
		balance -= cost(view, rules, player_id, item)
	return balance >= 0


## On some turns, an offer to each human at peace with nothing standing between
## them. Each such turn is for the next kind of offer.
static func offers(view: GameState, rules: Ruleset, player_id: int) -> Array[Command]:
	var result: Array[Command] = []
	if view.turn % rules.ai.deal_offer_interval != 0:
		return result
	@warning_ignore("integer_division")
	var kind: int = view.turn / rules.ai.deal_offer_interval % Kind.size()
	for other: int in view.living_player_ids():
		if other == player_id or view.players[other].ai \
				or not view.diplomacy.has_met(player_id, other) \
				or view.diplomacy.at_war(player_id, other) \
				or view.diplomacy.offer_between(player_id, other) != null:
			continue
		var offer: OfferDealCommand = _offer(view, rules, player_id, other, kind)
		if offer != null and offer.validate(view, rules).is_empty() \
				and agrees(view, rules, player_id, other, offer.asks, offer.gives):
			result.append(offer)
	return result


## Ends agreements it gives and no longer wants to, and takes back offers it no
## longer agrees to.
static func endings(view: GameState, rules: Ruleset, player_id: int) -> Array[Command]:
	var result: Array[Command] = []
	var losing: bool = AiCities.is_losing_gold(view, rules, player_id)
	for other: int in view.living_player_ids():
		if other == player_id or view.diplomacy.at_war(player_id, other):
			continue
		for agreement: Agreement in view.diplomacy.agreements_between(player_id, other):
			if agreement.from != player_id or agreement.paid:
				continue
			if (agreement.kind == Agreement.OPEN_BORDERS
						and AiPeace.outmatched(view, rules, player_id, other)) \
					or (agreement.kind == Agreement.GOLD_PER_TURN and losing):
				result.append(
					CancelAgreementCommand.create(player_id, other, agreement.kind, player_id)
				)
		var offer: Deal = view.diplomacy.offer_between(player_id, other)
		# A gift is not a trade, so there is nothing to think better of.
		if offer != null and offer.from == player_id and not offer.asks.is_empty() \
				and not agrees(view, rules, player_id, other, offer.asks, offer.gives):
			result.append(AnswerDealCommand.create(player_id, other, offer.id, false))
	return result


## What getting an item is worth in gold. What comes over time counts for fewer
## turns than it may last, as war can end it.
static func _worth(
	view: GameState, rules: Ruleset, player_id: int, item: DealItem, borders_returned: bool
) -> int:
	var turns: int = rules.ai.deal_receive_turns
	if item is GoldItem:
		return (item as GoldItem).amount
	if item is CityItem:
		return AiPeace.value(view, rules, player_id, item)
	if item is GoldPerTurnItem:
		return (item as GoldPerTurnItem).amount * turns
	if item is ResourceItem:
		var resource: ResourceItem = item
		if not _can_use(view, rules, player_id, resource.resource_id):
			return 0
		var held: int = maxi(0, Resources.remaining(view, rules, player_id, resource.resource_id))
		var wanted: int = clampi(rules.ai.deal_resource_wanted - held, 0, resource.amount)
		return wanted * rules.ai.peace_resource_value * turns
	if item is LuxuryItem:
		var had: int = Resources.supply(view, rules, player_id, (item as LuxuryItem).resource_id)
		return 0 if had > 0 else rules.ai.peace_luxury_value * turns
	# Borders can be closed again at once, so they are only worth anything in
	# return for its own.
	if item is OpenBordersItem and borders_returned:
		return rules.ai.peace_borders_value
	return 0


## What giving an item up costs in gold.
static func cost(view: GameState, rules: Ruleset, player_id: int, item: DealItem) -> int:
	var turns: int = rules.trade.duration
	if item is GoldItem:
		return (item as GoldItem).amount
	if item is GoldPerTurnItem:
		return (item as GoldPerTurnItem).amount * turns
	if item is ResourceItem:
		return (item as ResourceItem).amount * rules.ai.peace_resource_value * turns
	if item is LuxuryItem:
		var full: int = rules.ai.peace_luxury_value * turns
		if Resources.supply(view, rules, player_id, (item as LuxuryItem).resource_id) < 2:
			return full
		@warning_ignore("integer_division")
		return full * rules.ai.deal_spare_luxury_percent / 100
	if item is OpenBordersItem:
		return rules.ai.peace_borders_value
	return 0


## Whether there is a unit or building the player could make that needs it.
static func _can_use(view: GameState, rules: Ruleset, player_id: int, resource: String) -> bool:
	for definitions: Dictionary in [rules.units, rules.buildings]:
		for id: String in definitions:
			if Resources.requirements(rules, id).has(resource) \
					and Research.item_lock_problem(view, rules, player_id, id).is_empty():
				return true
	return false


## The offer of this kind it would make the other, or null if it has none.
static func _offer(
	view: GameState, rules: Ruleset, player_id: int, other: int, kind: int
) -> OfferDealCommand:
	match kind:
		Kind.SELL:
			return _sale(view, rules, player_id, other)
		Kind.BUY:
			return _purchase(view, rules, player_id, other)
		Kind.SWAP:
			return _swap(view, rules, player_id, other)
	if view.diplomacy.has_open_borders(player_id, other) \
			or view.diplomacy.has_open_borders(other, player_id):
		return null
	return _make(player_id, other, OpenBordersItem.new(), OpenBordersItem.new())


## A resource it can spare, for the least gold each turn it would take.
static func _sale(
	view: GameState, rules: Ruleset, player_id: int, other: int
) -> OfferDealCommand:
	for item: DealItem in _spares(view, rules, player_id, other):
		var given_up: int = cost(view, rules, player_id, item)
		var price: int = ceili(float(given_up) / rules.ai.deal_receive_turns)
		return _make(player_id, other, item, GoldPerTurnItem.new(maxi(1, price)))
	return null


## A strategic resource it can use and has none of, for the most gold each turn
## that it is worth and that it gains.
static func _purchase(
	view: GameState, rules: Ruleset, player_id: int, other: int
) -> OfferDealCommand:
	for id: String in _seen_in_land(view, rules, other, ResourceType.Kind.STRATEGIC):
		if Resources.supply(view, rules, player_id, id) > 0:
			continue
		var wanted: ResourceItem = ResourceItem.new(id)
		@warning_ignore("integer_division")
		var price: int = mini(
			_worth(view, rules, player_id, wanted, false) / rules.trade.duration,
			Economy.gain(view, rules, player_id)
		)
		if price > 0:
			return _make(player_id, other, GoldPerTurnItem.new(price), wanted)
	return null


## A spare luxury for one it has none of.
static func _swap(
	view: GameState, rules: Ruleset, player_id: int, other: int
) -> OfferDealCommand:
	for id: String in _seen_in_land(view, rules, other, ResourceType.Kind.LUXURY):
		if Resources.supply(view, rules, player_id, id) > 0:
			continue
		for item: DealItem in _spares(view, rules, player_id, other):
			if item is LuxuryItem:
				return _make(player_id, other, item, LuxuryItem.new(id))
	return null


## What it has more of than it wants and could give the other, strategic resources
## first.
static func _spares(
	view: GameState, rules: Ruleset, player_id: int, other: int
) -> Array[DealItem]:
	var strategic: Array[DealItem] = []
	var luxuries: Array[DealItem] = []
	for id: String in rules.terrain.resources:
		if Resources.spare(view, rules, player_id, id) < 1:
			continue
		if rules.terrain.resources[id].kind == ResourceType.Kind.LUXURY:
			var luxury: LuxuryItem = LuxuryItem.new(id)
			if Resources.supply(view, rules, player_id, id) > 1 \
					and luxury.public_problem(view, rules, player_id, other).is_empty():
				luxuries.append(luxury)
		elif not _is_giving(view, player_id, other, id) \
				and (not _can_use(view, rules, player_id, id)
						or Resources.remaining(view, rules, player_id, id) > rules.ai.deal_resource_wanted):
			strategic.append(ResourceItem.new(id))
	return strategic + luxuries


static func _is_giving(view: GameState, player_id: int, other: int, resource: String) -> bool:
	return view.diplomacy.agreements_between(player_id, other).any(
		func(agreement: Agreement) -> bool:
			return agreement.from == player_id \
					and agreement.kind == Agreement.RESOURCE_PREFIX + resource
	)


## The resources of this kind it has seen connected in the other's land.
static func _seen_in_land(
	view: GameState, rules: Ruleset, other: int, kind: ResourceType.Kind
) -> Array[String]:
	var found: Dictionary[String, bool] = {}
	for hex: Vector2i in view.territory:
		var tile: Tile = view.map.get_tile(hex)
		if view.owner_of(hex) != other or tile == null or tile.resource_id.is_empty():
			continue
		var type: ResourceType = rules.terrain.resources[tile.resource_id]
		if type.kind == kind \
				and (tile.improvement_id == type.improvement or view.city_at(hex) != null):
			found[tile.resource_id] = true
	var result: Array[String] = []
	# In the order of the definitions, so that the same view gives the same offer.
	for id: String in rules.terrain.resources:
		if found.has(id):
			result.append(id)
	return result


static func _make(player_id: int, other: int, given: DealItem, asked: DealItem) -> OfferDealCommand:
	return OfferDealCommand.create(
		player_id, other, [given] as Array[DealItem], [asked] as Array[DealItem]
	)
