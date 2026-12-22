class_name EmbarkSettings
extends Resource
## Numbers for land units crossing water, stored in data/rules/embark.tres.

## Whether land units can go onto water at all.
@export var enabled: bool = true
## The ID of the technology a player needs for it. Empty for none.
@export var requires_technology: String = ""
## Movement points per turn on water.
@export var movement: int = 2
## What an embarked military unit defends with.
@export var strength: int = 5
## Percent less damage done by an attack made from the water onto the shore.
@export var landing_penalty: int = 30
