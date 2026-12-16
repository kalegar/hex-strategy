class_name Yields
extends RefCounted
## What a tile produces for the city working it.

var food: int
var production: int
var gold: int


func _init(food_amount: int = 0, production_amount: int = 0, gold_amount: int = 0) -> void:
	food = food_amount
	production = production_amount
	gold = gold_amount
