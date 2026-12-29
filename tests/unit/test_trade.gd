extends GutTest
## Trade deals and the agreements they make (issue #75).

const MAIN_SCENE: PackedScene = preload("res://src/ui/main.tscn")
const SETTINGS_PATH: String = "user://test_trade.cfg"
const DIR: String = "user://test_trade_saves"

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int
var _c: int


func before_each() -> void:
	_rules = TestRules.load()
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G G G G G G G G G G G G G")
	_state = GameState.new(1)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_a = _state.add_player("Ada").id
	_b = _state.add_player("Bo").id
	_c = _state.add_player("Cy").id
	_add("warrior", _a, _at(1, 8))
	_add("warrior", _b, _at(12, 8))
	_add("warrior", _c, _at(22, 8))
	_state.diplomacy.meet(_a, _b)
	_state.diplomacy.meet(_a, _c)
	_state.players[_a].gold = 100
	_state.players[_b].gold = 50
	_simulation = null


func after_all() -> void:
	DirAccess.remove_absolute(SETTINGS_PATH)
	DirAccess.remove_absolute(SaveGame.path_for(DIR, "one"))


func test_a_deal_does_nothing_until_the_other_side_accepts() -> void:
	_start()
	assert_eq(_offer(_a, _b, [GoldItem.new(30)], [GoldItem.new(5)]), "")
	assert_true(_state.diplomacy.has_offered(_a, _b))
	assert_eq([_state.players[_a].gold, _state.players[_b].gold], [100, 50])

	assert_eq(_answer(_b, _a, true), "")

	assert_eq([_state.players[_a].gold, _state.players[_b].gold], [75, 75])
	assert_null(_state.diplomacy.offer_between(_a, _b))


func test_an_offer_can_be_rejected_or_withdrawn() -> void:
	_start()
	_offer(_a, _b, [GoldItem.new(30)])
	assert_eq(_answer(_b, _a, false), "")
	assert_null(_state.diplomacy.offer_between(_a, _b))
	_offer(_a, _b, [GoldItem.new(30)])
	assert_eq(_answer(_a, _b, true), "You cannot accept your own offer")
	assert_eq(_answer(_a, _b, false), "")
	assert_null(_state.diplomacy.offer_between(_a, _b))
	assert_eq(_state.players[_a].gold, 100)


func test_a_counter_offer_replaces_the_one_standing() -> void:
	_start()
	_offer(_a, _b, [GoldItem.new(30)])
	var first: int = _state.diplomacy.offer_between(_a, _b).id

	assert_eq(_offer(_b, _a, [GoldItem.new(1)], [GoldItem.new(60)]), "")

	assert_false(_state.diplomacy.has_offered(_a, _b))
	assert_true(_state.diplomacy.has_offered(_b, _a))
	assert_eq(
		_simulation.submit(AnswerDealCommand.create(_a, _b, first, true)).error,
		"That offer is no longer there"
	)


func test_what_a_side_cannot_give_is_rejected() -> void:
	var capital: City = _city(_a, _at(3, 2))
	var theirs: City = _city(_b, _at(10, 2))
	_start()
	assert_eq(_offer(_a, _b, []), "The deal is empty")
	assert_eq(_offer(_a, _b, [GoldItem.new(101)]), "Not enough gold")
	assert_eq(_offer(_a, _b, [GoldItem.new(0)]), "The amount must be more than 0")
	assert_eq(_offer(_a, _b, [GoldItem.new(1), GoldItem.new(2)]), "Something is in the deal twice")
	assert_eq(_offer(_a, _b, [CityItem.new(capital.id)]), "An original capital cannot be traded")
	assert_eq(_offer(_a, _b, [CityItem.new(theirs.id)]), "No such city")
	assert_eq(_offer(_a, _b, [PeaceItem.new()], [PeaceItem.new()]), "You are not at war")
	assert_null(_state.diplomacy.offer_between(_a, _b))


func test_a_peace_treaty_is_on_both_sides() -> void:
	_state.diplomacy.declare_war(_a, _b)
	_start()
	assert_eq(_offer(_a, _b, [PeaceItem.new()]), "Both sides must agree to peace")
	assert_eq(
		_offer(_a, _b, [GoldItem.new(10)]), "At war, a deal must include a peace treaty"
	)
	assert_eq(_offer(_a, _b, [PeaceItem.new(), GoldItem.new(10)], [PeaceItem.new()]), "")
	assert_true(_state.diplomacy.at_war(_a, _b), "an offer alone changes nothing")
	_end(_a)

	assert_eq(_answer(_b, _a, true), "")

	assert_false(_state.diplomacy.at_war(_a, _b))
	assert_eq([_state.players[_a].gold, _state.players[_b].gold], [90, 60])


func test_an_offer_that_can_no_longer_be_honoured_lapses() -> void:
	_start()
	_offer(_a, _b, [GoldItem.new(80)], [GoldItem.new(5)])
	_state.players[_a].gold = 10

	assert_eq(_answer(_b, _a, true), "")

	assert_null(_state.diplomacy.offer_between(_a, _b))
	assert_eq([_state.players[_a].gold, _state.players[_b].gold], [10, 50], "nothing changed hands")


func test_asking_for_more_than_they_have_does_not_reveal_their_treasury() -> void:
	_start()
	assert_eq(_offer(_a, _b, [], [GoldItem.new(500)]), "")
	assert_eq(_answer(_b, _a, true), "")
	assert_eq(_state.players[_b].gold, 50)
	assert_null(_state.diplomacy.offer_between(_a, _b))


func test_declaring_war_or_attacking_drops_offers_and_agreements() -> void:
	_earn(_b, 2)
	_start()
	_agree(_a, _b, [OpenBordersItem.new()], [GoldPerTurnItem.new(2)])
	_offer(_a, _b, [GoldItem.new(1)])

	assert_eq(_simulation.submit(DeclareWarCommand.create(_a, _b)).error, "")

	assert_null(_state.diplomacy.offer_between(_a, _b))
	assert_eq(_state.diplomacy.agreements_between(_a, _b).size(), 0)


func test_gold_per_turn_lasts_as_long_as_the_data_says() -> void:
	_rules.trade.duration = 3
	_earn(_a, 10)
	_start()
	_agree(_a, _b, [GoldPerTurnItem.new(10)], [])
	for turn: int in 5:
		_next_turn()
	assert_eq([_state.players[_a].gold, _state.players[_b].gold], [120, 80])
	assert_eq(_state.diplomacy.agreements_between(_a, _b).size(), 0)


func test_a_payer_short_of_gold_pays_what_they_have_before_upkeep() -> void:
	_rules.economy.free_military_units = 0
	_rules.economy.military_upkeep = 1
	_state.players[_a].gold = 4
	_earn(_a, 11)
	_start()
	_agree(_a, _b, [GoldPerTurnItem.new(10)], [])
	# The income is lost once the promise is made.
	_state.cities()[0].buildings.clear()
	_rules.city = _rules.city.duplicate()
	_rules.city.center_gold = 0
	_next_turn()
	assert_eq(_state.players[_a].gold, 0)
	assert_eq(_state.players[_a].unpaid_turns, 1)
	# Bo had 50, got 4 and paid for one warrior.
	assert_eq(_state.players[_b].gold, 53)


func test_either_side_can_end_an_agreement_early() -> void:
	_earn(_a, 2)
	_start()
	_agree(_a, _b, [OpenBordersItem.new(), GoldPerTurnItem.new(2)], [])
	assert_eq(_simulation.submit(
		CancelAgreementCommand.create(_b, _a, Agreement.OPEN_BORDERS, _a)
	).error, "")
	assert_false(_state.diplomacy.has_open_borders(_a, _b))
	assert_eq(_simulation.submit(
		CancelAgreementCommand.create(_a, _b, Agreement.GOLD_PER_TURN, _a)
	).error, "")
	assert_eq(_state.diplomacy.agreements_between(_a, _b).size(), 0)
	assert_eq(_simulation.submit(
		CancelAgreementCommand.create(_a, _b, Agreement.GOLD_PER_TURN, _a)
	).error, "There is no such agreement")


func test_a_traded_city_keeps_what_it_has_but_loses_its_queue() -> void:
	_city(_a, _at(3, 2))
	_city(_b, _at(19, 2))
	var town: City = _city(_a, _at(10, 2))
	town.population = 3
	town.buildings.append("granary")
	town.queue.append("warrior")
	town.production_stored = 7
	var guard: Unit = _add("warrior", _a, town.position)
	_start()

	_agree(_a, _b, [CityItem.new(town.id)], [])

	assert_true(town.has_fired, "not on the turn it changes hands")
	assert_eq(town.owner_id, _b)
	assert_eq(_state.owner_of(town.position), _b)
	assert_eq(town.population, 3)
	assert_eq(town.buildings, ["granary"] as Array[String])
	assert_eq(town.saved_production.get("warrior"), 7, "kept, for when it is queued again")
	assert_eq(town.queue, [] as Array[String])
	assert_ne(guard.position, town.position)
	assert_ne(_state.owner_of(guard.position), _b)


func test_a_last_city_cannot_be_given_away() -> void:
	var only: City = _city(_a, _at(10, 2))
	only.capital_of = 0
	_start()
	assert_eq(_offer(_a, _b, [CityItem.new(only.id)]), "A last city cannot be traded")


func test_a_deal_cannot_give_away_every_city() -> void:
	var first: City = _town(_b, _at(10, 4))
	var second: City = _town(_b, _at(15, 4))
	_start()
	var both: Array = [CityItem.new(first.id), CityItem.new(second.id)]
	assert_eq(_offer(_b, _a, both), "A last city cannot be traded")
	assert_null(_state.diplomacy.offer_between(_a, _b))


func test_asking_for_every_city_tells_nothing_and_then_lapses() -> void:
	var first: City = _town(_b, _at(10, 4))
	var second: City = _town(_b, _at(15, 4))
	_reveal_to(_a)
	_start()
	assert_eq(_offer(_a, _b, [], [CityItem.new(first.id), CityItem.new(second.id)]), "")
	assert_eq(_answer(_b, _a, true), "")
	assert_eq([first.owner_id, second.owner_id], [_b, _b])
	assert_null(_state.diplomacy.offer_between(_a, _b))


func test_several_cities_can_go_while_one_is_kept() -> void:
	var first: City = _town(_b, _at(5, 4))
	var second: City = _town(_b, _at(10, 4))
	var third: City = _town(_b, _at(15, 4))
	_start()
	_agree(_b, _a, [CityItem.new(first.id), CityItem.new(second.id)], [])
	assert_eq([first.owner_id, second.owner_id, third.owner_id], [_a, _a, _b])


func test_a_city_received_in_the_same_deal_does_not_count_as_kept() -> void:
	var theirs: City = _town(_b, _at(10, 4))
	var mine: City = _town(_a, _at(3, 4))
	_town(_a, _at(18, 4))
	_reveal_to(_a)
	_start()
	# The only city B has, for one of A's.
	assert_eq(_offer(_b, _a, [CityItem.new(theirs.id)], [CityItem.new(mine.id)]), "A last city cannot be traded")
	assert_eq(_offer(_a, _b, [CityItem.new(mine.id)], [CityItem.new(theirs.id)]), "")
	assert_eq(_answer(_b, _a, true), "")
	assert_eq([theirs.owner_id, mine.owner_id], [_b, _a], "lapsed")


func test_an_ai_does_not_take_a_peace_that_costs_every_city() -> void:
	var first: City = _town(_b, _at(10, 4))
	var second: City = _town(_b, _at(15, 4))
	_state.diplomacy.declare_war(_a, _b)
	var offer: Deal = Deal.new(_a, _b)
	offer.gives.assign([PeaceItem.new(), GoldItem.new(100000)])
	offer.asks.assign([PeaceItem.new(), CityItem.new(first.id)])
	assert_true(AiPeace.accepts(_state, _rules, _b, offer), "one for a fortune")
	offer.asks.append(CityItem.new(second.id))
	assert_false(AiPeace.accepts(_state, _rules, _b, offer))

func test_a_view_holds_no_deals_of_other_players() -> void:
	_state.diplomacy.meet(_b, _c)
	_start()
	_offer(_a, _b, [GoldItem.new(1)])
	_agree(_a, _c, [OpenBordersItem.new()], [])
	var view: GameState = _view(_b)
	assert_true(view.diplomacy.has_offered(_a, _b))
	assert_eq(view.diplomacy.agreements_between(_a, _c).size(), 0)
	var other: GameState = _view(_c)
	assert_null(other.diplomacy.offer_between(_a, _b))
	assert_eq(other.diplomacy.agreements_between(_a, _c).size(), 1)


func test_offers_and_agreements_are_saved() -> void:
	_earn(_b, 3)
	_start()
	_agree(_a, _b, [OpenBordersItem.new()], [GoldPerTurnItem.new(3)])
	_offer(_a, _b, [GoldItem.new(7)])
	var path: String = SaveGame.path_for(DIR, "one")
	assert_eq(SaveGame.write(path, _state), "")

	var loaded: SaveGame.Result = SaveGame.read(path, _rules, GameTypes.entities())

	assert_eq(loaded.error, "")
	assert_eq(loaded.state.to_dict(), _state.to_dict())
	assert_true(loaded.state.diplomacy.has_offered(_a, _b))
	assert_true(loaded.state.diplomacy.has_open_borders(_a, _b))


func test_deals_travel_as_plain_data() -> void:
	_start()
	var command: OfferDealCommand = OfferDealCommand.create(
		_a, _b, [GoldItem.new(3), OpenBordersItem.new()] as Array[DealItem], [] as Array[DealItem]
	)
	var data: Variant = JSON.parse_string(JSON.stringify(command.to_dict()))
	assert_eq(_simulation.submit_data(data).error, "")
	assert_eq(_state.diplomacy.offer_between(_a, _b).gives.size(), 2)


func test_a_deal_is_made_on_screen() -> void:
	var main: Node = MAIN_SCENE.instantiate()
	DirAccess.remove_absolute(SETTINGS_PATH)
	main.set("settings_path", SETTINGS_PATH)
	main.set("data_dir", TestRules.DIR)
	main.set("mods_dir", "")
	add_child_autofree(main)
	main.start_game()
	main.get_node("Hud/Handover").dismiss()
	var state: GameState = main.get("_session").get("_simulation").state
	state.diplomacy.declare_war(1, 2)
	state.turns.start([[1], [2]] as Array[Array])
	state.players[1].gold = 40
	main.call("_refresh")
	main.call("_open_diplomacy", 2)
	var diplomacy: DiplomacyScreen = main.get_node("Hud/Diplomacy")
	var trade: TradeScreen = main.get_node("Hud/Trade")
	assert_null(_find_button(diplomacy, "Offer peace"))

	_find_button(diplomacy, "Trade").pressed.emit()
	assert_true(trade.visible)
	_find_button(trade.side(true), "Peace Treaty").pressed.emit()
	assert_eq(trade.draft_of(false).size(), 1, "peace goes on both sides")
	_find_button(trade.side(true), "Gold").pressed.emit()
	_find_button(trade, "Offer").pressed.emit()

	assert_true(state.diplomacy.has_offered(1, 2))
	assert_eq(state.diplomacy.offer_between(1, 2).gives.size(), 2)
	assert_false(trade.visible, "a human answers later")
	assert_true(diplomacy.visible)


func test_an_ai_acceptance_shows_in_the_deal_screen() -> void:
	var main: Node = _open_ai_game()
	var trade: TradeScreen = main.get_node("Hud/Trade")
	_find_button(trade.side(true), "Gold").pressed.emit()
	_find_button(trade, "Offer").pressed.emit()

	assert_eq(_ai_state(main).players[2].gold, 1, "the gift was taken")
	assert_true(trade.visible)
	assert_not_null(_find_label(trade, "Computer accepted your offer"))
	assert_eq(trade.draft_of(true).size(), 1)
	assert_null(_find_button(trade, "Offer"))
	assert_null(_find_button(trade.side(false), "Gold"), "nothing more can be added")
	assert_true(_find_button(trade.side(true), "Gold").disabled, "nor taken out")
	var box: SpinBox = trade.side(true).find_children("*", "SpinBox", true, false)[0]
	assert_false(box.editable)
	assert_string_contains(main.get("_error").text, "accepted your offer")

	_find_button(trade, "Close").pressed.emit()
	assert_false(trade.visible)
	main.call("_open_trade", 2)
	assert_null(_find_label(trade, "accepted your offer"), "a new deal starts clean")
	assert_eq(trade.draft_of(true).size(), 0)
	assert_not_null(_find_button(trade, "Offer"))


func test_an_ai_refusal_leaves_the_terms_to_change() -> void:
	var main: Node = _open_ai_game()
	var trade: TradeScreen = main.get_node("Hud/Trade")
	_find_button(trade.side(false), "Gold").pressed.emit()
	_find_button(trade, "Offer").pressed.emit()

	assert_true(trade.visible)
	assert_not_null(_find_label(trade, "Computer turned down your offer"))
	assert_eq(trade.draft_of(false).size(), 1)
	assert_true(_find_button(trade, "Offer").disabled, "not the same deal again")
	main.call("_refresh")
	assert_eq(trade.draft_of(false).size(), 1, "a redraw keeps the terms")

	var box: SpinBox = trade.side(false).find_children("*", "SpinBox", true, false)[0]
	box.value = 2
	assert_false(_find_button(trade, "Offer").disabled)
	assert_null(_find_label(trade, "turned down your offer"))
	_find_button(trade, "Offer").pressed.emit()
	assert_not_null(_find_label(trade, "turned down your offer"))
	assert_eq(trade.draft_of(false)[0].get("amount"), 2)


func test_a_deal_an_ai_cannot_honour_leaves_the_terms_to_change() -> void:
	var main: Node = _open_ai_game()
	# The real AI never takes what it cannot honour, so this one takes anything.
	main.get("_session").ai = AcceptingAi.new()
	var trade: TradeScreen = main.get_node("Hud/Trade")
	_find_button(trade.side(true), "Gold").pressed.emit()
	(trade.side(true).find_children("*", "SpinBox", true, false)[0] as SpinBox).value = 40
	_find_button(trade.side(false), "Gold").pressed.emit()
	(trade.side(false).find_children("*", "SpinBox", true, false)[0] as SpinBox).value = 30
	_find_button(trade, "Offer").pressed.emit()

	assert_true(trade.visible)
	assert_not_null(_find_label(trade, "has lapsed"))
	assert_eq(trade.draft_of(true).size(), 1)
	assert_eq(trade.draft_of(false).size(), 1)


func test_an_offer_that_cannot_be_made_says_why_in_the_deal_screen() -> void:
	var main: Node = _open_ai_game()
	_ai_state(main).diplomacy.declare_war(1, 2)
	main.call("_refresh")
	var trade: TradeScreen = main.get_node("Hud/Trade")
	_find_button(trade.side(true), "Gold").pressed.emit()
	_find_button(trade, "Offer").pressed.emit()

	assert_true(trade.visible)
	assert_not_null(_find_label(trade, "a deal must include a peace treaty"))
	assert_eq(trade.draft_of(true).size(), 1)


class AcceptingAi:
	extends AiPlayer

	func answer(view: GameState, _rules: Ruleset, player_id: int, other_id: int) -> Command:
		var offer: Deal = view.diplomacy.offer_between(player_id, other_id)
		return AnswerDealCommand.create(player_id, other_id, offer.id, true)


## A game against the computer, met and at peace, with the deal screen open.
func _open_ai_game() -> Node:
	var main: Node = MAIN_SCENE.instantiate()
	DirAccess.remove_absolute(SETTINGS_PATH)
	main.set("settings_path", SETTINGS_PATH)
	main.set("data_dir", TestRules.DIR)
	main.set("mods_dir", "")
	add_child_autofree(main)
	main.start_game(["Ada", "Computer"] as Array[String], [2] as Array[int])
	main.get_node("Hud/Handover").dismiss()
	var state: GameState = _ai_state(main)
	state.diplomacy.meet(1, 2)
	state.players[1].gold = 40
	main.call("_refresh")
	main.call("_open_trade", 2)
	return main


func _ai_state(main: Node) -> GameState:
	return main.get("_session").get("_simulation").state


func _find_label(under: Node, text: String) -> Label:
	for label: Label in under.find_children("*", "Label", true, false):
		if not label.is_queued_for_deletion() and label.visible and label.text.contains(text):
			return label
	return null


func _find_button(under: Node, text: String) -> Button:
	for button: Button in under.find_children("*", "Button", true, false):
		if not button.is_queued_for_deletion() and button.visible and button.text.begins_with(text):
			return button
	return null


func _offer(from: int, to: int, gives: Array, asks: Array = []) -> String:
	var mine: Array[DealItem] = []
	mine.assign(gives)
	var theirs: Array[DealItem] = []
	theirs.assign(asks)
	return _simulation.submit(OfferDealCommand.create(from, to, mine, theirs)).error


func _answer(player: int, other: int, accept: bool) -> String:
	var offer: Deal = _state.diplomacy.offer_between(player, other)
	var id: int = offer.id if offer != null else 0
	return _simulation.submit(AnswerDealCommand.create(player, other, id, accept)).error


func _agree(from: int, to: int, gives: Array, asks: Array) -> void:
	assert_eq(_offer(from, to, gives, asks), "")
	assert_eq(_answer(to, from, true), "")


func _start() -> void:
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


func _end(player: int) -> void:
	assert_eq(TestTurns.end(_simulation, player).error, "")


func _next_turn() -> void:
	for player: int in [_a, _b, _c]:
		_end(player)


func _view(player: int) -> GameState:
	return LocalSession.new(_simulation, GameTypes.entities()).get_view(player)


## A city that is nobody's original capital, so that it can be traded.
func _town(owner: int, hex: Vector2i) -> City:
	var city: City = _city(owner, hex)
	city.capital_of = 0
	return city


## Lets a player know of everything, so that they can ask for a city by name.
func _reveal_to(player: int) -> void:
	var all: Dictionary[Vector2i, bool] = {}
	for hex: Vector2i in _state.map.tiles:
		all[hex] = true
	_state.explored[player] = all


func _city(owner: int, hex: Vector2i) -> City:
	return CityRules.found(_state, _rules, owner, hex)


func _add(type_id: String, owner: int, hex: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, hex)
	_state.add_entity(unit)
	return unit


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))


func test_no_more_gold_a_turn_can_be_offered_than_is_gained() -> void:
	_earn(_a, 3)
	_start()
	assert_eq(_offer(_a, _b, [GoldPerTurnItem.new(4)]), "You only gain 3 gold a turn")
	assert_eq(_offer(_a, _b, [GoldPerTurnItem.new(3)]), "")


func test_gold_a_turn_already_being_paid_cannot_be_offered_again() -> void:
	_earn(_a, 3)
	_start()
	_agree(_a, _b, [GoldPerTurnItem.new(2)], [])
	assert_eq(_offer(_a, _c, [GoldPerTurnItem.new(2)]), "You only gain 1 gold a turn")


func test_more_can_be_asked_for_than_the_other_has_and_then_it_lapses() -> void:
	_start()
	assert_eq(_offer(_a, _b, [], [GoldPerTurnItem.new(5)]), "")
	assert_eq(_answer(_b, _a, true), "")
	assert_eq(_state.diplomacy.agreements_between(_a, _b).size(), 0)


func test_the_trade_screen_stops_at_the_gold_you_gain_a_turn() -> void:
	_earn(_a, 3)
	_start()
	var screen: TradeScreen = add_child_autofree(TradeScreen.new())
	screen.open_for(_view(_a), _rules, _a, _b)
	_find_button(screen.side(true), "Gold per turn").pressed.emit()
	var box: SpinBox = screen.side(true).find_children("*", "SpinBox", true, false)[0]
	assert_eq(box.max_value, 3.0)
	screen.open_for(_view(_b), _rules, _b, _a)
	assert_null(_find_button(screen.side(true), "Gold per turn"), "Bo gains nothing")


## Gives a player a city that gains this much gold a turn.
func _earn(player: int, gold: int) -> void:
	_rules.buildings["market"] = _rules.buildings["market"].duplicate()
	# The city itself gives some.
	_rules.buildings["market"].gold = gold - _rules.city.center_gold
	_city(player, _at(1 + player * 5, 2)).buildings.append("market")
