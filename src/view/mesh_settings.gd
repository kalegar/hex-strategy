class_name MeshSettings
extends Resource
## Which mesh the 3D view uses for each thing, stored in data/view/meshes.tres.
##
## Keys are "terrain/<id>", "feature/<id>", "unit/<id>", "improvement/<id>",
## "city" and "unexplored". A "terrain/<id>+<feature>" key, with more
## features in ID order, gives one mesh to a combination, in place of the parts. Each path is a scene or a mesh in the game's
## own files.
##
## A mesh is one hex size to the unit, with its origin at ground level in the
## middle of the tile. A road's runs from the middle to the edge to the east.
## Surfaces with a material named "owner" take the player's color.

@export var meshes: Dictionary[String, String] = {}
