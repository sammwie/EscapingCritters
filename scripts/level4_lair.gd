class_name Level4Lair
extends Node2D
## Level 4: Knows All's lair (Coder 1). Map: the designers' Lab_Boss_Arena.
##
## The lair is visited twice:
##   OPENING  The player starts in the entry room and walks in. Crossing the
##            Boss_Trigger makes Knows All talk, grab the player with a
##            tentacle and throw them into the maze (scenes/level4/maze.tscn).
##   FIGHT    Coming back from the maze. Crossing the Boss_Trigger starts
##            Coder 2's fight with KnowsAllArena.start(...). After the win the
##            vault gate opens, and the Exit tile goes to `ending_scene_path`.
##
## To test the fight straight away, tick Force Fight on the root and press F6.

enum Visit { OPENING, FIGHT }

const MAZE_SCENE := "res://scenes/level4/maze.tscn"
const LAIR_DIALOGUE := "res://dialogues/knows_all_lair.tres"
## The big room, in world pixels. The arena fences this in during the fight.
const ARENA_RECT := Rect2(48, 144, 496, 336)

## Which visit this is. The maze sets FIGHT before coming back.
static var visit := Visit.OPENING

@export var force_fight := false
@export_file("*.tscn") var ending_scene_path := "res://credits.tscn"
@export var explore_zoom := 3.5
## Zoomed out enough to see the whole room during the fight.
@export var fight_zoom := 2.8

var map: Level4Map
var player: CharacterBody2D
var camera: Camera2D
var hud: Level4Hud
var arena: KnowsAllArena
var boss_visual: KnowsAllBoss

var _triggered := false
var _in_dialogue := false
var _won := false
var _leaving := false


func _ready() -> void:
	if force_fight:
		visit = Visit.FIGHT
	GameState.set_progress(4, GameState.corruption_stage)
	SFX.set_level_mix(4)
	_add_backdrop()
	map = Level4Map.new()
	map.name = "Map"
	add_child(map)
	move_child(map, 1)
	map.build(Level4MapData.LAIR, "13", "2")

	player = get_node_or_null("Player") as CharacterBody2D
	player.global_position = map.entity_pos("Player_Start", Vector2(296, 552))
	player.set("facing", "north")
	camera = player.get_node_or_null("Camera2D") as Camera2D
	if camera:
		camera.zoom = Vector2.ONE * explore_zoom
		_set_camera_limits(true)
		camera.reset_smoothing()

	hud = Level4Hud.new()
	add_child(hud)

	boss_visual = KnowsAllBoss.new()
	boss_visual.name = "KnowsAllIdle"
	boss_visual.position = map.entity_pos("Boss", Vector2(296, 216))
	add_child(boss_visual)
	boss_visual.target = player

	_add_area(map.entity_rect("Boss_Trigger"), _on_trigger)
	_add_area(map.entity_rect("Exit"), _on_exit)

	if visit == Visit.FIGHT:
		var thrower := PotionThrower.new()
		thrower.name = "PotionThrower"
		thrower.player = player
		add_child(thrower)
		hud.toast.call_deferred("Knows All is waiting.", 3.0)
	else:
		hud.toast.call_deferred("Knows All's lair", 3.0)


func _unhandled_input(event: InputEvent) -> void:
	if _in_dialogue and Dialogue.active and InputMap.has_action("interact") \
			and event.is_action_pressed("interact"):
		Dialogue.request_advance()
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- trigger
func _on_trigger(body: Node) -> void:
	if _triggered or body != player:
		return
	_triggered = true
	if visit == Visit.FIGHT:
		_start_fight()
	else:
		_opening_cutscene()


func _opening_cutscene() -> void:
	player.set_physics_process(false)
	player.velocity = Vector2.ZERO
	player.set("facing", "north")
	# Pan up so Knows All and the player are both on screen.
	if camera:
		var mid := (boss_visual.global_position.y - player.global_position.y) / 2.0
		create_tween().tween_property(camera, "offset", Vector2(0, mid), 0.8) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await get_tree().create_timer(0.9).timeout

	var data := load(LAIR_DIALOGUE) as DialogueData
	if data:
		_in_dialogue = true
		Dialogue.start(data)
		while true:
			var ended: String = await Dialogue.conversation_ended
			if ended == data.npc_id:
				break
		_in_dialogue = false
	player.set_physics_process(false)

	# A tentacle shoots out and grabs the player.
	SFX.play("scary")
	var tentacle := _Tentacle.new()
	tentacle.from = boss_visual.global_position
	tentacle.to = player.global_position
	add_child(tentacle)
	var grow := create_tween()
	grow.tween_property(tentacle, "reach", 1.0, 0.35).set_ease(Tween.EASE_OUT)
	await grow.finished
	CameraShake.go(camera, 4.0, 0.3)
	get_tree().call_group("glitch_overlay", "flicker", 0.5, 1.0)

	# Reel the player in...
	var held := boss_visual.global_position + Vector2(0, 40)
	var reel := create_tween()
	reel.tween_method(func(p: Vector2):
		player.global_position = p
		tentacle.to = p, player.global_position, held, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await reel.finished
	hud.toast("Survive my maze, little one.", 2.5)
	await get_tree().create_timer(0.8).timeout

	# ...and fling them up out of the room.
	SFX.play("dash")
	var sprite := player.get_node_or_null("CritterSprite") as Node2D
	var fling := create_tween().set_parallel(true)
	var land := held + Vector2(0, -260)
	fling.tween_method(func(p: Vector2):
		player.global_position = p
		tentacle.to = p, held, land, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	if sprite:
		fling.tween_property(sprite, "rotation", TAU * 3.0, 0.7)
		fling.tween_property(sprite, "scale", sprite.scale * 0.3, 0.7)
	fling.tween_property(tentacle, "modulate:a", 0.0, 0.7)
	CameraShake.go(camera, 6.0, 0.6)
	get_tree().call_group("glitch_overlay", "flicker", 0.8, 1.0)
	await fling.finished
	Level4Maze.fresh = true
	GameState.change_scene(MAZE_SCENE, "", 0.6)


func _start_fight() -> void:
	if camera:
		_set_camera_limits(false)
		create_tween().tween_property(camera, "zoom", Vector2.ONE * fight_zoom, 0.4)
	boss_visual.queue_free()
	SFX.set_fight_mix()
	# No ending path here: when the boss dies the arena hands control back,
	# the vault opens and the player walks out through the Exit.
	arena = KnowsAllArena.start(self, player, ARENA_RECT, "")
	arena.won.connect(_on_won)
	_spawn_heart_pickups.call_deferred()


func _spawn_heart_pickups() -> void:
	await get_tree().create_timer(1.2).timeout
	for e in map.entities("Health_Pickup"):
		var h := _HeartPickup.new()
		h.position = e.pos
		add_child(h)


func _on_won(_at: Vector2) -> void:
	_won = true
	await get_tree().create_timer(1.4).timeout
	if camera:
		create_tween().tween_property(camera, "zoom", Vector2.ONE * explore_zoom, 0.8)
		_set_camera_limits(true)
	map.open_doors()
	SFX.play("open_door")
	hud.toast("The vault is open.", 3.0)


func _on_exit(body: Node) -> void:
	if _leaving or not _won or body != player:
		return
	_leaving = true
	if ending_scene_path != "" and ResourceLoader.exists(ending_scene_path):
		GameState.change_scene(ending_scene_path, "", 1.2)


# ---------------------------------------------------------------- helpers
## Keeps the camera inside the map while exploring. Off during the fight,
## where the zoomed-out view is wider than the map and the arena aims it.
func _set_camera_limits(on: bool) -> void:
	if camera == null:
		return
	var big := 10000000
	camera.limit_left = 0 if on else -big
	camera.limit_top = 0 if on else -big
	camera.limit_right = int(map.size_px.x) if on else big
	camera.limit_bottom = int(map.size_px.y) if on else big

func _add_backdrop() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.01, 0.05)
	bg.position = Vector2(-1000, -1000)
	bg.size = Vector2(2600, 2600)
	bg.z_index = -30
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	move_child(bg, 0)


func _add_area(r: Rect2, cb: Callable) -> Area2D:
	var a := Area2D.new()
	a.collision_layer = 0
	a.collision_mask = 4
	a.monitorable = false
	var cs := CollisionShape2D.new()
	var sh := RectangleShape2D.new()
	sh.size = r.size if r.size != Vector2.ZERO else Vector2(16, 16)
	cs.shape = sh
	a.add_child(cs)
	a.position = r.get_center()
	a.body_entered.connect(cb)
	add_child(a)
	return a


## The tentacle that grabs the player in the opening.
class _Tentacle extends Node2D:
	var from := Vector2.ZERO
	var to := Vector2.ZERO
	var reach := 0.0
	var _t := 0.0

	func _ready() -> void:
		z_index = 20
		top_level = true

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var tip := from.lerp(to, reach)
		var n := 16
		var side := (tip - from).orthogonal().normalized()
		var pts := PackedVector2Array()
		for i in n + 1:
			var f := float(i) / n
			var wave := sin(f * 9.0 - _t * 14.0) * 6.0 * sin(f * PI)
			pts.append(from.lerp(tip, f) + side * wave)
		for i in n:
			var w := lerpf(9.0, 3.0, float(i) / n)
			draw_line(pts[i], pts[i + 1], Color(0.14, 0.06, 0.2), w + 2.0)
			draw_line(pts[i], pts[i + 1], Color(0.45, 0.16, 0.6), w)
		draw_circle(tip, 5.0, Color(0.62, 0.18, 0.78))


## A heart lying on the lair floor during the fight. +1 heart, once.
class _HeartPickup extends Area2D:
	const HEART := preload("res://art/animals/heart.png")
	var _t := 0.0

	func _ready() -> void:
		collision_layer = 0
		collision_mask = 4
		monitorable = false
		z_index = 3
		var cs := CollisionShape2D.new()
		var sh := CircleShape2D.new()
		sh.radius = 10.0
		cs.shape = sh
		add_child(cs)
		body_entered.connect(_on_body)
		modulate.a = 0.0
		create_tween().tween_property(self, "modulate:a", 1.0, 0.5)

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var y := sin(_t * 3.0) * 2.0
		draw_circle(Vector2(0, 5), 5.0, Color(0, 0, 0, 0.25))
		draw_circle(Vector2(0, y), 9.0, Color(1, 0.3, 0.35, 0.2))
		if HEART and HEART.get_width() > 1:
			var s := 12.0 / HEART.get_height()
			var sz := HEART.get_size() * s
			draw_texture_rect(HEART, Rect2(Vector2(0, y) - sz / 2.0, sz), false)
		else:
			draw_circle(Vector2(-3, y - 1), 3.5, Color(0.9, 0.2, 0.3))
			draw_circle(Vector2(3, y - 1), 3.5, Color(0.9, 0.2, 0.3))
			draw_colored_polygon(PackedVector2Array([Vector2(-6.5, y), Vector2(6.5, y), Vector2(0, y + 7)]), Color(0.9, 0.2, 0.3))

	func _on_body(body: Node) -> void:
		if not body.is_in_group("player"):
			return
		var combat := body.get_node_or_null("PlayerCombat") as PlayerCombat
		if combat == null or not combat.enabled or combat.hearts >= combat.max_hearts:
			return
		combat.hearts += 1
		combat.hearts_changed.emit(combat.hearts, combat.max_hearts)
		SFX.play("item_pickup")
		queue_free()
