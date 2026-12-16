class_name Diplomacy
extends RefCounted
## Which players are at war. Everyone else is at peace.

## Each war as (lower player ID, higher player ID).
var _wars: Dictionary[Vector2i, bool] = {}


func at_war(a: int, b: int) -> bool:
	return _wars.has(_pair(a, b))


func declare_war(a: int, b: int) -> void:
	assert(a != b, "A player cannot fight themselves")
	_wars[_pair(a, b)] = true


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


func to_data() -> Array[Array]:
	var pairs: Array[Vector2i] = _wars.keys()
	pairs.sort()
	var result: Array[Array] = []
	for pair: Vector2i in pairs:
		result.append([pair.x, pair.y])
	return result


## The decoded wars, or null if the input is malformed or names unknown players.
static func from_data(input: Variant, players: Dictionary[int, PlayerState]) -> Diplomacy:
	if typeof(input) != TYPE_ARRAY:
		return null
	var result: Diplomacy = Diplomacy.new()
	var pairs: Array = input
	for pair_input: Variant in pairs:
		var pair: Variant = PlainData.read_hex({"pair": pair_input}, "pair")
		if pair == null:
			return null
		var ids: Vector2i = pair
		if ids.x == ids.y or not players.has(ids.x) or not players.has(ids.y):
			return null
		result.declare_war(ids.x, ids.y)
	return result


static func _pair(a: int, b: int) -> Vector2i:
	return Vector2i(mini(a, b), maxi(a, b))
