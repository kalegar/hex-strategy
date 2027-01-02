class_name AiSettings
extends Resource
## Numbers that steer the AI players, stored in data/rules/ai.tres. They change
## what an AI chooses, never what it may do.

## One city is wanted for this many hexes of the map, within the limits below.
@export var hexes_per_city: int = 200
@export var min_cities: int = 2
@export var max_cities: int = 8
## Settlers on the way or being built at once.
@export var max_settlers: int = 1
## Military units kept out looking around.
@export var explorers: int = 1
## Military units kept in each city.
@export var defenders_per_city: int = 1
## Military units built beyond those, once there is nothing else to build. Cities
## then stand idle.
@export var spare_military: int = 2
## No military unit is built that would leave less gold than this coming in.
@export var min_gold_per_turn: int = 0
## How far from a settler a site for a city is looked for, and how far for the
## first city, which should not wait.
@export var settle_radius: int = 8
@export var first_city_radius: int = 2
## What a site is worth: the yields of the best land around it, each times its
## weight, with more on a coast and less for each step to get there.
@export var site_food_weight: int = 3
@export var site_production_weight: int = 2
@export var site_gold_weight: int = 1
@export var site_coast_bonus: int = 3
## What a tile never seen is guessed to be worth, so that a settler will go and
## look rather than settle for poor land.
@export var site_unseen_value: int = 3
@export var site_distance_penalty: int = 2
## A settler stops looking once where it stands is worth this much of the best.
@export var site_good_enough_percent: int = 100
## An enemy this near a city of its own threatens it.
@export var threat_radius: int = 4
## Soldiers built beyond the guards while at war.
@export var war_soldiers: int = 4
## A settler keeps further than this from an enemy.
@export var settler_danger: int = 3
## An attack is worth making if the damage it is expected to deal is at least this
## percent of the damage it is expected to take.
@export var attack_trade_percent: int = 75
## Turns a soldier of another player is remembered after it was last seen.
@export var memory_turns: int = 20
## Whether it ever declares war. It fights one declared on it either way.
@export var starts_wars: bool = true
## The first turn on which an AI may start a war.
@export var war_turn: int = 30
## It does so only with an army this percent of what it reckons the other has.
@export var war_strength_percent: int = 150
## And only with this many soldiers beyond its city guards.
@export var war_min_soldiers: int = 4
## Soldiers gathered near its own city nearest the target before an army moves on
## it, and how near that city counts as gathered.
@export var muster_soldiers: int = 3
@export var muster_radius: int = 3
## Ranged units wanted for sieges, built once there are more melee soldiers than
## this.
@export var war_ranged: int = 4
## A soldier with less than this percent of its health falls back to heal.
@export var retreat_health: int = 50
## Having fallen back, it stays in its own land until it has this percent.
@export var return_health: int = 80
## Forts wanted by each city near another player's.
@export var forts_per_city: int = 1
## A city this near another player's known city is near enough for Forts.
@export var fort_enemy_range: int = 10
## With this many soldiers by an enemy city, it is attacked even at a bad trade.
@export var siege_soldiers: int = 3
## What a city with no soldier seen at it is taken to be defended by.
@export var defender_unit: String = "warrior"
## It is outmatched with less than this percent of what it reckons an enemy has,
## and then offers peace on every turn that is a multiple of the interval.
@export var peace_outmatched_percent: int = 67
@export var peace_offer_interval: int = 5
## The percent of what the other's cities are worth that it asks for peace when
## war_strength_percent as strong as them, and more the stronger it is.
@export var peace_price_percent: int = 25
## What things offered for peace are worth in gold. Those given each turn count
## for each turn peace is sure to last.
@export var peace_resource_value: int = 3
@export var peace_luxury_value: int = 2
@export var peace_borders_value: int = 10
## What a city is worth, besides what a settler would cost to buy: each citizen,
## each strategic and luxury resource seen in its land, and this percent of the
## price of its buildings.
@export var city_value_per_citizen: int = 30
@export var city_value_strategic: int = 30
@export var city_value_luxury: int = 20
@export var city_value_building_percent: int = 25
## A city that would change hands is worth less by the gold its distance from the
## capital would cost over this many turns.
@export var city_value_upkeep_turns: int = 15
## What it asks for peace moves by this percent of its war score.
@export var war_score_price_percent: int = 50
## With a war score this far below nothing, it gives in: it takes and offers plain
## peace, however its army compares.
@export var war_score_give_in: int = 30
## It gives in too once war weariness takes this much Happiness, winning or not.
@export var war_weariness_give_in: int = 15
## Once a score in a war can go no further, what it asks for peace falls to
## nothing over this many turns.
@export var war_price_fade_turns: int = 20
## Deals at peace are judged by the values above. What comes to it over time counts
## for this many turns, as war can end it, and what it gives for all of them.
@export var deal_receive_turns: int = 15
## It offers deals of its own on every turn that is a multiple of this.
@export var deal_offer_interval: int = 5
## It pays for a strategic resource only up to this much to hand, and sells only
## what is beyond it.
@export var deal_resource_wanted: int = 2
## What a spare copy of a luxury costs it, as a percent of what its last one does.
@export var deal_spare_luxury_percent: int = 25
## A city with this many citizens fewer than another is much smaller, and worth
## supplying from it before trading abroad.
@export var supply_size_gap: int = 3
## A soldier plunders a caravan only with no enemy soldier this near it.
@export var plunder_danger: int = 2
## Workers wanted for each city, and the most in all.
@export var workers_per_city: int = 1
@export var max_workers: int = 6
## What a job for a worker is worth: connecting a resource, each point of yield an
## improvement adds (weighted as for a city's site, and double for what the city
## is short of), more for a tile a citizen is on, and a stretch of road between
## its cities. Each step to get there takes off the penalty.
@export var worker_strategic_value: int = 100
@export var worker_luxury_value: int = 40
@export var worker_yield_value: int = 5
@export var worker_worked_bonus: int = 10
@export var worker_road_value: int = 24
## What building a Fort is worth to a worker.
@export var worker_fort_value: int = 22
@export var worker_distance_penalty: int = 3
## A city with less spare food than this is short of food, and otherwise of
## production.
@export var worker_food_surplus: int = 2
## A worker keeps settler_danger from an enemy in sight, and from where one was
## seen for this many turns after.
@export var worker_caution_turns: int = 3
## A city short of production or gold counts it for this percent of the usual when
## placing citizens. So does food, where that would leave it starving.
@export var work_need_percent: int = 300
## A building is bought only with this much gold left after, and as many turns of
## any gold being lost. None is bought that the city will finish within
## buy_skip_turns.
@export var buy_gold_reserve: int = 50
@export var buy_reserve_turns: int = 10
@export var buy_skip_turns: int = 3
## A Palace is built only where moving the capital there would leave this much
## more gold a turn, counting what distance costs and what connections earn.
@export var palace_min_gain: int = 2
## Technology IDs to research, first wanted first. Then the cheapest.
@export var research_order: Array[String] = []
## Building IDs to build, first wanted first. Then the cheapest.
@export var build_order: Array[String] = []
## Ships wanted, by unit ID, in the order to build them. An ID may be repeated.
@export var fleet: Array[String] = []
