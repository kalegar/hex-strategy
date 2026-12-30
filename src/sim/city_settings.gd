class_name CitySettings
extends Resource
## Numbers for cities, stored in data/rules/city.tres.

@export_group("Land")
## The fewest steps between two cities.
@export var min_distance: int = 4
## How far from its center a city can claim and work tiles.
@export var max_radius: int = 3
@export_group("Growth")
@export var food_per_citizen: int = 2
## Food needed for the second citizen, and how much more each one after needs.
@export var growth_cost_base: int = 10
@export var growth_cost_per_citizen: int = 5
@export_group("Borders")
## A city claims a tile for this much progress, plus some for every tile it
## holds above the free ones.
@export var border_cost_base: int = 10
@export var border_cost_per_tile: int = 3
@export var border_free_tiles: int = 7
## Culture each city makes a turn, before its buildings, and more for each
## citizen. It is what pays for the next tile.
@export var culture_base: int = 1
@export var culture_per_citizen: int = 1
@export_group("City center")
## The center tile yields at least this much.
@export var center_food: int = 2
@export var center_production: int = 3
@export var center_gold: int = 1
@export_group("Science")
## Science each city makes a turn, before its buildings.
@export var science: int = 3
@export_group("Production")
@export var max_queue: int = 8
## ID of the road a city is founded with.
@export var road: String = "road"
## An item that has not been first in the queue for more than this many turns
## loses some of its saved production each turn.
@export var stale_after_turns: int = 5
@export var stale_loss: int = 1
