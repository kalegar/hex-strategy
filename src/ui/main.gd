extends Node
## The game screen. Reaches the game only through its GameSession.

const MAP_PATH: String = "res://maps/twin_shores.json"

var _session: GameSession
var _catalog: TerrainCatalog
var _view: GameState

@onready var _map_view: MapView = $MapView
@onready var _camera: MapCamera = $MapCamera
@onready var _tile_panel: TilePanel = $Hud/TilePanel
@onready var _error: Label = $Hud/Error


func _ready() -> void:
	_catalog = TerrainCatalog.load_default()
	var names: Array[String] = ["Player 1", "Player 2"]
	var game: GameSetup.Result = GameSetup.new_local_game(MAP_PATH, names, randi(), _catalog)
	if game.session == null:
		_error.text = "Could not start the game: " + game.error
		push_error(_error.text)
		return
	_session = game.session
	# Hotseat will switch between players' views in the hand-over screen (#15).
	_view = _session.get_view(_session.local_player_ids()[0])
	_map_view.hover_changed.connect(_update_tile_panel.unbind(1))
	_map_view.selection_changed.connect(_update_tile_panel.unbind(1))
	_map_view.show_map(_view.map)
	_camera.frame(_map_view.bounds())


## Describes the hovered tile, or the selected one when the mouse is elsewhere.
func _update_tile_panel() -> void:
	var hex: Variant = _map_view.hovered if _map_view.hovered != null else _map_view.selected
	var tile: Tile = null
	if hex != null:
		var coordinates: Vector2i = hex
		tile = _view.map.get_tile(coordinates)
	_tile_panel.show_tile(tile, _catalog)
