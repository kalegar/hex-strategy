class_name ProjectType
extends Resource
## Something a city can work on that is never finished: a part of its production
## becomes something else each turn. Stored in data/projects.

@export var id: String
@export var name: String
## ID of the technology it takes, or empty.
@export var requires_technology: String = ""
## Percent of the city's production that becomes each of these.
@export var gold_percent: int = 0
@export var science_percent: int = 0
