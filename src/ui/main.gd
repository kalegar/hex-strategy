extends Node
## The game screen. Reaches the game only through its GameSession.


var _session: GameSession
var _rules: Ruleset
var _view: GameState
## The local player at the screen.
var _viewer_id: int
var _selection: SelectionController
var _hotseat: Hotseat
var _focus: TurnFocus
## Where preferences are kept. Changed only by tests, before the screen is added.
var settings_path: String = UserSettings.PATH
var _settings: UserSettings
## Per player, news of other players that they have yet to read.
var _notices: Dictionary[int, Array] = {}
## Per player, attacks on them that they have yet to be told of.
var _kept_attacks: Dictionary[int, Array] = {}
## The message being shown: its lines, and the attacks summed up after them, so
## that later ones can be added.
var _told: Array[MessageLine] = []
var _attacks: Array[Dictionary] = []
## Offers, by ID, that have been put in front of their player.
var _presented: Dictionary[int, bool] = {}
## Whether closing an answered deal goes back to the diplomacy screen.
var _trade_from_diplomacy: bool = false
## Where games are saved. Changed only by tests, before the screen is added.
var saves_dir: String = SaveGame.DIR
## Where the definitions come from. Changed only by tests, before the screen is added.
var data_dir: String = Ruleset.DIR
var mods_dir: String = Ruleset.MODS_DIR
## How long each frame may spend on the AI's turn, so that the screen keeps up.
const AI_FRAME_MSEC: int = 8

@onready var _map_view: MapView = $MapView
@onready var _camera: MapCamera = $MapCamera
@onready var _map_view_3d: MapView3D = $MapView3D
@onready var _tile_panel: TilePanel = $Hud/TilePanel
@onready var _turn_bar: TurnBar = $Hud/TurnBar
@onready var _city_screen: CityScreen = $Hud/CityScreen
@onready var _error: MessageLabel = $Hud/Error
@onready var _outcome: OutcomeScreen = $Hud/Outcome
@onready var _forecast: Label = $Hud/Forecast
@onready var _unit_panel: UnitPanel = $Hud/UnitPanel
@onready var _start: StartScreen = $Hud/Start
@onready var _setup: SetupScreen = $Hud/Setup
@onready var _handover: HandoverScreen = $Hud/Handover
@onready var _settings_menu: SettingsMenu = $Hud/Settings
@onready var _settings_button: Button = $Hud/SettingsButton
@onready var _save_menu: SaveMenu = $Hud/SaveMenu
@onready var _save_button: Button = $Hud/SaveButton
@onready var _load_button: Button = $Hud/LoadButton
@onready var _diplomacy: DiplomacyScreen = $Hud/Diplomacy
@onready var _trade: TradeScreen = $Hud/Trade
@onready var _offers: OfferList = $Hud/Offers
@onready var _research: ResearchScreen = $Hud/Research
@onready var _war_prompt: WarPrompt = $Hud/WarPrompt


func _ready() -> void:
	_rules = Ruleset.load_from(data_dir, mods_dir)
	_map_view.catalog = _rules.terrain
	if not _rules.problems.is_empty():
		var report: String = "\n".join(_rules.problems)
		_start.show_problem("The game's data has problems:\n" + report)
		push_error(report)
	_hotseat = Hotseat.new(_camera)
	_keep_the_wheel_off_the_map()
	_error.place_chosen.connect(_go_to_place)
	# An offer waits for whatever covers the screen to go.
	for screen: Control in [
		_trade, _diplomacy, _research, _war_prompt, _settings_menu, _save_menu
	]:
		screen.visibility_changed.connect(_present_offer_soon)
	_start.start_pressed.connect(_open_setup)
	_setup.start_pressed.connect(start_game)
	_setup.back_pressed.connect(_close_setup)
	_diplomacy.rules = _rules
	_settings = UserSettings.new(settings_path)
	_map_view_3d.follow(_map_view, _camera)
	_map_view.can_aim_changed.connect(
		func() -> void: _camera.right_drag_pans = not _map_view.can_aim
	)
	_map_view.aiming_changed.connect(
		func() -> void: _camera.edge_pans = _map_view.aiming
	)
	_error.minimum_size_changed.connect(_place_forecast)
	_settings.changed.connect(_apply_view)
	_apply_view()
	_start.settings_pressed.connect(_open_settings)
	_settings_button.pressed.connect(_open_settings)
	# The camera polls the keys, so covering the screen is not enough to stop it.
	_settings_menu.visibility_changed.connect(
		func() -> void: _camera.set_process(not _settings_menu.visible)
	)
	_trade.visibility_changed.connect(
		func() -> void: _camera.set_process(not _trade.visible)
	)
	_diplomacy.visibility_changed.connect(
		func() -> void: _camera.set_process(not _diplomacy.visible)
	)
	_research.visibility_changed.connect(
		func() -> void: _camera.set_process(not _research.visible)
	)
	_war_prompt.visibility_changed.connect(
		func() -> void: _camera.set_process(not _war_prompt.visible)
	)
	# The turn bar grows with what it has to say, and the City Screen ends above it.
	_turn_bar.resized.connect(
		func() -> void: _city_screen.offset_bottom = _turn_bar.offset_bottom - _turn_bar.size.y - 8.0
	)
	_start.load_pressed.connect(_open_load)
	_save_button.pressed.connect(_open_save)
	_load_button.pressed.connect(_open_load)
	_save_menu.save_chosen.connect(save_game)
	_save_menu.load_chosen.connect(load_game)
	_save_menu.visibility_changed.connect(
		func() -> void: _camera.set_process(not _save_menu.visible)
	)


## The wheel otherwise passes through panels to the camera, for example at the end
## of a list.
func _keep_the_wheel_off_the_map() -> void:
	for element: Node in $Hud.get_children():
		if element is Control:
			(element as Control).mouse_force_pass_scroll_events = false


func _process(_delta: float) -> void:
	if _session != null:
		_session.advance(AI_FRAME_MSEC)


func _open_setup(names: Array[String], ai_seats: Array[int]) -> void:
	if not _rules.problems.is_empty():
		return
	_start.hide()
	_setup.open_for(_rules, names, ai_seats)


func _close_setup() -> void:
	_setup.hide()
	_start.show()


## Sets up a new game and hands the screen to the first human player.
func start_game(
	names: Array[String] = ["", ""], ai_seats: Array[int] = [],
	civilizations: Array[String] = [], leaders: Array[String] = []
) -> void:
	if not _rules.problems.is_empty():
		return
	var game: GameSetup.Result = GameSetup.new_local_game(
		_rules.setup.map_path, names, randi(), _rules, ai_seats, civilizations, leaders
	)
	if game.session == null:
		_error.text = "Could not start the game: " + game.error
		push_error(_error.text)
		return
	_begin(game.session)


func save_game(save_name: String) -> void:
	var problem: String = SaveGame.check_name(save_name)
	if problem.is_empty():
		problem = _session.save_game(SaveGame.path_for(saves_dir, save_name))
	if not problem.is_empty():
		_save_menu.show_error(problem)
		return
	_save_menu.hide()
	_error.text = "Saved '%s'" % save_name


func load_game(save_name: String) -> void:
	if not _rules.problems.is_empty():
		return
	var game: GameSetup.Result = GameSetup.load_local_game(
		SaveGame.path_for(saves_dir, save_name), _rules
	)
	if game.session == null:
		_save_menu.show_error(game.error)
		return
	_save_menu.hide()
	_begin(game.session)


## Shows a new or loaded game, starting with whoever is able to act.
func _begin(session: GameSession) -> void:
	if _session != null:
		_session.events_received.disconnect(_on_events_received)
		_session.command_rejected.disconnect(_on_command_rejected)
	_session = session
	_session.paced = true
	_session.events_received.connect(_on_events_received)
	_session.command_rejected.connect(_on_command_rejected)
	_viewer_id = _session.local_player_ids()[0]
	_view = _session.get_view(_viewer_id)
	var next: int = Hotseat.next_player(_session, _viewer_id)
	if next != _viewer_id:
		_viewer_id = next
		_view = _session.get_view(next)
	if _selection == null:
		_connect_game_ui()
	else:
		_selection.use_session(_session)
	_hotseat.forget_cameras()
	_notices.clear()
	_kept_attacks.clear()
	_presented.clear()
	_clear_message()
	_diplomacy.hide()
	_trade.hide()
	_research.hide()
	_war_prompt.hide()
	_forecast.text = ""
	_outcome.hide()
	_start.hide()
	_setup.hide()
	_map_view.show_map(_view.map)
	_show_view()
	_restore_camera()
	if _view.winner != 0:
		_handover.hide()
		_outcome.show_victory(_view)
	elif _session.local_player_ids().size() == 1:
		# Nobody to hand over to.
		_handover.hide()
		_begin_turn()
	else:
		_handover.show_for(_view.players[_viewer_id].name, _view.turn)


## Done once, when there is first a game to act on.
func _connect_game_ui() -> void:
	_selection = SelectionController.new(_session, _rules, _map_view)
	_focus = TurnFocus.new(_selection, _map_view, _camera)
	_map_view.hover_changed.connect(_update_tile_panel.unbind(1))
	_map_view.selection_changed.connect(_update_tile_panel.unbind(1))
	_turn_bar.end_turn_pressed.connect(_end_turn)
	_turn_bar.diplomacy_pressed.connect(_open_diplomacy)
	_diplomacy.declare_war_pressed.connect(_declare_war)
	_diplomacy.trade_pressed.connect(_open_trade)
	_offers.view_pressed.connect(_open_offer)
	_diplomacy.cancel_agreement_pressed.connect(_cancel_agreement)
	_trade.offer_pressed.connect(_offer_deal)
	_trade.answer_pressed.connect(_answer_deal)
	_trade.terms_asked.connect(_suggest_terms)
	_turn_bar.research_pressed.connect(_open_research)
	_research.research_chosen.connect(_choose_research)
	_selection.city_contacted.connect(_open_diplomacy)
	_selection.war_wanted.connect(_ask_about_war)
	_selection.war_held.connect(func(reason: String) -> void: _error.text = reason)
	_war_prompt.confirmed.connect(_selection.declare_war_and_order)
	_unit_panel.found_city_pressed.connect(_selection.found_city)
	_unit_panel.order_pressed.connect(_selection.give_order)
	_unit_panel.build_pressed.connect(_selection.build)
	_unit_panel.remove_road_pressed.connect(_selection.remove_road)
	_unit_panel.cancel_move_pressed.connect(_selection.cancel_move)
	_unit_panel.route_chosen.connect(_selection.assign_route)
	_unit_panel.move_chosen.connect(_selection.relocate)
	_handover.continued.connect(_begin_turn)
	_selection.selection_updated.connect(_update_selection)
	_selection.forecast_changed.connect(_show_forecast)
	_outcome.new_game_pressed.connect(get_tree().reload_current_scene)
	_city_screen.closed.connect(_selection.close_city)
	_city_screen.queue_changed.connect(_selection.set_queue)
	_city_screen.buy_requested.connect(_selection.buy)


func _open_save() -> void:
	_save_menu.open_to_save(saves_dir)


func _open_load() -> void:
	_save_menu.open_to_load(saves_dir, _session != null)


## Ends the turn, or goes to what is still waiting for orders.
func _end_turn() -> void:
	if _session.is_ai_playing():
		return
	# An offer comes first, then a city with nothing to build, research and units.
	var offers: Array[Deal] = Orders.waiting_offers(_view, _viewer_id)
	if not offers.is_empty():
		_open_offer(offers[0].from)
		return
	if Orders.waiting_city(_view, _viewer_id) == null \
			and Research.needs_choice(_view, _rules, _viewer_id):
		_open_research()
	elif not _focus.go_to_next(_view, _viewer_id):
		_session.submit(EndTurnCommand.create(_viewer_id))


func _open_research() -> void:
	if _view.winner == 0:
		_research.open_for(_view, _rules, _viewer_id)


func _choose_research(technology_id: String) -> void:
	_research.hide()
	_session.submit(ResearchCommand.create(_viewer_id, technology_id))


func _declare_war(target_id: int) -> void:
	_session.submit(DeclareWarCommand.create(_viewer_id, target_id))


func _ask_about_war(owner_id: int, hex: Vector2i) -> void:
	_war_prompt.ask(_view.players[owner_id].called(), owner_id, hex)


## From the diplomacy screen.
func _open_trade(target_id: int) -> void:
	_trade_from_diplomacy = true
	_show_trade(target_id)


## Straight to an offer, from its message or because it has just arrived.
func _open_offer(other_id: int) -> void:
	_trade_from_diplomacy = false
	_show_trade(other_id)


func _show_trade(target_id: int) -> void:
	var offer: Deal = _view.diplomacy.offer_between(_viewer_id, target_id)
	if offer != null:
		_presented[offer.id] = true
	_diplomacy.hide()
	_trade.open_for(_view, _rules, _viewer_id, target_id)


## An AI answers at once, so the screen stays open to show what it says.
func _offer_deal(target_id: int, gives: Array[DealItem], asks: Array[DealItem]) -> void:
	# The view holds nobody the viewer has not met.
	var other: PlayerState = _view.players.get(target_id)
	if other == null or not other.ai:
		_close_trade(target_id)
	_session.submit(OfferDealCommand.create(_viewer_id, target_id, gives, asks))


func _suggest_terms(
	target_id: int, gives: Array[DealItem], asks: Array[DealItem], original: Deal
) -> void:
	_trade.show_terms(_session.suggest_deal(_viewer_id, target_id, gives, asks, original))


func _answer_deal(target_id: int, offer_id: int, accept: bool) -> void:
	_close_trade(target_id)
	_session.submit(AnswerDealCommand.create(_viewer_id, target_id, offer_id, accept))


## Back to the diplomacy screen if that is where the deal was opened from, to
## show what comes of it.
func _close_trade(target_id: int) -> void:
	_trade.hide()
	if _trade_from_diplomacy:
		_open_diplomacy(target_id)


func _cancel_agreement(target_id: int, kind: String, giver_id: int) -> void:
	_session.submit(CancelAgreementCommand.create(_viewer_id, target_id, kind, giver_id))


func _open_diplomacy(other_id: int) -> void:
	var met: bool = _view.diplomacy.has_met(_viewer_id, other_id)
	if met and not _view.players[other_id].eliminated and _view.winner == 0:
		_diplomacy.open_for(_view, _viewer_id, other_id)


func _present_offer_soon() -> void:
	# Deferred, as one screen may be closing only for another to open.
	_present_offer.call_deferred()


## Opens an AI player's offer that the viewer has yet to see. A human's waits to be
## opened from its message.
func _present_offer() -> void:
	if _session == null or _view.winner != 0 or _session.is_ai_playing() \
			or not _view.turns.can_act(_viewer_id):
		return
	for screen: Control in [
		_start, _handover, _outcome, _trade, _diplomacy, _research, _war_prompt,
		_settings_menu, _save_menu
	]:
		if screen.visible:
			return
	for offer: Deal in Orders.waiting_offers(_view, _viewer_id):
		if _view.players[offer.from].ai and not _presented.has(offer.id):
			_open_offer(offer.from)
			return


## To what a clicked message is about.
func _go_to_place(hex: Vector2i) -> void:
	_camera.center_on(_map_view.to_global(_map_view.layout.hex_to_pixel(hex)))


## Takes a fresh view of the game and shows it.
func _refresh() -> void:
	_view = _session.get_view(_viewer_id)
	_show_view()


func _on_events_received(player_id: int, events: Array[GameEvent]) -> void:
	var news: Array[MessageLine] = _news(player_id, events)
	var attacks: Array[Dictionary] = _attacks_on(events)
	# Players sharing the screen hear again, at their next turn, what happened after
	# they finished.
	var done: bool = player_id == _viewer_id and _view.turns.has_finished(_viewer_id)
	var later: bool = player_id != _viewer_id or _handover.visible \
			or (done and _session.local_player_ids().size() > 1)
	if later:
		_keep_news(player_id, news)
		_keep_attacks(player_id, attacks)
	if player_id != _viewer_id:
		return
	_present_offer_soon()
	# Taken before the view is refreshed, to see what this changed.
	var selected: int = _selection.selected_id
	var was_waiting: bool = TurnFocus.needs_decision(_view, selected)
	_view = _session.get_view(_viewer_id)
	# Others, such as an AI, may act after the viewer. Each batch adds to the last.
	if not done:
		_clear_message()
	var own: MessageLine = describe_events(events, _viewer_id, _view)
	if own != null:
		_told.append(own)
	_told.append_array(news)
	_attacks.append_array(attacks)
	_show_message()
	var new_turn: bool = events.any(
		func(event: GameEvent) -> bool: return event.type == "turn_started"
	)
	# A new turn starts again from the first player.
	var previous: int = _viewer_id
	if new_turn or not _view.turns.can_act(_viewer_id):
		var next: int = Hotseat.next_player(_session, _viewer_id)
		if next != _viewer_id:
			_viewer_id = next
			_view = _session.get_view(next)
	_show_view()
	_show_deal_answer(events)
	_announce(events)
	if _viewer_id != previous:
		if not later:
			_keep_news(previous, news)
			_keep_attacks(previous, attacks)
		_hand_over(previous)
		return
	if new_turn and not _handover.visible:
		# Nobody else took the screen, so what was kept has been read.
		_notices.erase(_viewer_id)
		_kept_attacks.erase(_viewer_id)
	if not _focus_held(events) and (
		new_turn or TurnFocus.finished(_view, _viewer_id, selected, was_waiting, events)
	):
		_auto_focus()


## Puts an answer to the viewer's offer in the deal screen, if it is open.
func _show_deal_answer(events: Array[GameEvent]) -> void:
	if not _trade.visible:
		return
	for event: GameEvent in events:
		if event.type not in ["deal_accepted", "deal_rejected", "deal_lapsed"] \
				or event.data["player_id"] != _trade.other_id or event.data["target_id"] != _viewer_id:
			continue
		var who: String = _view.players[_trade.other_id].called()
		var text: String = "%s turned down your offer" % who
		if event.type == "deal_accepted":
			text = "%s accepted your offer" % who
		elif event.type == "deal_lapsed":
			text = "The deal with %s could not be honoured and has lapsed" % who
		_trade.show_answer(event.type == "deal_accepted", text)


## A queued move that stopped the turn is shown, whatever the settings say.
func _focus_held(events: Array[GameEvent]) -> bool:
	for event: GameEvent in events:
		if event.type == "turn_held":
			_focus.go_to_unit(_view, event.data["unit_id"])
			return true
	return false


## Hides everything until the next player says they are ready.
func _hand_over(previous: int) -> void:
	_hotseat.remember_camera(previous)
	_map_view.select(null)
	_clear_message()
	_forecast.text = ""
	_diplomacy.hide()
	_trade.hide()
	_research.hide()
	_handover.show_for(_view.players[_viewer_id].name, _view.turn)


## The player has taken the screen.
func _begin_turn() -> void:
	_restore_camera()
	_told.assign(_notices.get(_viewer_id, []))
	_attacks.assign(_kept_attacks.get(_viewer_id, []))
	_notices.erase(_viewer_id)
	_kept_attacks.erase(_viewer_id)
	_show_message()
	_auto_focus()
	_present_offer_soon()


func _restore_camera() -> void:
	_hotseat.restore_camera(
		_viewer_id, _map_view.bounds(), _map_view.period(), _opening_area()
	)


## On the first turn, the surroundings of the viewer's settler. Otherwise empty.
func _opening_area() -> Rect2:
	if _view.turn != 1:
		return Rect2()
	for entity: SimEntity in _view.entities.values():
		var unit: Unit = entity as Unit
		if unit != null and unit.owner_id == _viewer_id and _rules.units[unit.type_id].founds_cities:
			var seen: Array = Visibility.visible_hexes(_view, _rules, _viewer_id).keys()
			return _map_view.start_area(unit.position, seen)
	return Rect2()


## Selects whatever needs the player next, if they want that. On the first turn
## this is the settler, which is the first unit each player is given.
func _auto_focus() -> void:
	if _view.winner == 0 and _settings.is_on(UserSettings.AUTO_FOCUS):
		_focus.go_to_next(_view, _viewer_id)


## Shows the map flat or in 3D, as the player prefers. The flat view still holds
## what is shown while it is hidden.
func _apply_view() -> void:
	var solid: bool = _settings.is_on(UserSettings.VIEW_3D)
	_map_view.visible = not solid
	_map_view.set_process(not solid)
	_map_view.set_process_unhandled_input(not solid)
	_map_view_3d.set_active(solid)


func _open_settings() -> void:
	_settings_menu.open(_settings)


func _announce(events: Array[GameEvent]) -> void:
	if _view.winner != 0:
		_outcome.show_victory(_view)
		return
	for event: GameEvent in events:
		if event.type == "player_eliminated":
			_outcome.show_defeat(_view.players[event.data["player_id"]].name)


const NEWS_OF_OTHERS: Array[String] = [
	"players_met", "war_declared", "peace_made", "deal_accepted", "deal_rejected",
	"deal_withdrawn", "deal_lapsed", "agreement_cancelled",
]

## What to tell the player about these events, or null. The view is as they left
## it.
static func describe_events(
	events: Array[GameEvent], player_id: int, view: GameState
) -> MessageLine:
	var text: String = ""
	# Those of every event that says the same, by what it says.
	var lines: Dictionary[String, MessageLine] = {}
	for event: GameEvent in events:
		var said: String = ""
		if event.data.get("blocked", false):
			said = "The unit stopped short"
		match event.type:
			"city_blocked":
				said = "Too close to another city"
			"queue_blocked":
				said = "A queued move was blocked"
			"upkeep_unpaid":
				said = "Out of gold: upkeep is unpaid"
			"unit_woken":
				said = "A unit on alert has seen an enemy"
			"combat":
				if event.data["attacker"] == player_id:
					said = describe_combat(event.data)
		if said.is_empty():
			continue
		text = said
		var line: MessageLine = lines.get_or_add(said, MessageLine.new(said))
		line.add_place(MessageLine.place_of(event.data, view))
	return lines.get(text)


## What these events say about other players, and about research, for the player
## they were sent to.
func _news(player_id: int, events: Array[GameEvent]) -> Array[MessageLine]:
	var lines: Array[MessageLine] = []
	var view: GameState = null
	for event: GameEvent in events:
		# Kept with the news, so that it is not lost when the screen is handed over.
		if event.type == "technology_researched":
			lines.append(MessageLine.new(
				"Researched %s" % _rules.technologies[event.data["technology_id"]].name
			))
			continue
		var about: String = ""
		match event.type:
			"unit_expelled":
				about = "A unit was moved out of closed territory"
			"resource_missing":
				about = "%s is waiting for %s to build a %s" % [
					event.data["city"], event.data["resource"], event.data["item"]
				]
			"route_plundered":
				about = describe_plunder(event.data, player_id)
			"city_starved":
				about = "%s lost a citizen to hunger" % event.data["city"]
		if not about.is_empty():
			if view == null:
				view = _session.get_view(player_id)
			var line: MessageLine = MessageLine.new(about)
			line.add_place(MessageLine.place_of(event.data, view))
			lines.append(line)
			continue
		if event.type not in NEWS_OF_OTHERS:
			continue
		if view == null:
			view = _session.get_view(player_id)
		if event.type == "players_met":
			lines.append(MessageLine.new("You have met %s" % view.players[event.data["other_id"]].name))
			continue
		var actor: int = event.data["player_id"]
		var target: int = event.data["target_id"]
		if actor == player_id:
			# Accepting an offer that has lapsed needs saying to whoever tried.
			if event.type == "deal_lapsed":
				lines.append(MessageLine.new("The deal could not be honoured and has lapsed"))
			continue
		var who: String = view.players[actor].called()
		var whom: String = "you" if target == player_id else view.players[target].called()
		var said: String = ""
		match event.type:
			"war_declared":
				said = "%s declared war on %s" % [who, whom]
			"deal_accepted":
				said = "%s accepted your offer" % who
			"deal_rejected":
				said = "%s turned down your offer" % who
			"deal_withdrawn":
				said = "%s withdrew their offer" % who
			"deal_lapsed":
				said = "The deal with %s could not be honoured and has lapsed" % who
			"agreement_cancelled":
				said = "%s ended an agreement with you" % who
			"peace_made":
				said = "%s made peace with %s" % [who, whom]
		lines.append(MessageLine.new(said))
	return lines


func _keep_news(player_id: int, news: Array[MessageLine]) -> void:
	if not news.is_empty():
		_notices.get_or_add(player_id, []).append_array(news)


## The attacks among these events that were made on the player they were sent to,
## who alone is told what was hit.
static func _attacks_on(events: Array[GameEvent]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for event: GameEvent in events:
		if event.type == "combat" and event.data.has("hit"):
			result.append(event.data)
	return result


func _keep_attacks(player_id: int, attacks: Array[Dictionary]) -> void:
	if not attacks.is_empty():
		_kept_attacks.get_or_add(player_id, []).append_array(attacks)


func _clear_message() -> void:
	_told.clear()
	_attacks.clear()
	_error.text = ""


func _show_message() -> void:
	var names: Dictionary[int, String] = {}
	for id: int in _view.players:
		names[id] = _view.players[id].called()
	var lines: Array[MessageLine] = _told.duplicate()
	lines.append_array(AttackReport.lines(_attacks, _rules, names))
	_error.show_lines(lines)


## Below the message, however many lines it takes: the offers, then the forecast.
func _place_forecast() -> void:
	var below: float = _error.position.y + maxf(23.0, _error.get_minimum_size().y) + 5.0
	_offers.position.y = below
	if _offers.visible:
		below += _offers.get_combined_minimum_size().y + 5.0
	_forecast.position.y = below


static func describe_plunder(data: Dictionary, player_id: int) -> String:
	if data["raider_id"] != player_id:
		return "Your trade route was plundered"
	if data["player_id"] == player_id:
		return "Your own trade route was broken up"
	return "You plundered a trade route for %d gold" % data["gold"]


static func describe_combat(data: Dictionary) -> String:
	var text: String = "Dealt %d damage, took %d." % [data["dealt"], data["taken"]]
	if data["destroyed"]:
		text += " Enemy destroyed."
	if data["captured"]:
		text = "Captured!"
		if data["taken"] > 0:
			text += " Took %d damage." % data["taken"]
	if data["lost"]:
		text += " Your unit was lost."
	return text


func _show_forecast(text: String) -> void:
	_forecast.text = text


func _on_command_rejected(_player_id: int, reason: String) -> void:
	_error.text = reason
	_trade.show_rejection(reason)


func _show_view() -> void:
	_map_view.update_map(_view.map, Visibility.visible_hexes(_view, _rules, _viewer_id))
	_selection.show_state(_view, _viewer_id)
	_turn_bar.show_state(_view, _rules, _viewer_id)
	_offers.show_state(_view, _viewer_id)
	_place_forecast()
	_diplomacy.show_state(_view, _viewer_id)
	_trade.show_state(_view)
	_turn_bar.show_waiting(
		Orders.waiting_city(_view, _viewer_id), Orders.waiting_unit(_view, _viewer_id),
		Research.needs_choice(_view, _rules, _viewer_id),
		_session.is_ai_playing(), not Orders.waiting_offers(_view, _viewer_id).is_empty()
	)
	_update_tile_panel()


func _update_selection() -> void:
	_city_screen.show_city(_view, _selection.selected_city(), _rules)
	var unit: Unit = _selection.selected_unit()
	_unit_panel.show_unit(
		unit, _rules, _selection.founding_problem(), _selection.build_choices(),
		_view.map.get_tile(unit.position) if unit != null else null,
		Embarking.embarked_movement(_view, _rules, _viewer_id),
		_selection.road_removal_problem()
	)
	_unit_panel.show_trade(_selection.trade_choices())


## Describes the hovered tile, or the selected one when the mouse is elsewhere.
func _update_tile_panel() -> void:
	var hex: Variant = _map_view.hovered if _map_view.hovered != null else _map_view.selected
	_tile_panel.show_hex(_view, hex, _rules)
