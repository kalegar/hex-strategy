class_name AnswerDealCommand
extends Command
## Accepts or turns down the offer standing with another player. Turning down
## one's own offer withdraws it.

var target_id: int
var offer_id: int
var accept: bool


static func create(player: int, target: int, offer: int, accepted: bool) -> AnswerDealCommand:
	var command: AnswerDealCommand = AnswerDealCommand.new()
	command.player_id = player
	command.target_id = target
	command.offer_id = offer
	command.accept = accepted
	return command


func type_name() -> String:
	return "answer_deal"


## An AI answers as soon as it is asked, while the other is still in their turn.
func allowed_out_of_turn(state: GameState) -> bool:
	return state.players[player_id].ai


func validate(state: GameState, _rules: Ruleset) -> String:
	if not state.players.has(target_id) or state.players[target_id].eliminated:
		return "No such player"
	var offer: Deal = state.diplomacy.offer_between(player_id, target_id)
	if offer == null or offer.id != offer_id:
		return "That offer is no longer there"
	if accept and offer.from == player_id:
		return "You cannot accept your own offer"
	return ""


## An accepted offer happens all at once, or lapses if any of it cannot.
func apply(state: GameState, rules: Ruleset) -> Array[GameEvent]:
	var offer: Deal = state.diplomacy.offer_between(player_id, target_id)
	var data: Dictionary = {"player_id": player_id, "target_id": target_id}
	state.diplomacy.withdraw_offers(player_id, target_id)
	if not accept:
		var ending: String = "deal_withdrawn" if offer.from == player_id else "deal_rejected"
		return GameEvent.for_each([player_id, target_id], ending, data)
	for item: DealItem in offer.gives:
		if not item.problem(state, rules, offer.from, offer.to).is_empty():
			return GameEvent.for_each([player_id, target_id], "deal_lapsed", data)
	for item: DealItem in offer.asks:
		if not item.problem(state, rules, offer.to, offer.from).is_empty():
			return GameEvent.for_each([player_id, target_id], "deal_lapsed", data)
	var was_at_war: bool = state.diplomacy.at_war(player_id, target_id)
	# What one side gives is paid for if the other side gives anything.
	for item: DealItem in offer.gives:
		item.paid_for = not offer.asks.is_empty()
	for item: DealItem in offer.asks:
		item.paid_for = not offer.gives.is_empty()
	for item: DealItem in offer.gives:
		item.apply(state, rules, offer.from, offer.to)
	for item: DealItem in offer.asks:
		item.apply(state, rules, offer.to, offer.from)
	var events: Array[GameEvent] = GameEvent.for_each(
		[player_id, target_id], "deal_accepted", data
	)
	if was_at_war and not state.diplomacy.at_war(player_id, target_id):
		events.append_array(GameEvent.for_each(
			state.players_knowing([player_id, target_id]), "peace_made", data
		))
	return events


func write_data(data: Dictionary) -> void:
	data["target_id"] = target_id
	data["offer_id"] = offer_id
	data["accept"] = accept


func read_data(data: Dictionary) -> bool:
	var target: Variant = PlainData.read_int(data, "target_id")
	var offer: Variant = PlainData.read_int(data, "offer_id")
	var accepted: Variant = data.get("accept")
	if target == null or offer == null or typeof(accepted) != TYPE_BOOL:
		return false
	target_id = target
	offer_id = offer
	accept = accepted
	return true
