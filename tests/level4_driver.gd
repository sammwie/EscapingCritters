extends Node
## Automated Level 4 playthrough: lair opening -> maze -> lair fight -> ending.
var fails := 0
var passes := 0

func check(ok: bool, what: String) -> void:
	if ok:
		passes += 1
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL ", what)

func scene() -> Node:
	return get_tree().current_scene

func player() -> CharacterBody2D:
	return get_tree().get_first_node_in_group("player") as CharacterBody2D

func wait(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout

func wait_scene(name_part: String, timeout := 15.0) -> bool:
	var t := 0.0
	while t < timeout:
		if scene() and scene().scene_file_path.contains(name_part) and not GameState.transition.busy:
			return true
		await wait(0.1)
		t += 0.1
	return false

func advance_dialogue(max_lines := 20) -> void:
	for i in max_lines:
		await wait(0.6)
		if not Dialogue.active:
			return
		Dialogue.request_advance()


## Walks the player to `target` with real key presses, following an A* path
## over a grid. grid_cell: world size of a cell; solid(cell) -> bool.
func walk_to(target: Vector2, cell_size: float, cols: int, rows: int, solid: Callable, timeout := 30.0) -> bool:
	var p := player()
	var nav := AStarGrid2D.new()
	nav.region = Rect2i(0, 0, cols, rows)
	nav.cell_size = Vector2.ONE * cell_size
	nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	nav.update()
	for y in rows:
		for x in cols:
			if solid.call(Vector2i(x, y)):
				nav.set_point_solid(Vector2i(x, y))
	var from := Vector2i((p.global_position / cell_size).floor())
	var to := Vector2i((target / cell_size).floor())
	var path := nav.get_id_path(from, to)
	if path.is_empty():
		print("  no path from %s to %s" % [from, to])
		return false
	var t := 0.0
	for c in path:
		var goal := (Vector2(c) + Vector2(0.5, 0.5)) * cell_size
		while t < timeout:
			if not is_instance_valid(p) or not p.is_inside_tree():
				_release_all()
				return true # scene changed under us
			if p.global_position.distance_to(goal) <= 3.0:
				break
			var d := goal - p.global_position
			_release_all()
			if absf(d.x) > 2.0:
				Input.action_press("move_right" if d.x > 0 else "move_left")
			if absf(d.y) > 2.0:
				Input.action_press("move_down" if d.y > 0 else "move_up")
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
	_release_all()
	return t < timeout

func _release_all() -> void:
	for a in ["move_left", "move_right", "move_up", "move_down"]:
		Input.action_release(a)

func lair_solid(lair: Level4Lair, closed_door: bool) -> Callable:
	return func(c: Vector2i) -> bool:
		var ch := String(lair.map.data.grid[c.y])[c.x]
		return ch in ["1", "3"] or (closed_door and ch == "2")

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _run() -> void:
	# ---- lair opening
	Level4Lair.visit = Level4Lair.Visit.OPENING
	get_tree().change_scene_to_file("res://scenes/level4/lair.tscn")
	await wait(1.0)
	var lair := scene() as Level4Lair
	check(lair != null, "lair loads")
	check(lair.map.picture != null, "lair uses the designers' map picture")
	check(lair.map.picture and lair.map.picture.texture.resource_path.ends_with("level5-2_map.png"), "lair picks the lab-shaped picture")
	var p := player()
	check(p.global_position.distance_to(Vector2(592, 1104)) < 1.0, "player starts at Player_Start")
	# walls: try to walk into the entry room's left wall
	var col := p.move_and_collide(Vector2(-200, 0), true)
	check(col != null, "lair walls block the player")
	# really walk north through the entry doorway to the trigger
	var grid_rows: int = lair.map.data.grid.size()
	var grid_cols: int = String(lair.map.data.grid[0]).length()
	await walk_to(Vector2(592, 870), 32.0, grid_cols, grid_rows, lair_solid(lair, true), 20.0)
	await wait(1.6)
	check(Dialogue.active, "walking through the entry doorway reaches Knows All, who talks")
	await advance_dialogue()
	check(await wait_scene("knowsall_minion_maze_test", 12.0), "player is thrown into Nayah's maze")

	# ---- maze (Coder 3's scene, world drawn at 2x)
	await wait(1.5)
	var maze := scene()
	p = player()
	var minions := maze.get_node("Minions")
	check(minions.get_child_count() == 20, "Nayah's 20 minions are in the maze")
	check(p.global_position.distance_to(Vector2(112, 1360)) < 4.0, "player lands at Nayah's start point")
	check(Inventory.count(&"sword") == 0 and Inventory.count(&"red_potion") == 0, "bag starts empty")
	var pickups := maze.get_node("Pickups").get_children()
	check(pickups.size() == 6, "6 pickups placed (got %d)" % pickups.size())
	# minions really hurt the player
	var combat := p.get_node("PlayerCombat") as PlayerCombat
	var m1 := minions.get_child(0) as Node2D
	p.global_position = m1.global_position + Vector2(0, 40)
	var t := 0.0
	while combat.hearts == combat.max_hearts and t < 8.0:
		await wait(0.2)
		t += 0.2
	check(combat.hearts < combat.max_hearts, "a minion chases and hurts the player (%.1fs)" % t)
	# die, then R restarts the maze fresh
	for i in 8:
		combat.take_damage(1, p.global_position + Vector2(5, 0))
		await wait(1.2)
		if combat.hearts <= 0:
			break
	await wait(0.5)
	check(maze.get_node("TestUI/Panel").visible, "dying shows Nayah's restart panel")
	var rr := InputEventKey.new(); rr.physical_keycode = KEY_R; rr.keycode = KEY_R; rr.pressed = true
	Input.parse_input_event(rr)
	await wait(2.0)
	check(scene() != maze and scene().scene_file_path.contains("knowsall_minion_maze_test"), "R after dying restarts the maze")
	maze = scene()
	p = player()
	minions = maze.get_node("Minions")
	combat = p.get_node("PlayerCombat") as PlayerCombat
	pickups = maze.get_node("Pickups").get_children()
	check(combat.hearts == combat.max_hearts and pickups.size() == 6, "restart gives full hearts and all items back")
	# freeze minions so the rest of the checks are steady
	minions.process_mode = Node.PROCESS_MODE_DISABLED
	p.global_position = Vector2(112, 1360)
	await wait(0.3)
	check(p.move_and_collide(Vector2(-100, 0), true) != null, "maze walls block the player")
	for it in pickups.duplicate():
		if is_instance_valid(it):
			p.global_position = it.global_position
			await wait(0.3)
	check(Inventory.count(&"sword") == 1, "sword collected")
	check(Inventory.count(&"red_potion") == 3, "3 red potions collected (got %d)" % Inventory.count(&"red_potion"))
	check(Inventory.count(&"blue_potion") == 2, "2 blue potions collected")
	check(GameState.has_item(&"sword") and PotionThrower.count == 3, "items registered for Coder 2's fight")
	combat.take_damage(3, p.global_position + Vector2(10, 0))
	await wait(1.3)
	check(combat.hearts == combat.max_hearts - 3, "damage lands in the maze")
	var ev := InputEventKey.new(); ev.physical_keycode = KEY_R; ev.keycode = KEY_R; ev.pressed = true
	Input.parse_input_event(ev)
	await wait(0.3)
	check(combat.hearts == combat.max_hearts - 1 and Inventory.count(&"blue_potion") == 1, "R drinks a blue potion (+2 hearts)")
	check(scene() == maze, "R while alive does not restart the maze")
	# exit
	p.global_position = Vector2(912, 1296)
	check(await wait_scene("level4/lair", 12.0), "maze exit goes back to the lair")

	# ---- lair fight
	await wait(1.0)
	lair = scene() as Level4Lair
	p = player()
	check(Level4Lair.visit == Level4Lair.Visit.FIGHT, "lair is in fight mode")
	check(lair.get_node_or_null("PotionThrower") != null, "potion thrower ready for the fight")
	grid_rows = lair.map.data.grid.size()
	grid_cols = String(lair.map.data.grid[0]).length()
	await walk_to(Vector2(592, 870), 32.0, grid_cols, grid_rows, lair_solid(lair, true), 20.0)
	await wait(1.5)
	check(lair.arena != null, "walking in again starts the fight")
	await wait(2.5)
	await advance_dialogue()
	await wait(1.0)
	var boss := get_tree().get_first_node_in_group("enemy") as KnowsAllBoss
	check(boss != null and boss.mode == KnowsAllBoss.Mode.FIGHT, "Knows All is fighting")
	check(lair.map._doors != null, "vault gate closed during the fight")
	var hp0 := boss.hp
	var q := InputEventKey.new(); q.physical_keycode = KEY_Q; q.pressed = true
	Input.parse_input_event(q)
	await wait(1.0)
	check(boss.hp < hp0 and PotionThrower.count == 2, "Q throws a red potion from the maze at Knows All (hp %d -> %d)" % [hp0, boss.hp])
	check(p.get_node("PlayerCombat").attack_damage == 2, "sword from the maze gives 2 damage")
	var guard := 0
	while is_instance_valid(boss) and boss.mode != KnowsAllBoss.Mode.DEAD and guard < 200:
		boss.take_hit(2, boss.global_position)
		await wait(0.15)
		guard += 1
	var w := 0.0
	while lair.map._doors != null and w < 15.0:
		await wait(0.25)
		w += 0.25
	print("gate opened %.1fs after last hit" % w)
	check(lair._won, "boss defeated")
	check(lair.map._doors == null, "vault gate opens after the win")
	p = player()
	check(p.is_physics_processing(), "player can move again after the win")
	await walk_to(Vector2(592, 144), 32.0, grid_cols, grid_rows, lair_solid(lair, false), 30.0)
	check(await wait_scene("credits", 60.0), "walking through the open vault gate plays the ending text, then the credits")
	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(1 if fails else 0)
