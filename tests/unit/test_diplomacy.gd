extends GutTest
## Meeting other players, and war and peace between those who have met.

const MAIN_SCENE: PackedScene = preload("res://src/ui/main.tscn")
const SETTINGS_PATH: String = "user://test_diplomacy.cfg"
const DIR: String = "user://test_diplomacy_saves"

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _a: int
var _b: int
var _c: int


func before_all() -> void:
	_rules = TestRules.load()


func before_each() -> void:
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G G G G G G G G G G G G G")
	var map_text: String = JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	})
	_state = GameState.new(1)
	_state.map = MapLoader.parse(map_text, _rules.terrain).map
	_a = _state.add_player("Ada").id
	_b = _state.add_player("Bo").id
	_c = _state.add_player("Cy").id
	_simulation = null


func after_all() -> void:
	DirAccess.remove_absolute(SETTINGS_PATH)
	DirAccess.remove_absolute(SaveGame.path_for(DIR, "one"))


func test_nobody_has_met_at_the_start() -> void:
	_add("warrior", _a, _at(2, 4))
	_add("warrior", _b, _at(12, 4))
	_add("warrior", _c, _at(21, 4))
	_start()
	for pair: Array in [[_a, _b], [_a, _c], [_b, _c]]:
		assert_false(_state.diplomacy.has_met(pair[0], pair[1]))


func test_a_unit_coming_into_sight_meets_and_both_are_told() -> void:
	var mover: Unit = _add("warrior", _a, _at(2, 4))
	_add("warrior", _b, _at(6, 4))
	_start()

	var result: CommandResult = _simulation.submit(
		MoveUnitCommand.create(_a, mover.id, _at(4, 4))
	)

	assert_eq(result.error, "")
	assert_true(_state.diplomacy.has_met(_a, _b))
	assert_true(_state.diplomacy.has_met(_b, _a))
	var told: Dictionary = {}
	for event: GameEvent in result.events:
		if event.type == "players_met":
			told[event.audience] = event.data["other_id"]
	assert_eq(told, {_a: _b, _b: _a})


func test_a_city_in_sight_is_enough_and_meeting_is_permanent() -> void:
	var scout: Unit = _add("warrior", _a, _at(5, 4))
	CityRules.found(_state, _rules, _b, _at(7, 4))
	_start()
	assert_true(_state.diplomacy.has_met(_a, _b))

	scout.position = _at(20, 4)
	_end(_c)

	assert_true(_state.diplomacy.has_met(_a, _b))


func test_war_cannot_be_declared_on_a_player_not_met() -> void:
	_add("warrior", _a, _at(2, 4))
	_add("warrior", _b, _at(12, 4))
	_start()
	assert_eq(
		_simulation.submit(DeclareWarCommand.create(_a, _b)).error,
		"You have not met that player"
	)
	assert_false(_state.diplomacy.at_war(_a, _b))


func test_peace_is_offered_by_one_side_and_accepted_by_the_other() -> void:
	_war_between_neighbours()

	assert_eq(_peace(_a, _b), "")
	assert_true(_state.diplomacy.at_war(_a, _b), "an offer alone changes nothing")
	assert_true(_state.diplomacy.has_offered(_a, _b))

	assert_eq(_peace(_b, _a), "")
	assert_false(_state.diplomacy.at_war(_a, _b))
	assert_false(_state.diplomacy.has_offered(_a, _b))


func test_peace_needs_a_war() -> void:
	_add("warrior", _a, _at(2, 4))
	_add("warrior", _b, _at(4, 4))
	_start()
	assert_eq(_peace(_a, _b), "You are not at war")


func test_attacking_withdraws_any_offer_between_the_two() -> void:
	var units: Array[Unit] = _war_between_neighbours()
	_peace(_a, _b)

	var result: CommandResult = _simulation.submit(
		AttackCommand.create(_b, units[1].id, units[0].position)
	)

	assert_eq(result.error, "")
	assert_false(_state.diplomacy.has_offered(_a, _b))
	assert_eq(_peace(_b, _a), "")
	assert_true(_state.diplomacy.at_war(_a, _b), "B has only made an offer of its own")


func test_peace_changes_the_turn_order_from_the_next_turn() -> void:
	_war_between_neighbours()
	_next_turn()
	_peace(_a, _b)
	_end(_a)
	_peace(_b, _a)
	assert_false(_state.diplomacy.at_war(_a, _b))
	_end(_b)
	_end(_c)
	assert_true(_state.turns.can_act(_a))
	assert_true(_state.turns.can_act(_b))


func test_a_view_does_not_reveal_unmet_players_or_their_wars() -> void:
	_add("warrior", _a, _at(2, 4))
	_add("warrior", _b, _at(14, 4))
	_add("warrior", _c, _at(16, 4))
	_start()
	_simulation.submit(DeclareWarCommand.create(_b, _c))

	var view: GameState = _view(_a)

	assert_eq(view.players.keys(), [_a])
	var data: String = JSON.stringify(view.to_dict())
	assert_false(data.contains("Bo"), "no name")
	assert_false(data.contains("Cy"), "no name")
	assert_eq(view.to_dict()["wars"], [])
	assert_eq(view.to_dict()["met"], [])
	assert_eq(view.to_dict()["turns"]["groups"], [])


func test_a_border_in_sight_shows_without_naming_or_meeting_its_owner() -> void:
	var city: City = CityRules.found(_state, _rules, _b, _at(7, 4))
	# Sees the city's eastern tiles, but the city itself is out of range.
	_add("warrior", _a, city.position + Vector2i(3, 0))
	_start()

	var view: GameState = _view(_a)

	assert_false(_state.diplomacy.has_met(_a, _b))
	assert_eq(view.owner_of(city.position + Vector2i(1, 0)), _b)
	assert_eq(view.players[_b].name, "")
	assert_false(view.diplomacy.has_met(_a, _b))
	assert_false(JSON.stringify(view.to_dict()).contains("Bo"))


func test_news_of_unmet_players_is_not_sent() -> void:
	_add("warrior", _b, _at(14, 4))
	_add("warrior", _c, _at(16, 4))
	_add("warrior", _a, _at(2, 4))
	_start()

	var events: Array[GameEvent] = _simulation.submit(DeclareWarCommand.create(_b, _c)).events
	events.append_array(TestTurns.end(_simulation, _b).events)

	for event: GameEvent in events:
		assert_ne(event.audience, 0, event.type + " goes to everyone")
		assert_ne(event.audience, _a, event.type)


func test_waiting_for_an_unmet_player_does_not_name_them() -> void:
	# A is at war with B, and B with C, whom A has never seen.
	_add("warrior", _a, _at(12, 4))
	_add("warrior", _b, _at(14, 4))
	_add("warrior", _c, _at(16, 4))
	_start()
	assert_false(_state.diplomacy.has_met(_a, _c))
	_state.diplomacy.declare_war(_a, _b)
	_state.diplomacy.declare_war(_b, _c)
	_state.turns.start([[_c, _a, _b]] as Array[Array])

	assert_false(_view(_a).turns.can_act(_a))
	assert_false(_view(_a).players.has(_c))
	assert_eq(
		_simulation.submit(EndTurnCommand.create(_a)).error,
		"Waiting for another player to finish"
	)


func test_meetings_and_offers_are_saved() -> void:
	_war_between_neighbours()
	_peace(_a, _b)
	var path: String = SaveGame.path_for(DIR, "one")
	assert_eq(SaveGame.write(path, _state), "")

	var loaded: SaveGame.Result = SaveGame.read(path, _rules, GameTypes.entities())

	assert_eq(loaded.error, "")
	assert_true(loaded.state.diplomacy.has_met(_a, _b))
	assert_false(loaded.state.diplomacy.has_met(_a, _c))
	assert_true(loaded.state.diplomacy.has_offered(_a, _b))
	assert_false(loaded.state.diplomacy.has_offered(_b, _a))


func test_damaged_diplomacy_is_refused() -> void:
	_start()
	for change: Dictionary in [
		{"met": [[1, 99]]},
		{"met": "none"},
		{"offers": [[1, 2]]},
		{"agreements": [{"kind": "open_borders"}]},
	]:
		var data: Dictionary = _state.to_dict().merged(change, true)
		assert_null(GameState.from_dict(data, GameTypes.entities()), str(change))


func test_the_screen_declares_war_and_makes_peace() -> void:
	var main: Node = _open_game()
	var state: GameState = main.get("_session").get("_simulation").state
	var bar: TurnBar = main.get_node("Hud/TurnBar")
	var screen: DiplomacyScreen = main.get_node("Hud/Diplomacy")
	assert_null(_find_button(bar, "Player 2"), "not met yet")

	state.diplomacy.meet(1, 2)
	main.call("_refresh")
	assert_null(_find_button(bar, "Declare war"), "the turn bar no longer declares war")
	_find_button(bar, "Diplomacy").pressed.emit()
	_find_button(bar, "Player 2").pressed.emit()
	assert_true(screen.visible)
	assert_string_contains(_text(screen), "At peace")

	_find_button(screen, "Declare war").pressed.emit()
	assert_true(state.diplomacy.at_war(1, 2))
	assert_string_contains(_text(screen), "At war")

	_find_button(screen, "Trade").pressed.emit()
	var trade: TradeScreen = main.get_node("Hud/Trade")
	_find_button(trade, "Peace Treaty").pressed.emit()
	_find_button(trade, "Offer").pressed.emit()
	assert_true(state.diplomacy.has_offered(1, 2))


func test_clicking_the_city_of_a_met_player_opens_the_screen() -> void:
	var main: Node = _open_game()
	var state: GameState = main.get("_session").get("_simulation").state
	var viewer_unit: Unit = null
	for entity: SimEntity in state.entities.values():
		if entity.owner_id == 1:
			viewer_unit = entity as Unit
	var city: City = CityRules.found(state, _rules, 2, viewer_unit.position + Vector2i(2, 0))
	Visibility.reveal(state, _rules, 1)
	main.call("_refresh")

	(main.get_node("MapView") as MapView).city_label_clicked.emit(city.id)

	var screen: DiplomacyScreen = main.get_node("Hud/Diplomacy")
	assert_true(screen.visible)
	assert_string_contains(_text(screen), "Player 2")


func _open_game() -> Node:
	DirAccess.remove_absolute(SETTINGS_PATH)
	var main: Node = MAIN_SCENE.instantiate()
	main.set("settings_path", SETTINGS_PATH)
	main.set("data_dir", TestRules.DIR)
	main.set("mods_dir", "")
	add_child_autofree(main)
	main.start_game()
	main.get_node("Hud/Handover").dismiss()
	return main


## The first button not being removed whose text contains this, or null.
func _find_button(under: Node, text: String) -> Button:
	for button: Button in under.find_children("*", "Button", true, false):
		if not button.is_queued_for_deletion() and button.text.contains(text):
			return button
	return null


func _text(under: Node) -> String:
	return "\n".join(under.find_children("*", "Label", true, false).map(
		func(label: Label) -> String: return label.text
	))


## A and B at war with a warrior each, side by side.
func _war_between_neighbours() -> Array[Unit]:
	var mine: Unit = _add("warrior", _a, _at(4, 4))
	var theirs: Unit = _add("warrior", _b, Hex.neighbor(mine.position, 0))
	_add("warrior", _c, _at(21, 4))
	_start()
	assert_eq(_simulation.submit(DeclareWarCommand.create(_a, _b)).error, "")
	return [mine, theirs]


func _start() -> void:
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)


## Offers a peace treaty, or accepts the one the other player has offered.
func _peace(player: int, target: int) -> String:
	if _state.diplomacy.has_offered(target, player):
		var offer: int = _state.diplomacy.offer_between(player, target).id
		return _simulation.submit(AnswerDealCommand.create(player, target, offer, true)).error
	var treaty: Array[DealItem] = [PeaceItem.new()]
	var same: Array[DealItem] = [PeaceItem.new()]
	return _simulation.submit(OfferDealCommand.create(player, target, treaty, same)).error


func _end(player: int) -> void:
	assert_eq(TestTurns.end(_simulation, player).error, "")


func _next_turn() -> void:
	for player: int in [_a, _b, _c]:
		_end(player)


func _view(player: int) -> GameState:
	return LocalSession.new(_simulation, GameTypes.entities()).get_view(player)


func _add(type_id: String, owner: int, hex: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, hex)
	_state.add_entity(unit)
	return unit


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))
