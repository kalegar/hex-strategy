class_name SetupSettings
extends Resource
## How a new game begins, stored in data/rules/setup.tres.

## Unit IDs given to each player, in this order. The first is selected on the
## first turn.
@export var starting_units: Array[String]
@export_file("*.json") var map_path: String
## One per player, repeating if there are more players.
@export var player_colors: Array[Color]
