class_name Inventory
extends RefCounted
## Level 4 inventory (Coder 1). Everything the player picks up in the maze.
##
##   Inventory.add(&"red_potion")      Inventory.count(&"blue_potion")
##   Inventory.use(&"blue_potion")     Inventory.reset()
##
## It stays in sync with the systems Coder 2 already built, so nothing there
## has to change:
##   - the sword is GameState.add_item(&"sword"), which KnowsAllArena reads
##   - red potions are PotionThrower.count, which Q throws at Knows All
## Blue potions live here and heal 2 hearts with R (see Level4Hud).
##
## To add a new item: add it to ITEMS, then give it a pickup in the maze.

const ITEMS := {
	&"sword": {"name": "Sword", "hint": "Space to swing", "color": Color(0.85, 0.9, 1.0)},
	&"red_potion": {"name": "Red potion", "hint": "Q to throw", "color": Color(0.9, 0.15, 0.2)},
	&"blue_potion": {"name": "Blue potion", "hint": "R to heal", "color": Color(0.25, 0.55, 1.0)},
}
## Order the HUD lists them in.
const ORDER := [&"sword", &"red_potion", &"blue_potion"]

static var _counts := {}


static func add(id: StringName, n := 1) -> void:
	match id:
		&"sword":
			GameState.add_item(&"sword")
		&"red_potion":
			PotionThrower.add(n)
		_:
			_counts[id] = count(id) + n


static func count(id: StringName) -> int:
	match id:
		&"sword":
			return 1 if GameState.has_item(&"sword") else 0
		&"red_potion":
			return PotionThrower.count
		_:
			return int(_counts.get(id, 0))


## Removes one. Returns false if there was none to use.
static func use(id: StringName) -> bool:
	if count(id) <= 0:
		return false
	match id:
		&"sword":
			return false # the sword is never used up
		&"red_potion":
			PotionThrower.count -= 1
		_:
			_counts[id] = count(id) - 1
	return true


static func has(id: StringName) -> bool:
	return count(id) > 0


## Empties the bag. Called when the player lands in the maze for the first time.
static func reset() -> void:
	_counts.clear()
	PotionThrower.count = 0
	GameState.items.erase(&"sword")


static func display_name(id: StringName) -> String:
	return String(ITEMS.get(id, {}).get("name", String(id)))
