class_name PersonalityType
extends Resource
## One way for an AI player to behave, stored in data/personalities. It changes
## some of the numbers in data/rules/ai.tres for the players that have it.

@export var id: String
@export var name: String
## The numbers that differ, by their names in AiSettings. The rest are shared.
@export var overrides: Dictionary
