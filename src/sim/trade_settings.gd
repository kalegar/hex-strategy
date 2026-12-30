class_name TradeSettings
extends Resource
## Numbers for trade deals and trade routes, stored in data/rules/trade.tres.

## Turns that gold per turn and open borders last.
@export var duration: int = 30
## Turns after peace before war can be declared again.
@export var peace_turns: int = 10
## Turns a trade route lasts.
@export var route_turns: int = 10
## A route earns this much gold a turn, plus a percent of the gold the cities at
## both ends make.
@export var route_base_gold: int = 1
@export var route_yield_percent: int = 5
## Percent of that a route by water earns.
@export var sea_route_percent: int = 200
## Percent of its home city's food or production that a domestic route delivers.
@export var domestic_percent: int = 25
## Gold for plundering a domestic route, which earns none of its own.
@export var domestic_plunder_gold: int = 10
## Routes a player can run at once before any technology adds to it.
@export var base_route_limit: int = 0
