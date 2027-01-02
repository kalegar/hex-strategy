class_name Diplomacy
extends RefCounted
## Who has met whom and who is at war, the offers standing between players and the
## agreements in force. Players who are not at war are at peace.

## Each pair as (lower player ID, higher player ID).
var _met: Dictionary[Vector2i, bool] = {}
var _wars: Dictionary[Vector2i, bool] = {}
## Turns left in which war cannot be declared, by pair.
var _truces: Dictionary[Vector2i, int] = {}
## The war scores of each pair at war: the lower player ID's, then the other's.
var _scores: Dictionary[Vector2i, Vector2i] = {}
## How many turns each war has gone on, by pair.
var _war_turns: Dictionary[Vector2i, int] = {}
## How many turns ago a score of each war first stood at the most it can.
var _maxed: Dictionary[Vector2i, int] = {}
## The turn each player last made each other an offer, by (maker, other).
var _offered_on: Dictionary[Vector2i, int] = {}
## The standing offer between a pair, at most one.
var _offers: Dictionary[Vector2i, Deal] = {}
var _agreements: Array[Agreement] = []
var _next_offer: int = 1


func has_met(a: int, b: int) -> bool:
	return _met.has(_pair(a, b))


## Meeting is mutual and permanent.
func meet(a: int, b: int) -> void:
	assert(a != b, "A player cannot meet themselves")
	_met[_pair(a, b)] = true


func at_war(a: int, b: int) -> bool:
	return _wars.has(_pair(a, b))


## Players at war have met. War ends every offer and agreement between them.
func declare_war(a: int, b: int) -> void:
	assert(a != b, "A player cannot fight themselves")
	meet(a, b)
	if not at_war(a, b):
		_scores.erase(_pair(a, b))
		_war_turns.erase(_pair(a, b))
		_maxed.erase(_pair(a, b))
	_wars[_pair(a, b)] = true
	_truces.erase(_pair(a, b))
	withdraw_offers(a, b)
	for agreement: Agreement in agreements_between(a, b):
		_agreements.erase(agreement)


## Turns for which war cannot be declared between the two.
func truce_turns(a: int, b: int) -> int:
	return _truces.get(_pair(a, b), 0)


func make_peace(a: int, b: int, truce: int = 0) -> void:
	_wars.erase(_pair(a, b))
	_scores.erase(_pair(a, b))
	_war_turns.erase(_pair(a, b))
	_maxed.erase(_pair(a, b))
	if truce > 0:
		_truces[_pair(a, b)] = truce
	withdraw_offers(a, b)


## How well `player` is doing in their war with `against`. 0 at peace.
func war_score(player: int, against: int) -> int:
	var both: Vector2i = _scores.get(_pair(player, against), Vector2i.ZERO)
	return both.x if player < against else both.y


## Nothing to players at peace. No score goes further than `limit` either way.
func add_war_score(player: int, against: int, amount: int, limit: int) -> void:
	if not at_war(player, against):
		return
	var both: Vector2i = _scores.get(_pair(player, against), Vector2i.ZERO)
	both += Vector2i(amount, 0) if player < against else Vector2i(0, amount)
	_scores[_pair(player, against)] = both.clampi(-limit, limit)


## The turns since either score in the war first stood at the limit.
func turns_maxed(a: int, b: int) -> int:
	return _maxed.get(_pair(a, b), 0)


## The turns of attrition a player has been through, in all their wars together,
## once each has gone on for more than `after` turns.
func worn_turns(player: int, after: int) -> int:
	var total: int = 0
	for pair: Vector2i in _war_turns:
		if pair.x == player or pair.y == player:
			total += maxi(0, _war_turns[pair] - after)
	return total


## Counts a turn of every war. Once one has gone on for more than `after` turns,
## each score in it that is not nothing moves `amount` further from it, up to
## `limit`. From when one first stands there, the turns since are counted too.
func wear_down(after: int, amount: int, limit: int) -> void:
	for pair: Vector2i in _wars:
		_war_turns[pair] = _war_turns.get(pair, 0) + 1
		var both: Vector2i = _scores.get(pair, Vector2i.ZERO)
		if _maxed.has(pair) or maxi(absi(both.x), absi(both.y)) >= limit:
			_maxed[pair] = _maxed.get(pair, 0) + 1
		if _war_turns[pair] > after and _scores.has(pair):
			_scores[pair] = (both + both.sign() * amount).clampi(-limit, limit)


## The turn `from` last made `to` an offer, or 0 if never.
func offered_on(from: int, to: int) -> int:
	return _offered_on.get(Vector2i(from, to), 0)


func note_offer(from: int, to: int, turn: int) -> void:
	_offered_on[Vector2i(from, to)] = turn


## The offer standing between two players, whichever made it, or null.
func offer_between(a: int, b: int) -> Deal:
	return _offers.get(_pair(a, b))


func has_offered(from: int, to: int) -> bool:
	var offer: Deal = offer_between(from, to)
	return offer != null and offer.from == from


## Takes the place of any offer between the two.
func set_offer(offer: Deal) -> void:
	offer.id = _next_offer
	_next_offer += 1
	_offers[_pair(offer.from, offer.to)] = offer


## Removes the offer between two players.
func withdraw_offers(a: int, b: int) -> void:
	_offers.erase(_pair(a, b))


func agreements_between(a: int, b: int) -> Array[Agreement]:
	var result: Array[Agreement] = []
	for agreement: Agreement in _agreements:
		if _pair(agreement.from, agreement.to) == _pair(a, b):
			result.append(agreement)
	return result


## Every agreement, oldest first.
func agreements() -> Array[Agreement]:
	return _agreements.duplicate()


## Open borders granted again start over. Payments add up.
func add_agreement(agreement: Agreement) -> void:
	if agreement.kind == Agreement.OPEN_BORDERS:
		end_agreements(agreement.kind, agreement.from, agreement.to)
	_agreements.append(agreement)


func end_agreements(kind: String, from: int, to: int, unpaid_only: bool = false) -> void:
	_agreements.assign(_agreements.filter(func(agreement: Agreement) -> bool:
		return agreement.kind != kind or agreement.from != from or agreement.to != to \
				or (unpaid_only and agreement.paid)
	))


## Takes a turn off every agreement and truce, and drops those that have run out.
func count_down() -> void:
	for pair: Vector2i in _truces.keys():
		_truces[pair] -= 1
		if _truces[pair] <= 0:
			_truces.erase(pair)
	for agreement: Agreement in _agreements:
		agreement.turns_left -= 1
	_agreements.assign(_agreements.filter(
		func(agreement: Agreement) -> bool: return agreement.turns_left > 0
	))


## Whether `owner` lets `visitor` into their territory.
func has_open_borders(owner: int, visitor: int) -> bool:
	return _agreements.any(func(agreement: Agreement) -> bool:
		return agreement.kind == Agreement.OPEN_BORDERS and agreement.from == owner \
				and agreement.to == visitor
	)


## Splits players into groups linked by wars, directly or through others. A
## player at peace is alone in a group. Groups and members keep the given order.
func groups(player_ids: Array[int]) -> Array[Array]:
	var result: Array[Array] = []
	var placed: Dictionary[int, bool] = {}
	for first: int in player_ids:
		if placed.has(first):
			continue
		var linked: Dictionary[int, bool] = {first: true}
		var frontier: Array[int] = [first]
		while not frontier.is_empty():
			var player: int = frontier.pop_back()
			for other: int in player_ids:
				if not linked.has(other) and at_war(player, other):
					linked[other] = true
					frontier.append(other)
		var group: Array[int] = []
		for player: int in player_ids:
			if linked.has(player):
				group.append(player)
				placed[player] = true
		result.append(group)
	return result


## What one player may know: whom they have met and what stands between them, and
## the wars among the players they know.
func known_to(player_id: int, known: Dictionary[int, PlayerState]) -> Diplomacy:
	var result: Diplomacy = Diplomacy.new()
	for pair: Vector2i in _met:
		if (pair.x == player_id or pair.y == player_id) and known.has(pair.x) and known.has(pair.y):
			result._met[pair] = true
	for pair: Vector2i in _wars:
		if known.has(pair.x) and known.has(pair.y):
			result._wars[pair] = true
			if _scores.has(pair) and (pair.x == player_id or pair.y == player_id):
				result._scores[pair] = _scores[pair]
			if pair.x == player_id or pair.y == player_id:
				if _war_turns.has(pair):
					result._war_turns[pair] = _war_turns[pair]
				if _maxed.has(pair):
					result._maxed[pair] = _maxed[pair]
	for pair: Vector2i in _truces:
		if (pair.x == player_id or pair.y == player_id) and known.has(pair.x) and known.has(pair.y):
			result._truces[pair] = _truces[pair]
	for made: Vector2i in _offered_on:
		if made.x == player_id and known.has(made.y):
			result._offered_on[made] = _offered_on[made]
	for pair: Vector2i in _offers:
		if pair.x == player_id or pair.y == player_id:
			result._offers[pair] = _offers[pair]
	result._agreements.assign(_agreements.filter(
		func(agreement: Agreement) -> bool: return agreement.from == player_id or agreement.to == player_id
	))
	return result


## Adds this to data, as plain data.
func write_data(data: Dictionary) -> void:
	data["met"] = _pairs_data(_met)
	data["wars"] = _pairs_data(_wars)
	var scored: Array[Vector2i] = _scores.keys()
	scored.sort()
	data["war_scores"] = scored.map(func(pair: Vector2i) -> Array[int]:
		return [pair.x, pair.y, _scores[pair].x, _scores[pair].y]
	)
	var pairs: Array[Vector2i] = _offers.keys()
	pairs.sort()
	data["offers"] = pairs.map(func(pair: Vector2i) -> Dictionary: return _offers[pair].to_dict())
	data["agreements"] = _agreements.map(
		func(agreement: Agreement) -> Dictionary: return agreement.to_dict()
	)
	data["next_offer"] = _next_offer
	var fought: Array[Vector2i] = _war_turns.keys()
	fought.sort()
	data["war_turns"] = fought.map(
		func(pair: Vector2i) -> Array[int]: return [pair.x, pair.y, _war_turns[pair]]
	)
	var over: Array[Vector2i] = _maxed.keys()
	over.sort()
	data["war_maxed"] = over.map(
		func(pair: Vector2i) -> Array[int]: return [pair.x, pair.y, _maxed[pair]]
	)
	var made: Array[Vector2i] = _offered_on.keys()
	made.sort()
	data["offered_on"] = made.map(
		func(by: Vector2i) -> Array[int]: return [by.x, by.y, _offered_on[by]]
	)
	var truced: Array[Vector2i] = _truces.keys()
	truced.sort()
	data["truces"] = truced.map(
		func(pair: Vector2i) -> Array[int]: return [pair.x, pair.y, _truces[pair]]
	)


## The decoded diplomacy, or null if the input is malformed or names unknown players.
static func from_data(data: Dictionary, players: Dictionary[int, PlayerState]) -> Diplomacy:
	var met: Variant = _read_pairs(data.get("met"), players)
	var wars: Variant = _read_pairs(data.get("wars"), players)
	var offers: Variant = PlainData.read_array(data, "offers")
	var held: Variant = PlainData.read_array(data, "agreements")
	var next_offer: Variant = PlainData.read_int(data, "next_offer")
	# Older saves have none.
	var truces: Variant = _read_truces(data.get("truces", []), players)
	var scores: Variant = _read_scores(data.get("war_scores", []), players)
	var offered: Variant = _read_offered(data.get("offered_on", []), players)
	var fought: Variant = _read_truces(data.get("war_turns", []), players)
	var maxed: Variant = _read_truces(data.get("war_maxed", []), players)
	if maxed == null or fought == null or offered == null or scores == null or truces == null or met == null or wars == null or offers == null or held == null or next_offer == null:
		return null
	var result: Diplomacy = Diplomacy.new()
	var met_pairs: Array = met
	for pair: Vector2i in met_pairs:
		result.meet(pair.x, pair.y)
	var war_pairs: Array = wars
	for pair: Vector2i in war_pairs:
		result.declare_war(pair.x, pair.y)
	var offer_inputs: Array = offers
	for offer_input: Variant in offer_inputs:
		var offer: Deal = Deal.from_dict(offer_input)
		if offer == null or not _between_two(offer.from, offer.to, players):
			return null
		result._offers[_pair(offer.from, offer.to)] = offer
	var agreement_inputs: Array = held
	for agreement_input: Variant in agreement_inputs:
		var agreement: Agreement = Agreement.from_dict(agreement_input)
		if agreement == null or not _between_two(agreement.from, agreement.to, players):
			return null
		result._agreements.append(agreement)
	result._next_offer = next_offer
	result._truces = truces
	result._scores = scores
	result._offered_on = offered
	result._war_turns = fought
	result._maxed = maxed
	return result


## Turns by (maker, other), from a list of [maker, other, turn], or null.
static func _read_offered(input: Variant, players: Dictionary[int, PlayerState]) -> Variant:
	if typeof(input) != TYPE_ARRAY:
		return null
	var result: Dictionary[Vector2i, int] = {}
	var entries: Array = input
	for entry_input: Variant in entries:
		if typeof(entry_input) != TYPE_ARRAY or (entry_input as Array).size() != 3:
			return null
		var values: Array = (entry_input as Array).map(PlainData.to_int_or_null)
		if values.has(null) or not _between_two(values[0], values[1], players):
			return null
		result[Vector2i(values[0], values[1])] = values[2]
	return result


## War scores by pair, from a list of [player, player, score, score], or null.
static func _read_scores(input: Variant, players: Dictionary[int, PlayerState]) -> Variant:
	if typeof(input) != TYPE_ARRAY:
		return null
	var result: Dictionary[Vector2i, Vector2i] = {}
	var entries: Array = input
	for entry_input: Variant in entries:
		if typeof(entry_input) != TYPE_ARRAY or (entry_input as Array).size() != 4:
			return null
		var values: Array = (entry_input as Array).map(PlainData.to_int_or_null)
		if values.has(null) or not _between_two(values[0], values[1], players):
			return null
		result[_pair(values[0], values[1])] = Vector2i(values[2], values[3])
	return result


static func _between_two(a: int, b: int, players: Dictionary[int, PlayerState]) -> bool:
	return a != b and players.has(a) and players.has(b)


static func _pairs_data(set_of_pairs: Dictionary[Vector2i, bool]) -> Array[Array]:
	var pairs: Array[Vector2i] = set_of_pairs.keys()
	pairs.sort()
	var result: Array[Array] = []
	for pair: Vector2i in pairs:
		result.append([pair.x, pair.y])
	return result


## A list of pairs of two different players, or null.
static func _read_pairs(input: Variant, players: Dictionary[int, PlayerState]) -> Variant:
	if typeof(input) != TYPE_ARRAY:
		return null
	var result: Array = []
	var pairs: Array = input
	for pair_input: Variant in pairs:
		var pair: Variant = PlainData.read_hex({"pair": pair_input}, "pair")
		if pair == null:
			return null
		var ids: Vector2i = pair
		if ids.x == ids.y or not players.has(ids.x) or not players.has(ids.y):
			return null
		result.append(ids)
	return result


## Turns by pair, from a list of [player, player, turns], or null. For truces and
## wars.
static func _read_truces(input: Variant, players: Dictionary[int, PlayerState]) -> Variant:
	if typeof(input) != TYPE_ARRAY:
		return null
	var result: Dictionary[Vector2i, int] = {}
	var entries: Array = input
	for entry_input: Variant in entries:
		if typeof(entry_input) != TYPE_ARRAY or (entry_input as Array).size() != 3:
			return null
		var entry: Array = entry_input
		var a: Variant = PlainData.to_int_or_null(entry[0])
		var b: Variant = PlainData.to_int_or_null(entry[1])
		var turns: Variant = PlainData.to_int_or_null(entry[2])
		if a == null or b == null or turns == null or not _between_two(a, b, players):
			return null
		result[_pair(a, b)] = turns
	return result


static func _pair(a: int, b: int) -> Vector2i:
	return Vector2i(mini(a, b), maxi(a, b))
