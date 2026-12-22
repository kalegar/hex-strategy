class_name TechnologyType
extends Resource
## Definition of a technology, stored in data/technologies/<id>.tres.

@export var id: String
@export var name: String
## Science needed to research it.
@export var cost: int
## The IDs of the technologies that must be researched first.
@export var requires: Array[String] = []
## What researching it adds to, by the kinds in Research.BONUS_NAMES, each with a
## whole number above 0. Untyped, so that a mod's JSON can set it.
@export var bonuses: Dictionary = {}
