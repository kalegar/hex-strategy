class_name AiTerms
## "What would make this deal work?": changes the draft a player puts to an AI
## into terms it would take. It keeps what the player asks for and changes what
## they give, dropping requests only when no payment would do.
##
## The AI judges from its own view. What the player can pay comes from theirs.


## The terms, from the player to the AI, or null if there are none. `original` is
## an offer of the AI's that the draft was a counter to, and is put back if it
## still stands up.
static func suggest(
	view: GameState, own: GameState, rules: Ruleset, draft: Deal, original: Deal = null
) -> Deal:
	var player: int = draft.from
	var ai: int = draft.to
	if original != null:
		var first: Deal = _deal(player, ai, original.asks, original.gives)
		if _works(view, own, rules, first):
			return first
	var gives: Array[DealItem] = []
	for item: DealItem in draft.gives:
		var held: DealItem = _within(own, rules, player, ai, item)
		if held != null:
			gives.append(held)
	var asks: Array[DealItem] = []
	for item: DealItem in draft.asks:
		if item.problem(view, rules, ai, player).is_empty():
			asks.append(item)
	if view.diplomacy.at_war(player, ai):
		for side: Array[DealItem] in [gives, asks]:
			if not side.any(func(item: DealItem) -> bool: return item.is_mutual()):
				side.append(PeaceItem.new())
	while true:
		var deal: Deal = _paid(view, own, rules, _deal(player, ai, gives, asks))
		if deal != null:
			return deal
		var dearest: int = _dearest(view, rules, ai, player, asks)
		if dearest < 0:
			return null
		asks.remove_at(dearest)
		# With nothing left to ask for, what is left is only a gift.
		if asks.is_empty():
			return null
	return null


static func _deal(
	player: int, ai: int, gives: Array[DealItem], asks: Array[DealItem]
) -> Deal:
	var deal: Deal = Deal.new(player, ai)
	deal.gives = _copy(gives)
	deal.asks = _copy(asks)
	return deal


static func _copy(items: Array[DealItem]) -> Array[DealItem]:
	var result: Array[DealItem] = []
	result.assign(DealItem.list_from_data(DealItem.list_to_data(items)))
	return result


## Whether both sides can hand it over and the AI would take it.
static func _works(view: GameState, own: GameState, rules: Ruleset, deal: Deal) -> bool:
	var command: OfferDealCommand = OfferDealCommand.create(deal.from, deal.to, deal.gives, deal.asks)
	return command.validate(own, rules).is_empty() \
			and DealItem.problem_with_side(view, rules, deal.to, deal.from, deal.asks).is_empty() \
			and AiDeals.accepts(view, rules, deal.to, deal)


## The deal with enough added to what the player gives, and no more than that, or
## null if all they have would not do.
static func _paid(view: GameState, own: GameState, rules: Ruleset, deal: Deal) -> Deal:
	if _works(view, own, rules, deal):
		return deal
	# In the order they are called on. Cities are too much to put up unasked.
	var probes: Array[DealItem] = [GoldItem.new(), GoldPerTurnItem.new()]
	for probe: DealItem in [LuxuryItem.new(), ResourceItem.new(), OpenBordersItem.new()]:
		probes.append_array(probe.options(own, rules, deal.from))
	## Per item raised or added, its key and the amount it had before, 0 if absent.
	var raised: Array[Array] = []
	var works: bool = false
	for probe: DealItem in probes:
		var most: int = _most(own, rules, deal.from, probe)
		var at: int = _find(deal.gives, probe.key())
		var had: int = 0 if at < 0 else _amount(deal.gives[at])
		# Amounts are limited by _most. The rest they either have or have not.
		if most <= had or not probe.has_amount() \
				and not probe.problem(own, rules, deal.from, deal.to).is_empty():
			continue
		_set_amount(deal.gives, probe, most)
		raised.append([probe, had])
		works = _works(view, own, rules, deal)
		if works:
			break
	if not works:
		return null
	# The last called on are the first to be given back.
	raised.reverse()
	for entry: Array in raised:
		var item: DealItem = entry[0]
		var low: int = entry[1]
		var high: int = _amount(deal.gives[_find(deal.gives, item.key())])
		# The least that will still do.
		while low < high:
			@warning_ignore("integer_division")
			var middle: int = (low + high) / 2
			_set_amount(deal.gives, item, middle)
			if _works(view, own, rules, deal):
				high = middle
			else:
				low = middle + 1
		_set_amount(deal.gives, item, high)
	return deal


## The item with no more than the player can hand over, or null if they can
## hand over none of it.
static func _within(
	own: GameState, rules: Ruleset, player: int, ai: int, item: DealItem
) -> DealItem:
	var result: DealItem = _copy([item] as Array[DealItem])[0]
	if result.has_amount():
		var most: int = _most(own, rules, player, result)
		if most < 1:
			return null
		result.set("amount", mini(_amount(result), most))
	return result if result.problem(own, rules, player, ai).is_empty() else null


## The largest amount of this the player can give. 1 for what has no amount.
static func _most(own: GameState, rules: Ruleset, player: int, item: DealItem) -> int:
	if item is GoldItem:
		return own.players[player].gold
	if item is GoldPerTurnItem:
		return Economy.gain(own, rules, player)
	if item is ResourceItem:
		return Resources.spare(own, rules, player, (item as ResourceItem).resource_id)
	return 1


static func _amount(item: DealItem) -> int:
	return item.get("amount") if item.has_amount() else 1


## Puts this much of an item on a side, taking it off at 0.
static func _set_amount(side: Array[DealItem], item: DealItem, amount: int) -> void:
	var at: int = _find(side, item.key())
	if amount < 1:
		if at >= 0:
			side.remove_at(at)
		return
	if at < 0:
		side.append(_copy([item] as Array[DealItem])[0])
		at = side.size() - 1
	if side[at].has_amount():
		side[at].set("amount", amount)


static func _find(side: Array[DealItem], key: String) -> int:
	for i: int in side.size():
		if side[i].key() == key:
			return i
	return -1


## Which request costs the AI most, peace aside, or -1 if there is none. A city,
## which it may not give at all, comes before anything.
static func _dearest(
	view: GameState, rules: Ruleset, ai: int, player: int, asks: Array[DealItem]
) -> int:
	var at_war: bool = view.diplomacy.at_war(ai, player)
	var result: int = -1
	var most: int = -1
	for i: int in asks.size():
		if asks[i].is_mutual():
			continue
		var value: int = AiPeace.value(view, rules, ai, asks[i]) if at_war \
				else AiDeals.cost(view, rules, ai, asks[i])
		if asks[i] is CityItem:
			value += 1000000
		if value > most:
			most = value
			result = i
	return result
