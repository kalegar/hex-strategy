extends GutTest
## Each side of a war has a score, which the AI weighs (issue #158).

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation


func before_each() -> void:
	_rules = TestRules.load()
	_rules.combat.set("war_score_losing_gold", 1)
	_rules.combat.set("war_score_gold_per_point", 10)
	_rules.combat.set("war_score_max", 100)
	_rules.ai.set("war_score_price_percent", 50)
	_rules.ai.set("war_score_give_in", 30)
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G ".repeat(24).strip_edges())
	_state = GameState.new(7)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	}), _rules.terrain).map
	_state.add_player("Human")
	_state.add_player("Computer")
	_state.add_player("Onlooker")
	_state.diplomacy.meet(1, 3)
	_state.diplomacy.meet(2, 3)
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


func test_the_games_numbers() -> void:
	var rules: Ruleset = Ruleset.load_from("res://data/")
	assert_eq(rules.problems, [] as Array[String])
	assert_eq(rules.combat.get("war_score_losing_gold"), 1)
	assert_eq(rules.ai.get("war_score_price_percent"), 50)
	var limits: Array = ["aggressive", "neutral", "wary", "defensive"].map(
		func(id: String) -> int: return rules.for_personality(id).ai.get("war_score_give_in")
	)
	assert_eq(limits, [50, 30, 20, 15])


# Fighting


func test_destroying_a_unit_moves_both_scores_by_its_price() -> void:
	_war()
	var attacker: Unit = _unit(1, "warrior", 5, 4)
	_unit(2, "warrior", 6, 4).health = 1
	_attack(attacker, 6, 4)
	assert_eq(_scores(), [_price("warrior"), -_price("warrior")])


func test_an_attacker_that_dies_counts_for_the_defender() -> void:
	_war()
	var attacker: Unit = _unit(1, "warrior", 5, 4)
	attacker.health = 1
	_unit(2, "warrior", 6, 4)
	_attack(attacker, 6, 4)
	assert_eq(_scores(), [-_price("warrior"), _price("warrior")])


func test_a_city_shooting_a_unit_dead_counts() -> void:
	_war()
	var city: City = _city(1, 5, 4)
	_unit(2, "warrior", 7, 4).health = 1
	Visibility.reveal(_state, _rules, 1)
	var command: CityAttackCommand = CityAttackCommand.create(1, city.id, _at(7, 4))
	assert_eq(_simulation.submit(command).error, "")
	assert_eq(_scores(), [_price("warrior"), -_price("warrior")])


func test_capturing_a_civilian_counts() -> void:
	_war()
	var attacker: Unit = _unit(1, "warrior", 5, 4)
	_unit(2, "worker", 6, 4)
	_attack(attacker, 6, 4)
	assert_eq(_scores(), [_price("worker"), -_price("worker")])


func test_plundering_a_trade_unit_counts() -> void:
	_war()
	var caravan: Unit = _unit(2, "worker", 6, 4)
	caravan.route = TradeRoute.new()
	TradeRoutes._plunder(_state, _rules, caravan, 1)
	assert_eq(_scores(), [_price("worker"), -_price("worker")])


func test_capturing_a_city_counts_its_worth_as_it_stood_and_its_garrison() -> void:
	_war()
	_rules.buildings["walls"].cost = 40
	_city(2, 20, 4)
	var city: City = _city(2, 6, 4)
	city.population = 3
	city.buildings.append("walls")
	city.health = 1
	_unit(2, "warrior", 6, 4)
	# A settler to found it, three citizens and a quarter of the walls.
	var worth: int = Economy.price(_rules, "settler") + 3 * _rules.ai.city_value_per_citizen \
			+ Economy.price(_rules, "walls") / 4
	_attack(_unit(1, "warrior", 5, 4), 6, 4)
	assert_eq(city.owner_id, 1)
	var gained: int = roundi(worth / 10.0) + _price("warrior")
	assert_eq(_scores(), [gained, -gained])


func test_a_city_handed_over_in_a_deal_does_not_count() -> void:
	_war()
	_city(2, 20, 4)
	var city: City = _city(2, 6, 4)
	var item: CityItem = CityItem.new(city.id)
	item.apply(_state, _rules, 2, 1)
	assert_eq(_scores(), [0, 0])


func test_losses_between_players_at_peace_do_not_count() -> void:
	var caravan: Unit = _unit(2, "worker", 6, 4)
	caravan.route = TradeRoute.new()
	TradeRoutes._plunder(_state, _rules, caravan, 1)
	assert_eq(_scores(), [0, 0])


# Losing gold


func test_each_turn_of_losing_gold_lowers_the_loser_alone() -> void:
	_war()
	_broke()
	_turn()
	assert_eq(_scores(), [-1, 0])
	_turn()
	assert_eq(_scores(), [-2, 0])


func test_earning_enough_costs_nothing() -> void:
	_war()
	_unit(1, "warrior", 1, 1)
	_unit(2, "warrior", 20, 1)
	_turn()
	assert_eq(_scores(), [0, 0])


func test_losing_gold_at_peace_costs_nothing() -> void:
	_broke()
	_turn()
	_war()
	assert_eq(_scores(), [0, 0])


# Attrition


func test_the_games_attrition() -> void:
	var combat: CombatSettings = Ruleset.load_from("res://data/").combat
	assert_eq([combat.get("war_score_attrition_after"), combat.get("war_score_attrition")], [15, 1])


func test_a_long_war_pushes_each_score_further_from_nothing() -> void:
	_attrition(3, 2)
	_war()
	_state.diplomacy.call("add_war_score", 1, 2, 50, 100)
	_state.diplomacy.call("add_war_score", 2, 1, -40, 100)
	for i: int in 3:
		_turn()
	assert_eq(_scores(), [50, -40], "not before it has gone on long enough")
	_turn()
	assert_eq(_scores(), [52, -42])
	_turn()
	assert_eq(_scores(), [54, -44])


func test_a_score_of_nothing_stays_there() -> void:
	_attrition(1, 2)
	_war()
	for i: int in 3:
		_turn()
	assert_eq(_scores(), [0, 0])


func test_attrition_starts_over_with_each_war() -> void:
	_attrition(2, 1)
	_war()
	for i: int in 4:
		_turn()
	_state.diplomacy.make_peace(1, 2)
	_war()
	_state.diplomacy.call("add_war_score", 1, 2, 10, 100)
	for i: int in 2:
		_turn()
	assert_eq(_scores(), [10, 0])
	_turn()
	assert_eq(_scores(), [11, 0])


func test_how_long_a_war_has_gone_on_is_saved() -> void:
	_attrition(2, 1)
	_war()
	_state.diplomacy.call("add_war_score", 1, 2, 10, 100)
	_turn()
	_turn()
	_state = GameState.from_dict(_state.to_dict(), GameTypes.entities())
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)
	_turn()
	assert_eq(_scores(), [11, 0])


func _attrition(after: int, amount: int) -> void:
	_rules.combat.set("war_score_attrition_after", after)
	_rules.combat.set("war_score_attrition", amount)


# The score itself


func test_it_starts_again_with_each_war() -> void:
	_war()
	_state.diplomacy.call("add_war_score", 1, 2, 50, 100)
	_state.diplomacy.make_peace(1, 2)
	assert_eq(_scores(), [0, 0])
	_war()
	assert_eq(_scores(), [0, 0])


func test_it_is_saved_and_older_saves_have_none() -> void:
	_war()
	_state.diplomacy.call("add_war_score", 2, 1, -70, 100)
	var loaded: GameState = GameState.from_dict(_state.to_dict(), GameTypes.entities())
	assert_eq(loaded.diplomacy.call("war_score", 2, 1), -70)
	assert_eq(loaded.diplomacy.call("war_score", 1, 2), 0)
	var data: Dictionary = _state.to_dict()
	_erase_key(data, "war_scores")
	var old: GameState = GameState.from_dict(data, GameTypes.entities())
	assert_not_null(old)
	assert_eq(old.diplomacy.call("war_score", 2, 1), 0)


func test_both_sides_see_both_scores_and_nobody_else_does() -> void:
	_war()
	_state.diplomacy.call("add_war_score", 1, 2, 80, 100)
	_state.diplomacy.call("add_war_score", 2, 1, -90, 100)
	for viewer: int in [1, 2]:
		var view: GameState = _view(viewer)
		assert_eq(
			[view.diplomacy.call("war_score", 1, 2), view.diplomacy.call("war_score", 2, 1)],
			[80, -90], "player %d" % viewer
		)
	assert_eq(_view(3).diplomacy.call("war_score", 1, 2), 0)


func test_the_diplomacy_screen_shows_both() -> void:
	_war()
	_state.diplomacy.call("add_war_score", 1, 2, 80, 100)
	_state.diplomacy.call("add_war_score", 2, 1, -90, 100)
	var screen: DiplomacyScreen = DiplomacyScreen.new()
	add_child_autofree(screen)
	screen.open_for(_view(1), 1, 2)
	assert_string_contains(_texts(screen), "War score: you +80, Computer -90")
	_state.diplomacy.make_peace(1, 2)
	screen.show_state(_view(1), 1)
	assert_false(_texts(screen).contains("War score"))


# The AI


func test_the_price_of_peace_rises_and_falls_with_the_score() -> void:
	_strong_ai()
	var base: int = _asked()
	_state.diplomacy.call("add_war_score", 2, 1, 10, 100)
	assert_eq(_asked(), base + 50)
	_state.diplomacy.call("add_war_score", 2, 1, -20, 100)
	assert_eq(_asked(), base - 50)


func test_the_price_is_never_below_nothing() -> void:
	_strong_ai()
	_rules.ai.set("war_score_price_percent", 500)
	_state.diplomacy.call("add_war_score", 2, 1, -29, 100)
	assert_eq(_asked(), 0)
	_state.players[2].gold = 100
	assert_false(_takes([], [GoldItem.new(10)]), "it still pays nothing")


func test_beaten_badly_enough_it_takes_plain_peace_though_stronger() -> void:
	_strong_ai()
	_state.diplomacy.call("add_war_score", 2, 1, -29, 100)
	assert_false(_takes([], []))
	_state.diplomacy.call("add_war_score", 2, 1, -1, 100)
	assert_true(_takes([], []))


func test_beaten_badly_enough_it_offers_peace() -> void:
	_strong_ai()
	_state.turn = 5
	assert_eq(AiPeace.offers(_view(2), _rules, 2).size(), 0)
	_state.diplomacy.call("add_war_score", 2, 1, -30, 100)
	assert_eq(AiPeace.offers(_view(2), _rules, 2).size(), 1)


# Helpers


func _war() -> void:
	_state.diplomacy.declare_war(1, 2)


func _scores() -> Array:
	return [_state.diplomacy.call("war_score", 1, 2), _state.diplomacy.call("war_score", 2, 1)]


## What losing one is worth to a war score.
func _price(type_id: String) -> int:
	return roundi(Economy.price(_rules, type_id) / 10.0)


func _city(owner: int, column: int, row: int) -> City:
	return CityRules.found(_state, _rules, owner, _at(column, row))


func _unit(owner: int, type_id: String, column: int, row: int) -> Unit:
	return _state.add_entity(Unit.create(_rules.units[type_id], owner, _at(column, row))) as Unit


func _attack(attacker: Unit, column: int, row: int) -> void:
	Visibility.reveal(_state, _rules, attacker.owner_id)
	var command: AttackCommand = AttackCommand.create(
		attacker.owner_id, attacker.id, _at(column, row)
	)
	assert_eq(_simulation.submit(command).error, "")


## Player 1 has more soldiers than they can pay for, and nothing coming in.
func _broke() -> void:
	_rules.economy.free_military_units = 2
	for row: int in 4:
		_unit(1, "warrior", 1, row)
	_unit(2, "warrior", 20, 1)
	_unit(3, "warrior", 20, 7)


func _turn() -> void:
	var turn: int = _state.turn
	for attempt: int in 3:
		for player: int in [1, 2, 3]:
			if _state.turn == turn and _state.turns.can_act(player):
				for unit: SimEntity in _state.entities.values():
					if unit is Unit and unit.owner_id == player:
						(unit as Unit).order = Unit.Order.SLEEP
				assert_eq(TestTurns.end(_simulation, player).error, "")
	assert_eq(_state.turn, turn + 1)


## Gives the AI an army far stronger than it reckons the human's, so that it is
## never outmatched.
func _strong_ai() -> void:
	_war()
	_city(2, 2, 4)
	_city(1, 20, 4)
	for row: int in 8:
		_unit(2, "warrior", 1, row)
	var seen: Dictionary[Vector2i, bool] = {_at(20, 4): true}
	_state.memory_of(2).record(_state, seen)
	_state.explored.get_or_add(2, {})[_at(20, 4)] = true


func _view(player: int) -> GameState:
	return GameState.from_dict(Visibility.view_data(_state, _rules, player), GameTypes.entities())


## Whether the AI takes a peace with these besides.
func _takes(gives: Array, asks: Array) -> bool:
	var deal: Deal = Deal.new(1, 2)
	deal.gives = [PeaceItem.new()] as Array[DealItem]
	deal.gives.append_array(gives)
	deal.asks = [PeaceItem.new()] as Array[DealItem]
	deal.asks.append_array(asks)
	return AiPeace.accepts(_view(2), _rules, 2, deal)


## The least gold it takes for peace.
func _asked() -> int:
	for gold: int in 5000:
		if _takes([GoldItem.new(gold)] if gold > 0 else [], []):
			return gold
	return -1


func _erase_key(data: Dictionary, key: String) -> void:
	data.erase(key)
	for value: Variant in data.values():
		if value is Dictionary:
			_erase_key(value, key)


func _texts(screen: DiplomacyScreen) -> String:
	return "\n".join(screen.find_children("*", "Label", true, false).filter(
		func(label: Label) -> bool: return label.visible
	).map(func(label: Label) -> String: return label.text))


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
