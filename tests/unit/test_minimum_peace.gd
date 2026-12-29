extends GutTest
## Peace lasts a minimum time, and what was paid for cannot be taken back (#136).

const MAIN_SCENE: PackedScene = preload("res://src/ui/main.tscn")
const SETTINGS_PATH: String = "user://test_minimum_peace_settings.cfg"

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
	for player: int in [_a, _b, _c]:
		_state.add_entity(Unit.create(
			_rules.units["warrior"], player, Hex.from_offset(Vector2i(player * 7 - 6, 8))
		))
		_state.players[player].gold = 100
	_state.diplomacy.meet(_a, _b)
	_state.diplomacy.meet(_a, _c)
	# Both earn enough to promise gold each turn.
	_rules.buildings["market"] = _rules.buildings["market"].duplicate()
	_rules.buildings["market"].gold = 10
	for player: int in [_a, _b]:
		var hex: Vector2i = Hex.from_offset(Vector2i(player * 7 - 6, 2))
		CityRules.found(_state, _rules, player, hex).buildings.append("market")
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


func after_all() -> void:
	DirAccess.remove_absolute(SETTINGS_PATH)


func test_the_games_data_gives_ten_turns() -> void:
	assert_eq(Ruleset.load_from("res://data/").trade.peace_turns, 10)


func test_war_cannot_be_declared_just_after_peace() -> void:
	_make_peace()
	assert_eq(_declare(_a, _b), "War cannot be declared for 10 more turns")
	assert_eq(_declare(_b, _a), "War cannot be declared for 10 more turns")
	assert_false(_state.diplomacy.at_war(_a, _b))


func test_war_can_be_declared_once_the_turns_have_passed() -> void:
	_make_peace()
	for i: int in 9:
		_next_turn()
	assert_eq(_declare(_a, _b), "War cannot be declared for 1 more turn")
	_next_turn()
	assert_eq(_declare(_a, _b), "")


func test_peace_binds_only_the_two_who_made_it() -> void:
	_make_peace()
	assert_eq(_declare(_a, _c), "")


func test_how_long_peace_lasts_is_data() -> void:
	_rules.trade.peace_turns = 2
	_make_peace()
	_next_turn()
	_next_turn()
	assert_eq(_declare(_a, _b), "")


func test_a_deal_without_peace_in_it_binds_nobody() -> void:
	_agree([GoldItem.new(10)], [])
	assert_eq(_declare(_a, _b), "")


func test_the_receiver_alone_can_end_payments_that_were_paid_for() -> void:
	_agree([GoldItem.new(50)], [GoldPerTurnItem.new(2)])
	assert_eq(
		_cancel(_b, _a, Agreement.GOLD_PER_TURN, _b),
		"They paid for this, so only they can end it"
	)
	assert_eq(_state.diplomacy.agreements_between(_a, _b).size(), 1)
	assert_eq(_cancel(_a, _b, Agreement.GOLD_PER_TURN, _b), "")
	assert_eq(_state.diplomacy.agreements_between(_a, _b).size(), 0)


func test_payments_that_bought_peace_cannot_be_ended_by_the_payer() -> void:
	_declare(_a, _b)
	_agree([PeaceItem.new(), GoldPerTurnItem.new(2)], [PeaceItem.new()])
	assert_eq(
		_cancel(_a, _b, Agreement.GOLD_PER_TURN, _a),
		"They paid for this, so only they can end it"
	)


func test_either_side_can_end_a_gift() -> void:
	_agree([GoldPerTurnItem.new(2)], [])
	assert_eq(_cancel(_a, _b, Agreement.GOLD_PER_TURN, _a), "")


func test_ending_a_gift_leaves_what_was_paid_for() -> void:
	_agree([GoldPerTurnItem.new(3)], [GoldItem.new(50)])
	_agree([GoldPerTurnItem.new(2)], [])
	assert_eq(_cancel(_a, _b, Agreement.GOLD_PER_TURN, _a), "")
	var left: Array[Agreement] = _state.diplomacy.agreements_between(_a, _b)
	assert_eq(left.map(func(agreement: Agreement) -> int: return agreement.amount), [3])


func test_a_luxury_that_was_paid_for_cannot_be_taken_back() -> void:
	var city: City = _state.cities()[0]
	var tile: Tile = _state.map.get_tile(_state.map.neighbors(city.position)[0])
	tile.resource_id = "wine"
	tile.improvement_id = "mine"
	_agree([LuxuryItem.new("wine")], [GoldItem.new(10)])
	assert_eq(
		_cancel(_a, _b, Agreement.RESOURCE_PREFIX + "wine", _a),
		"They paid for this, so only they can end it"
	)


func test_either_side_can_still_end_open_borders_that_were_paid_for() -> void:
	_agree([OpenBordersItem.new()], [GoldItem.new(10)])
	assert_eq(_cancel(_a, _b, Agreement.OPEN_BORDERS, _a), "")


func test_war_still_ends_what_was_paid_for() -> void:
	_agree([GoldPerTurnItem.new(2)], [GoldItem.new(10)])
	assert_eq(_declare(_a, _b), "")
	assert_eq(_state.diplomacy.agreements_between(_a, _b).size(), 0)


func test_both_are_kept_in_a_save() -> void:
	_make_peace()
	_agree([GoldPerTurnItem.new(2)], [GoldItem.new(10)])
	_next_turn()

	var copy: GameState = GameState.from_dict(
		JSON.parse_string(JSON.stringify(_state.to_dict())), GameTypes.entities()
	)

	assert_eq(copy.diplomacy.truce_turns(_a, _b), 9)
	assert_true(copy.diplomacy.agreements_between(_a, _b)[0].paid)


func test_a_save_from_before_them_still_loads() -> void:
	_agree([GoldPerTurnItem.new(2)], [])
	var data: Dictionary = _state.to_dict()
	data.erase("truces")
	for agreement: Dictionary in data["agreements"]:
		agreement.erase("paid")

	var copy: GameState = GameState.from_dict(data, GameTypes.entities())

	assert_not_null(copy)
	assert_eq(copy.diplomacy.truce_turns(_a, _b), 0)
	assert_false(copy.diplomacy.agreements_between(_a, _b)[0].paid)


func test_both_players_know_how_long_peace_holds_and_others_do_not() -> void:
	_state.diplomacy.meet(_b, _c)
	_make_peace()
	var session: LocalSession = LocalSession.new(_simulation, GameTypes.entities())
	assert_eq(session.get_view(_a).diplomacy.truce_turns(_a, _b), 10)
	assert_eq(session.get_view(_b).diplomacy.truce_turns(_a, _b), 10)
	assert_eq(session.get_view(_c).diplomacy.truce_turns(_a, _b), 0)


func test_the_screen_says_why_and_for_how_long() -> void:
	var main: Node = MAIN_SCENE.instantiate()
	main.set("settings_path", SETTINGS_PATH)
	main.set("data_dir", TestRules.DIR)
	main.set("mods_dir", "")
	add_child_autofree(main)
	main.start_game()
	main.get_node("Hud/Handover").dismiss()
	var state: GameState = main.get("_session").get("_simulation").state
	state.diplomacy.meet(1, 2)
	state.diplomacy.declare_war(1, 2)
	state.diplomacy.make_peace(1, 2, 10)
	# Player 1 pays for something, and was paid for it.
	state.diplomacy.add_agreement(Agreement.new(Agreement.GOLD_PER_TURN, 1, 2, 2, 30, true))
	main.call("_refresh")
	var screen: DiplomacyScreen = main.get_node("Hud/Diplomacy")
	screen.open_for(main.get("_view"), 1, 2)

	var buttons: Array[Node] = screen.find_children("*", "Button", true, false).filter(
		func(button: Button) -> bool:
			return not button.is_queued_for_deletion() and button.text in ["Declare war", "End"]
	)
	var text: String = "\n".join(screen.find_children("*", "Label", true, false).map(
		func(label: Label) -> String: return label.text
	))

	assert_eq(buttons.size(), 2)
	for button: Button in buttons:
		assert_true(button.visible and button.disabled, button.text)
	assert_string_contains(text, "War cannot be declared for 10 more turns")
	assert_string_contains(text, "They paid for this, so only they can end it")
	assert_string_contains(text, "30 turns left")


## War, then a peace treaty between Ada and Bo.
func _make_peace() -> void:
	assert_eq(_declare(_a, _b), "")
	_agree([PeaceItem.new()], [PeaceItem.new()])


## A deal Ada offers Bo, who accepts it.
func _agree(gives: Array, asks: Array) -> void:
	var given: Array[DealItem] = []
	given.assign(gives)
	var asked: Array[DealItem] = []
	asked.assign(asks)
	assert_eq(_simulation.submit(OfferDealCommand.create(_a, _b, given, asked)).error, "")
	var offer: int = _state.diplomacy.offer_between(_a, _b).id
	assert_eq(_simulation.submit(AnswerDealCommand.create(_b, _a, offer, true)).error, "")


func _declare(player: int, target: int) -> String:
	return _simulation.submit(DeclareWarCommand.create(player, target)).error


func _cancel(player: int, target: int, kind: String, giver: int) -> String:
	return _simulation.submit(CancelAgreementCommand.create(player, target, kind, giver)).error


func _next_turn() -> void:
	var turn: int = _state.turn
	# Bounded, so that a game that has ended cannot hang the test.
	for i: int in 3:
		for player: int in [_a, _b, _c]:
			if _state.turn == turn and _state.turns.can_act(player):
				TestTurns.end(_simulation, player)
	assert_eq(_state.turn, turn + 1, "the turn passed")
