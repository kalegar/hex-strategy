class_name OfferDealCommand
extends Command
## Puts an offer to another player, in place of any standing between the two, so
## that answering with changes is the same as making an offer.

var target_id: int
var gives: Array[DealItem] = []
var asks: Array[DealItem] = []


static func create(
	player: int, target: int, given: Array[DealItem], asked: Array[DealItem]
) -> OfferDealCommand:
	var command: OfferDealCommand = OfferDealCommand.new()
	command.player_id = player
	command.target_id = target
	command.gives = given
	command.asks = asked
	return command


func type_name() -> String:
	return "offer_deal"


func validate(state: GameState, rules: Ruleset) -> String:
	if not state.players.has(target_id) or state.players[target_id].eliminated:
		return "No such player"
	if target_id == player_id or not state.diplomacy.has_met(player_id, target_id):
		return "You have not met that player"
	if gives.is_empty() and asks.is_empty():
		return "The deal is empty"
	for side: Array[DealItem] in [gives, asks]:
		var keys: Dictionary[String, bool] = {}
		for item: DealItem in side:
			if keys.has(item.key()):
				return "Something is in the deal twice"
			keys[item.key()] = true
	var ungivable: String = DealItem.problem_with_side(state, rules, player_id, target_id, gives)
	if not ungivable.is_empty():
		return ungivable
	for item: DealItem in asks:
		if item is CityItem and not _knows_city(state, (item as CityItem).city_id):
			return "No such city"
		var error: String = item.public_problem(state, rules, target_id, player_id)
		if not error.is_empty():
			return error
	var peace_given: bool = gives.any(func(item: DealItem) -> bool: return item.is_mutual())
	var peace_asked: bool = asks.any(func(item: DealItem) -> bool: return item.is_mutual())
	if peace_given != peace_asked:
		return "Both sides must agree to peace"
	if state.diplomacy.at_war(player_id, target_id) and not peace_given:
		return "At war, a deal must include a peace treaty"
	return ""


func apply(state: GameState, _rules: Ruleset) -> Array[GameEvent]:
	var deal: Deal = Deal.new(player_id, target_id)
	deal.gives = gives
	deal.asks = asks
	for item: DealItem in gives:
		item.describe_from(state)
	for item: DealItem in asks:
		item.describe_from(state)
	state.diplomacy.set_offer(deal)
	state.diplomacy.note_offer(player_id, target_id, state.turn)
	return GameEvent.for_each(
		[player_id, target_id], "deal_offered", {"player_id": player_id, "target_id": target_id}
	)


## Whether the player has seen the city, or is in a position to.
func _knows_city(state: GameState, city_id: int) -> bool:
	var city: City = state.get_entity(city_id) as City
	if city == null:
		return false
	var memory: PlayerMemory = state.memory.get(player_id, PlayerMemory.new())
	return memory.cities.has(city_id) \
			or state.explored.get(player_id, {}).has(city.position)


func write_data(data: Dictionary) -> void:
	data["target_id"] = target_id
	data["gives"] = DealItem.list_to_data(gives)
	data["asks"] = DealItem.list_to_data(asks)


func read_data(data: Dictionary) -> bool:
	var target: Variant = PlainData.read_int(data, "target_id")
	var given: Variant = DealItem.list_from_data(data.get("gives"))
	var asked: Variant = DealItem.list_from_data(data.get("asks"))
	if target == null or given == null or asked == null:
		return false
	target_id = target
	gives = given
	asks = asked
	return true
