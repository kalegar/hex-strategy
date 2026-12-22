class_name TurnFocus
extends RefCounted
## Takes the player to whatever needs a decision next.

var _selection: SelectionController
var _map_view: MapView
var _camera: MapCamera


func _init(selection: SelectionController, map_view: MapView, camera: MapCamera) -> void:
	_selection = selection
	_map_view = map_view
	_camera = camera


## Selects the next city with nothing to build, or else the next unit waiting for
## orders. Returns false if there is neither.
func go_to_next(view: GameState, player_id: int) -> bool:
	var city: City = Orders.waiting_city(view, player_id)
	var unit: Unit = Orders.waiting_unit(view, player_id)
	if city != null:
		_go_to(city.id, city.position)
	elif unit != null:
		_go_to(unit.id, unit.position)
	return city != null or unit != null


## Whether the unit or city with this ID is waiting to be told something.
static func needs_decision(view: GameState, id: int) -> bool:
	var unit: Unit = view.get_entity(id) as Unit
	if unit != null:
		return unit.moves_left > 0 and unit.order == Unit.Order.NONE and unit.goal == null \
				and unit.route == null
	var city: City = view.get_entity(id) as City
	return city != null and city.queue.is_empty()


## Whether these events mean the player has just dealt with the selection.
## `view` is the state after them, and `was_waiting` says whether the selection
## needed a decision before.
static func finished(
	view: GameState, player_id: int, selected_id: int, was_waiting: bool,
	events: Array[GameEvent]
) -> bool:
	if needs_decision(view, selected_id):
		return false
	return events.any(func(event: GameEvent) -> bool:
		match event.type:
			"unit_moved", "unit_queued", "city_founded", "city_blocked", "route_assigned", \
					"unit_relocated":
				return true
			"unit_ordered":
				# Waking a unit is the start of dealing with it.
				return event.data["order"] != Unit.Order.NONE
			"combat":
				return event.data["attacker"] == player_id
			"city_changed":
				# Only for giving an idle city work, so that a queue can be edited.
				return was_waiting
		return false
	)


## Selects a unit and brings it into view.
func go_to_unit(view: GameState, id: int) -> void:
	var unit: Unit = view.get_entity(id) as Unit
	if unit != null:
		_go_to(unit.id, unit.position)


func _go_to(id: int, hex: Vector2i) -> void:
	_selection.select_entity(id)
	_camera.bring_into_view(_map_view.to_global(_map_view.layout.hex_to_pixel(hex)))
