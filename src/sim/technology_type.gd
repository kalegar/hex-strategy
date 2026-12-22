class_name TechnologyType
extends Resource
## Definition of a technology, stored in data/technologies/<id>.tres.

@export var id: String
@export var name: String
## Science needed to research it.
@export var cost: int
## The IDs of the technologies that must be researched first.
@export var requires: Array[String] = []
