extends GutTest
## When an AI sues for peace, and what it takes to buy it (#111).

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
	_state.diplomacy.declare_war(1, 2)
	_state.players[1].gold = 1000
	# Somewhere for each to be, far apart.
	_unit(1, "settler", 23, 0)
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)
	_session = LocalSession.new(_simulation, GameTypes.entities())


func test_a_city_with_no_soldier_seen_is_taken_to_hold_a_warrior() -> void:
	_their_city(20, 4)
	_their_city(20, 8)
	var warrior: UnitType = _rules.units["warrior"]
	assert_eq(AiWar.reckoned(_view(), _rules, 2, 1), 2.0 * warrior.strength)
	assert_eq(Ruleset.load_from("res://data/").ai.defender_unit, "warrior")


func test_the_games_data_steers_peace() -> void:
	var ai: AiSettings = Ruleset.load_from("res://data/").ai
	assert_eq(
		[ai.peace_outmatched_percent, ai.peace_offer_interval, ai.peace_price_percent],
		[67, 5, 25]
	)
	assert_eq(
		[ai.peace_resource_value, ai.peace_luxury_value, ai.peace_borders_value],
		[3, 2, 10]
	)


func test_outmatched_it_accepts_a_plain_peace() -> void:
	_strengths(1, 3)
	assert_true(_is_accepted([]))


func test_holding_its_own_it_wants_more_than_peace() -> void:
	_strengths(3, 1)
	assert_false(_is_accepted([]))


func test_its_price_at_half_again_the_strength() -> void:
	_cities_worth_400()
	_strengths(3, 2)
	assert_false(_is_accepted([GoldItem.new(99)]))
	assert_true(_is_accepted([GoldItem.new(100)]))


func test_the_stronger_it_is_the_more_it_asks() -> void:
	_cities_worth_400()
	_strengths(3, 1)
	assert_false(_is_accepted([GoldItem.new(199)]))
	assert_true(_is_accepted([GoldItem.new(200)]))


func test_gold_each_turn_counts_for_as_long_as_peace_is_sure() -> void:
	_cities_worth_400()
	_rules.ai.city_value_building_percent = 0
	_strengths(3, 2)
	# Their city is taken to hold a warrior too, so it is 120 strong against 60,
	# which makes the price 133.
	_earn(20)
	_strengths(6, 2)
	assert_false(_is_accepted([GoldPerTurnItem.new(13)]))
	assert_true(_is_accepted([GoldPerTurnItem.new(14)]))


func test_it_will_not_agree_to_give_what_it_has_not_got() -> void:
	_strengths(3, 2)
	_state.players[2].gold = 10
	assert_false(_is_accepted([GoldItem.new(500)], [GoldItem.new(20)]))


func test_what_it_is_asked_for_is_taken_off() -> void:
	_cities_worth_400()
	_strengths(3, 2)
	_state.players[2].gold = 100
	assert_false(_is_accepted([GoldItem.new(150)], [GoldItem.new(60)]))
	assert_true(_is_accepted([GoldItem.new(160)], [GoldItem.new(60)]))


func test_outmatched_it_still_pays_nothing() -> void:
	_strengths(1, 3)
	_state.players[2].gold = 100
	assert_false(_is_accepted([], [GoldItem.new(10)]))


func test_what_things_are_worth() -> void:
	var city: City = _their_city(20, 4, 3)

	var view: GameState = _view()
	var worth: Callable = func(item: DealItem) -> int:
		return AiPeace.value(view, _rules, 2, item)
	assert_eq(
		[
			worth.call(GoldItem.new(7)), worth.call(GoldPerTurnItem.new(3)),
			worth.call(ResourceItem.new("iron", 2)), worth.call(LuxuryItem.new("wine")),
			worth.call(CityItem.new(city.id)), worth.call(OpenBordersItem.new()),
		],
		[7, 30, 60, 20, Economy.price(_rules, "settler") + 90, 10]
	)


func test_outmatched_it_offers_peace_now_and_then() -> void:
	_strengths(1, 3)
	_state.turn = 5
	_play()
	var offer: Deal = _state.diplomacy.offer_between(1, 2)
	assert_not_null(offer)
	if offer == null:
		return
	assert_eq(offer.from, 2)
	assert_eq([offer.gives.size(), offer.asks.size()], [1, 1])
	assert_true(offer.gives[0] is PeaceItem and offer.asks[0] is PeaceItem)


func test_between_those_turns_it_makes_no_offer() -> void:
	_strengths(1, 3)
	_state.turn = 4
	_play()
	assert_null(_state.diplomacy.offer_between(1, 2))


func test_holding_its_own_it_makes_no_offer() -> void:
	_strengths(3, 2)
	_state.turn = 5
	_play()
	assert_null(_state.diplomacy.offer_between(1, 2))


func test_it_does_not_keep_offering_another_ai_peace() -> void:
	# An AI answers at once, so it would be asked again and again.
	_state.players[1].ai = true
	_strengths(1, 3)
	_state.turn = 5
	for player: int in [1, 2]:
		Visibility.reveal(_state, _rules, player)
	_session.play_ai_turn()
	assert_eq(_state.turn, 6)
	assert_null(_state.diplomacy.offer_between(1, 2))


func test_while_offering_peace_it_does_not_attack() -> void:
	_strengths(1, 3)
	var enemy: Unit = _unit(1, "warrior", 3, 4)
	enemy.health = 20
	_state.turn = 5
	_play()
	# It may have healed a little, but it was not hit.
	assert_gte(enemy.health, 20)
	assert_not_null(_state.diplomacy.offer_between(1, 2), "the offer still stands")


func test_on_other_turns_an_outmatched_ai_still_fights() -> void:
	_strengths(1, 3)
	var enemy: Unit = _unit(1, "warrior", 3, 4)
	enemy.health = 20
	_state.turn = 4
	_play()
	assert_null(_state.get_entity(enemy.id))


## Makes a city of one citizen worth 400, so that a quarter of it, the neutral
## share, is 100 gold.
func _cities_worth_400() -> void:
	_rules.ai.city_value_per_citizen = 400 - Economy.price(_rules, "settler")


## Gives the AI a city and so many warriors beside it, and has it remember so many
## of the human's, at full health. Called again, it only adds what is missing.
func _strengths(own: int, theirs: int) -> void:
	if _state.cities().filter(func(city: City) -> bool: return city.owner_id == 2).is_empty():
		CityRules.found(_state, _rules, 2, _at(2, 4)).queue.append("warrior")
	var have: int = _state.entities.values().filter(func(entity: SimEntity) -> bool:
		return entity is Unit and entity.owner_id == 2
	).size()
	for i: int in range(have, own):
		_unit(2, "warrior", 2 if i < 5 else 1, posmod(4 - i, 5))
	for i: int in theirs:
		var seen: Sighting = Sighting.new(100 + i, 1, "warrior", 100, _at(23, i), _state.turn)
		seen.in_sight = false
		_state.sightings_of(2)[100 + i] = seen


## Whether the AI takes a peace the human offers, with these besides.
func _is_accepted(gives: Array, asks: Array = []) -> bool:
	var given: Array[DealItem] = [PeaceItem.new()]
	given.append_array(gives)
	var asked: Array[DealItem] = [PeaceItem.new()]
	asked.append_array(asks)
	if not _state.diplomacy.at_war(1, 2):
		_state.diplomacy.declare_war(1, 2)
	_session.submit(OfferDealCommand.create(1, 2, given, asked))
	assert_null(_state.diplomacy.offer_between(1, 2), "it answers at once")
	return not _state.diplomacy.at_war(1, 2)


## Gives the human a city that gains this much gold a turn.
func _earn(gold: int) -> void:
	_rules.buildings["market"] = _rules.buildings["market"].duplicate()
	# The city itself gives some.
	_rules.buildings["market"].gold = gold - _rules.city.center_gold
	_their_city(20, 4).buildings.append("market")


## Ends the human's turn, and lets the AI take its own.
func _play() -> void:
	for player: int in [1, 2]:
		Visibility.reveal(_state, _rules, player)
	assert_eq(TestTurns.end(_simulation, 1).error, "")
	_session.play_ai_turn()


func _view() -> GameState:
	Visibility.reveal(_state, _rules, 2)
	return GameState.from_dict(Visibility.view_data(_state, _rules, 2), GameTypes.entities())


## A city of the human's that the AI knows of.
func _their_city(column: int, row: int, population: int = 1) -> City:
	var city: City = CityRules.found(_state, _rules, 1, _at(column, row))
	city.population = population
	var seen: Dictionary[Vector2i, bool] = {city.position: true}
	_state.memory_of(2).record(_state, seen)
	_state.explored.get_or_add(2, {})[city.position] = true
	return city


func _unit(owner: int, type_id: String, column: int, row: int) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, _at(column, row))
	_state.add_entity(unit)
	return unit


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
