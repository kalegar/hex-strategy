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
static func next_player(session: GameSession, otherwise: int) -> int:
	var acting: Array[int] = session.acting_player_ids()
	return otherwise if acting.is_empty() else acting[0]


func forget_cameras() -> void:
	_camera_views.clear()


func remember_camera(player_id: int) -> void:
	_camera_views[player_id] = [_camera.position, _camera.zoom]


## Returns the camera to where this player left it. A player who has not had it
## yet is shown `opening`, or the whole area if that is empty.
func restore_camera(
	player_id: int, area: Rect2, period: float = 0.0, opening: Rect2 = Rect2()
) -> void:
	_camera.period = period
	if _camera_views.has(player_id):
		_camera.position = _camera_views[player_id][0]
		_camera.zoom = _camera_views[player_id][1]
	elif opening.has_area():
		_camera.frame_part(area, period, opening)
	else:
		_camera.frame(area, period)
