class_name Tile
extends RefCounted
## One hex of the map. Definitions are referred to by ID.

var terrain_id: String
## Empty for no feature.
var feature_id: String


func _init(terrain: String = "", feature: String = "") -> void:
	terrain_id = terrain
	feature_id = feature
