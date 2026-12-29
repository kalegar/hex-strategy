extends GutTest
## AI seats: when they act, what they may see, and that their turns always end.

const ScriptedAi = preload("res://tests/support/scripted_ai.gd")
const MAIN_SCENE: PackedScene = preload("res://src/ui/main.tscn")
const SAVE_PATH: String = "user://test_ai_save.json"
const SETTINGS_PATH: String = "user://test_ai_settings.cfg"

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _session: LocalSession
## Events sent to each player, in order.
var _received: Dictionary[int, Array]
var _rejected: Array[String]


func before_each() -> void:
	_rules = TestRules.load()


func after_all() -> void:
	DirAccess.remove_absolute(SAVE_PATH)
	DirAccess.remove_absolute(SETTINGS_PATH)


## A game with these seats, true for each that is an AI, all of whom have met.
func _new_game(seats: Array[bool]) -> void:
	var rows: Array[String] = []
	for row: int in 6:
		rows.append("G G G G G G G G G G G G G G G G")
	var map_text: String = JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	})
	_state = GameState.new(7)
	_state.map = MapLoader.parse(map_text, _rules.terrain).map
	for i: int in seats.size():
		var player: PlayerState = _state.add_player("P%d" % (i + 1))
		player.ai = seats[i]
	for first: int in _state.players:
		for second: int in _state.players:
			if first < second:
				_state.diplomacy.meet(first, second)
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)
	_session = LocalSession.new(_simulation, GameTypes.entities())
	_received = {}
	_rejected = []
	_session.events_received.connect(
		func(player_id: int, events: Array[GameEvent]) -> void:
			if not _received.has(player_id):
				_received[player_id] = []
			_received[player_id].append_array(events)
	)
	_session.command_rejected.connect(
		func(_player_id: int, reason: String) -> void: _rejected.append(reason)
	)


func test_an_ai_seat_is_not_a_local_player() -> void:
	_new_game([false, true])
	assert_eq(_session.local_player_ids(), [1] as Array[int])
	assert_eq(_session.acting_player_ids(), [1] as Array[int])
	assert_null(_session.get_view(2), "the screen cannot ask for what the AI sees")
	_end(1)
	assert_false(_received.has(2))


func test_the_ai_plays_once_the_human_has_finished() -> void:
	_new_game([false, true])
	_unit(1, "warrior", Vector2i(1, 1)).order = Unit.Order.SKIP
	_unit(2, "warrior", Vector2i(10, 1))
	_end(1)
	assert_eq(_rejected, [] as Array[String])
	assert_eq(_state.turn, 2)
	assert_true(_state.turns.can_act(1))


func test_the_ai_decides_everything_its_turn_needs() -> void:
	_new_game([false, true])
	_add_technology()
	# So that the warrior has nowhere to go but the city.
	_rules.ai.explorers = 0
	var city: City = CityRules.found(_state, _rules, 2, Vector2i(10, 2))
	_unit(2, "warrior", Vector2i(10, 1))
	_unit(2, "worker", Vector2i(11, 1))
	_end(1)
	assert_eq(_state.turn, 2)
	var sent: Array = _commands_of(2)
	assert_has(sent, "set_production")
	assert_has(sent, "research")
	# The warrior is told to fortify, and the worker sets off to a tile.
	assert_eq(sent.count("set_order"), 1)
	assert_eq(sent.back(), "end_turn")
	assert_false(city.queue.is_empty())
	assert_false(_state.players[2].research_queue.is_empty())
	_end(1)
	assert_eq(_commands_of(2).count("build"), 1)


func test_the_ai_keeps_playing_turn_after_turn() -> void:
	_new_game([false, true])
	CityRules.found(_state, _rules, 2, Vector2i(10, 2))
	for i: int in 40:
		# A turn cannot end on an offer left unanswered.
		for offer: Deal in Orders.waiting_offers(_state, 1):
			_session.submit(AnswerDealCommand.create(1, offer.from, offer.id, false))
		_end(1)
	assert_eq(_state.turn, 41)


func test_the_ai_waits_for_every_human() -> void:
	_new_game([true, false, false])
	assert_eq(_state.turns.waiting_for(1), 2)
	assert_eq(_session.acting_player_ids(), [2, 3] as Array[int], "humans play at once")
	assert_string_contains(
		_simulation.submit(EndTurnCommand.create(1)).error, "Waiting for"
	)
	_end(3)
	assert_eq(_commands_of(1), [], "one human is still playing")
	_end(2)
	assert_eq(_state.turn, 2)
	assert_eq(_logged_players(), [3, 2, 1])


func test_the_ai_moves_after_the_humans_at_war_too() -> void:
	_new_game([true, false])
	_state.diplomacy.declare_war(1, 2)
	_end(2)
	assert_eq(_state.turn, 2, "the AI has the lower ID but still went second")
	assert_eq(_logged_players(), [2, 1])
	assert_true(_state.turns.can_act(2), "and the human is first again")


func test_humans_at_war_still_alternate() -> void:
	_new_game([false, true, false])
	_state.diplomacy.declare_war(1, 2)
	_state.diplomacy.declare_war(2, 3)
	_end(1)
	_end(3)
	assert_eq(_state.turn, 2)
	assert_true(_state.turns.can_act(1))
	assert_eq(_state.turns.waiting_for(3), 1, "a war chain through the AI still counts")


func test_ai_players_act_one_at_a_time_in_player_order() -> void:
	_new_game([false, true, true])
	assert_eq(_state.turns.waiting_for(2), 1)
	_state.turns.finish(1)
	assert_true(_state.turns.can_act(2))
	assert_eq(_state.turns.waiting_for(3), 2)


func test_an_eliminated_human_does_not_hold_up_the_ai() -> void:
	_new_game([false, false, true])
	_state.players[1].eliminated = true
	_end(2)
	assert_eq(_state.turn, 2)


func test_a_poor_offer_is_turned_down_at_once() -> void:
	_new_game([false, true])
	_state.players[1].gold = 50
	_state.players[2].gold = 50
	_offer(1, 2, [] as Array[DealItem], [GoldItem.new(10)])
	assert_null(_state.diplomacy.offer_between(1, 2))
	assert_eq(_state.turn, 1)
	assert_true(_state.turns.can_act(1), "still the human's turn")
	assert_has(_event_types(1), "deal_rejected")
	assert_eq([_state.players[1].gold, _state.players[2].gold], [50, 50])


func test_plain_peace_is_accepted_at_once_though_the_ai_is_waiting() -> void:
	_new_game([false, true])
	_state.diplomacy.declare_war(1, 2)
	_offer(1, 2, [PeaceItem.new()] as Array[DealItem], [PeaceItem.new()] as Array[DealItem])
	assert_eq(_rejected, [] as Array[String])
	assert_false(_state.diplomacy.at_war(1, 2))
	assert_has(_event_types(1), "deal_accepted")
	assert_true(_state.turns.can_act(1))


func test_peace_that_would_cost_the_ai_is_turned_down() -> void:
	_new_game([false, true])
	_state.diplomacy.declare_war(1, 2)
	_state.players[2].gold = 50
	_offer(
		1, 2, [PeaceItem.new()] as Array[DealItem], [PeaceItem.new(), GoldItem.new()] as Array[DealItem]
	)
	assert_true(_state.diplomacy.at_war(1, 2))
	assert_null(_state.diplomacy.offer_between(1, 2))


func test_only_answering_a_deal_is_allowed_out_of_turn() -> void:
	_new_game([false, true])
	var unit: Unit = _unit(2, "warrior", Vector2i(10, 1))
	var result: CommandResult = _simulation.submit(
		SetOrderCommand.create(2, unit.id, Unit.Order.SKIP)
	)
	assert_string_contains(result.error, "Waiting for")


func test_a_human_cannot_answer_out_of_turn() -> void:
	_new_game([false, false])
	_state.diplomacy.declare_war(1, 2)
	_end(1)
	_end(2)
	var offer: OfferDealCommand = OfferDealCommand.create(
		1, 2, [PeaceItem.new()] as Array[DealItem], [PeaceItem.new()] as Array[DealItem]
	)
	_session.submit(offer)
	var id: int = _state.diplomacy.offer_between(1, 2).id
	_session.submit(AnswerDealCommand.create(2, 1, id, true))
	assert_eq(_rejected.size(), 1)
	assert_true(_state.diplomacy.at_war(1, 2))


func test_an_offer_from_the_ai_waits_for_the_human() -> void:
	_new_game([false, true])
	var ai: ScriptedAi = ScriptedAi.new()
	ai.script_commands = func(view: GameState, player_id: int) -> Array:
		if view.turn > 1 or view.diplomacy.offer_between(player_id, 1) != null:
			return []
		return [OfferDealCommand.create(player_id, 1, [GoldItem.new()] as Array[DealItem], [])]
	_session.ai = ai
	_state.players[2].gold = 30
	_end(1)
	assert_eq(_state.turn, 2)
	var offer: Deal = _state.diplomacy.offer_between(1, 2)
	assert_not_null(offer)
	_session.submit(AnswerDealCommand.create(1, 2, offer.id, true))
	assert_eq(_rejected, [] as Array[String])
	assert_null(_state.diplomacy.offer_between(1, 2))


func test_refused_commands_cannot_stall_the_game() -> void:
	_new_game([false, true])
	_unit(2, "warrior", Vector2i(10, 1))
	var ai: ScriptedAi = ScriptedAi.new()
	ai.only_scripted = true
	ai.script_commands = func(_view: GameState, player_id: int) -> Array:
		return [SetOrderCommand.create(player_id, 999, Unit.Order.SKIP)]
	_session.ai = ai
	_end(1)
	assert_eq(_state.turn, 2)
	assert_eq(_rejected, [] as Array[String], "the player is not told of the AI's mistakes")
	assert_push_warning("could not finish its turn")


func test_an_ai_that_keeps_busy_cannot_stall_the_game() -> void:
	_new_game([false, true])
	var city: City = CityRules.found(_state, _rules, 2, Vector2i(10, 2))
	var ai: ScriptedAi = ScriptedAi.new()
	ai.only_scripted = true
	ai.script_commands = func(_view: GameState, player_id: int) -> Array:
		return [SetProductionCommand.create(player_id, city.id, ["warrior"] as Array[String])]
	_session.ai = ai
	_end(1)
	assert_eq(_state.turn, 2)
	assert_push_warning("could not finish its turn")


func test_the_same_seed_gives_the_same_ai_actions() -> void:
	assert_eq(_play_two_ais(10), _play_two_ais(10))


func test_two_ais_play_many_turns() -> void:
	_play_two_ais(60)
	assert_eq(_state.turn, 61)


func test_a_new_game_can_have_ai_seats() -> void:
	var game: GameSetup.Result = GameSetup.new_local_game(
		_rules.setup.map_path, ["A", "B"] as Array[String], 3, _rules, [2] as Array[int]
	)
	assert_not_null(game.session, game.error)
	assert_eq(game.session.local_player_ids(), [1] as Array[int])


func test_a_save_remembers_which_seats_are_ai() -> void:
	_new_game([false, true])
	assert_eq(_session.save_game(SAVE_PATH), "")
	var loaded: GameSetup.Result = GameSetup.load_local_game(SAVE_PATH, _rules)
	assert_not_null(loaded.session, loaded.error)
	assert_eq(loaded.session.local_player_ids(), [1] as Array[int])


func test_an_older_save_loads_as_all_human() -> void:
	_new_game([false, false])
	var data: Dictionary = _state.to_dict()
	for player: Dictionary in data["players"]:
		player.erase("ai")
	var state: GameState = GameState.from_dict(data, GameTypes.entities())
	assert_not_null(state)
	assert_false(state.players[2].ai)


func test_the_screen_stays_with_the_human() -> void:
	var main: Node = _main_against_ai()
	var handover: HandoverScreen = main.get_node("Hud/Handover")
	handover.dismiss()
	TestTurns.press_end(main)
	await _turn_two(main)
	assert_eq(main.get("_session").get("_simulation").state.turn, 2)
	assert_false(handover.visible)
	assert_eq(main.get("_viewer_id"), 1)


func test_the_human_is_shown_the_answer_to_an_offer() -> void:
	var main: Node = _main_against_ai()
	(main.get_node("Hud/Handover") as HandoverScreen).dismiss()
	var state: GameState = main.get("_session").get("_simulation").state
	state.diplomacy.meet(1, 2)
	state.players[2].gold = 10
	main.call("_offer_deal", 2, [] as Array[DealItem], [GoldItem.new()] as Array[DealItem])
	assert_string_contains((main.get_node("Hud/Error") as Label).text, "turned down your offer")


func test_news_of_the_ai_turn_is_not_lost() -> void:
	var main: Node = _main_against_ai()
	(main.get_node("Hud/Handover") as HandoverScreen).dismiss()
	var session: LocalSession = main.get("_session")
	var state: GameState = session.get("_simulation").state
	state.diplomacy.meet(1, 2)
	var ai: ScriptedAi = ScriptedAi.new()
	ai.script_commands = func(view: GameState, player_id: int) -> Array:
		if view.diplomacy.at_war(player_id, 1):
			return []
		return [DeclareWarCommand.create(player_id, 1)]
	session.ai = ai
	TestTurns.press_end(main)
	await _turn_two(main)
	assert_string_contains((main.get_node("Hud/Error") as Label).text, "declared war on you")


func _main_against_ai() -> Node:
	var main: Node = MAIN_SCENE.instantiate()
	DirAccess.remove_absolute(SETTINGS_PATH)
	main.set("settings_path", SETTINGS_PATH)
	main.set("data_dir", TestRules.DIR)
	main.set("mods_dir", "")
	add_child_autofree(main)
	main.call("start_game", ["Ada", "Bot"] as Array[String], [2] as Array[int])
	return main


func _turn_two(main: Node) -> void:
	var state: GameState = main.get("_session").get("_simulation").state
	await wait_until(func() -> bool: return state.turn == 2, 5.0)


## Two AIs, each with a city and units, for this many turns. Returns what they did.
func _play_two_ais(turns: int) -> Array[Dictionary]:
	_new_game([true, true])
	for entry: Array in [[1, Vector2i(2, 2)], [2, Vector2i(12, 2)]]:
		var owner: int = entry[0]
		var hex: Vector2i = entry[1]
		CityRules.found(_state, _rules, owner, hex)
		_unit(owner, "warrior", hex + Vector2i(1, 0))
	for i: int in turns:
		_session.play_ai_turn()
	return _simulation.command_log


## The test definitions have none of their own.
func _add_technology() -> void:
	var technology: TechnologyType = TechnologyType.new()
	technology.id = "lore"
	technology.name = "Lore"
	technology.cost = 20
	_rules.technologies[technology.id] = technology


func _unit(owner: int, type_id: String, hex: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, hex)
	_state.add_entity(unit)
	return unit


func _end(player_id: int) -> void:
	_session.submit(EndTurnCommand.create(player_id))


func _offer(from: int, to: int, gives: Array[DealItem], asks: Array) -> void:
	for item: DealItem in gives:
		if item is GoldItem:
			(item as GoldItem).amount = 10
	var asked: Array[DealItem] = []
	asked.assign(asks)
	_session.submit(OfferDealCommand.create(from, to, gives, asked))
	assert_eq(_rejected, [] as Array[String])


func _commands_of(player_id: int) -> Array:
	return _simulation.command_log.filter(
		func(entry: Dictionary) -> bool: return entry["player_id"] == player_id
	).map(func(entry: Dictionary) -> String: return entry["type"])


func _logged_players() -> Array:
	return _simulation.command_log.map(
		func(entry: Dictionary) -> int: return entry["player_id"]
	)


func _event_types(player_id: int) -> Array:
	return _received.get(player_id, []).map(func(event: GameEvent) -> String: return event.type)
