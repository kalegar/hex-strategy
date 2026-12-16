extends Node
## The game screen. Reaches the game only through its GameSession.

const MAP_PATH: String = "res://maps/twin_shores.json"

var _session: GameSession
var _rules: Ruleset
var _view: GameState
var _viewer_id: int
var _units: UnitController

@onready var _map_view: MapView = $MapView
@onready var _camera: MapCamera = $MapCamera
@onready var _tile_panel: TilePanel = $Hud/TilePanel
@onready var _error: Label = $Hud/Error


func _ready() -> void:
	_rules = Ruleset.load_default()
	var names: Array[String] = ["Player 1", "Player 2"]
	var game: GameSetup.Result = GameSetup.new_local_game(MAP_PATH, names, randi(), _rules)
	if game.session == null:
		_error.text = "Could not start the game: " + game.error
		push_error(_error.text)
		return
	_session = game.session
	# Hotseat will switch between players' views in the hand-over screen (#15).
	_viewer_id = _session.local_player_ids()[0]
	_view = _session.get_view(_viewer_id)
	_units = UnitController.new(_session, _rules, _map_view)
	_session.events_received.connect(_on_events_received)
	_session.command_rejected.connect(_on_command_rejected)
	_map_view.hover_changed.connect(_update_tile_panel.unbind(1))
	_map_view.selection_changed.connect(_update_tile_panel.unbind(1))
	_map_view.show_map(_view.map)
	_units.show_state(_view)
	_camera.frame(_map_view.bounds())


func _on_events_received(player_id: int, _events: Array[GameEvent]) -> void:
	if player_id != _viewer_id:
		return
	_error.text = ""
	_view = _session.get_view(_viewer_id)
	_units.show_state(_view)
	_update_tile_panel()


func _on_command_rejected(_player_id: int, reason: String) -> void:
	_error.text = reason


## Describes the hovered tile, or the selected one when the mouse is elsewhere.
func _update_tile_panel() -> void:
	var hex: Variant = _map_view.hovered if _map_view.hovered != null else _map_view.selected
	_tile_panel.show_hex(_view, hex, _rules)
