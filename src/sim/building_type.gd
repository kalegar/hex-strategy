class_name BuildingType
extends Resource
## Definition of a building, stored in data/buildings/<id>.tres. Each city can
## have one of each. The effects are per turn.

@export var id: String
@export var name: String
## Production needed to build it.
@export var cost: int
@export var food: int
@export var production: int
@export var gold: int
@export var science: int
## Grows the city's borders, and adds to its owner's total.
@export var culture: int
## Adds to its owner's Faith.
@export var faith: int
## Adds to its owner's Happiness.
@export var happiness: int
## Ends the unrest of a captured city.
@export var ends_occupation: bool
## It can be built only in a city its owner took by force from whoever founded it.
@export var only_captured: bool
## Finishing it makes its city the capital.
@export var moves_capital: bool
## It has to be produced.
@export var cannot_be_bought: bool
## The ID of a building the city must already have before this one can be built or
## bought. Empty for none.
@export var requires: String
## Percent added to the city's maximum health. The bonuses of a city's buildings add.
@export var city_health_percent: int
## Percent added to the damage of the city's ranged attack. They add too.
@export var city_attack_percent: int
## Percent added to the production going into a land military unit. They add too.
@export var military_production_percent: int
## What a domestic trade route from its city carries: "food" or "production".
## Empty for none.
@export var supplies: String
## Connects its city by sea to the owner's others that have one. Only a city on
## the coast can have it.
@export var sea_link: bool
## Tiles further that the owner sees around the city's land.
@export var city_sight: int
## The ID of the technology needed to build one. Empty for none.
@export var requires_technology: String
## Amounts of strategic resources it uses up, by resource ID. Untyped, so that a
## mod's JSON can set it.
@export var requires_resources: Dictionary = {}
