extends GutTest
## Playing against the computer on the main screen.

const ScriptedAi = preload("res://tests/support/scripted_ai.gd")
const MAIN_SCENE: PackedScene = preload("res://src/ui/main.tscn")
const DIR: String = "user://test_ai_game_saves"
const SETTINGS_PATH: String = "user://test_ai_game_settings.cfg"
const VERSUS: String = "New game against the computer"

var _main: Node


func before_each() -> void:
	DirAccess.remove_absolute(SETTINGS_PATH)
	_main = MAIN_SCENE.instantiate()
	_main.set("settings_path", SETTINGS_PATH)
	_main.set("saves_dir", DIR)
	_main.set("data_dir", TestRules.DIR)
	_main.set("mods_dir", "")
	add_child_autofree(_main)


func after_all() -> void:
	DirAccess.remove_absolute(SETTINGS_PATH)
	DirAccess.remove_absolute(SaveGame.path_for(DIR, "mid"))
	DirAccess.remove_absolute(DIR)


func test_the_start_screen_offers_a_computer_opponent() -> void:
	_button(_main.get_node("Hud/Start"), VERSUS).pressed.emit()
	_button(_main.get_node("Hud/Setup"), "Start game").pressed.emit()
	assert_false((_main.get_node("Hud/Start") as StartScreen).visible)
	assert_false(_state().players[1].ai)
	assert_true(_state().players[2].ai)
	assert_eq(_state().players[1].name, "Player 1")
	assert_eq(_state().players[2].name, "Computer")


func test_names_entered_are_used_against_the_computer() -> void:
	var edits: Array[Node] = _main.get_node("Hud/Start").find_children("*", "LineEdit", true, false)
	(edits[0] as LineEdit).text = "Ada"
	(edits[1] as LineEdit).text = "Deep"
	_button(_main.get_node("Hud/Start"), VERSUS).pressed.emit()
	_button(_main.get_node("Hud/Setup"), "Start game").pressed.emit()
	assert_eq(_state().players[1].name, "Ada")
	assert_eq(_state().players[2].name, "Deep")


func test_the_two_player_game_is_still_between_humans() -> void:
	_button(_main.get_node("Hud/Start"), "New two-player game").pressed.emit()
	_button(_main.get_node("Hud/Setup"), "Start game").pressed.emit()
	assert_false(_state().players[2].ai)
	assert_true(_handover().visible)


func test_nobody_is_asked_to_pass_the_device() -> void:
	_start()
	assert_false(_handover().visible)
	assert_not_null(_main.get("_selection").selected_unit(), "the first turn begins at once")


func test_the_screen_shows_that_the_computer_is_playing() -> void:
	_start()
	TestTurns.press_end(_main)
	assert_eq(_state().turn, 1, "the computer has not played within the key press")
	var button: Button = _button(_bar(), "Waiting for the computer…")
	assert_not_null(button)
	if button == null:
		return
	assert_true(button.disabled)
	await _computer_is_done()
	assert_eq(_state().turn, 2)
	assert_false(button.disabled)
	assert_ne(button.text, "Waiting for the computer…")


func test_keys_do_nothing_while_the_computer_plays() -> void:
	_start()
	TestTurns.press_end(_main)
	_bar().end_turn_pressed.emit()
	assert_eq((_main.get_node("Hud/Error") as Label).text, "")


func test_the_computer_plays_in_the_3d_view() -> void:
	(_main.get("_settings") as UserSettings).set_on(UserSettings.VIEW_3D, true)
	_start()
	TestTurns.press_end(_main)
	assert_not_null(_button(_bar(), "Waiting for the computer…"))
	await _computer_is_done()
	assert_eq(_state().turn, 2)


func test_a_game_saved_while_the_computer_plays_carries_on() -> void:
	_start()
	TestTurns.press_end(_main)
	_main.call("save_game", "mid")
	await _computer_is_done()
	_main.call("load_game", "mid")
	assert_eq(_state().turn, 1)
	assert_true(_state().players[2].ai)
	assert_false(_handover().visible)
	await _computer_is_done()
	assert_eq(_state().turn, 2)


func test_beating_the_computer_is_announced() -> void:
	_start()
	var city: City = _only_a_city(2, Vector2i(6, 3))
	var warrior: Unit = _warrior(1, city.position - Vector2i(1, 0))
	_state().diplomacy.meet(1, 2)
	var session: LocalSession = _main.get("_session")
	session.submit(DeclareWarCommand.create(1, 2))
	session.submit(AttackCommand.create(1, warrior.id, city.position))
	assert_has(_outcome_texts(), "Ada wins")


func test_losing_to_the_computer_is_announced() -> void:
	_start()
	var city: City = _only_a_city(1, Vector2i(6, 3))
	city.queue.append("warrior")
	# At war first, or the warrior would be put out of the city's borders.
	_state().diplomacy.declare_war(1, 2)
	var warrior: Unit = _warrior(2, city.position - Vector2i(1, 0))
	var ai: ScriptedAi = ScriptedAi.new()
	ai.script_commands = func(_view: GameState, player_id: int) -> Array:
		return [AttackCommand.create(player_id, warrior.id, city.position)]
	(_main.get("_session") as LocalSession).ai = ai
	_main.call("_refresh")
	TestTurns.press_end(_main)
	await wait_until(func() -> bool: return _state().winner != 0, 5.0)
	assert_has(_outcome_texts(), "Computer wins")


func test_a_paced_session_plays_the_ai_a_step_at_a_time() -> void:
	var session: LocalSession = _session_against_ai()
	session.paced = true
	var simulation: Simulation = session.get("_simulation")
	assert_false(session.is_ai_playing())
	TestTurns.skip_units(simulation.state, 1)
	session.submit(EndTurnCommand.create(1))
	assert_true(session.is_ai_playing())
	var sent: int = simulation.command_log.size()
	session.advance(0)
	assert_eq(simulation.command_log.size(), sent + 1)
	for i: int in 20:
		session.advance(0)
	assert_false(session.is_ai_playing())
	assert_eq(simulation.state.turn, 2)


func test_a_paced_session_still_answers_offers_at_once() -> void:
	var session: LocalSession = _session_against_ai()
	session.paced = true
	var state: GameState = (session.get("_simulation") as Simulation).state
	state.diplomacy.meet(1, 2)
	state.players[1].gold = 10
	session.submit(
		OfferDealCommand.create(1, 2, [GoldItem.new()] as Array[DealItem], [] as Array[DealItem])
	)
	assert_null(state.diplomacy.offer_between(1, 2))


func _session_against_ai() -> LocalSession:
	var rules: Ruleset = TestRules.load()
	return GameSetup.new_local_game(
		rules.setup.map_path, ["A", "B"] as Array[String], 3, rules, [2] as Array[int]
	).session


func _start() -> void:
	_main.call("start_game", ["Ada", "Computer"] as Array[String], [2] as Array[int])


func _computer_is_done() -> void:
	await wait_until(
		func() -> bool: return not (_main.get("_session") as LocalSession).is_ai_playing(), 5.0
	)


## Takes away the player's units and gives them a capital about to fall.
func _only_a_city(owner: int, hex: Vector2i) -> City:
	var state: GameState = _state()
	for entity: SimEntity in state.entities.values():
		if entity.owner_id == owner:
			state.remove_entity(entity.id)
	var city: City = CityRules.found(state, _main.get("_rules"), owner, Hex.from_offset(hex))
	city.health = 1
	return city


func _warrior(owner: int, hex: Vector2i) -> Unit:
	var rules: Ruleset = _main.get("_rules")
	for other: Unit in _state().units_at(hex):
		_state().remove_entity(other.id)
	var unit: Unit = Unit.create(rules.units["warrior"], owner, hex)
	_state().add_entity(unit)
	return unit


func _state() -> GameState:
	return (_main.get("_session") as LocalSession).get("_simulation").state


func _bar() -> TurnBar:
	return _main.get_node("Hud/TurnBar")


func _handover() -> HandoverScreen:
	return _main.get_node("Hud/Handover")


func _outcome_texts() -> Array:
	var outcome: OutcomeScreen = _main.get_node("Hud/Outcome")
	assert_true(outcome.visible)
	return outcome.find_children("*", "Label", true, false).map(
		func(label: Label) -> String: return label.text
	)


func _button(within: Node, text: String) -> Button:
	for button: Button in within.find_children("*", "Button", true, false):
		if button.text == text:
			return button
	return null
