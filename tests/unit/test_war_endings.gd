extends GutTest
## Long and lost wars come to an end: a capped score, a fading price, payment from
## the loser (#156), and war weariness (#250).

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation


func before_each() -> void:
	_rules = TestRules.load()
	_rules.combat.set("war_score_gold_per_point", 10)
	_rules.combat.set("war_score_max", 100)
	_rules.combat.set("war_weariness_percent", 25)
	_rules.ai.set("war_score_price_percent", 50)
	_rules.ai.set("war_score_give_in", 30)
	_rules.ai.set("war_weariness_give_in", 15)
	_rules.ai.set("war_price_fade_turns", 20)
	_rules.ai.buy_gold_reserve = 50
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G ".repeat(24).strip_edges())
	_state = GameState.new(7)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_state.add_player("Human")
	_state.add_player("Computer").ai = true
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


func test_the_games_numbers() -> void:
	var rules: Ruleset = Ruleset.load_from("res://data/")
	assert_eq(rules.problems, [] as Array[String])
	assert_eq(
		[rules.combat.get("war_score_gold_per_point"), rules.combat.get("war_score_max"),
			rules.combat.get("war_weariness_percent"), rules.combat.get("war_score_losing_gold"),
			rules.ai.get("war_price_fade_turns")],
		[10, 100, 25, 1, 20]
	)
	var limits: Array = ["aggressive", "neutral", "wary", "defensive"].map(
		func(id: String) -> Array:
			var ai: AiSettings = rules.for_personality(id).ai
			return [ai.get("war_score_give_in"), ai.get("war_weariness_give_in")]
	)
	assert_eq(limits, [[50, 20], [30, 15], [20, 12], [15, 10]])


func test_a_score_stops_at_the_most_either_way() -> void:
	_war()
	_score(2, 250)
	_score(1, -250)
	assert_eq([_read(2), _read(1)], [100, -100])
	_score(2, -5)
	assert_eq(_read(2), 95)


func test_attrition_stops_there_too() -> void:
	_rules.combat.war_score_attrition_after = 0
	_rules.combat.war_score_attrition = 30
	_war()
	_score(1, 90)
	_score(2, -90)
	_wear(2)
	assert_eq([_read(1), _read(2)], [100, -100])


func test_once_a_score_hits_the_most_the_winners_price_fades_away() -> void:
	_strong_ai()
	_score(2, 100)
	var full: int = _asked()
	assert_true(full > 0)
	_wear(10)
	assert_almost_eq(_asked(), int(full / 2.0), 1)
	_wear(10)
	assert_eq(_asked(), 0)


func test_the_losers_score_hitting_the_most_fades_it_too() -> void:
	_strong_ai()
	_score(1, -100)
	_wear(20)
	assert_eq(_asked(), 0)


func test_below_the_most_the_price_holds() -> void:
	_strong_ai()
	_score(2, 99)
	var full: int = _asked()
	_wear(10)
	assert_eq(_asked(), full)


func test_a_losing_ai_offers_to_pay_but_keeps_a_reserve() -> void:
	_weak_ai()
	_state.players[2].gold = 80
	_score(2, -40)
	var gives: Array[DealItem] = _offered()
	assert_eq(_gold_in(gives), 30, "all but the reserve")


func test_it_pays_no_more_than_the_war_is_worth() -> void:
	_weak_ai()
	_state.players[2].gold = 100000
	_score(2, -40)
	# A quarter of its one city, and half of 40 points at 10 gold each.
	var worth: int = AiWorth.cities(_view(), _rules, 2)
	assert_eq(_gold_in(_offered()), int(worth * _rules.ai.peace_price_percent / 100.0) + 200)


func test_an_ai_that_is_not_losing_offers_no_payment() -> void:
	_weak_ai()
	_state.players[2].gold = 1000
	assert_eq(_offered().size(), 1, "peace alone")


func test_a_losing_ai_agrees_to_pay_what_it_can_afford() -> void:
	_weak_ai()
	_state.players[2].gold = 200
	_score(2, -40)
	assert_true(_takes([], [GoldItem.new(150)]))
	assert_false(_takes([], [GoldItem.new(151)]), "that would leave less than the reserve")


func test_it_never_pays_with_a_city() -> void:
	_weak_ai()
	_city(2, 2, 8)
	_score(2, -90)
	assert_false(_takes([], [CityItem.new(_state.cities()[-1].id)]))


func test_weariness_is_a_quarter_of_the_attrition_and_wars_add_up() -> void:
	_state.add_player("Third")
	_rules.combat.war_score_attrition_after = 2
	_war()
	_wear(2)
	assert_eq(_weariness(1), 0)
	_wear(8)
	assert_eq([_weariness(1), _weariness(2)], [-2, -2])
	_state.diplomacy.declare_war(1, 3)
	_wear(10)
	assert_eq(_weariness(1), -(18 + 8) / 4)


func test_weariness_lifts_with_peace_and_is_part_of_happiness() -> void:
	_rules.combat.war_score_attrition_after = 0
	_city(1, 2, 4)
	var before: int = Happiness.of(_state, _rules, 1)
	_war()
	_wear(40)
	assert_eq(Happiness.of(_state, _rules, 1), before - 10)
	_state.diplomacy.make_peace(1, 2)
	assert_eq(Happiness.of(_state, _rules, 1), before)


func test_a_player_sees_their_own_weariness() -> void:
	_rules.combat.war_score_attrition_after = 0
	_city(2, 2, 4)
	_war()
	_wear(40)
	assert_eq(Happiness.sources(_view(), _rules, 2)["War weariness"], -10)


func test_a_weary_ai_takes_plain_peace_and_offers_it_though_winning() -> void:
	_rules.combat.war_score_attrition_after = 0
	_strong_ai()
	_score(2, 20)
	_wear(59)
	assert_false(_takes([], []))
	_wear(1)
	assert_true(_takes([], []))
	_state.turn = 5
	assert_eq(AiPeace.offers(_view(), _rules, 2).size(), 1)


# Helpers


func _war() -> void:
	_state.diplomacy.declare_war(1, 2)


func _score(player: int, amount: int) -> void:
	_state.diplomacy.call("add_war_score", player, 3 - player, amount, _rules.combat.get("war_score_max"))


func _read(player: int) -> int:
	return _state.diplomacy.war_score(player, 3 - player)


func _wear(turns: int) -> void:
	for i: int in turns:
		WarScore.wear_down(_state, _rules)


func _weariness(player: int) -> int:
	return Happiness.sources(_state, _rules, player)["War weariness"]


func _city(owner: int, column: int, row: int) -> City:
	return CityRules.found(_state, _rules, owner, _at(column, row))


func _unit(owner: int, column: int, row: int) -> void:
	_state.add_entity(Unit.create(_rules.units["warrior"], owner, _at(column, row)))


func _strong_ai() -> void:
	_war()
	_city(2, 2, 4)
	_city(1, 20, 4)
	for row: int in 8:
		_unit(2, 1, row)
	_look()


func _weak_ai() -> void:
	_war()
	_city(2, 2, 4)
	_city(1, 20, 4)
	for i: int in 8:
		var seen: Sighting = Sighting.new(100 + i, 1, "warrior", 100, _at(23, i), _state.turn)
		seen.in_sight = false
		_state.sightings_of(2)[100 + i] = seen
	_look()


func _look() -> void:
	var seen: Dictionary[Vector2i, bool] = {_at(20, 4): true}
	_state.memory_of(2).record(_state, seen)
	_state.explored.get_or_add(2, {})[_at(20, 4)] = true


func _view() -> GameState:
	return GameState.from_dict(Visibility.view_data(_state, _rules, 2), GameTypes.entities())


## What the AI gives in the peace it offers.
func _offered() -> Array[DealItem]:
	_state.turn = 5
	var offers: Array[Command] = AiPeace.offers(_view(), _rules, 2)
	assert_eq(offers.size(), 1)
	if offers.is_empty():
		return [] as Array[DealItem]
	assert_eq((offers[0] as OfferDealCommand).validate(_state, _rules), "")
	return (offers[0] as OfferDealCommand).gives


func _gold_in(items: Array[DealItem]) -> int:
	for item: DealItem in items:
		if item is GoldItem:
			return (item as GoldItem).amount
	return 0


func _takes(gives: Array, asks: Array) -> bool:
	var deal: Deal = Deal.new(1, 2)
	deal.gives = [PeaceItem.new()] as Array[DealItem]
	deal.gives.append_array(gives)
	deal.asks = [PeaceItem.new()] as Array[DealItem]
	deal.asks.append_array(asks)
	return AiPeace.accepts(_view(), _rules, 2, deal)


func _asked() -> int:
	for gold: int in 5000:
		if _takes([GoldItem.new(gold)] if gold > 0 else [], []):
			return gold
	return -1


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
