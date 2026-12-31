class_name MapView3D
extends Node3D
## The map in 3D, seen from the south at a fixed angle.
##
## It keeps no state of its own about the game or the selection: it draws what the
## 2D MapView has been told to show, follows the MapCamera's pan and zoom, and
## hands clicks back to the MapView. So the two views cannot disagree.
##
## On a map that wraps there is one of everything, moved to whichever side of the
## camera it is nearer.

## Degrees below level that the camera looks.
const PITCH: float = 55.0
const FIELD_OF_VIEW: float = 40.0
## How much wider the far edge of the screen looks than the middle.
const STRETCH: float = sin(deg_to_rad(PITCH)) * cos(deg_to_rad(FIELD_OF_VIEW / 2.0)) \
		/ sin(deg_to_rad(PITCH - FIELD_OF_VIEW / 2.0))
## Heights of the flat markings above the ground.
const HIGHLIGHT_HEIGHT: float = 0.04
const LINE_HEIGHT: float = 0.3
## How far high ground is raised. Less than the tile meshes are thick, so that no
## gap shows beneath them.
const LIFT: float = 0.25
## How far a unit sharing a tile stands to each side, and in front of a city.
const SHARED_OFFSET: float = 0.45
const CITY_OFFSET: float = 0.45
## A unit's clickable body.
const BODY_RADIUS: float = 0.3
const BODY_HEIGHT: float = 0.9

var camera: Camera3D = Camera3D.new()
var overlay: MapOverlay3D = MapOverlay3D.new()

var _map_view: MapView
var _camera: MapCamera
var _meshes: ViewMeshes = ViewMeshes.load_default()
## The ground, kept from one change to the next.
var _world: Node3D = Node3D.new()
## Units, kept until they change.
var _pieces: Node3D = Node3D.new()
## What each unit's node was made from.
var _unit_looks: Dictionary[int, int] = {}
## Cities and borders, made anew after each change.
var _things: Node3D = Node3D.new()
## What each tile's node was made from.
var _tile_looks: Dictionary[Vector2i, int] = {}
var _markings: Node3D = Node3D.new()
var _tiles: Dictionary[Vector2i, Node3D] = {}
var _units: Dictionary[int, Node3D] = {}
var _cities: Dictionary[int, Node3D] = {}
var _borders: int = 0
## Number of markings of each kind.
var _highlights: Dictionary[String, int] = {}
var _world_dirty: bool = true
var _markings_dirty: bool = true
## The camera's x that everything was last placed around.
var _placed_around: float = INF
var _materials: Dictionary[Color, StandardMaterial3D] = {}
var _lit_materials: Dictionary[Color, StandardMaterial3D] = {}
var _fog: StandardMaterial3D


func _ready() -> void:
	camera.fov = FIELD_OF_VIEW
	camera.rotation_degrees = Vector3(-PITCH, 0.0, 0.0)
	add_child(camera)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, -35.0, 0.0)
	sun.light_energy = 0.9
	add_child(sun)
	var environment: Environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.3, 0.3, 0.3)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = 0.45
	var world_environment: WorldEnvironment = WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)
	add_child(_world)
	add_child(_things)
	add_child(_pieces)
	add_child(_markings)
	add_child(overlay)
	_fog = _flat(Color(0.0, 0.0, 0.0, MapView.FOG_SHADE))
	set_active(false)


## Sets what this draws and where its camera goes.
func follow(map_view: MapView, map_camera: MapCamera) -> void:
	_map_view = map_view
	_camera = map_camera
	overlay.follow(self, map_view)
	_map_view.world_changed.connect(func() -> void: _world_dirty = true)
	_map_view.markings_changed.connect(func() -> void: _markings_dirty = true)


## Shows this view in place of the 2D one, or hides it.
func set_active(active: bool) -> void:
	visible = active
	overlay.visible = active
	camera.current = active
	set_process(active)
	set_process_unhandled_input(active)
	if _camera != null:
		_camera.stretch = STRETCH if active else 1.0
	_world_dirty = true
	_markings_dirty = true


## Where a hex is in the world: flat, with north toward negative Z.
static func hex_to_world(hex: Vector2i) -> Vector3:
	var flat: Vector2 = HexLayout.new(1.0).hex_to_pixel(hex)
	return Vector3(flat.x, 0.0, flat.y)


## The middle of a hex's ground, which is raised on high ground.
func ground(hex: Vector2i) -> Vector3:
	var map: GameMap = _map_view.shown_map()
	var tile: Tile = map.get_tile(map.wrapped(hex))
	var raised: bool = tile != null and _map_view.catalog.elevation(tile) > 0
	return hex_to_world(hex) + Vector3(0.0, LIFT if raised else 0.0, 0.0)


## Where a point above a hex's ground appears on screen.
func screen_position(hex: Vector2i, height: float = 0.0) -> Vector2:
	var point: Vector3 = ground(hex) + Vector3(0.0, height, 0.0)
	point.x += _shift(point.x)
	return camera.unproject_position(point)


## The hex clicked at a screen position: that of a unit or city standing in the
## way, or else of the ground. Null off the map.
func hex_at(screen: Vector2) -> Variant:
	var origin: Vector3 = camera.project_ray_origin(screen)
	var direction: Vector3 = camera.project_ray_normal(screen)
	var nearest: float = INF
	var found: Variant = null
	for body: Node3D in _units.values() + _cities.values():
		var low: Vector3 = body.position
		var points: PackedVector3Array = Geometry3D.get_closest_points_between_segments(
			origin, origin + direction * 1000.0, low, low + Vector3(0.0, BODY_HEIGHT, 0.0)
		)
		var along: float = origin.distance_to(points[0])
		if points[0].distance_to(points[1]) <= BODY_RADIUS and along < nearest:
			nearest = along
			found = body.get_meta(&"hex")
	if found != null:
		return found
	if direction.y >= 0.0:
		return null
	# The raised level first, as it is the nearer.
	for level: float in [LIFT, 0.0]:
		var point: Vector3 = origin + direction * ((level - origin.y) / direction.y)
		var hex: Vector2i = _map_view.shown_map().wrapped(
			HexLayout.new(1.0).pixel_to_hex(Vector2(point.x, point.z))
		)
		if _tiles.has(hex) and ground(hex).y == level:
			return hex
	return null


## Brings the camera and the drawing up to date now.
func refresh() -> void:
	_place_camera()
	if _world_dirty:
		_world_dirty = false
		_markings_dirty = true
		_build_world()
	if _markings_dirty:
		_markings_dirty = false
		_build_markings()
		# What is new has yet to be moved to the camera's side.
		_placed_around = INF
	_wrap_around()
	overlay.queue_redraw()


## How far to move something at this x to bring it to the camera's side.
func _shift(x: float) -> float:
	var map: GameMap = _map_view.shown_map()
	if not map.wraps:
		return 0.0
	var apart: float = map.width * sqrt(3.0)
	return roundf((_camera.position.x / MapView.HEX_SIZE - x) / apart) * apart


## Keeps everything within half a map of the camera.
func _wrap_around() -> void:
	if not _map_view.shown_map().wraps or _camera.position.x == _placed_around:
		return
	_placed_around = _camera.position.x
	for node: Node3D in _world.get_children() + _pieces.get_children() \
			+ _things.get_children() + _markings.get_children():
		if not node.has_meta(&"home"):
			node.set_meta(&"home", node.position.x)
		var home: float = node.get_meta(&"home")
		node.position.x = home + _shift(home)


## The length of each marking of a kind that is a bar.
func marking_lengths(kind: String) -> Array[float]:
	var result: Array[float] = []
	for node: Node in _markings.get_children():
		var bar: MeshInstance3D = node as MeshInstance3D
		if bar != null and bar.get_meta(&"kind") == kind:
			result.append((bar.mesh as BoxMesh).size.x)
	return result


func tile_node(hex: Vector2i) -> Node3D:
	return _tiles.get(hex)


func unit_node(id: int) -> Node3D:
	return _units.get(id)


func city_node(id: int) -> Node3D:
	return _cities.get(id)


func border_count() -> int:
	return _borders


func highlight_count(kind: String) -> int:
	return _highlights.get(kind, 0)


static func is_fogged(node: Node3D) -> bool:
	return node.get_meta(&"fogged", false)


func left_click(screen: Vector2) -> void:
	var label: int = overlay.city_at(screen)
	if label != 0:
		_map_view.city_label_clicked.emit(label)
		return
	var hex: Variant = hex_at(screen)
	_map_view.select(hex)
	_map_view.hex_clicked.emit(hex)


func right_click(screen: Vector2) -> void:
	_map_view.press_order(screen)
	_map_view.release_order(screen, hex_at(screen))


func hover(screen: Variant) -> void:
	if screen == null:
		_map_view.set_hovered(null)
		return
	var at: Vector2 = screen
	_map_view.set_hovered(hex_at(at))


func _process(_delta: float) -> void:
	if _map_view == null:
		return
	refresh()
	# Checked every frame because the camera can move under a still mouse.
	var over_ui: bool = get_viewport().gui_get_hovered_control() != null
	hover(null if over_ui else get_viewport().get_mouse_position())


func _unhandled_input(event: InputEvent) -> void:
	if _map_view.gave_up_aim(event):
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click and click.button_index == MOUSE_BUTTON_LEFT and click.pressed:
		left_click(click.position)
	elif click and click.button_index == MOUSE_BUTTON_RIGHT:
		if click.pressed:
			_map_view.press_order(click.position)
		else:
			_map_view.release_order(click.position, hex_at(click.position))
	elif event.is_action_pressed("ui_cancel"):
		_map_view.select(null)
		_map_view.hex_clicked.emit(null)


## Looks at the point the MapCamera is centered on, from far enough to show as
## much as it would.
func _place_camera() -> void:
	var focus: Vector2 = _camera.position / MapView.HEX_SIZE
	var tall: float = camera.get_viewport().get_visible_rect().size.y \
			/ (_camera.zoom.x * MapView.HEX_SIZE)
	var distance: float = tall / (2.0 * tan(deg_to_rad(FIELD_OF_VIEW) / 2.0))
	var pitch: float = deg_to_rad(PITCH)
	camera.position = Vector3(focus.x, 0.0, focus.y) \
			+ Vector3(0.0, sin(pitch), cos(pitch)) * distance


func _build_world() -> void:
	for child: Node in _things.get_children():
		_things.remove_child(child)
		child.queue_free()
	_cities.clear()
	_borders = 0
	var map: GameMap = _map_view.shown_map()
	_update_tiles(map)
	var state: GameState = _map_view.units.state
	if state == null:
		_update_units(null, null)
		return
	var rules: Ruleset = _map_view.units.rules
	for city: City in state.cities():
		_add_city(state, rules, city)
	_update_units(state, rules)
	for hex: Vector2i in state.territory:
		_add_borders(state, rules, hex)


## Replaces the nodes of the tiles that look different, and no others.
func _update_tiles(map: GameMap) -> void:
	for hex: Vector2i in _tiles.keys():
		if not map.tiles.has(hex):
			_remove_tile(hex)
	for hex: Vector2i in map.tiles:
		var look: int = _look_of(map, hex).hash()
		if _tile_looks.get(hex) != look:
			_remove_tile(hex)
			_add_tile(hex, map.tiles[hex])
			_tile_looks[hex] = look


func _remove_tile(hex: Vector2i) -> void:
	if _tiles.has(hex):
		_world.remove_child(_tiles[hex])
		_tiles[hex].queue_free()
		_tiles.erase(hex)
		_tile_looks.erase(hex)


## Everything a tile's node depends on.
func _look_of(map: GameMap, hex: Vector2i) -> Array:
	var tile: Tile = map.tiles[hex]
	var roads: int = 0
	if not tile.road_id.is_empty():
		var around: Array[Vector2i] = Hex.neighbors(hex)
		for i: int in around.size():
			var other: Tile = map.get_tile(map.wrapped(around[i]))
			if other != null and not other.road_id.is_empty():
				roads |= 1 << i
	return [
		tile.terrain_id, tile.features.duplicate(), tile.road_id, roads, tile.improvement_id,
		tile.resource_id, _map_view.is_fogged(hex),
	]


func _add_tile(hex: Vector2i, tile: Tile) -> void:
	var node: Node3D = Node3D.new()
	node.position = ground(hex)
	_world.add_child(node)
	_tiles[hex] = node
	var keys: Array[String] = _meshes.tile_keys(tile)
	_add_model(node, keys[0], "Base")
	if tile.terrain_id.is_empty():
		return
	for i: int in range(1, keys.size()):
		_add_model(node, keys[i], "Feature" if i == 1 else "Feature%d" % i)
	if not tile.improvement_id.is_empty():
		_add_model(node, "improvement/" + tile.improvement_id, "Improvement")
	if not tile.resource_id.is_empty():
		_add_model(node, "resource/" + tile.resource_id, "Resource")
	if not tile.road_id.is_empty():
		_add_road(node, hex, tile)
	if _map_view.is_fogged(hex):
		_fog_over(node)


## A length toward each neighbor with a road, or a stub if there is none.
func _add_road(node: Node3D, hex: Vector2i, tile: Tile) -> void:
	var road: Node3D = Node3D.new()
	road.name = "Road"
	road.position.y = 0.01
	node.add_child(road)
	var map: GameMap = _map_view.shown_map()
	for next: Vector2i in Hex.neighbors(hex):
		var other: Tile = map.get_tile(map.wrapped(next))
		if other == null or other.road_id.is_empty():
			continue
		var toward: Vector3 = hex_to_world(next) - hex_to_world(hex)
		var length: Node3D = _meshes.create("improvement/" + tile.road_id)
		length.rotation.y = atan2(-toward.z, toward.x)
		road.add_child(length)
	if road.get_child_count() == 0:
		var stub: Node3D = _meshes.create("improvement/" + tile.road_id)
		stub.scale.x = 0.4
		road.add_child(stub)


func _add_model(parent: Node3D, key: String, node_name: String) -> Node3D:
	var model: Node3D = _meshes.create(key)
	model.name = node_name
	parent.add_child(model)
	return model


## A node holding a model on a disc of its owner's color.
func _add_piece(
	parent: Node3D, hex: Vector2i, key: String, color: Color, radius: float, offset: Vector3
) -> Node3D:
	var piece: Node3D = Node3D.new()
	piece.position = ground(hex) + offset
	piece.set_meta(&"hex", hex)
	parent.add_child(piece)
	var disc: MeshInstance3D = MeshInstance3D.new()
	disc.name = "Owner"
	var shape: CylinderMesh = CylinderMesh.new()
	shape.top_radius = radius
	shape.bottom_radius = radius
	shape.height = 0.06
	disc.mesh = shape
	disc.position.y = 0.04
	disc.material_override = _lit(color)
	piece.add_child(disc)
	var model: Node3D = _add_model(piece, key, "Model")
	_tint(model, color)
	return piece


func _add_city(state: GameState, rules: Ruleset, city: City) -> void:
	var color: Color = UnitLayer.owner_color(state, rules, city.owner_id)
	var piece: Node3D = _add_piece(_things, city.position, "city", color, 0.75, Vector3.ZERO)
	_cities[city.id] = piece
	if _map_view.is_fogged(city.position):
		_fog_over(piece)


## Replaces the nodes of the units that look different, and no others. There may
## be no state yet.
func _update_units(state: GameState, rules: Ruleset) -> void:
	# Who shares each hex, found once rather than for every unit.
	var stacks: Dictionary[Vector2i, Array] = {}
	var towns: Dictionary[Vector2i, bool] = {}
	if state != null:
		stacks = UnitLayer.stacks(state, rules)
		for city: City in state.cities():
			towns[city.position] = true
	var shown: Dictionary[int, bool] = {}
	for hex: Vector2i in stacks:
		var here: Array = stacks[hex]
		for i: int in here.size():
			var unit: Unit = here[i]
			shown[unit.id] = true
			_update_unit(state, rules, unit, i, here.size(), towns.has(hex))
	for id: int in _units.keys():
		if not shown.has(id):
			_remove_unit(id)


## `index` is the unit's place among the `sharing` units on its hex.
func _update_unit(
	state: GameState, rules: Ruleset, unit: Unit, index: int, sharing: int, in_city: bool
) -> void:
	# Units sharing a hex stand apart, and a unit in a city stands to the side and
	# in front, clear of its buildings.
	var offset: Vector3 = Vector3.ZERO
	var size: float = UnitLayer.scale_for(sharing)
	if sharing > 1:
		var place: Vector2 = UnitLayer.places(sharing)[index] * (SHARED_OFFSET / 0.9)
		offset = Vector3(place.x, 0.0, place.y)
	elif in_city:
		var military: bool = rules.units[unit.type_id].unit_class == UnitType.UnitClass.MILITARY
		offset.x = -SHARED_OFFSET if military else SHARED_OFFSET
	if in_city:
		# A ring of units keeps its shape, moved forward as a whole.
		offset.z = offset.z + CITY_OFFSET if size < 1.0 else CITY_OFFSET
	var color: Color = UnitLayer.owner_color(state, rules, unit.owner_id)
	var embarked: bool = UnitLayer.looks_embarked(state, rules, unit)
	var spent: bool = unit.moves_left <= 0
	var look: int = [
		unit.type_id, unit.position, ground(unit.position).y, offset, size, color, embarked, spent,
	].hash()
	if _unit_looks.get(unit.id) == look:
		return
	_remove_unit(unit.id)
	var piece: Node3D = _add_piece(_pieces, unit.position, "unit/" + unit.type_id, color, 0.3, offset)
	piece.scale = Vector3.ONE * size
	_units[unit.id] = piece
	_unit_looks[unit.id] = look
	if embarked:
		_add_model(piece, "embarked", "Embarked")
	if spent:
		_overlay_material(piece, _fog)


func _remove_unit(id: int) -> void:
	if _units.has(id):
		_pieces.remove_child(_units[id])
		_units[id].queue_free()
		_units.erase(id)
		_unit_looks.erase(id)


## Bars along the edges of a tile that face land its owner does not hold.
func _add_borders(state: GameState, rules: Ruleset, hex: Vector2i) -> void:
	var owner: int = state.owner_of(hex)
	var color: Color = UnitLayer.owner_color(state, rules, owner)
	if _map_view.is_fogged(hex):
		color = color.darkened(MapView.FOG_SHADE)
	for next: Vector2i in Hex.neighbors(hex):
		if state.owner_of(state.map.wrapped(next)) == owner:
			continue
		var middle: Vector3 = ground(hex)
		var toward: Vector3 = (hex_to_world(next) - hex_to_world(hex)).normalized()
		var across: Vector3 = toward.cross(Vector3.UP)
		var edge: Vector3 = middle + toward * (sqrt(3.0) / 2.0 - 0.07) + Vector3(0.0, 0.05, 0.0)
		_things.add_child(_bar(edge - across * 0.48, edge + across * 0.48, 0.09, _flat(color)))
		_borders += 1


func _build_markings() -> void:
	for child: Node in _markings.get_children():
		_markings.remove_child(child)
		child.queue_free()
	_highlights.clear()
	for hex: Vector2i in _map_view.reachable_hexes():
		_add_patch("reachable", hex, MapView.REACHABLE_COLOR)
	for hex: Vector2i in _map_view.target_hexes():
		_add_patch("target", hex, MapView.TARGET_COLOR)
	for hex: Vector2i in _map_view.swap_hexes():
		_add_patch("swap", hex, MapView.SWAP_COLOR)
	_add_firing_outline()
	_add_route("queued", _map_view.queued_path, MapView.QUEUED_COLOR)
	_add_route("path", _map_view.path_shown(), MapView.PATH_COLOR)
	if not _map_view.queued_path.is_empty():
		_add_ring("queued", _map_view.queued_path.back(), MapView.QUEUED_COLOR, 0.4)
	if _map_view.hovered != null:
		_add_ring("hover", _map_view.hovered, MapView.HOVER_COLOR, 0.93)
	if _map_view.selected != null:
		_add_ring("selected", _map_view.selected, MapView.SELECTION_COLOR, 0.95)
	var state: GameState = _map_view.units.state
	if state == null:
		return
	var city: City = state.get_entity(_map_view.cities.selected_id) as City
	if city != null:
		for hex: Vector2i in city.worked:
			var color: Color = MapView.SELECTION_COLOR if city.locked.has(hex) else Color.WHITE
			_add_ring("worked", hex, color, 0.3)


## Two dashes along each outer edge of where the selection can fire.
func _add_firing_outline() -> void:
	if _map_view.firing_hexes().is_empty():
		return
	for edge: Array in MapView.outer_edges(_map_view.shown_map(), _map_view.firing_hexes()):
		var middle: Vector3 = ground(edge[0])
		var toward: Vector3 = (hex_to_world(edge[1]) - hex_to_world(edge[0])).normalized()
		var across: Vector3 = toward.cross(Vector3.UP)
		var center: Vector3 = middle + toward * (sqrt(3.0) / 2.0) + Vector3(0.0, LINE_HEIGHT, 0.0)
		var dashes: Node3D = Node3D.new()
		for side: float in [-1.0, 1.0]:
			dashes.add_child(_bar(
				center + across * side * 0.1, center + across * side * 0.4, 0.08,
				_flat(MapView.FIRING_COLOR)
			))
		_mark("firing", dashes)


func _add_patch(kind: String, hex: Vector2i, color: Color) -> void:
	var shape: CylinderMesh = CylinderMesh.new()
	shape.top_radius = 0.95
	shape.bottom_radius = 0.95
	shape.height = 0.01
	shape.radial_segments = 6
	shape.rings = 0
	var patch: MeshInstance3D = MeshInstance3D.new()
	patch.mesh = shape
	patch.position = ground(hex) + Vector3(0.0, HIGHLIGHT_HEIGHT, 0.0)
	patch.material_override = _flat(color)
	_mark(kind, patch)


## A hexagonal outline.
func _add_ring(kind: String, hex: Vector2i, color: Color, radius: float) -> void:
	var ring: Node3D = Node3D.new()
	var middle: Vector3 = ground(hex) + Vector3(0.0, HIGHLIGHT_HEIGHT + 0.02, 0.0)
	var corners: PackedVector2Array = HexLayout.new(radius).corners(Vector2i.ZERO)
	ring.position = middle
	for i: int in 6:
		var from: Vector3 = Vector3(corners[i].x, 0.0, corners[i].y)
		var to: Vector3 = Vector3(corners[(i + 1) % 6].x, 0.0, corners[(i + 1) % 6].y)
		ring.add_child(_bar(from, to, 0.07, _flat(color)))
	_mark(kind, ring)


func _add_route(kind: String, route: Array[Vector2i], color: Color) -> void:
	var hexes: Array[Vector2i] = _map_view.shown_map().unrolled(route)
	for i: int in hexes.size() - 1:
		var lift: Vector3 = Vector3(0.0, LINE_HEIGHT, 0.0)
		_mark(kind, _bar(
			ground(hexes[i]) + lift, ground(hexes[i + 1]) + lift, 0.09, _flat(color)
		))


func _mark(kind: String, node: Node3D) -> void:
	node.set_meta(&"kind", kind)
	_markings.add_child(node)
	_highlights[kind] = _highlights.get(kind, 0) + 1


## A thin box from one point to another, which may be higher or lower.
func _bar(from: Vector3, to: Vector3, width: float, material: Material) -> MeshInstance3D:
	var shape: BoxMesh = BoxMesh.new()
	shape.size = Vector3(from.distance_to(to), 0.02, width)
	var bar: MeshInstance3D = MeshInstance3D.new()
	bar.mesh = shape
	bar.position = (from + to) / 2.0
	var along: Vector3 = to - from
	bar.rotation.y = atan2(-along.z, along.x)
	bar.rotation.z = atan2(along.y, Vector2(along.x, along.z).length())
	bar.material_override = material
	return bar


func _fog_over(node: Node3D) -> void:
	node.set_meta(&"fogged", true)
	_overlay_material(node, _fog)


## Laid over every mesh below the node, so it works with any artist's model.
func _overlay_material(node: Node, material: Material) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).material_overlay = material
	for child: Node in node.get_children():
		_overlay_material(child, material)


## Colors the surfaces an artist has set aside for the owner.
func _tint(node: Node, color: Color) -> void:
	var instance: MeshInstance3D = node as MeshInstance3D
	if instance != null and instance.mesh != null:
		for surface: int in instance.mesh.get_surface_count():
			var material: Material = instance.get_active_material(surface)
			if material != null and material.resource_name == "owner":
				instance.set_surface_override_material(surface, _lit(color))
	for child: Node in node.get_children():
		_tint(child, color)


func _lit(color: Color) -> StandardMaterial3D:
	if not _lit_materials.has(color):
		var material: StandardMaterial3D = StandardMaterial3D.new()
		material.albedo_color = color
		_lit_materials[color] = material
	return _lit_materials[color]


## Unshaded, for markings. Shared between everything of one color.
func _flat(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var material: StandardMaterial3D = StandardMaterial3D.new()
		material.albedo_color = color
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if color.a < 1.0:
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_materials[color] = material
	return _materials[color]
