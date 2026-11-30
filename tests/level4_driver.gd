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
	check(p.global_position.distance_to(Vector2(296, 552)) < 1.0, "player starts at Player_Start")
	# walls: try to walk into the entry room's left wall
	var col := p.move_and_collide(Vector2(-200, 0), true)
	check(col != null, "lair walls block the player")
	# walk north through the entry door to the trigger
	p.global_position = Vector2(296, 470)
	await wait(0.2)
	p.global_position = Vector2(296, 432)
	await wait(1.6)
	check(Dialogue.active, "Knows All talks at the trigger")
	await advance_dialogue()
	check(await wait_scene("level4/maze", 12.0), "player is thrown into the maze")

	# ---- maze
	await wait(1.2)
	var maze := scene() as Level4Maze
	p = player()
	check(maze.map.picture != null and maze.map.picture.texture.resource_path.ends_with("level5-1_map.png"), "maze picks the cave-shaped picture")
	check(p.global_position.distance_to(Vector2(48, 48)) < 2.0, "player drops in at top-left")
	check(Inventory.count(&"sword") == 0 and Inventory.count(&"red_potion") == 0, "bag starts empty")
	var pickups := maze.get_node("Pickups").get_children()
	check(pickups.size() == 6, "6 pickups placed (got %d)" % pickups.size())
	check(get_tree().get_nodes_in_group("minion_spawn").size() == 8, "8 minion spawn markers")
	check(p.move_and_collide(Vector2(0, -100), true) != null, "maze walls block the player")
	# real walking: hold right for a bit, should hit the wall at x=64
	Input.action_press("move_right")
	await wait(1.0)
	Input.action_release("move_right")
	check(p.global_position.x < 64.0 and p.global_position.x > 50.0, "walking right stops at the corridor wall (x=%.1f)" % p.global_position.x)
	for it in pickups.duplicate():
		if is_instance_valid(it):
			p.global_position = it.global_position
			await wait(0.25)
	check(Inventory.count(&"sword") == 1, "sword collected")
	check(Inventory.count(&"red_potion") == 3, "3 red potions collected (got %d)" % Inventory.count(&"red_potion"))
	check(Inventory.count(&"blue_potion") == 2, "2 blue potions collected")
	check(GameState.has_item(&"sword"), "sword registered with GameState for Coder 2")
	check(PotionThrower.count == 3, "red potions registered with PotionThrower")
	# heal
	var combat := p.get_node("PlayerCombat") as PlayerCombat
	combat.take_damage(3, p.global_position + Vector2(10, 0))
	await wait(1.3)
	check(combat.hearts == 2, "damage lands in the maze")
	var ev := InputEventKey.new(); ev.physical_keycode = KEY_R; ev.pressed = true
	Input.parse_input_event(ev)
	await wait(0.2)
	check(combat.hearts == 4 and Inventory.count(&"blue_potion") == 1, "R drinks a blue potion (+2 hearts)")
	# death -> respawn with items
	p.global_position = Vector2(300, 300)
	for i in 6:
		combat.take_damage(1, p.global_position + Vector2(5, 0))
		await wait(1.2)
	await wait(2.5)
	check(p.global_position.distance_to(Vector2(48, 48)) < 2.0, "dying sends the player back to the start")
	check(combat.hearts == combat.max_hearts, "hearts refilled after dying")
	check(Inventory.count(&"red_potion") == 3, "items kept after dying")
	# exit
	p.global_position = Vector2(456, 648)
	check(await wait_scene("level4/lair", 12.0), "maze exit goes back to the lair")

	# ---- lair fight
	await wait(1.0)
	lair = scene() as Level4Lair
	p = player()
	check(Level4Lair.visit == Level4Lair.Visit.FIGHT, "lair is in fight mode")
	check(lair.get_node_or_null("PotionThrower") != null, "potion thrower ready for the fight")
	p.global_position = Vector2(296, 432)
	await wait(1.5)
	check(lair.arena != null, "fight starts at the trigger")
	await wait(2.5)
	await advance_dialogue()
	await wait(1.0)
	var boss := get_tree().get_first_node_in_group("enemy") as KnowsAllBoss
	check(boss != null and boss.mode == KnowsAllBoss.Mode.FIGHT, "Knows All is fighting")
	check(lair.map._doors != null and not lair.map.is_open(Vector2(296, 136), "123"), "vault gate closed during the fight")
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
	p.set_physics_process(true)
	p.global_position = Vector2(296, 72)
	check(await wait_scene("credits", 12.0), "exit goes to the ending scene")
	print("RESULT passes=%d fails=%d" % [passes, fails])
	get_tree().quit(1 if fails else 0)
