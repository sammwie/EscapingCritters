class_name Level4Maze
extends Node2D
## Level 4: the maze (Coder 1). Map: the designers' Cave_Maze.
##
## The player drops in at the top-left, collects weapons and potions, avoids
## Knows All's minions and reaches the Exit, which goes back to the lair for
## the boss fight.
##
## Items: the sword sits on the designers' Treasure tile. Potions use the cell
## lists below: the top-left cell (column, row) of a 2x2 open block, since
## corridors are two cells wide. Items are placed in the middle of the block.
##
## FOR CODER 3 (minions): spawn points are Marker2D nodes in the
## "minion_spawn" group under MinionSpawns. The player has a PlayerCombat
## here, so minions can call
##     player.get_node("PlayerCombat").take_damage(1, global_position)
## and the player can hit anything in the "enemy" group that has
## take_hit(damage, from_pos). When hearts hit 0 the player restarts at
## the drop-in point with their items, so minions don't need to handle that.

const LAIR_SCENE := "res://scenes/level4/lair.tscn"
const START_CELL := Vector2i(2, 2)
const RED_POTION_CELLS := [Vector2i(14, 2), Vector2i(2, 27), Vector2i(14, 33)]
const BLUE_POTION_CELLS := [Vector2i(6, 29), Vector2i(23, 22)]
const MINION_CELLS := [
	Vector2i(2, 8), Vector2i(8, 12), Vector2i(20, 14), Vector2i(23, 12),
	Vector2i(29, 20), Vector2i(22, 26), Vector2i(29, 30), Vector2i(26, 39),
]

## True when arriving from the lair opening: the bag is emptied.
static var fresh := true

@export var player_hearts := 5
@export var zoom := 4.0

var map: Level4Map
var player: CharacterBody2D
var camera: Camera2D
var combat: PlayerCombat
var hud: Level4Hud
var combat_hud: CombatHUD
var start_pos := Vector2.ZERO

var _leaving := false
var _respawning := false


func _ready() -> void:
	GameState.set_progress(4, GameState.corruption_stage)
	SFX.set_level_mix(4)
	if fresh:
		Inventory.reset()
		fresh = false

	map = Level4Map.new()
	map.name = "Map"
	add_child(map)
	move_child(map, 0)
	map.build(Level4MapData.CAVE, "123")
	start_pos = map.entity_pos("Player_Start", _cell_center(START_CELL))

	player = get_node_or_null("Player") as CharacterBody2D
	player.global_position = start_pos
	camera = player.get_node_or_null("Camera2D") as Camera2D
	if camera:
		camera.zoom = Vector2.ONE * zoom
		camera.limit_left = 0
		camera.limit_top = 0
		camera.limit_right = int(map.size_px.x)
		camera.limit_bottom = int(map.size_px.y)
		camera.reset_smoothing()

	_add_pickups()
	_add_minion_spawns()
	_add_exit()

	combat = PlayerCombat.new()
	combat.name = "PlayerCombat"
	combat.max_hearts = player_hearts
	player.add_child(combat)
	combat_hud = CombatHUD.new()
	add_child(combat_hud)
	hud = Level4Hud.new()
	add_child(hud)
	await get_tree().process_frame
	combat.hearts_changed.connect(combat_hud.set_hearts)
	combat.died.connect(_on_died)
	combat_hud.set_hearts(combat.hearts, combat.max_hearts)

	_drop_in()


func _drop_in() -> void:
	player.set_physics_process(false)
	var sprite := player.get_node_or_null("CritterSprite") as Node2D
	if sprite == null:
		player.set_physics_process(true)
		return
	sprite.position.y = -140.0
	sprite.rotation = TAU
	var fall := create_tween().set_parallel(true)
	fall.tween_property(sprite, "position:y", 0.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_property(sprite, "rotation", 0.0, 0.55)
	await fall.finished
	CameraShake.go(camera, 4.0, 0.3)
	SFX.play("jump")
	player.set_physics_process(true)
	hud.toast("Find a weapon. Find the way out. Don't get caught.", 4.0)


# ---------------------------------------------------------------- items
func _add_pickups() -> void:
	var items := Node2D.new()
	items.name = "Pickups"
	add_child(items)
	var sword_at := map.entity_pos("Treasure", _cell_center(Vector2i(2, 41)))
	_pickup(items, &"sword", sword_at)
	for c in RED_POTION_CELLS:
		_pickup(items, &"red_potion", _cell_center(c))
	for c in BLUE_POTION_CELLS:
		_pickup(items, &"blue_potion", _cell_center(c))


func _pickup(parent: Node, id: StringName, at: Vector2) -> void:
	if not map.is_open(at):
		push_warning("Level 4 maze: %s at %s is inside a wall, skipped" % [id, at])
		return
	var p := Level4Pickup.new()
	p.item_id = id
	p.position = at
	p.picked.connect(_on_picked)
	parent.add_child(p)


func _on_picked(id: StringName) -> void:
	match id:
		&"sword":
			hud.toast("You found a sword! It hits twice as hard.", 3.0)
		&"red_potion":
			hud.toast("Red potion! Save it for Knows All (Q to throw).", 3.0)
		&"blue_potion":
			hud.toast("Blue potion! Press R to heal.", 3.0)


# ---------------------------------------------------------------- minions
func _add_minion_spawns() -> void:
	var root := Node2D.new()
	root.name = "MinionSpawns"
	add_child(root)
	for i in MINION_CELLS.size():
		var at := _cell_center(MINION_CELLS[i])
		if not map.is_open(at):
			continue
		var m := Marker2D.new()
		m.name = "MinionSpawn%d" % (i + 1)
		m.position = at
		m.add_to_group("minion_spawn")
		root.add_child(m)


# ---------------------------------------------------------------- exit
func _add_exit() -> void:
	var at := map.entity_pos("Exit", Vector2(456, 648))
	var glow := _ExitGlow.new()
	glow.position = at
	add_child(glow)
	var a := Area2D.new()
	a.name = "Exit"
	a.collision_layer = 0
	a.collision_mask = 4
	a.monitorable = false
	var cs := CollisionShape2D.new()
	var sh := RectangleShape2D.new()
	sh.size = Vector2(16, 16)
	cs.shape = sh
	a.add_child(cs)
	a.position = at
	a.body_entered.connect(_on_exit)
	add_child(a)


func _on_exit(body: Node) -> void:
	if _leaving or body != player:
		return
	_leaving = true
	player.set_physics_process(false)
	if not Inventory.has(&"sword"):
		hud.toast("No weapon... Knows All won't wait.", 2.0)
	Level4Lair.visit = Level4Lair.Visit.FIGHT
	GameState.change_scene(LAIR_SCENE, "", 0.6)


# ---------------------------------------------------------------- dying
func _on_died() -> void:
	if _respawning:
		return
	_respawning = true
	hud.toast("Caught! Back to the start.", 2.0)
	await get_tree().create_timer(1.0).timeout
	await GameState.transition.fade_action(func():
		player.global_position = start_pos
		player.velocity = Vector2.ZERO
		combat.reset()
		if camera:
			camera.reset_smoothing()
		get_tree().call_group("minion", "reset_to_spawn"), 0.4)
	_respawning = false


# ---------------------------------------------------------------- helpers
func _cell_center(c: Vector2i) -> Vector2:
	var s := float(Level4MapData.CAVE.cell)
	# Corridors are two cells wide, so stand on the corner between four cells.
	return Vector2(c.x + 1, c.y + 1) * s


class _ExitGlow extends Node2D:
	var _t := 0.0

	func _ready() -> void:
		z_index = 1

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var a := 0.35 + 0.2 * sin(_t * 3.0)
		draw_circle(Vector2.ZERO, 14.0, Color(0.7, 0.2, 0.9, a * 0.5))
		draw_arc(Vector2.ZERO, 10.0 + sin(_t * 3.0) * 2.0, 0.0, TAU, 32, Color(0.85, 0.5, 1.0, a + 0.3), 1.5)
