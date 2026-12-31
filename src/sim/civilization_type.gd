class_name CivilizationType
extends Resource
## A people a player can lead, stored in data/civilizations.

@export var id: String
@export var name: String
## What its units, cities and borders are drawn in.
@export var color: Color = Color.WHITE
## For its cities, in the order founded. Cities are numbered once these run out.
@export var city_names: Array[String]
