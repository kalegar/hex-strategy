extends Node
## The game screen. Reaches the game only through its GameSession.

const MAP_PATH: String = "res://maps/twin_shores.json"

var _session: GameSession
var _rules: Ruleset
var _view: GameState
## The local player at the screen.
var _viewer_id: int
var _selection: SelectionController
## Where each player left the camera, as [position, zoom].
var _camera_views: Dictionary[int, Array] = {}

@onready var _map_view: MapView = $MapView
@onready var _camera: MapCamera = $MapCamera
@onready var _tile_panel: TilePanel = $Hud/TilePanel
@onready var _turn_bar: TurnBar = $Hud/TurnBar
@onready var _city_screen: CityScreen = $Hud/CityScreen
@onready var _error: Label = $Hud/Error
@onready var _outcome: OutcomeScreen = $Hud/Outcome
@onready var _forecast: Label = $Hud/Forecast
@onready var _unit_panel: UnitPanel = $Hud/UnitPanel
@onready var _start: StartScreen = $Hud/Start
@onready var _handover: HandoverScreen = $Hud/Handover


func _ready() -> void:
	_rules = Ruleset.load_default()
	_start.start_pressed.connect(start_game)


## Sets up a new hotseat game and hands the screen to the first player.
func start_game(names: Array[String] = StartScreen.DEFAULT_NAMES) -> void:
	var game: GameSetup.Result = GameSetup.new_local_game(MAP_PATH, names, randi(), _rules)
	if game.session == null:
		_error.text = "Could not start the game: " + game.error
		push_error(_error.text)
		return
	_session = game.session
	_viewer_id = _session.local_player_ids()[0]
	_view = _session.get_view(_viewer_id)
	_selection = SelectionController.new(_session, _rules, _map_view)
	_session.events_received.connect(_on_events_received)
	_session.command_rejected.connect(_on_command_rejected)
	_map_view.hover_changed.connect(_update_tile_panel.unbind(1))
	_map_view.selection_changed.connect(_update_tile_panel.unbind(1))
	_turn_bar.end_turn_pressed.connect(_end_turn)
	_turn_bar.declare_war_pressed.connect(_declare_war)
	_unit_panel.found_city_pressed.connect(_selection.found_city)
	_unit_panel.order_pressed.connect(_selection.give_order)
	_handover.continued.connect(_frame_for_viewer)
	_selection.selection_updated.connect(_update_selection)
	_selection.forecast_changed.connect(_show_forecast)
	_outcome.new_game_pressed.connect(get_tree().reload_current_scene)
	_city_screen.closed.connect(_selection.close_city)
	_city_screen.queue_changed.connect(_selection.set_queue)
	_map_view.show_map(_view.map)
	_show_view()
	_start.hide()
	_handover.show_for(_view.players[_viewer_id].name, _view.turn)
	_frame_for_viewer()


## Ends the turn, or goes to what is still waiting for orders.
func _end_turn() -> void:
	var city: City = Orders.waiting_city(_view, _viewer_id)
	var unit: Unit = Orders.waiting_unit(_view, _viewer_id)
	if _rules.require_orders and city != null:
		_go_to(city.id, city.position)
	elif _rules.require_orders and unit != null:
		_go_to(unit.id, unit.position)
	else:
		_session.submit(EndTurnCommand.create(_viewer_id))


func _go_to(id: int, hex: Vector2i) -> void:
	_selection.select_entity(id)
	_camera.bring_into_view(_map_view.to_global(_map_view.layout.hex_to_pixel(hex)))


func _declare_war(target_id: int) -> void:
	_session.submit(DeclareWarCommand.create(_viewer_id, target_id))


func _on_events_received(player_id: int, events: Array[GameEvent]) -> void:
	if player_id != _viewer_id:
		return
	var blocked: bool = events.any(
		func(event: GameEvent) -> bool: return event.data.get("blocked", false)
	)
	_error.text = "The unit stopped short" if blocked else ""
	if events.any(func(event: GameEvent) -> bool: return event.type == "city_blocked"):
		_error.text = "Too close to another city"
	if events.any(func(event: GameEvent) -> bool: return event.type == "unit_woken"):
		_error.text = "A unit on alert has seen an enemy"
	for event: GameEvent in events:
		if event.type == "combat" and event.data["attacker"] == _viewer_id:
			_error.text = describe_combat(event.data)
	_view = _session.get_view(_viewer_id)
	# A new turn starts again from the first player. The hand-over screen comes with #15.
	var new_turn: bool = events.any(
		func(event: GameEvent) -> bool: return event.type == "turn_started"
	)
	var previous: int = _viewer_id
	if new_turn or not _view.turns.can_act(_viewer_id):
		for id: int in _session.local_player_ids():
			if not _view.players[id].eliminated and _view.turns.can_act(id):
				_viewer_id = id
				_view = _session.get_view(id)
				break
	_show_view()
	if _viewer_id != previous:
		_hand_over(previous)
	_announce(events)


## Hides everything until the next player says they are ready.
func _hand_over(previous: int) -> void:
	_camera_views[previous] = [_camera.position, _camera.zoom]
	_map_view.select(null)
	_error.text = ""
	_forecast.text = ""
	_handover.show_for(_view.players[_viewer_id].name, _view.turn)


## Returns the camera to where this player left it, or shows the whole map.
func _frame_for_viewer() -> void:
	if _camera_views.has(_viewer_id):
		_camera.position = _camera_views[_viewer_id][0]
		_camera.zoom = _camera_views[_viewer_id][1]
	else:
		_camera.frame(_map_view.bounds())


func _announce(events: Array[GameEvent]) -> void:
	if _view.winner != 0:
		_outcome.show_victory(_view)
		return
	for event: GameEvent in events:
		if event.type == "player_eliminated":
			_outcome.show_defeat(_view.players[event.data["player_id"]].name)


static func describe_combat(data: Dictionary) -> String:
	var text: String = "Dealt %d damage, took %d." % [data["dealt"], data["taken"]]
	if data["destroyed"]:
		text += " Enemy destroyed."
	if data["captured"]:
		text = "Captured!"
	if data["lost"]:
		text += " Your unit was lost."
	return text


func _show_forecast(text: String) -> void:
	_forecast.text = text


func _on_command_rejected(_player_id: int, reason: String) -> void:
	_error.text = reason


func _show_view() -> void:
	_map_view.update_map(_view.map, Visibility.visible_hexes(_view, _rules, _viewer_id))
	_selection.show_state(_view, _viewer_id)
	_turn_bar.show_state(_view, _viewer_id)
	_turn_bar.show_waiting(
		Orders.waiting_city(_view, _viewer_id), Orders.waiting_unit(_view, _viewer_id)
	)
	_update_tile_panel()


func _update_selection() -> void:
	_city_screen.show_city(_view, _selection.selected_city(), _rules)
	_unit_panel.show_unit(_selection.selected_unit(), _rules, _selection.founding_problem())


## Describes the hovered tile, or the selected one when the mouse is elsewhere.
func _update_tile_panel() -> void:
	var hex: Variant = _map_view.hovered if _map_view.hovered != null else _map_view.selected
	_tile_panel.show_hex(_view, hex, _rules)
