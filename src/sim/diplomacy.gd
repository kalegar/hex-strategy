class_name Diplomacy
extends RefCounted
## Who has met whom, who is at war, and who has offered peace. Players who are not
## at war are at peace.

## Each pair as (lower player ID, higher player ID).
var _met: Dictionary[Vector2i, bool] = {}
var _wars: Dictionary[Vector2i, bool] = {}
## Standing peace offers, each as (offering player, player offered to).
var _offers: Dictionary[Vector2i, bool] = {}


func has_met(a: int, b: int) -> bool:
	return _met.has(_pair(a, b))


## Meeting is mutual and permanent.
func meet(a: int, b: int) -> void:
	assert(a != b, "A player cannot meet themselves")
	_met[_pair(a, b)] = true


func at_war(a: int, b: int) -> bool:
	return _wars.has(_pair(a, b))


## Players at war have met. Any earlier offers between them lapse.
func declare_war(a: int, b: int) -> void:
	assert(a != b, "A player cannot fight themselves")
	meet(a, b)
	_wars[_pair(a, b)] = true
	withdraw_offers(a, b)


func make_peace(a: int, b: int) -> void:
	_wars.erase(_pair(a, b))
	withdraw_offers(a, b)


func has_offered(from: int, to: int) -> bool:
	return _offers.has(Vector2i(from, to))


func offer_peace(from: int, to: int) -> void:
	_offers[Vector2i(from, to)] = true


## Removes the offers between two players, in both directions.
func withdraw_offers(a: int, b: int) -> void:
	_offers.erase(Vector2i(a, b))
	_offers.erase(Vector2i(b, a))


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
	for offer: Vector2i in _offers:
		if offer.x == player_id or offer.y == player_id:
			result._offers[offer] = true
	return result


## Adds this to data, as plain data.
func write_data(data: Dictionary) -> void:
	data["met"] = _pairs_data(_met)
	data["wars"] = _pairs_data(_wars)
	data["offers"] = _pairs_data(_offers)


## The decoded diplomacy, or null if the input is malformed or names unknown players.
static func from_data(data: Dictionary, players: Dictionary[int, PlayerState]) -> Diplomacy:
	var met: Variant = _read_pairs(data.get("met"), players)
	var wars: Variant = _read_pairs(data.get("wars"), players)
	var offers: Variant = _read_pairs(data.get("offers"), players)
	if met == null or wars == null or offers == null:
		return null
	var result: Diplomacy = Diplomacy.new()
	var met_pairs: Array = met
	for pair: Vector2i in met_pairs:
		result.meet(pair.x, pair.y)
	var war_pairs: Array = wars
	for pair: Vector2i in war_pairs:
		result.declare_war(pair.x, pair.y)
	var offer_pairs: Array = offers
	for offer: Vector2i in offer_pairs:
		# Only a war can have an offer to end it.
		if not result.at_war(offer.x, offer.y):
			return null
		result.offer_peace(offer.x, offer.y)
	return result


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


static func _pair(a: int, b: int) -> Vector2i:
	return Vector2i(mini(a, b), maxi(a, b))
