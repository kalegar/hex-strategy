extends GutTest
## "What would make this deal work?": an AI changes a draft into terms it would
## take (#146).

const MAIN_SCENE: PackedScene = preload("res://src/ui/main.tscn")
const SETTINGS_PATH: String = "user://test_ai_suggestion.cfg"
const ASK: String = "What would make this deal work?"

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _session: LocalSession


func before_each() -> void:
	_rules = TestRules.load()
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G G G G G G G G G G G G G")
	_state = GameState.new(7)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_state.add_player("Human")
	_state.add_player("Computer").ai = true
	_state.diplomacy.meet(1, 2)
	_state.players[1].gold = 1000
	_state.players[2].gold = 100
	_city(1, 20, 4)
	_city(2, 3, 4)
	for i: int in 2:
		_unit(2, "warrior", 2, 3 + i)
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)
	_session = LocalSession.new(_simulation, GameTypes.entities())


func after_all() -> void:
	DirAccess.remove_absolute(SETTINGS_PATH)


func test_it_names_a_price_for_what_is_asked() -> void:
	_connect(2, "wine")
	var deal: Deal = _suggest([], [LuxuryItem.new("wine")])
	assert_eq(_terms(deal.gives), ["gold 60"])
	assert_eq(_terms(deal.asks), ["luxury:wine"])
	_assert_it_is_taken(deal)


func test_what_is_already_offered_is_raised_not_repeated() -> void:
	_connect(2, "wine")
	var deal: Deal = _suggest([GoldItem.new(10)], [LuxuryItem.new("wine")])
	assert_eq(_terms(deal.gives), ["gold 60"])


func test_what_gold_in_hand_cannot_cover_is_paid_each_turn() -> void:
	_connect(2, "wine")
	_state.players[1].gold = 20
	var deal: Deal = _suggest([], [LuxuryItem.new("wine")])
	# The other 40 or more comes as 3 a turn, over the 15 turns the AI counts, and
	# no more is taken now than the rest of the 60.
	assert_eq(_terms(deal.gives), ["gold 15", "gold_per_turn 3"])
	_assert_it_is_taken(deal)


func test_a_draft_it_would_take_is_left_as_it_is() -> void:
	var deal: Deal = _suggest([GoldItem.new(30)], [GoldItem.new(20)])
	assert_eq(_terms(deal.gives), ["gold 30"])
	assert_eq(_terms(deal.asks), ["gold 20"])


func test_requests_are_dropped_only_when_nothing_else_works() -> void:
	_connect(2, "wine")
	_state.players[1].gold = 0
	# More than the player could ever pay: 160, against 10 a turn for 15 turns.
	var deal: Deal = _suggest([], [GoldItem.new(100), LuxuryItem.new("wine")])
	assert_eq(_terms(deal.asks), ["luxury:wine"], "the dearest goes first")
	_assert_it_is_taken(deal)


## At war, a luxury would be counted for less than this gold.
func test_dearest_is_judged_by_what_it_costs_at_peace() -> void:
	_connect(2, "wine")
	_state.players[1].gold = 0
	var deal: Deal = _suggest([], [GoldItem.new(30), LuxuryItem.new("wine")])
	assert_eq(_terms(deal.asks), ["gold 30"])


func test_what_the_player_cannot_deliver_is_left_out() -> void:
	_connect(2, "wine")
	var deal: Deal = _suggest([LuxuryItem.new("silk")], [LuxuryItem.new("wine")])
	assert_eq(_terms(deal.gives), ["gold 60"])


func test_it_says_when_nothing_would_do() -> void:
	var city: City = _city(2, 8, 4)
	city.capital_of = 0
	assert_null(_suggest([], [CityItem.new(city.id)]))


func test_at_war_the_terms_hold_a_peace_treaty() -> void:
	_state.diplomacy.declare_war(1, 2)
	var deal: Deal = _suggest([], [])
	assert_not_null(deal)
	assert_has(_terms(deal.gives), "peace")
	assert_has(_terms(deal.asks), "peace")
	_assert_it_is_taken(deal)


func test_the_offer_it_made_first_is_put_back() -> void:
	_connect(2, "wine")
	var original: Deal = Deal.new(2, 1)
	original.gives.assign([LuxuryItem.new("wine")])
	original.asks.assign([GoldPerTurnItem.new(4)])
	var deal: Deal = _suggest([GoldItem.new(1)], [LuxuryItem.new("wine")], original)
	assert_eq(_terms(deal.gives), ["gold_per_turn 4"])
	assert_eq(_terms(deal.asks), ["luxury:wine"])


func test_an_offer_it_can_no_longer_honour_is_not_put_back() -> void:
	_connect(2, "wine")
	var original: Deal = Deal.new(2, 1)
	original.gives.assign([GoldItem.new(500)])
	original.asks.assign([GoldPerTurnItem.new(4)])
	var deal: Deal = _suggest([], [LuxuryItem.new("wine")], original)
	assert_eq(_terms(deal.gives), ["gold 60"])


func test_asking_changes_nothing() -> void:
	_connect(2, "wine")
	# What the players have seen is brought up to date first, so as not to count.
	Visibility.reveal(_state, _rules, 1)
	Visibility.reveal(_state, _rules, 2)
	var before: Dictionary = _state.to_dict()
	_suggest([], [LuxuryItem.new("wine")])
	assert_eq(_state.to_dict(), before)


func test_only_an_ai_can_be_asked() -> void:
	_state.players[2].ai = false
	assert_null(_suggest([GoldItem.new(5)], []))


func test_the_button_is_only_for_dealing_with_an_ai() -> void:
	var main: Node = _open_game([] as Array[int])
	assert_null(_button(main.get_node("Hud/Trade"), ASK))


func test_accepting_the_terms_carries_out_the_deal() -> void:
	var main: Node = _open_game([2] as Array[int])
	var trade: TradeScreen = main.get_node("Hud/Trade")
	_button(trade.side(false), "Open borders").pressed.emit()
	_button(trade, ASK).pressed.emit()
	assert_eq(_terms(trade.draft_of(true)), ["gold 10"])
	assert_not_null(_label(trade, "would accept"))

	_button(trade, "Accept").pressed.emit()
	var state: GameState = main.get("_session").get("_simulation").state
	assert_eq(state.players[1].gold, 30)
	assert_true(state.diplomacy.has_open_borders(2, 1))


func test_refusing_the_terms_brings_back_the_players_own() -> void:
	var main: Node = _open_game([2] as Array[int])
	var trade: TradeScreen = main.get_node("Hud/Trade")
	_button(trade.side(false), "Open borders").pressed.emit()
	_button(trade, ASK).pressed.emit()
	_button(trade, "Reject").pressed.emit()
	assert_eq(_terms(trade.draft_of(true)), [])
	assert_eq(_terms(trade.draft_of(false)), ["open_borders"])
	assert_null(_label(trade, "would accept"))
	assert_not_null(_button(trade, "Offer"))


func test_the_screen_says_when_nothing_would_do() -> void:
	var main: Node = _open_game([2] as Array[int])
	var state: GameState = main.get("_session").get("_simulation").state
	var city: City = CityRules.found(state, main.get("_rules"), 2, Vector2i(6, 6))
	CityRules.found(state, main.get("_rules"), 2, Vector2i(2, 4)).capital_of = 2
	city.capital_of = 0
	var seen: Dictionary[Vector2i, bool] = {city.position: true}
	state.memory_of(1).record(state, seen)
	state.explored.get_or_add(1, {}).merge(seen)
	main.call("_refresh")
	var trade: TradeScreen = main.get_node("Hud/Trade")
	_button(trade.side(false), "City").pressed.emit()
	_button(trade, ASK).pressed.emit()
	assert_not_null(_label(trade, "No terms would satisfy Computer"))
	assert_eq(trade.draft_of(false).size(), 1, "the draft is kept")


func test_after_a_refused_counter_the_first_offer_comes_back() -> void:
	var main: Node = _open_game([2] as Array[int])
	var state: GameState = main.get("_session").get("_simulation").state
	var offer: Deal = Deal.new(2, 1)
	offer.gives.assign([GoldItem.new(5)])
	offer.asks.assign([GoldItem.new(6)])
	state.diplomacy.set_offer(offer)
	main.call("_refresh")
	var trade: TradeScreen = main.get_node("Hud/Trade")
	(trade.side(false).find_children("*", "SpinBox", true, false)[0] as SpinBox).value = 9
	_button(trade, "Send counter-offer").pressed.emit()
	assert_not_null(_label(trade, "turned down your offer"))

	_button(trade, ASK).pressed.emit()
	assert_eq(_terms(trade.draft_of(false)), ["gold 5"])
	assert_eq(_terms(trade.draft_of(true)), ["gold 6"])


func _suggest(gives: Array, asks: Array, original: Deal = null) -> Deal:
	Visibility.reveal(_state, _rules, 1)
	Visibility.reveal(_state, _rules, 2)
	var mine: Array[DealItem] = []
	mine.assign(gives)
	var theirs: Array[DealItem] = []
	theirs.assign(asks)
	return _session.suggest_deal(1, 2, mine, theirs, original)


## The AI takes these terms when they are offered to it.
func _assert_it_is_taken(deal: Deal) -> void:
	var told: Array[String] = []
	_session.events_received.connect(func(_id: int, events: Array[GameEvent]) -> void:
		for event: GameEvent in events:
			told.append(event.type))
	_session.submit(OfferDealCommand.create(1, 2, deal.gives, deal.asks))
	assert_has(told, "deal_accepted")


func _terms(items: Array[DealItem]) -> Array:
	var result: Array = items.map(func(item: DealItem) -> String:
		if item is GoldItem or item is GoldPerTurnItem:
			return "%s %d" % [item.type_name(), item.get("amount")]
		return item.key())
	result.sort()
	return result


## A game on the screen, met and at peace, with the deal screen open.
func _open_game(ai_seats: Array[int]) -> Node:
	DirAccess.remove_absolute(SETTINGS_PATH)
	var main: Node = MAIN_SCENE.instantiate()
	main.set("settings_path", SETTINGS_PATH)
	main.set("data_dir", TestRules.DIR)
	main.set("mods_dir", "")
	add_child_autofree(main)
	main.start_game(["Ada", "Computer"] as Array[String], ai_seats)
	main.get_node("Hud/Handover").dismiss()
	var state: GameState = main.get("_session").get("_simulation").state
	state.diplomacy.meet(1, 2)
	state.players[2].personality = ""
	state.players[1].gold = 40
	state.players[2].gold = 20
	main.call("_refresh")
	main.call("_open_trade", 2)
	return main


func _button(under: Node, text: String) -> Button:
	for button: Button in under.find_children("*", "Button", true, false):
		if not button.is_queued_for_deletion() and button.visible and button.text.begins_with(text):
			return button
	return null


func _label(under: Node, text: String) -> Label:
	for label: Label in under.find_children("*", "Label", true, false):
		if not label.is_queued_for_deletion() and label.visible and label.text.contains(text):
			return label
	return null


func _city(owner: int, column: int, row: int) -> City:
	var city: City = CityRules.found(_state, _rules, owner, _at(column, row))
	city.buildings.append("market")
	city.queue.append("warrior")
	return city


## Connects one of a luxury next to the player's first city.
func _connect(player: int, id: String) -> void:
	var city: City = _state.cities().filter(func(c: City) -> bool: return c.owner_id == player)[0]
	var tile: Tile = _state.map.get_tile(_state.map.neighbors(city.position)[0])
	tile.resource_id = id
	tile.improvement_id = _rules.terrain.resources[id].improvement


func _unit(owner: int, type_id: String, column: int, row: int) -> void:
	_state.add_entity(Unit.create(_rules.units[type_id], owner, _at(column, row)))


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
