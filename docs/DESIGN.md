# Hex Strategy: Design Document

*Working title.*

Items marked **(proposed)** have not been confirmed yet.

## 1. Vision

A turn-based 4X strategy game on a hex grid, set in an original fantasy world. Each player leads a civilization, founds cities, raises armies, builds buildings and wonders, and competes for one of several victories. Civilization V is the main genre reference; names, art, text and content are our own.

## 2. Pillars

1. **Position matters.** Terrain and one-unit-per-hex make movement and placement real decisions.
2. **Several ways to win.** Each victory path should reward a different style of play.
3. **Multiplayer from the start.** Every rule is designed for several players acting through a single authority.
4. **Readable.** A player can see why something happened and predict what an action will do.

## 3. Decisions so far

| Topic | Decision |
| --- | --- |
| Engine / language | Godot 4.7, statically typed GDScript |
| Visuals | 2D top-down, with a 3D preview behind a setting |
| Setting | Fantasy; magic is expressed through units, abilities and wonders, with no separate mana or spell system |
| Players | Full game targets 2 to 12+ |
| Turns | Hybrid: simultaneous at peace, alternating between players at war. AI players always go after the humans |
| Online hosting | Player-hosted and dedicated server, running the same rules code |
| Unit stacking | One military unit per hex, and any number of civilian and trade units |
| Combat | Instant, both sides take damage, small randomness |
| Cities | Population works nearby hexes; borders expand |
| MVP opponent | Hotseat (two humans, one machine) |

## 4. Core game

### 4.1 Map

- Hex grid, pointy-top, stored in axial coordinates.
- Each tile has a terrain type, any number of features (forest, hills), optional resource and an owner.
- Terrain sets yields, movement cost and defence.
- The MVP loads a hand-made map from a data file. Procedural generation comes later.
- A map can wrap east to west, like the side of a cylinder, but never north to south (`wraps` in the map file). Neighbours, distance, sight, movement, combat and borders all take the shorter way round. Both views pan east and west without end and draw across the seam. A wrapping map needs at least 60 columns, and the camera cannot zoom out far enough to show any of it twice, which the tilted 3D view reaches sooner. The game is played on `wide_seas.json`.

### 4.2 Turns

A **turn** ends when every living player has finished it.

- **At peace:** all players act at the same time. The authority applies actions in the order it receives them.
- **At war:** players who are at war act one after another. Everyone else keeps playing simultaneously.
- **War chains:** if A is at war with B, and B with C, all three form one group and act in sequence. Separate wars run in parallel.
- **Declaring war:** takes effect at once, and attacks are allowed immediately. Only a player you have met can be declared on. After peace it cannot be declared again between the two for 10 turns, a number set in `data/rules/trade.tres`.
- **Making peace:** through a deal holding a peace treaty (section 4.9). The turn order changes from the next turn.
- **Rest of the declaring turn:** actions stay live, first come first served. Alternating order starts with the next turn.
- **Turn order:** the same every turn. At war, players act in player order; in hotseat, each turn starts with the first player.
- **Turn timer:** needed for online play; not in the MVP.
- **AI players:** act only after every human has finished the turn, at peace and at war, one at a time in player order. Only humans act simultaneously, and humans at war keep their alternating order among themselves (a war chain through an AI still joins them). An AI may attack on the turn it declares war.
- **Hotseat:** simultaneous players simply take the device one after another, with a hand-over screen between them. With only one human, as against the computer, there is none.
- **Ending your turn:** no offer to you can be left unanswered (accept it, reject it or counter it), every city needs something to build, a player with a city needs something to research (section 4.8), and every unit needs to have used its movement or been given an order. An AI may leave a city with nothing to build only while it can build neither Gold nor Science Production.

**AI players** (section 7.7) answer an offer the moment it is made, while the player who made it is still in their turn. This is the one thing an AI does out of turn. An offer from an AI waits for the human's turn like any other, and then opens the deal screen by itself, one offer after another. The screen can be closed to decide later. An offer from a human does not open by itself. Every waiting offer is listed with the messages, with a button that opens it, and the end turn button leads to it. One that arrives after its recipient has finished the turn waits for their next.

**Unit orders**

- **Queued move:** right-clicking beyond a unit's reach sends it there over several turns. The unit sets off at once with the movement it has, and does so again if given a new destination. On later turns it moves only when the player ends the turn, so it can be cancelled first. If it cannot end a turn's move where it should, the queue is dropped and the turn goes on until the unit is given orders. So it does if a unit arrives with movement left.
- **Aiming a move:** with a unit selected, holding the right button previews the way to the hex under the pointer, with the turns it takes if more than one, and letting go gives the order. The map pans while the pointer is near the edge of the screen. Esc, or letting go off the map, gives it up. A queued route is shown whenever its unit is selected.
- **Skip:** leaves the unit out for this turn. Moving it cancels the skip.
- **Sleep** (civilians) and **Fortify** (military): the unit rests until the player selects it. A fortified unit defends 20% better until it moves or attacks.
- **Alert** (any unit): sleeps, and fortifies if military, until an enemy at war comes into the unit's own line of sight. It stays dug in after waking.
- Orders are private. Others can see that a unit is fortified, but not its orders.

### 4.3 Units

- Military, civilian and trade classes. A hex holds at most one military unit per owner and any number of that owner's civilians, and units of different owners never share a hex, except during a capture, which takes every civilian there. Trade units (section 4.10) are the exception: any number of them share a hex with anyone.
- A unit can move through another player's units unless the two players are at war.
- **Swapping places.** Ordering a military unit, ships included, onto another of its owner's swaps them, if both can make the trip this turn, at any distance. Each pays for its own way, and the other's order and queued move end. If the other cannot make the trip, the ordered unit stops short of it. A move queued from further off does not swap: finding the unit still there, it is cancelled. Two units queued onto each other's tiles swap when the turn ends.
- **Borders are closed.** A unit cannot enter another player's territory unless the two are at war, or the owner has opened their borders to it. Movement goes by the borders the player knows of, so one not yet seen stops the unit when it gets there. A unit caught inside, after peace is made, an agreement ends or borders grow over it, is moved to the nearest free tile it may be on, on land or water as it was if it can. A new unit never appears in closed territory, and a civilian cannot be captured inside a third player's borders.
- **Declaring war from the map.** Ordering a unit to a tile in closed territory asks whether to declare war on its owner, if war is all that stands in the way. Confirming declares it and carries out the order, queued if it takes more than a turn. A tile holding one of their units or cities is only marked as a target, and the attack is left to the player. There is no prompt for land merely crossed, for an owner not met or not known to the player, or while the player cannot act, and while a peace treaty holds the player is told for how long instead. A queued move that finds borders closed stops, without asking.
- Zone of control: entering a tile next to a military unit of a player at war with you uses up the rest of the unit's movement. Any unit is stopped, but only military units exert control. A unit that starts its turn there can leave freely. Previews and move orders use only the enemies you can see, and the enemy cities you remember, so an unseen enemy is not revealed; the unit just stops when it gets there. A city does not exert control by itself, but a military unit stationed in it does.
- Stats: movement points, health, melee strength, ranged strength and range, sight.
- Settlers found cities and are consumed.
- Scouts move farther than they can see.
- Workers build improvements (section 4.7).

**Naval units** (`naval` in the unit's file) move on water (`water` in the terrain's file). The Trade Ship is one (section 4.10), and the rest are military. Today those are the Galley (ranged, like the Archer) and the Trireme (melee, like the Warrior), both with 4 movement and costing half as much again. The Trireme requires Sailing, and the Galley, which can attack from a distance, Navigation.

- Only a coastal city, one with water directly beside it, can build them. A lake of one tile counts. A new ship appears in the city or on the water beside it, and waits if there is no room.
- Ships cannot enter land, apart from their owner's cities beside the water, which act as ports. Land units enter water only by embarking.
- Zone of control does not cross the shore. A ship, in port or not, exerts it on the water; land units exert it on land.
- Across the shore only ranged attacks work: galleys fire on land units and cities, and land ranged units and cities fire on ships. A trireme and a melee unit on land cannot attack each other. The exception is a city: a trireme can attack and capture a coastal city from the water.
- A ship in a city adds to its defence and is lost if the city falls.
- Military ships count toward upkeep. They heal only in their owner's territory (the amounts outside it are `naval_healing_neutral` and `naval_healing_hostile` in `data/rules/combat.tres`, both 0).

**Embarked units.** With Sailing, military and civilian land units can move onto water, where they are embarked, and from there back onto land. A unit whose file sets `can_embark` to false cannot, which is meant for trade units. The numbers are in `data/rules/embark.tres`.

- Embarked units have 2 movement, whatever they have on land, and 3 with Navigation, from the turn it is researched. Getting on or off the water uses up the rest of a unit's movement. Nobody puts to sea on finding that unexplored ground is water.
- A water tile holds one ship, one embarked military unit and any number of embarked civilians, of the same player. The ship shields the others: it has to be sunk first.
- Embarked units cannot build, found cities, fortify or attack at sea, and they exert no zone of control. They can sleep and go on alert.
- An embarked military unit defends with strength 5, without bonuses, and does not hit back. Galleys, triremes, land ranged units and cities can attack it. Land melee units cannot. A ship captures an embarked civilian.
- **Landing attack:** an embarked melee unit can attack an adjacent unit or city on land, doing 30% less damage. If it wins it goes ashore; otherwise it stays embarked. Either way its turn is over.
- Embarked units heal only in their owner's territory.

### 4.4 Combat

- Damage depends on the strength ratio, terrain and health, with a small random factor rolled by the authority.
- Melee attackers take damage back. Ranged attackers do not.
- Units heal when they do not act: 15 health a turn in their own territory, 10 in neutral land (including other players' land at peace) and 5 in the territory of a player they are at war with. The amounts are in `data/rules/combat.tres`.
- Cities have health and defence and are captured by a melee unit. A city's maximum health is the base number in `data/rules/combat.tres` plus what its buildings add, and it heals back up to the new maximum. A captured city keeps its buildings and their bonuses.
- Taking a city costs the attacker the damage it strikes back with, leaving at least 1 health. A city that is captured, or received in a deal, cannot fire until the next turn.
- A melee winner survives the fight and advances. A civilian on its own is captured; ranged units cannot attack one.
- A unit attacking from its own city, or from a Fort on anyone's land, holds its post: it does not advance after destroying a unit, so a civilian left there is not captured, and it captures a lone civilian without moving. Taking a city is the exception: the captor moves in. A Fort here is any improvement that gives a defence bonus.
- Ranged units can fire on anything in range that their owner can see and that they have a clear line to themselves, by the rules of sight (section 4.6). Another unit seeing behind a mountain does not let them fire there, while one seeing past their own sight, along a clear line, does. They can weaken a city but not take it.\n- **Firing range.** Selecting one of your ranged units or cities outlines, dashed, the hexes it can fire into now.
- A unit stationed in a city adds to its defence and is lost if the city falls. A captured city loses a citizen and its production queue, and keeps its buildings.
- A city can fire once a turn on an enemy military unit within its range (2) that its owner can see and that it has a clear line to from its own tile, without return fire. Its strength falls as it is wounded. It cannot fire on civilians or cities. Select the city and right-click the target; the damage is previewed. Range and strength are in `data/rules/combat.tres`. Cities do not fire on their own.
- An attack uses up the unit's turn.
- A player is told when they are attacked: what was hit and what they lost, with several attacks summed up for each attacker. The message never says where an attack came from. In hotseat it waits for their turn. A city losing a citizen to hunger is reported too.
- **Finding the place.** Clicking a message about something on the map takes the camera there. Each line is clicked on its own, and one summing up several places goes to each in turn. Each attacker has its own line, which leads to what was hit, never to where the attack came from. Messages with no place take no click.

### 4.5 Cities

- Each population point works one hex within the city's borders, producing food, production and gold.
- Food drives growth. Production builds one queued item at a time. Gold is a shared treasury.
- Gold pays for upkeep, of military units, roads (section 4.7) and cities far from the capital (below), and for buying buildings. Each player has 10 free military units, and each one beyond that costs 1 gold a turn. Civilian units are free. Scouts count as military. Upkeep is taken after the turn's income. If the treasury cannot cover it, gold drops to 0 and the turn counts as unpaid. No unit is disbanded. For each unpaid turn in a row, the player's military units deal 5% less damage (up to 40%), and after 3 unpaid turns the cities also lose 10% of their production for each further turn (up to 50%). Cities are not weakened in combat. As soon as upkeep can be paid again, all the penalties end. A city connected to its owner's capital earns gold (below). Road upkeep and the cost of distance are part of the same sum, with the same penalties. The turn bar says when upkeep is unpaid and what it costs. A building can be bought from the City Screen for 4 times its production cost, and is added at once and leaves the queue if it was there. Units cannot be bought. Production already saved stays for the next item. The free limit, the upkeep, the price multiple and the penalties are in `data/rules/economy.tres`. The gold line in the turn bar shows income, upkeep and the net a turn.
- **Distance from the capital.** A city more than 6 tiles from its owner's capital costs 1 gold a turn for every 4 tiles beyond that, or part of them: 1 gold from 7 to 10 tiles, 2 from 11 to 14. Tiles are counted the shorter way round a wrapping map. Neither a Courthouse nor a road connection lowers it. A Palace, which moves the capital, changes what every city costs. The City Screen shows a city's share, and the turn bar the total within the upkeep. An AI founds no city whose distance it could not pay for, counting the gold of the city's own tile. The free distance and the rate are in `data/rules/economy.tres` (`capital_free_distance` and `distance_per_gold`).
- **City connections.** A city connected to its owner's capital earns 1.1 gold a turn for each of its citizens and 0.15 for each of the capital's, less 1, and never less than 0 (`connection_gold_*` in `data/rules/city.tres`). Fractions are paid; what the player is shown is rounded. A road connects through any land but that of a player at war with the owner. A **Lighthouse** (Navigation, coastal cities only) connects its city by sea to the owner's others with one, and to a coastal capital, which needs none. Both ends must be on the same water, explored all the way. Road and sea links chain, and units cut neither. The gold counts as the city's in what its international trade routes earn.
- A city saves production separately for each kind of item, and only the first in the queue gains any. An item moved down or removed keeps what it had. Finishing or buying one forgets it, and production beyond the cost carries to the next item. A captured city loses it all. Nothing is saved while the queue is empty. A finished unit with no free tile in or next to the city waits.
- An item that has not been first in the queue for more than 5 turns goes stale, and loses 1 saved production a turn until it is first again. This stops a city from readying many items to finish in a row. The City Screen says when an item is losing production. The numbers are in `data/rules/city.tres`.
- On the map, a city's label has a second line for the viewer's own cities: the current item and the turns left (for example "Archer: 3 turns"), "waiting for room" for a finished unit with no free tile, or "Nothing queued". The turns match the City Screen. Other players' cities show no production. Clicking either line opens the city.
- A city can have one of each building.
- A Library adds 2 science a turn (section 4.8).
- A building can require another that the city has finished building. Until then it is not offered in the production list, and the rules refuse to queue or buy it. Queueing the requirement is not enough.
- Defensive buildings (section 4.4): Walls add 50% to a city's maximum health. A Castle requires Walls and adds another 50% health and 50% to the damage of the city's ranged attack. The bonuses add together. They are set in each building's data file (`city_health_percent`, `city_attack_percent`, `requires`).
- Tiles are assigned automatically, with manual override.
- Borders expand as the city accumulates Culture toward its next tile, up to 3 tiles from the center. The first city to claim a tile keeps it.
- **Early buildings.** A Well (+1 food), Hunting Lodge (+1 production), Trading Post (+1 gold), Palisade (+25% city health, adding to Walls) and Watchtower (its owner sees 1 tile further around that city's land) can be built from the start, at 20 each. A Forge (Iron Working, 40) gives +1 production, and 10% more goes into land military units, keeping the fractions; ships, settlers, workers and caravans gain nothing from it, and it uses up no Iron.
- **Capital.** A player's capital is the first city they found, until a Palace (Masonry, 80) moves it. A Palace can be built only in a city that is not the capital, cannot be bought, and makes its city the capital when finished, which removes any other. If the capital is captured or traded away, its Palace is lost and the capital returns to the original one if held, and otherwise goes to the largest city. The original capital keeps counting for domination (section 5), and still cannot be traded. A diamond marks an original capital and a star the current one, in both map views. Cities are connected to the current capital, and their distance from it costs gold (above).
- **Gold and Science Production.** Something a city can work on that is never finished. Each turn 50% of its production, rounded down but at least 1 while it makes any, becomes gold (needs Currency) or science (needs Writing), and the rest is lost. It counts as something to build, cannot be bought, and can only be last in a queue: anything added goes in ahead of it, and choosing the other takes its place. Production saved toward other items is kept and goes stale as usual, and what was left over from a finished item waits for the next real one. A city in resistance gets nothing from it. They are defined in `data/projects/`.
- **Happiness.** One number for each player, worked out from how things stand, and seen only by them. It starts at 5. Each different luxury they have, connected or received in a deal, adds 3, and further copies add nothing. An Alehouse, which can be built from the start, adds 2, and a Theatre (Calendar) adds 3. Each citizen takes off 1, each city after the first 2, and unpaid upkeep 3. Each captured city takes off 4 until it has a Courthouse, which costs 30 and can be built from the start. A city is captured if it was taken by force by someone who did not found it; one received in a deal is not, and its founder taking it back ends it. Capturing a city destroys its Courthouse, so each captor has to build their own; a deal leaves it standing. A captured city is also in **resistance** for 1 turn, and 1 more for every 5 citizens it has left (so 1 to 4 citizens resist for 1 turn, and 5 to 9 for 2): it builds nothing and can buy nothing, though what to build next can be chosen. At 5 or more the player is very happy: cities need 20% less food to grow, and each makes 1 more Culture. Below 0 they are unhappy: cities need twice the food to grow. At -5 or less their cities do not grow, though they can still starve, and produce 25% less. The turn bar shows the number, and on hover where it comes from. The numbers are in `data/rules/city.tres`, and a building's in its `happiness`.
- **Faith.** Buildings give Faith each turn; a city makes none of its own. A Burial Site, which can be built from the start, gives 1. It adds to one total for its owner, which only they see, and which nothing spends until Religion is built (section 4.11). The City Screen shows each city's, and the turn bar the total once there is any.
- **Culture.** Each city makes 1 Culture a turn, plus 1 for each citizen, plus what its buildings give (a Monument gives 2). The next tile costs 10, plus 3 for each tile the city holds above 7. The same Culture also adds to its owner's total, which only they see, and which nothing spends yet. A captured city loses its progress toward the next tile, and the total is kept. A city traded in a deal keeps its progress. The City Screen says when the border next grows, and the turn bar shows the total. The numbers are in `data/rules/city.tres`, and a building's in its `culture`.
- A new city is named after its founder and numbered, taking the first number that gives a name no city has, so no two cities ever share one.
- Cities are at least 4 tiles apart. A city the player has seen, even if it is now out of sight, counts: "Found city" is disabled and the rules refuse the order without costing the turn. A city the player has never seen still counts, but only trying reveals it, and that costs the settler its turn.
- A player sees their own territory and the tiles next to it.

### 4.6 Visibility

Each player has unexplored, explored and visible tiles. The authority decides what each player may know.

An explored tile out of sight shows what the player last saw there: the ground, borders and any city, drawn fogged. Changes appear when the tile is seen again. Units are not remembered. A remembered city cannot be attacked, and another player's production is never shown. A player who loses a city knows it at once.

Units see in a straight line. Terrain and features have a height, and a tile can be seen but not seen past if its height is above the level the viewer stands at. Forests are height 1, hills and mountains height 2. A unit on hills stands at level 1, so it sees over forest, but not past other hills or mountains. Standing in forest raises nothing. A tile can hold both forest and hills; their yields, movement cost and defence add up.

A move order is judged only on what the player knows, as is whether it offers war (section 4.3). Routes go around an enemy city the player remembers, judged by who held it when last seen. If something unseen is in the way, the unit stops on the last free tile before it and keeps its remaining movement.

**Meeting.** Players start as strangers. Two meet when either has a unit or city of the other in sight, whether seen by a unit, a city or its land. Meeting is mutual and permanent, and both are told. A player's view holds nothing about those they have not met: no names, wars or news of them. The exception is a border in sight, which shows in its owner's color without naming them. Once the game is over, everyone is named.

**War score.** Each side of a war has a score, which starts at nothing with each war and stays between -100 and 100 (`war_score_max`). A point stands for 10 gold (`war_score_gold_per_point`). Destroying or capturing a unit gains its purchase price and costs its owner the same, whether it falls in a fight, to a city's shot, with a captured city, or is a trade unit plundered. Capturing a city does the same with what the city is worth (section 7.7), and a city handed over in a deal does not count. Each turn a player spends more gold than comes in costs them 1 (`war_score_losing_gold` in `data/rules/combat.tres`), in each of their wars. Once a war has gone on for 15 turns, each score in it that is not nothing moves 1 further from nothing every turn after (`war_score_attrition_after` and `war_score_attrition`). **War weariness:** a quarter of the attrition of all a player's wars comes off their Happiness (`war_weariness_percent`), falling on both sides alike, and lifts when peace is made. Both sides see both scores, on the diplomacy screen. Nobody else does.

**Diplomacy.** A screen for one met player shows whether you are at war or peace, and offers to declare war or to trade, and lists the agreements between the two. While peace still holds, it says for how many turns. Either side can end open borders, or an agreement that was a gift, early. Gold per turn or a resource that was paid for, meaning the other side of the deal gave something for it (a peace treaty counts), can be ended early only by the one receiving it. War ends everything. It opens from the Diplomacy list in the HUD or by clicking one of their cities.

### 4.7 Workers and improvements

A worker builds on the tile it stands on, over several turns, and is not used up. The work stays on the tile: moving the worker pauses it. A working worker does not hold up the end of the turn. Improvements are data.

| Improvement | Turns | Effect | Ground |
| --- | --- | --- | --- |
| Farm | 3 | +1 food | Grassland, plains or desert without hills or forest |
| Mine | 4 | +1 production, +2 on hills | Hills, or plains or desert without forest |
| Fort | 4 | +50% defence for military units | Any passable land |
| Road | 2 | Half a movement point per step, except in enemy land | Any passable land |

- A tile holds one improvement and also a road. A new improvement replaces the old one.
- Farms, mines and forts are built only in your own territory. Roads can also be built in unowned land. Nothing is built in another player's.
- The road discount needs a road at both ends of the step. A city is founded with a road on its tile. Anyone may use any road.
- What a road step costs depends on whose land the tile entered is in: the mover's own, neutral (unowned, or a player at peace) or enemy (a player at war). `movement_cost`, `neutral_movement_cost` and `enemy_movement_cost` in the road's file set the three: half a point, half a point and no discount (0). Paths go by the borders the player knows of; a move pays for the land as it is.
- **Why roads cost gold.** Road upkeep and city connections (section 4.5) are there to discourage filling your land with roads: build connections only where they are needed, and when you can afford them.
- **Road upkeep.** Each tile of road costs gold a turn (`upkeep` in the road's file, 1). The road under a city is free. The owner of the land pays, whoever built it, and on unowned land the player who built it does, so a later claim moves the cost. The tile panel says who pays.
- **Removing a road.** A worker can remove the road where it stands, if it is on its owner's land, or unowned land and its owner built it. Never under a city. It takes 1 turn (`removal_turns`).
- **One worker at work on a tile.** Several workers can share a tile, but only one works it. Another told to start anything there, to build or to remove the road, takes over: the first is active again, and the work done stays.
- A Fort's bonus adds to the terrain and fortify bonuses, whoever owns the land.
- Improvements cannot be damaged yet.

**Resources.** A map places resources on land tiles (`data/resources/`). A resource adds to its tile's yields, improved or not, and a worker can build its improvement there whatever the terrain.

| Resource | Bonus | Connected by | Revealed by | Amount |
| --- | --- | --- | --- | --- |
| Iron | +1 production | Mine | Mining | 2 to 4 |
| Horses | +1 production | Pasture (3 turns, +1 production) | Animal Husbandry | 2 to 4 |

- Until a player has the technology, the resource is hidden from them and gives them nothing.

**Luxuries** are always visible, and pay before they are improved. They raise Happiness (section 4.5), and can be traded.

| Luxuries | Bonus | Connected by |
| --- | --- | --- |
| Gold, Copper, Silver | +2 gold | Mine (Mining) |
| Salt | +1 gold, +1 food | Mine (Mining) |
| Wine, Cotton, Spices, Sugar, Silk | +2 gold | Plantation (4 turns, +1 gold; Calendar) |
| Furs, Ivory, Truffles | +2 gold | Camp (3 turns, +1 gold; Trapping) |
- A resource is connected while it is in its owner's territory, its owner has the technology to see it and to build its improvement, and it has that improvement or a city on it. A city connects it at once, or as soon as the technology is researched.
- A player's total of a strategic resource is the sum of the amounts on their connected tiles, so it follows the land. The turn bar shows it.
- A tile's amount is rolled when the game starts, unless the map fixes it.

**Using.** A unit or building can use up an amount of a strategic resource (`requires_resources`).

| Unit | Strength | Movement | Cost | Needs |
| --- | --- | --- | --- | --- |
| Horseman | 24 | 4 | 25 | 1 Horses, Animal Husbandry |
| Swordsman | 28 | 2 | 30 | 1 Iron, Iron Working |

- A city takes the amount as the item becomes its current one, and releases it if the item is moved down or removed. A finished unit or building keeps it, and a unit that dies gives it back.
- An item cannot be made current without enough. One that reaches the front anyway (the item before it finished or was removed) waits there, gaining no production, and its owner is told.
- If supply is lost, what exists is unaffected and the amount remaining goes negative. Nothing that needs it is built until it is no longer negative.
- The turn bar shows what remains, and on hover the total, used and remaining.

### 4.8 Research

- Each city makes 3 science a turn, plus what its buildings add. The base is in `data/rules/city.tres`, and a building's amount is `science` in its file.
- Technologies are data (`data/technologies/`), each with a cost and the technologies it requires. Later ones cost more.
- A player with a city chooses what to research. Choosing a technology with unresearched requirements queues the whole path to it, the cheapest available first (ties by id). Choosing something else replaces the queue.
- Each turn the science goes into the current technology. As a turn starts, one that has reached its cost is researched, and the next in the queue begins. Each technology keeps its points when the player switches away.
- Science beyond the cost, or earned with nothing chosen, is stored and goes into the current technology at the next turn.
- A player cannot end their turn with a city and nothing queued, unless everything is researched.
- The technology tree screen opens from the Research button, and from the end turn button when something must be chosen. Columns follow the requirements, with a line to each one. Each technology is shown as researched, researching, queued, available or locked, with its cost, saved progress, turns until it would be done (counting what has to come first) and what it unlocks. Clicking one chooses it and closes the screen. The queue is listed at the top. The layout is worked out from the data.
- Research is private: other players see none of it.
- A unit, building or improvement can require a technology (`requires_technology` in its file). Until its owner has researched it, it is not offered in the production list or to workers, and the rules refuse to queue, buy or build it. A captured city keeps buildings its new owner has not researched, with their bonuses. What is already on the map stays usable, including the road a city is founded with.
- Without any research a player can build the Settler, Warrior, Scout, Worker, Monument, Burial Site, Alehouse, Courthouse, Well, Hunting Lodge, Trading Post, Palisade and Watchtower. Each player starts with a Settler, a Warrior and a Worker (`data/rules/setup.tres`).
- Sailing also allows embarking (section 4.3).

| Technology | Cost | Requires | Unlocks |
| --- | --- | --- | --- |
| Agriculture | 30 | | Farm, Granary |
| Mining | 30 | | Mine, Workshop, reveals Iron |
| Archery | 30 | | Archer |
| Animal Husbandry | 30 | | Pasture, Horseman, reveals Horses |
| Calendar | 60 | Agriculture | Plantation |
| Trapping | 30 | | Camp, Scout |
| Iron Working | 60 | Mining | Swordsman |
| Sailing | 30 | | Trireme, Embarking, 1 trade route |
| Roads | 30 | | Road, Trade Caravan, 1 trade route |
| Writing | 30 | | Library |
| Masonry | 60 | Mining | Walls, Fort |
| Currency | 60 | Roads, Writing | Market, 1 trade route |
| Engineering | 120 | Masonry, Currency | Castle |
| Guilds | 120 | Currency | 1 trade route |
| Navigation | 60 | Sailing | Galley, Trade Ship, embarked units move 1 further, 1 trade route |

- Besides unlocking things, a technology can give bonuses (`bonuses` in its file), which add up. The kinds are trade routes and embarked movement; a new technology using one needs no code.

### 4.9 Trade

A **deal** is what each of two players who have met gives the other, put together in a dialog with theirs on the left and yours on the right. It happens all at once, and only when both have agreed.

After an offer to an AI player the dialog stays open and shows the answer. An accepted deal is shown as it was made until the dialog is closed. One that is refused, or has lapsed, keeps its terms, which must be changed before they can be offered again. An offer to a human closes the dialog, as they answer later.

| Item | What it does |
| --- | --- |
| Gold | A sum, paid once |
| Gold per turn | Paid each turn for 30 turns |
| Open borders | The giver lets the receiver's units in, for 30 turns. One-sided |
| City | The city and its land change hands. It keeps its population, buildings and saved production, loses its queue, and the old owner's units are moved out |
| Peace Treaty | Ends a war. Listed only at war, and always on both sides |

- At most one offer stands between two players. The other player sees it on their turn and can accept it, reject it, or change it and send it back. The sender can withdraw it.
- An offer lapses if it can no longer be honoured when accepted, or if either player attacks or declares war on the other.
- At war, a deal must hold a peace treaty. It may also carry anything else, given or asked for.
- No original capital can be traded, whoever holds it. Nor can a deal leave its giver without a city: one received in the same deal does not count as kept.
- A side cannot give what it does not have. Asking for more than the other has is allowed, so as to reveal nothing, and the offer lapses if accepted.
- Nobody can offer more than they have: gold from the treasury, spare resources, and no more gold per turn than they gain each turn, after upkeep and what they already pay. More may be asked for than the other has, as it is not known, and the deal then lapses.
- Gold per turn is paid before military upkeep. A payer who cannot cover it pays what they have.
- War ends gold per turn and open borders both ways.
- Only the two players in a deal or agreement know of it.
- The duration is in `data/rules/trade.tres`. Each kind of item is its own script, so more can be added without changing the dialog or the deal rules.

Alliances, defensive pacts and tradeable resources come later.

A strategic resource can be given as an amount, for 30 turns like gold per turn. A player can give only what they have connected themselves and are not using. A luxury is given one copy at a time, even their only one, and not again to a player already receiving it.

### 4.10 Trade routes

A **Trade Caravan** (a trade unit, built in cities, 2 movement, no upkeep, needs Roads, cannot embark) runs a route from the city it is in to a city of a player its owner is at peace with and knows of, or to another of its owner's (below). It is never ordered to move. While idle in one of its owner's cities it can be given a route, or moved at once to another of their cities, which uses its turn.

A **Trade Ship** (a trade unit that is also a naval one, 4 movement, costs 30, no upkeep, needs Navigation) does the same by water. Only a coastal city can build it, and it can be moved only to another coastal city, whether or not water joins the two. Below, what is said of caravans holds for ships too, except where noted.

**Limit.** A player can run only so many routes at once: none to start with, and one more for each of Roads, Sailing, Currency, Guilds and Navigation. A finished or plundered route frees its place at once. The turn bar and an idle caravan show the routes used and allowed.

**Assigning.** A route lasts 10 turns. The way there is the shortest over land its owner has explored, ignoring terrain costs, roads, borders and units, and can be at most turns x movement / 2 tiles long (10 for a caravan), so that there is time to get there and back: 20 for a ship. A ship's way is over explored water, and through any city on it. A player has at most one route from a given city to a given city; the reverse is a different route.

**Travel.** At the end of each turn the caravan moves its full movement along the way, going back and forth, and on its first way out a caravan lays a road where there is none, so one removed later stays removed. When the 10 turns are up it returns home at once, idle. Nothing stops it or moves it, war does not cancel the route, and the owner cannot cancel it. It does not hold up the end of the turn.

**Income.** Each turn the owner earns 1 gold plus 5% of the gold the two cities make, fixed when the route is assigned. Fractions add up and are paid as whole gold. A route by sea earns twice that (`sea_route_percent` in `data/rules/trade.tres`). The target's owner earns nothing.

**Domestic routes.** A city with a Granary or a Forge can send a route to another of its owner's cities. It earns no gold. Instead the target gets 25% of what the home city makes itself: food for a Granary, production for a Forge, and both for both, each rounded down but at least 1. By sea it is twice that. The home city loses nothing, what it receives from routes is not sent on, and deliveries from several cities add up, arriving in full whatever the target's state. The amounts are fixed when the route is assigned, and a route keeps them if the building goes. Travel, the length of a route and the limit are as for any other, and A to B and B to A are different routes. The route menu, the unit and the target's City Screen show what it brings. Which buildings supply what is set in their files (`supplies`), and the share in `data/rules/trade.tres`.

**Plunder.** Land units deal with caravans, and warships with Trade Ships: an embarked unit can neither plunder a Trade Ship nor protect one. A military unit that moves onto a caravan of a player it is at war with plunders it, as does a caravan moving onto such a unit, or war being declared while they share a tile. The plunderer gets the gold the route earns over its whole life, or 10 gold for a domestic one (`domestic_plunder_gold`), and the caravan is destroyed. A city protects a caravan, and so does a military unit of its owner until defeated. Trade units cannot be attacked. A parked unit that ambushes a caravan wakes, and stays dug in.

**Cities changing hands.** Capturing a city plunders every route that starts or ends there, and the captor gets the gold, though nothing for a route of their own. A city traded in a deal ends its routes with no gold. Idle caravans in a city that changes hands, and those whose routes end with a deal, go to their owner's nearest city, a ship to the nearest on the coast, and are lost if there is none.

Routes and their income are private. The numbers are in `data/rules/trade.tres`. Movement bonuses come later.


### 4.11 Religion

**Not yet built** (#203). Faith (section 4.5) is spent on it. All the numbers will be data.

- **Founding** costs 60 Faith. The player picks a free religion, one follower belief, one founder belief, and a city with a Faith building, which becomes its holy city.
- There can be half as many religions as players, and at least 2: the Ember Path, the Deep Roots, the Tidecallers and the Silent Stars.
- A religion can gain one more belief of each kind, for 80 and then 120 Faith. No two religions share a belief.
- **Follower beliefs** help any city that follows, whoever owns it: +1 food, +1 production, +2 Culture, or +25% city health.
- **Founder beliefs** reward the founder for each following city: +1 gold, science, Faith or Culture.
- A city follows at most one religion.
- **Passive spread:** a city gains 1 pressure a turn from each follower city within 6 hexes, plus 1 by trade route. At 20 it follows the religion with the most. Holy cities never convert.
- **Missionaries** are civilian units costing 40 Faith, with 2 uses of 20 pressure each. They respect closed borders and can be captured at war.
- **Buying with Faith:** a Temple (+2 Faith) costs 60 Faith, in a city that follows a religion.
- Religion has no effect on diplomacy until AI players remember how they have been treated (#176).

## 5. Victory

| Victory | Condition | Phase |
| --- | --- | --- |
| Domination | Hold every original capital | MVP |
| Science | Complete a final research project | Later |
| Culture | To be designed | Later |
| Religion | To be designed | Later |
| Economy | Amass wealth and complete a very expensive great project | Later |

A player's original capital is the first city they found. Domination is won by holding every original capital, once every other remaining player has founded one, or by being the last player left.

A player with no cities and no settlers is eliminated, and their remaining units are removed.

## 6. Civilizations

The full game has distinct fantasy civilizations, each with a unique ability and at least one unique unit or building. So far there are four, Humans, Elves, Dwarves and Orcs, which differ only in name, colour and city names. Abilities, units and buildings are still to be designed.

Each player's civilization is chosen on the setup screen when a new game is begun, and no two players have the same one. Random, the default, takes one that is not in use, decided by the game's seed; this is also how a computer player gets one unless one is chosen for it. A player's units, cities and borders are in their civilization's colour, and their cities take its names in the order founded, then numbers once those run out. Each civilization has leaders, two so far, chosen along with it on the setup screen or taken at random by the seed. A computer player has its leader's personality (below, under Personalities); a leader changes nothing yet for a human. Players go by their civilization's name followed by their leader's, as in "Dwarves (Grimforge)", and a human who typed a name has that there in place of the leader's. A sentence about them uses the part in parentheses alone, as in "Galand's borders are open to you", while titles and labels that say who a player is keep the whole name. The diplomacy screen then names the leader of a player who typed a name. A leader's name, seen once the player is met, may tell what personality to expect. Leaders are data, in `data/leaders/`. The border of one not yet met is in their colour, which tells that much.

Games saved before there were civilizations keep colours by seat and numbered cities. Civilizations are data, in `data/civilizations/`.

## 7. Technical architecture

### 7.1 Layers

```
UI and map view (Godot scenes)
        |  sends commands        ^  receives events
        v                        |
Session (local hotseat now; network host or client later)
        |
Simulation (rules and game state; no nodes, no rendering, no input)
```

### 7.2 Rules for the simulation

- State changes **only** through commands (`MoveUnit`, `FoundCity`, `Attack`, `SetProduction`, `EndTurn`, ...). Each command names its player, is validated, then applied.
- Applying a command emits events, which the view animates. The view never edits state.
- All randomness comes from a generator stored in the game state.
- Entities refer to each other by integer ID, not object reference.
- The whole state serializes to plain data, for saves, reconnection and tests.
- Saves are versioned JSON files. A file is checked before use, and only registered types can be created from it. One that names what does not exist, or holds an amount play could not lead to, is refused as damaged. A file may be up to 256 MB, and a game too large for that is not written.
- It runs headless, so a dedicated server uses the same code.

### 7.3 Multiplayer readiness

The MVP has no networking, but must not need rework to add it:

- The UI only talks to a session interface, never to the simulation directly.
- The view reads a per-player filtered view of state, so hidden information is never needed by a client.
- Commands and events are serializable.
- There is no single "current player" assumption; the turn system tracks a set of players who may act.
- Network and save data are decoded as plain data only, never as objects or Godot resources, which could run code from another player.

### 7.4 Content

Units, buildings, terrain and civilizations are data files referenced by string IDs, so content can be added without changing rules code. The game's own files are Godot resources or JSON. Mods are JSON only, because a resource file can run code (see [MODDING.md](MODDING.md)). Rule numbers are in `data/rules/`.

**3D view.** A fixed camera looks down and north. It draws what the 2D view has been told to show, so selection and orders work the same in both. Which mesh each thing uses is set in `data/view/meshes.tres`, so artists can swap one without code; the conventions for a mesh are in `src/view/mesh_settings.gd`. Anything without a mesh shows a placeholder. Mods cannot supply meshes yet, because scene and resource files can run code.

### 7.5 Testing

The simulation has automated tests that run headless. Framework: GUT.

### 7.6 Layout

```
src/sim/       rules and state
src/ai/        what AI players choose to do
src/session/   local and (later) network sessions
src/view/      map rendering, camera
src/ui/        HUD and menus
data/          unit, building, terrain definitions
maps/          hand-made maps
tests/
docs/
```

### 7.7 AI players

An AI is a seat in the game, not part of the rules. It is given the same filtered view a human in that seat would get, and changes the game only through commands. `AiPlayer` (`src/ai/`) chooses; the session submits one command at a time and asks again with a fresh view. It gets no bonuses and sees nothing extra, and it uses no randomness, so the same game gives the same actions.

The screen plays an AI turn a little each frame, so that it stays responsive, and the turn button says it is waiting. It is not redrawn for an AI command that changes nothing the player can tell. A headless session plays it all at once.

A refused command is not tried again that turn. If an AI cannot finish its turn, or takes too many commands over it, the turn is ended for it, so that a fault cannot stall the game.

**Cities.** In an idle city an AI builds, in this order: a defender, if it has too few; a settler, while it has fewer cities than it wants and knows a site it can reach or still has ground to explore; a worker, while it has fewer than one a city (6 at most) and there is work waiting; buildings; and a few spare military units. The number of cities it wants grows with the map. It builds no military unit it cannot pay for, and puts buildings that earn gold first while losing it. Once nothing is worth building it puts the city on Gold Production while losing gold or holding less than it keeps back for buying, and otherwise on Science Production, and switches to a real item as soon as one is worth it. Until it can build either, it leaves the city idle, which a human cannot do.

**Worked tiles.** A city works for gold while the player is losing it, judged with every city on its usual tiles, and for production while it builds a settler, or a soldier at war. Otherwise it takes the usual tiles. Where its choice would leave a city short of food, it takes the most food instead. It chooses by locking tiles, as a human does, and releases them when the need has passed.

**Buying.** An AI buys a building when 50 gold would be left after, plus 10 turns of any gold it is losing. It buys defences for a threatened city first, then what earns gold while losing it, then the next in its order of building, in its larger city first, and saves up for that one rather than buy something after it. It does not buy what the city will finish within 3 turns.

**Research.** An AI takes the technologies its data lists first, then the cheapest. If it wants more cities and has nowhere to settle or explore, the technology that lets units cross water comes first, from its next choice.

**Units.** A settler founds a city where it stands if nowhere it knows of is better, and otherwise heads there, across water if it can. With nowhere to go it waits, and looks again each turn. Tiles it has never seen are given a small guessed value, so that it will look before settling poor land. One military unit explores, one guards each city and any others explore too. A soldier waiting on a war, or resting from its wounds, goes on alert, so that it digs in, and is woken once there is nothing to wait for. A unit with nothing left to do rests.

**Swapping places.** A soldier or warship whose way is blocked by the AI's own units, with no step it can take along it, swaps places with one of them further along that is resting (fortified, asleep or on alert), before looking for a way round. A resting unit is going nowhere, so it is not set back. One in a city or on a Fort holds its post and is not moved. The swap ends the other's rest, so the two do not change back.

**Workers.** A worker takes the job worth most for the steps it takes to reach. A strategic resource comes first, then a luxury, then a better yield on a tile a citizen is on, then road joining each city to the nearest of the older ones, if its income covers the upkeep of another tile, then a Fort, then other tiles. It also lays a road to a city not yet connected if the connection would pay for it, and builds a Lighthouse only where it would connect a city. While losing gold it also removes roads it pays for that are on no road between two of its cities. A city short of food gets food, and otherwise production. It does not replace an improvement except to connect a resource. A city within 10 hexes of another player's gets one Fort: within 2 hexes of the city, on the side facing theirs, on a tile nobody works that has no resource, the best defended such tile. A worker falls back to a city from an enemy, and takes no work near one, or near where one was seen in the last 3 turns. With nothing to do it stays awake.

**Memory.** An AI remembers each soldier of another player that it has seen, where it saw it and how strong it was, for 20 turns, a number set in `data/rules/ai.tres`. It forgets one sooner if it watches it destroyed. This is saved with the game.

**Starting a war.** From turn 30, an AI that has met a player, has at least 4 soldiers beyond its city guards, and has 1.5 times the strength it reckons they have, declares war on them, if it can reach a city or land of theirs that it knows of. It reckons from the soldiers it remembers and a warrior for each city of theirs it knows of where it has seen no soldier. It fights one war at a time.

**Personalities.** Each AI player has one, its leader's. Without a leader it is picked at random from the game's seed. The player is not told which, beyond the leader's name. The numbers above and below on war, peace and guards are the Neutral ones; a personality (`data/personalities/`) changes any of them, apart from how long soldiers are remembered, and its own orders of research and building.

| | Aggressive | Neutral | Wary | Defensive |
| --- | --- | --- | --- | --- |
| Starts wars | from turn 15 | from turn 30 | from turn 50 | never |
| Strength it needs to | 1.1 times | 1.5 times | 2 times | - |
| Soldiers beyond guards it needs to | 3 | 4 | 4 | - |
| Outmatched below | 50% | 67% | 90% | 80% |
| Gold it asks for peace at equal strength | 136 | 67 | 40 | 133 |
| Guards in each city | 1 | 1 | 1 | 2 |
| Leans towards | soldiers and production | the standard orders | food, science and gold | walls and castles |

A Defensive AI still fights a war declared on it, and takes cities in it. Games saved before there were personalities carry on as Neutral.

**Attacking.** Soldiers with no city to guard gather at its city nearest the enemy city, move on it once there are enough, and take the fights they survive and come out of well enough, or any they survive once several are by a city. They attack a unit they can destroy between them even at a bad trade, and otherwise pick on the weakened. Ranged soldiers step up and fire from where the enemy's soldiers do not control, with others close by unless the shot destroys its target. A move that ends near an enemy ends on the best defended ground that loses no time. Once it has a core of melee soldiers it builds ranged ones for sieges. A soldier below half its health falls back to its own land, and stays there until it has 80% again, leaving a fight only for what it is sure to destroy or capture; guards stay at their posts. If it has found no city, they search for one.

**War score in the AI's peace.** The price of peace moves by half the gold the AI's war score stands for (`war_score_price_percent`), up when it is ahead and down when behind, never below nothing. An AI whose score is 30 below nothing gives in: it takes a plain peace, and offers one as an outmatched AI does, however the armies compare. An aggressive AI gives in at 50, a wary one at 20 and a defensive one at 15 (`war_score_give_in`). It also gives in, winning or not, once war weariness takes 15 Happiness from it: 20 for an aggressive AI, 12 for a wary one and 10 for a defensive one (`war_weariness_give_in`).

**Paying for peace.** An AI that is giving in with a score below nothing puts up payment with its offer, and agrees to pay what is asked of it, up to roughly what it would ask in the other's place: gold above its reserve, at most half of what it gains each turn, and spare resources and luxuries. It never pays with a city.

**A fading price.** Once either score in a war has stood at its limit, what an AI asks for peace falls to nothing over the next 20 turns (`war_price_fade_turns`).

**What a city is worth.** An AI values a city in gold by what a settler would cost to buy (120), plus 30 for each citizen, 30 for each strategic resource and 20 for each luxury seen in its land, plus a quarter of the price of its buildings. It goes by what it has seen, so a city may have grown or built since, and one it has never seen counts as the smallest there could be, as does a payer with no city it knows of. The same value serves at war and at peace. A city that would change hands in a deal, to the AI or from it, is worth less to it by the gold its distance from the AI's capital would cost over 15 turns, and never less than nothing (`city_value_upkeep_turns`). The price of peace goes by the payer's cities without that. The numbers are in `data/rules/ai.tres`.

**Peace.** An AI is outmatched with less than two thirds of the strength it reckons an enemy has. It then offers its enemy, a person or another AI, a plain peace treaty on every fifth turn, leaving them be on that turn, and accepts any peace that costs it nothing on balance. Otherwise it can be bought: when 1.5 times as strong it asks a quarter of what the payer's cities are worth (below), and more the stronger it is. An aggressive AI asks 40%, a defensive one 50% and a wary one 20% (`peace_price_percent`). Gold each turn, resources and luxuries count for the 10 turns peace is sure to last, a city for what it is worth, open borders for a set sum, and what it is asked to give is taken off.

**Deals.** At peace an AI takes a deal that is worth at least what it gives up, judged by the values above, and never gives a city. It pays for a city up to what it is worth. What comes to it over time counts for 15 turns, as war can end it, and what it gives for all 30. A strategic resource is worth something only if it could use it, and only up to 2 to hand. A luxury is worth something only if it has none, and a spare copy costs it a quarter of its last one. Open borders are worth something to it only in return for its own, and it gives none while outmatched.

**What would make this deal work?** A button in the deal screen, only against an AI, turns the player's draft into terms the AI would take. It keeps what the player asks for and changes what they give: gold first, then gold each turn, then spare luxuries, resources and open borders, never a city, and no more than is needed. A request is dropped only if no payment would cover it, the dearest first. At war the terms include a peace treaty. After a counter-offer is turned down, the AI's original offer is put back if both sides can still deliver it. The player accepts the terms, or rejects them and gets their own draft back. The AI judges from its own view; what the player has only limits what it asks for.

It offers a human a deal of its own on every fifth turn, taking these in turn: selling a resource or luxury it can spare for gold each turn, buying a strategic resource it has none of, swapping luxuries, and open borders both ways. It asks only for what it has seen in the human's land, and makes no offer while another stands between them. It takes back an offer it no longer agrees to. It closes its borders to a player who outmatches it, and stops gifts of gold while losing gold.

**The Palace.** An AI builds a Palace in the city that would make the best capital: the one where the gold earned by city connections, less what distance costs, would be highest. It does so only if that is at least 2 gold a turn better than now (`palace_min_gain` in `data/rules/ai.tres`), the city is not threatened, and no other Palace is on the way.

**Trade routes.** An AI builds a trade unit while it has fewer than the routes it may run and knows a city it could trade with, or has one of its own to supply or join by road, before any building. It takes first a kind that could supply or lay a road, then the one whose best route earns most, and in a city that cannot build that, the next. An idle one first supplies a city with at least 3 citizens fewer than its home (`supply_size_gap` in `data/rules/ai.tres`), then, if a caravan, takes a domestic route to a city no road yet joins to its home, so that the road is laid, if its income covers the upkeep, and otherwise takes the route from its city that earns most. It moves to another of its cities to supply a small one, or when there is nothing to do where it is. While losing gold it puts the routes that earn first. It trades with anyone it is at peace with, however strong. A route is kept further than 3 hexes from any enemy in sight that could plunder it when it starts. Its soldiers and warships plunder an enemy trade unit they can reach this turn if no enemy military unit is within 2 hexes of it, those guarding a city only near home, and not a ship covering an embarked unit. It does not yet escort its own.

**Ships.** An AI builds up to three ships, two Galleys and then a Trireme (`fleet` in `data/rules/ai.tres`), passing over any it cannot build yet, in coastal cities, while there is an enemy on the water near its coast, or a coastal city it is at war with or arming against that a ship could sail to. Ships take the attacks worth making, as soldiers do. They go after enemies off its own coast first. At war, one then covers each embarked unit of its own, settlers first, sharing its tile so as to shield it. The rest go for the coastal enemy city nearest its own. They return to home waters when badly damaged or with nothing to do. They do not count towards starting a war.

**Defending.** Its cities fire, at what they can destroy first. Soldiers near its cities take the fights they expect to survive and come out of well enough, even those that were resting. A spare soldier goes to a city with an enemy close by and waits next to it, or in a Fort within 2 hexes of it. A soldier in a city or a Fort attacks without leaving it (section 4.4). Settlers keep their distance from enemies and fall back to a city. It builds extra soldiers before settlers.

Its numbers are in `data/rules/ai.tres`, as changed by its personality: how many cities, guards and explorers, what to hold back when buying, when a wounded soldier falls back and returns, which cities get Forts, how sites and workers' jobs are valued, and what to research and build first. It does not remember how it has been treated.

## 8. MVP

**Goal:** two players on one machine can play a complete game from first settler to captured capital.

**In scope**

- Hand-made map, camera pan and zoom, tile selection
- Settlers, one melee unit, one ranged unit
- Movement with terrain costs and pathfinding
- Fog of war
- Founding cities, worked tiles, growth, border expansion
- Production of units and a few buildings, gold treasury
- Combat and city capture
- Hybrid turns with war and peace
- Domination victory
- Save and load

**Out of scope:** networking, AI, research, culture, religion, wonders, workers, trade, diplomacy beyond war and peace, map generation, 3D, final art and audio.

## 9. After the MVP

Rough order: research tree, workers and improvements, AI opponents, online multiplayer, wonders, unique civilizations, remaining victories, map generation.

## 10. Open questions and risks

- Title.
- How culture and religion victories work.
- Whether war can be refused or delayed, and whether a peace offer can be declined or withdrawn.
- **Turn length with many players:** with 12+ players, a long war chain makes most of the game wait. Turn timers or another resolution rule may be needed.
- **First come, first served:** at peace, two players can race for the same tile or wonder, and connection speed can decide it.
- **Large games:** 12+ players affects map size, performance and UI, and relies on AI to fill seats.
