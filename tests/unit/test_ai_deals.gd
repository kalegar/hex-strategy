extends GutTest
## Which deals an AI takes and offers at peace, and which it ends (#116).

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _session: LocalSession


func before_each() -> void:
	_rules = TestRules.load()
	# Something that uses iron, so that the AI has a use for it.
	var knight: UnitType = _rules.units["warrior"].duplicate(true)
	knight.id = "knight"
	knight.requires_resources = {"iron": 1}
	_rules.units["knight"] = knight
	_rules.buildings["market"] = _rules.buildings["market"].duplicate()
	_rules.buildings["market"].gold = 9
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
	# Ten gold a turn each.
	_city(1, 20, 4)
	_city(2, 3, 4)
	for i: int in 2:
		_unit(2, "warrior", 2, 3 + i)
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)
	_session = LocalSession.new(_simulation, GameTypes.entities())


func test_the_games_data_steers_deals() -> void:
	var ai: AiSettings = Ruleset.load_from("res://data/").ai
	assert_eq(
		[ai.deal_offer_interval, ai.deal_receive_turns, ai.deal_resource_wanted,
			ai.deal_spare_luxury_percent],
		[5, 15, 2, 25]
	)


# Judging a deal


func test_it_takes_a_gift() -> void:
	assert_true(_takes([GoldItem.new(1)], []))


func test_gold_for_gold() -> void:
	assert_true(_takes([GoldItem.new(10)], [GoldItem.new(10)]))
	assert_false(_takes([GoldItem.new(9)], [GoldItem.new(10)]))


func test_gold_each_turn_counts_for_less_coming_than_going() -> void:
	# 15 turns of what comes in, against 30 of what goes out.
	assert_true(_takes([GoldPerTurnItem.new(2)], [GoldItem.new(30)]))
	assert_false(_takes([GoldPerTurnItem.new(2)], [GoldItem.new(31)]))
	assert_true(_takes([GoldItem.new(60)], [GoldPerTurnItem.new(2)]))
	assert_false(_takes([GoldItem.new(59)], [GoldPerTurnItem.new(2)]))


func test_it_will_not_promise_more_than_it_gains() -> void:
	assert_false(_takes([GoldItem.new(1000)], [GoldPerTurnItem.new(11)]))


func test_it_will_not_give_gold_it_has_not_got() -> void:
	assert_false(_takes([GoldPerTurnItem.new(100)], [GoldItem.new(101)]))


func test_a_resource_it_can_use() -> void:
	assert_true(_takes([ResourceItem.new("iron", 1)], [GoldItem.new(45)]))
	assert_false(_takes([ResourceItem.new("iron", 1)], [GoldItem.new(46)]))


func test_it_pays_for_no_more_than_it_wants_in_hand() -> void:
	assert_true(_takes([ResourceItem.new("iron", 5)], [GoldItem.new(90)]))
	assert_false(_takes([ResourceItem.new("iron", 5)], [GoldItem.new(91)]))
	_connect(2, "iron", 2)
	assert_false(_takes([ResourceItem.new("iron", 1)], [GoldItem.new(1)]))


func test_a_resource_it_cannot_use_is_worth_nothing() -> void:
	assert_false(_takes([ResourceItem.new("horses", 1)], [GoldItem.new(1)]))
	_add_technology("forging")
	_rules.units["knight"].requires_technology = "forging"
	assert_false(_takes([ResourceItem.new("iron", 1)], [GoldItem.new(1)]))


func test_what_it_asks_for_a_resource() -> void:
	_connect(2, "iron", 3)
	assert_true(_takes([GoldItem.new(90)], [ResourceItem.new("iron", 1)]))
	assert_false(_takes([GoldItem.new(89)], [ResourceItem.new("iron", 1)]))


func test_a_luxury_it_lacks() -> void:
	assert_true(_takes([LuxuryItem.new("wine")], [GoldItem.new(30)]))
	assert_false(_takes([LuxuryItem.new("wine")], [GoldItem.new(31)]))


func test_a_luxury_it_has_is_worth_nothing() -> void:
	_connect(2, "wine", 1)
	assert_false(_takes([LuxuryItem.new("wine")], [GoldItem.new(1)]))


func test_its_last_copy_of_a_luxury_is_dear() -> void:
	_connect(2, "wine", 1)
	assert_true(_takes([GoldItem.new(60)], [LuxuryItem.new("wine")]))
	assert_false(_takes([GoldItem.new(59)], [LuxuryItem.new("wine")]))


func test_a_spare_copy_is_cheap() -> void:
	_connect(2, "wine", 2)
	assert_true(_takes([GoldItem.new(15)], [LuxuryItem.new("wine")]))
	assert_false(_takes([GoldItem.new(14)], [LuxuryItem.new("wine")]))


func test_open_borders_are_sold() -> void:
	assert_true(_takes([GoldItem.new(10)], [OpenBordersItem.new()]))
	assert_false(_takes([GoldItem.new(9)], [OpenBordersItem.new()]))


func test_open_borders_are_not_bought() -> void:
	assert_false(_takes([OpenBordersItem.new()], [GoldItem.new(1)]))


func test_open_borders_for_open_borders() -> void:
	assert_true(_takes([OpenBordersItem.new()], [OpenBordersItem.new()]))


func test_wary_it_opens_no_borders() -> void:
	_remember_soldiers(6)
	assert_false(_takes([GoldItem.new(1000)], [OpenBordersItem.new()]))
	assert_false(_takes([OpenBordersItem.new()], [OpenBordersItem.new()]))


func test_it_gives_no_city() -> void:
	var second: City = _city(2, 3, 0)
	_state.players[1].gold = 100000
	assert_false(_takes([GoldItem.new(100000)], [CityItem.new(second.id)]))


func test_a_city_is_paid_for_up_to_what_it_is_worth() -> void:
	var theirs: City = _city(1, 20, 0)
	_show([theirs.position])
	# A settler, its one citizen and a quarter of its market.
	@warning_ignore("integer_division")
	var worth: int = Economy.price(_rules, "settler") + _rules.ai.city_value_per_citizen \
			+ Economy.price(_rules, "market") / 4
	_state.players[2].gold = worth + 1
	assert_true(_takes([CityItem.new(theirs.id)], []))
	assert_true(_takes([CityItem.new(theirs.id)], [GoldItem.new(worth)]))
	assert_false(_takes([CityItem.new(theirs.id)], [GoldItem.new(worth + 1)]))


func test_a_fair_deal_offered_to_it_is_carried_out() -> void:
	_offer_it([GoldItem.new(50)], [OpenBordersItem.new()])
	assert_null(_state.diplomacy.offer_between(1, 2), "it answers at once")
	assert_true(_state.diplomacy.has_open_borders(2, 1))


func test_a_bad_deal_offered_to_it_is_turned_down() -> void:
	_offer_it([GoldItem.new(1)], [OpenBordersItem.new()])
	assert_null(_state.diplomacy.offer_between(1, 2))
	assert_false(_state.diplomacy.has_open_borders(2, 1))
	assert_eq(_state.players[1].gold, 1000)


# Offers of its own


func test_it_offers_to_sell_a_resource_it_can_spare() -> void:
	_connect(2, "iron", 3)
	_state.turn = 20
	_assert_offers("gold per turn 6 for iron 1", ["resource:iron"], ["gold_per_turn:6"])


func test_it_keeps_the_resources_it_wants_in_hand() -> void:
	_connect(2, "iron", 2)
	_state.turn = 20
	assert_eq(_offers().size(), 0)


func test_it_offers_to_sell_a_spare_luxury() -> void:
	_connect(2, "wine", 2)
	_state.turn = 20
	_assert_offers("a spare wine", ["luxury:wine"], ["gold_per_turn:1"])


func test_it_offers_to_buy_a_resource_it_has_none_of() -> void:
	_show(_connect(1, "iron", 3))
	_state.turn = 5
	_assert_offers("iron for gold each turn", ["gold_per_turn:1"], ["resource:iron"])


func test_it_asks_for_nothing_it_has_not_seen() -> void:
	_connect(1, "iron", 3)
	_connect(1, "silk", 1)
	_connect(2, "wine", 2)
	for turn: int in [5, 10]:
		_state.turn = turn
		assert_eq(_offers().size(), 0, "turn %d" % turn)


func test_it_offers_to_swap_luxuries() -> void:
	_connect(2, "wine", 2)
	_show(_connect(1, "silk", 1))
	_state.turn = 10
	_assert_offers("wine for silk", ["luxury:wine"], ["luxury:silk"])


func test_it_offers_open_borders_both_ways() -> void:
	_state.turn = 15
	_assert_offers("borders", ["open_borders"], ["open_borders"])


func test_it_offers_no_borders_that_are_open() -> void:
	_state.diplomacy.add_agreement(Agreement.new(Agreement.OPEN_BORDERS, 1, 2, 0, 30))
	_state.turn = 15
	assert_eq(_offers().size(), 0)


func test_it_makes_no_offer_between_turns() -> void:
	_state.turn = 14
	assert_eq(_offers().size(), 0)


func test_it_makes_no_such_offer_at_war() -> void:
	_state.diplomacy.declare_war(1, 2)
	_state.turn = 15
	assert_eq(_offers().size(), 0)


func test_it_makes_no_offer_to_another_ai() -> void:
	_state.players[1].ai = true
	_state.turn = 15
	assert_eq(_offers().size(), 0)


func test_it_leaves_a_standing_offer_alone() -> void:
	_state.diplomacy.set_offer(Deal.new(1, 2))
	_state.turn = 15
	assert_eq(_offers().size(), 0)


func test_an_offer_it_makes_can_be_accepted() -> void:
	_state.turn = 15
	_play()
	var offer: Deal = _state.diplomacy.offer_between(1, 2)
	assert_not_null(offer)
	if offer == null:
		return
	_session.submit(AnswerDealCommand.create(1, 2, offer.id, true))
	assert_true(_state.diplomacy.has_open_borders(1, 2))
	assert_true(_state.diplomacy.has_open_borders(2, 1))


# Ending what no longer serves it


func test_wary_it_closes_its_borders() -> void:
	_state.diplomacy.add_agreement(Agreement.new(Agreement.OPEN_BORDERS, 2, 1, 0, 30))
	assert_eq(_endings().size(), 0)
	_remember_soldiers(6)
	_play()
	assert_false(_state.diplomacy.has_open_borders(2, 1))


func test_losing_gold_it_stops_its_gifts() -> void:
	_state.diplomacy.add_agreement(Agreement.new(Agreement.GOLD_PER_TURN, 2, 1, 2, 30))
	assert_eq(_endings().size(), 0)
	_lose_gold()
	_play()
	assert_eq(_state.diplomacy.agreements_between(1, 2).size(), 0)


func test_it_goes_on_paying_what_was_paid_for() -> void:
	_state.diplomacy.add_agreement(Agreement.new(Agreement.GOLD_PER_TURN, 2, 1, 2, 30, true))
	_lose_gold()
	assert_eq(_endings().size(), 0)


func test_it_withdraws_an_offer_it_no_longer_agrees_to() -> void:
	_state.turn = 15
	_play()
	assert_not_null(_state.diplomacy.offer_between(1, 2))
	_remember_soldiers(6)
	assert_eq(_endings().size(), 1)


func test_it_lets_a_good_offer_stand() -> void:
	_state.turn = 15
	_play()
	assert_not_null(_state.diplomacy.offer_between(1, 2))
	assert_eq(_endings().size(), 0)


func test_it_does_not_take_back_a_gift() -> void:
	var offer: Deal = Deal.new(2, 1)
	offer.gives.assign([GoldItem.new(5)])
	_state.diplomacy.set_offer(offer)
	assert_eq(_endings().size(), 0)


func test_a_long_game_of_offers_turned_down_does_not_stall() -> void:
	_connect(2, "iron", 3)
	_connect(2, "wine", 2)
	_show(_connect(1, "silk", 1))
	var offered: Array[String] = []
	for i: int in 40:
		_play()
		var offer: Deal = _state.diplomacy.offer_between(1, 2)
		if offer != null:
			offered.append(_describe(offer.gives[0]))
			_session.submit(AnswerDealCommand.create(1, 2, offer.id, false))
	# Each kind in turn that it has something for, and round again.
	assert_eq(offered.slice(0, 4), ["luxury:wine", "open_borders", "resource:iron", "luxury:wine"])
	assert_push_warning_count(0)


# Helpers


## Whether the AI agrees to get the first of these for the second.
func _takes(receives: Array, gives: Array) -> bool:
	var offer: Deal = Deal.new(1, 2)
	offer.gives.assign(receives)
	offer.asks.assign(gives)
	return AiDeals.accepts(_view(), _rules, 2, offer)


func _offer_it(gives: Array, asks: Array) -> void:
	var given: Array[DealItem] = []
	given.assign(gives)
	var asked: Array[DealItem] = []
	asked.assign(asks)
	_session.submit(OfferDealCommand.create(1, 2, given, asked))


func _offers() -> Array[Command]:
	return AiDeals.offers(_view(), _rules, 2)


func _endings() -> Array[Command]:
	return AiDeals.endings(_view(), _rules, 2)


## That there is one offer, giving and asking for what is described.
func _assert_offers(what: String, gives: Array, asks: Array) -> void:
	var offers: Array[Command] = _offers()
	assert_eq(offers.size(), 1, what)
	if offers.size() != 1:
		return
	var offer: OfferDealCommand = offers[0] as OfferDealCommand
	assert_eq(offer.target_id, 1, what)
	assert_eq(offer.gives.map(_describe), gives, what)
	assert_eq(offer.asks.map(_describe), asks, what)
	assert_eq(offer.validate(_view(), _rules), "", what)


func _describe(item: DealItem) -> String:
	if item is GoldPerTurnItem:
		return "gold_per_turn:%d" % (item as GoldPerTurnItem).amount
	return item.key()


## Ends the human's turn, and lets the AI take its own.
func _play() -> void:
	for player: int in [1, 2]:
		Visibility.reveal(_state, _rules, player)
	var turn: int = _state.turn
	assert_eq(TestTurns.end(_simulation, 1).error, "")
	_session.play_ai_turn()
	assert_eq(_state.turn, turn + 1)


func _view() -> GameState:
	Visibility.reveal(_state, _rules, 2)
	return GameState.from_dict(Visibility.view_data(_state, _rules, 2), GameTypes.entities())


## Has the AI see these hexes, and remember them.
func _show(hexes: Array) -> void:
	var seen: Dictionary[Vector2i, bool] = {}
	for hex: Vector2i in hexes:
		seen[hex] = true
	_state.memory_of(2).record(_state, seen)
	_state.explored.get_or_add(2, {}).merge(seen)


## Connects so much of a resource next to the player's first city, and says where.
func _connect(player: int, id: String, amount: int) -> Array:
	var city: City = _state.cities().filter(func(c: City) -> bool: return c.owner_id == player)[0]
	var strategic: bool = _rules.terrain.resources[id].kind == ResourceType.Kind.STRATEGIC
	var hexes: Array = []
	for hex: Vector2i in _state.map.neighbors(city.position):
		var tile: Tile = _state.map.get_tile(hex)
		if not tile.resource_id.is_empty() or hexes.size() >= (1 if strategic else amount):
			continue
		tile.resource_id = id
		tile.amount = amount if strategic else 0
		tile.improvement_id = "mine"
		hexes.append(hex)
	return hexes


## Has the AI remember so many of the human's warriors.
func _remember_soldiers(count: int) -> void:
	for i: int in count:
		var seen: Sighting = Sighting.new(100 + i, 1, "warrior", 100, _at(23, i), _state.turn)
		seen.in_sight = false
		_state.sightings_of(2)[100 + i] = seen


## Gives the AI more soldiers than its income can pay for.
func _lose_gold() -> void:
	for i: int in 40:
		@warning_ignore("integer_division")
		var row: int = i / 8
		_unit(2, "warrior", 5 + i % 8, row)


func _add_technology(id: String) -> void:
	var technology: TechnologyType = TechnologyType.new()
	technology.id = id
	technology.name = id.capitalize()
	technology.cost = 30
	_rules.technologies[id] = technology


func _city(owner: int, column: int, row: int) -> City:
	var city: City = CityRules.found(_state, _rules, owner, _at(column, row))
	city.buildings.append("market")
	city.queue.append("warrior")
	return city


func _unit(owner: int, type_id: String, column: int, row: int) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, _at(column, row))
	_state.add_entity(unit)
	return unit


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
