class_name Hotseat
extends RefCounted
## Players sharing one screen: who should be at it, and where each of them left
## the camera.

var _camera: MapCamera
## Per player, as [position, zoom].
var _camera_views: Dictionary[int, Array] = {}


func _init(camera: MapCamera) -> void:
	_camera = camera


## The first local player who can act now, or `otherwise` if none can.
static func next_player(session: GameSession, view: GameState, otherwise: int) -> int:
	for id: int in session.local_player_ids():
		if not view.players[id].eliminated and view.turns.can_act(id):
			return id
	return otherwise


func forget_cameras() -> void:
	_camera_views.clear()


func remember_camera(player_id: int) -> void:
	_camera_views[player_id] = [_camera.position, _camera.zoom]


## Returns the camera to where this player left it, or shows the whole area.
func restore_camera(player_id: int, area: Rect2) -> void:
	if _camera_views.has(player_id):
		_camera.position = _camera_views[player_id][0]
		_camera.zoom = _camera_views[player_id][1]
	else:
		_camera.frame(area)
