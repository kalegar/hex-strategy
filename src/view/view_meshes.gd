class_name ViewMeshes
extends RefCounted
## Makes the 3D model for a thing, as the mesh table says, or a placeholder.

const PATH: String = "res://data/view/meshes.tres"
const _PLACEHOLDER: StringName = &"placeholder_mesh"

var _settings: MeshSettings


func _init(settings: MeshSettings) -> void:
	_settings = settings


static func load_default() -> ViewMeshes:
	var settings: MeshSettings = load(PATH) as MeshSettings if ResourceLoader.exists(PATH) else null
	if settings == null:
		push_warning("No mesh table at " + PATH)
		settings = MeshSettings.new()
	return ViewMeshes.new(settings)


## The file for a key, or an empty string if the table has none.
func path_of(key: String) -> String:
	return _settings.meshes.get(key, "")


## The keys whose meshes, stacked, make up a tile's ground.
func tile_keys(tile: Tile) -> Array[String]:
	if tile.terrain_id.is_empty():
		return ["unexplored"]
	var terrain: String = "terrain/" + tile.terrain_id
	if tile.features.is_empty():
		return [terrain]
	var both: String = "+".join([terrain] + tile.features)
	if _settings.meshes.has(both):
		return [both]
	var keys: Array[String] = [terrain]
	for id: String in tile.features:
		keys.append("feature/" + id)
	return keys


## A new model. Only the game's own files are loaded, since a scene can run code.
func create(key: String) -> Node3D:
	var path: String = path_of(key)
	if path.begins_with("res://") and ResourceLoader.exists(path):
		var resource: Resource = load(path)
		if resource is PackedScene:
			var model: Node = (resource as PackedScene).instantiate()
			if model is Node3D:
				return model
			model.free()
		elif resource is Mesh:
			var instance: MeshInstance3D = MeshInstance3D.new()
			instance.mesh = resource
			return instance
	return _placeholder()


static func is_placeholder(model: Node3D) -> bool:
	return model.has_meta(_PLACEHOLDER)


## Hard to miss.
static func _placeholder() -> Node3D:
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(0.4, 0.4, 0.4)
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color.MAGENTA
	box.material = material
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = box
	instance.position.y = 0.2
	var model: Node3D = Node3D.new()
	model.add_child(instance)
	model.set_meta(_PLACEHOLDER, true)
	return model
