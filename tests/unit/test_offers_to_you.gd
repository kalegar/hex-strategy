extends GutTest
## Trade offers come to the player, and need an answer before the turn ends (#196).

const MAIN_SCENE: PackedScene = preload("res://src/ui/main.tscn")
const SETTINGS_PATH: String = "user://test_offers.cfg"
const SAVES_DIR: String = "user://test_offers_saves"
const THREE_SEATS: String = "user://test_offers_map.json"

var _main: Node
var _trade: TradeScreen
var _diplomacy: DiplomacyScreen


## An AI that makes player 1 a gift on its first turn, to be found on the next.
class GivingAi:
	extends AiPlayer

	func commands(view: GameState, shared: Ruleset, player_id: int) -> Array[Command]:
		if view.turn == 1 and view.diplomacy.has_met(player_id, 1) \
				and view.diplomacy.offer_between(player_id, 1) == null \
				and not _made.has(player_id):
			_made[player_id] = true
			var gives: Array[DealItem] = [GoldItem.new()]
			var asks: Array[DealItem] = []
			var offer: Array[Command] = [OfferDealCommand.create(player_id, 1, gives, asks)]
			return offer
		return super.commands(view, shared, player_id)

	var _made: Dictionary[int, bool] = {}


func before_each() -> void:
	DirAccess.remove_absolute(SETTINGS_PATH)
	_main = MAIN_SCENE.instantiate()
	_main.set("settings_path", SETTINGS_PATH)
	_main.set("saves_dir", SAVES_DIR)
	_main.set("data_dir", TestRules.DIR)
	_main.set("mods_dir", "")
	add_child_autofree(_main)
	_trade = _main.get_node("Hud/Trade")
	_diplomacy = _main.get_node("Hud/Diplomacy")


func after_all() -> void:
	DirAccess.remove_absolute(SETTINGS_PATH)
	DirAccess.remove_absolute(SaveGame.path_for(SAVES_DIR, "offer"))
	DirAccess.remove_absolute(THREE_SEATS)


func test_an_ai_offer_opens_the_trade_screen_on_the_humans_turn() -> void:
	await _ai_offers([2])
	assert_true(_trade.visible)
	assert_eq(_trade.other_id, 2)
	assert_eq(_trade.draft_of(false).size(), 1, "loaded with what is offered")
	assert_not_null(_button(_trade, "Accept"))


func test_several_ai_offers_are_shown_one_after_another() -> void:
	await _ai_offers([2, 3])
	assert_eq(_trade.other_id, 2)
	await _press(_trade, "Accept")
	assert_true(_trade.visible)
	assert_eq(_trade.other_id, 3)
	assert_false(_diplomacy.visible)
	await _press(_trade, "Reject")
	assert_false(_trade.visible)
	assert_false(_diplomacy.visible)
	assert_null(_state().diplomacy.offer_between(1, 2))
	assert_null(_state().diplomacy.offer_between(1, 3))


func test_a_counter_offer_is_answered_at_once_before_the_next_offer() -> void:
	await _ai_offers([2, 3])
	var box: SpinBox = _trade.side(false).find_children("*", "SpinBox", true, false)[0]
	box.value = 500
	await _press(_trade, "Send counter-offer")
	assert_eq(_state().turn, 2)
	assert_eq(_trade.other_id, 2, "the answer is shown first")
	assert_not_null(_label(_trade, "turned down your offer"))
	assert_null(_state().diplomacy.offer_between(1, 2))
	await _press(_trade, "Close")
	assert_true(_trade.visible)
	assert_eq(_trade.other_id, 3)


func test_closing_leaves_the_offer_with_a_button_to_come_back_to_it() -> void:
	await _ai_offers([2])
	await _press(_trade, "Close")
	assert_false(_trade.visible, "it does not spring back")
	assert_true(_state().diplomacy.has_offered(2, 1))
	await _press(_offers(), "View offer")
	assert_true(_trade.visible)
	assert_false(_diplomacy.visible)
	assert_eq(_trade.other_id, 2)


func test_closing_one_of_several_shows_the_next() -> void:
	await _ai_offers([2, 3])
	await _press(_trade, "Close")
	assert_true(_trade.visible)
	assert_eq(_trade.other_id, 3)


func test_end_turn_goes_to_the_offer_until_it_is_answered() -> void:
	await _ai_offers([2])
	await _press(_trade, "Close")
	TestTurns.skip_all(_main)
	await _press(_trade, "Close")
	_bar().end_turn_pressed.emit()
	await wait_process_frames(2)
	assert_eq(_state().turn, 2)
	assert_true(_trade.visible)
	assert_eq(_trade.other_id, 2)
	await _press(_trade, "Reject")
	assert_null(_button(_offers(), "View offer"))
	TestTurns.press_end(_main)
	await wait_until(func() -> bool: return _state().turn == 3, 5.0)
	assert_eq(_state().turn, 3)


func test_a_human_offer_does_not_pop_up_and_its_button_opens_it() -> void:
	await _human_offers()
	assert_false(_trade.visible)
	assert_not_null(_label(_offers(), "Player 1"))
	assert_eq((_bar().find_children("*", "Button", true, false).filter(
		func(button: Button) -> bool: return button.text.begins_with("Diplomacy")
	)[0] as Button).text, "Diplomacy")
	await _press(_offers(), "View offer")
	assert_true(_trade.visible)
	assert_false(_diplomacy.visible)
	assert_eq(_trade.draft_of(false).size(), 1)
	await _press(_trade, "Accept")
	assert_false(_trade.visible)
	assert_false(_diplomacy.visible, "straight back to the map")
	assert_null(_button(_offers(), "View offer"))


func test_the_turn_cannot_end_on_an_unanswered_offer() -> void:
	await _human_offers()
	TestTurns.skip_units(_state(), 2)
	var error: String = EndTurnCommand.create(2).validate(_state(), _rules())
	assert_string_contains(error, "offer")


func test_every_way_an_offer_ends_releases_the_turn() -> void:
	await _human_offers()
	TestTurns.skip_units(_state(), 2)
	var state: GameState = _state()
	var offer: Deal = state.diplomacy.offer_between(1, 2)
	var endings: Dictionary[String, Callable] = {
		"accepted": func() -> void:
			AnswerDealCommand.create(2, 1, offer.id, true).apply(state, _rules()),
		"rejected": func() -> void:
			AnswerDealCommand.create(2, 1, offer.id, false).apply(state, _rules()),
		"countered": func() -> void:
			var gives: Array[DealItem] = [GoldItem.new()]
			var asks: Array[DealItem] = []
			OfferDealCommand.create(2, 1, gives, asks).apply(state, _rules()),
		"withdrawn": func() -> void:
			AnswerDealCommand.create(1, 2, offer.id, false).apply(state, _rules()),
		"ended by war": func() -> void: state.diplomacy.declare_war(1, 2),
	}
	for ending: String in endings:
		state.diplomacy.set_offer(offer)
		offer = state.diplomacy.offer_between(1, 2)
		assert_ne(EndTurnCommand.create(2).validate(state, _rules()), "", ending)
		endings[ending].call()
		assert_eq(EndTurnCommand.create(2).validate(state, _rules()), "", ending)


func test_a_waiting_offer_survives_saving_and_loading() -> void:
	await _ai_offers([2])
	_main.save_game("offer")
	await _press(_trade, "Close")
	_main.load_game("offer")
	await wait_process_frames(2)
	assert_true(_trade.visible)
	assert_not_null(_button(_offers(), "View offer"))
	TestTurns.skip_units(_state(), 1)
	assert_string_contains(EndTurnCommand.create(1).validate(_state(), _rules()), "offer")


func test_it_is_the_same_in_the_3d_view() -> void:
	(_main.get("_settings") as UserSettings).set_on(UserSettings.VIEW_3D, true)
	await _ai_offers([2])
	assert_true(_trade.visible)
	await _press(_trade, "Close")
	assert_not_null(_button(_offers(), "View offer"))


func test_messages_are_listed_one_to_a_line() -> void:
	_main.start_game()
	_main.get_node("Hud/Handover").dismiss()
	_state().diplomacy.meet(1, 2)
	_main.call("_refresh")
	var events: Array[GameEvent] = [
		GameEvent.new("players_met", {"other_id": 2}, 1),
		GameEvent.new("agreement_cancelled", {"player_id": 2, "target_id": 1}, 1),
	]
	_main.call("_on_events_received", 1, events)
	assert_eq((_main.get_node("Hud/Error") as Label).text.split("\n"), PackedStringArray(
		["You have met Player 2", "Player 2 ended an agreement with you"]
	))


## A game with these seats played by the computer, taken to the human's second
## turn, with an offer from each of them waiting.
func _ai_offers(seats: Array[int]) -> void:
	var names: Array[String] = ["Ada", "Bo"]
	if seats.size() > 1:
		names.append("Cy")
	if names.size() > 2:
		_use_a_map_for_three()
	_main.start_game(names, seats)
	_main.get("_session").ai = GivingAi.new()
	for seat: int in seats:
		_state().diplomacy.meet(1, seat)
		_state().players[seat].gold = 10
	_main.call("_refresh")
	TestTurns.press_end(_main)
	await wait_until(func() -> bool:
		return _state().turn == 2 and not _main.get("_session").is_ai_playing(), 5.0)
	await wait_process_frames(2)


## The test maps seat two, so a third start is added to one of them.
func _use_a_map_for_three() -> void:
	var setup: SetupSettings = _rules().setup.duplicate()
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(setup.map_path))
	(map["starts"] as Array).append([3, 8])
	FileAccess.open(THREE_SEATS, FileAccess.WRITE).store_string(JSON.stringify(map))
	setup.map_path = THREE_SEATS
	_rules().setup = setup


## Player 1 makes player 2 an offer, and player 2 takes the screen.
func _human_offers() -> void:
	_main.start_game()
	var handover: HandoverScreen = _main.get_node("Hud/Handover")
	handover.dismiss()
	_state().diplomacy.meet(1, 2)
	_state().players[1].gold = 10
	_main.call("_refresh")
	_main.call("_open_trade", 2)
	_button(_trade.side(true), "Gold").pressed.emit()
	_button(_trade, "Offer").pressed.emit()
	_diplomacy.hide()
	await wait_process_frames(2)
	TestTurns.press_end(_main)
	handover.dismiss()
	await wait_process_frames(2)


func _state() -> GameState:
	return _main.get("_session").get("_simulation").state


func _rules() -> Ruleset:
	return _main.get("_rules")


func _bar() -> TurnBar:
	return _main.get_node("Hud/TurnBar")


func _offers() -> Control:
	return _main.get_node("Hud/Offers")


## Presses a button, and lets the screen catch up.
func _press(under: Node, text: String) -> void:
	var button: Button = _button(under, text)
	assert_not_null(button, "there is a %s button" % text)
	if button != null:
		button.pressed.emit()
	await wait_process_frames(2)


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
