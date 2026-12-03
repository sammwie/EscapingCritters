class_name Level4Lair
extends Node2D
## Level 4: Knows All's lair (Coder 1). Map: the designers' Lab_Boss_Arena.
##
## The lair is visited twice:
##   OPENING  The player starts in the entry room and walks in. Crossing the
##            Boss_Trigger makes Knows All talk, grab the player with a
##            tentacle and throw them into Coder 3's maze
##            (scenes/knowsall_minion_maze_test.tscn).
##   FIGHT    Coming back from the maze. Crossing the Boss_Trigger starts
##            Coder 2's fight with KnowsAllArena.start(...). After the win the
##            vault gate opens, and the Exit tile goes to `ending_scene_path`.
##
## To test the fight straight away, tick Force Fight on the root and press F6.

enum Visit { OPENING, FIGHT }

const MAZE_SCENE := "res://scenes/knowsall_minion_maze_test.tscn" # Coder 3's maze
const LAIR_DIALOGUE := "res://dialogues/knows_all_lair.tres"
## The map is drawn at 2x, like Nayah's maze and Aradhana's arena test.
const WORLD_SCALE := 2.0
## Where the fight is fenced in: the middle of the big room. Same box as
## Aradhana's levels/knows_all_test.tscn, which her attacks are tuned for.
const ARENA_RECT := Rect2(382, 484, 420, 280)

## Which visit this is. The maze sets FIGHT before coming back.
static var visit := Visit.OPENING

## Black-screen story text after walking out through the vault, before the
## credits. Edit these in the Inspector on the lair's root node.
@export var ending_lines: PackedStringArray = [
	"The vault door groans open.",
	"There is no treasure inside. Only a second door, and a light you have never seen.",
	"The sun that never set. The friends who said the same words every day.",
	"Knows All built all of it to keep you happy, and to keep you here forever.",
	"You step through anyway.",
	"It is colder out here, and nothing is perfect. But it is real.",
	"You escaped.",
]

@export var force_fight := false
@export_file("*.tscn") var ending_scene_path := "res://credits.tscn"
@export var explore_zoom := 3.5
## Same zoom as Aradhana's arena test, so the whole fight box is on screen.
@export var fight_zoom := 3.0
## Zoomed out during the opening so Knows All and the player both fit.
@export var cutscene_zoom := 2.2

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
	SFX.play_lair_wind()
	_add_backdrop()
	map = Level4Map.new()
	map.name = "Map"
	add_child(map)
	move_child(map, 1)
	map.build(Level4MapData.LAIR, "13", "2", WORLD_SCALE)

	player = get_node_or_null("Player") as CharacterBody2D
	player.global_position = map.entity_pos("Player_Start", Vector2(592, 1104))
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
	boss_visual.position = map.entity_pos("Boss", Vector2(592, 432))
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

func _exit_tree() -> void:
	SFX.stop("lair_wind")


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
	# Knows All floats down toward the player, and the camera pulls back so
	# both stay above the dialogue box.
	var glide_to := player.global_position + Vector2(0, -230)
	if boss_visual.global_position.y < glide_to.y:
		create_tween().tween_property(boss_visual, "global_position", glide_to, 0.9) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if camera:
		var pan := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		pan.tween_property(camera, "offset", Vector2(0, -110), 0.9)
		pan.tween_property(camera, "zoom", Vector2.ONE * cutscene_zoom, 0.9)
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
	var held := boss_visual.global_position + Vector2(0, 80)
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
	var land := held + Vector2(0, -520)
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
	# The designers' Health_Pickup spots are outside the fight fence, so the
	# hearts go in the four corners of the fight box instead.
	var r := ARENA_RECT.grow(-36)
	for at in [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]:
		var h := _HeartPickup.new()
		h.position = at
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
	player.set_physics_process(false)
	await _play_ending()
	if ending_scene_path != "" and ResourceLoader.exists(ending_scene_path):
		GameState.change_scene(ending_scene_path, "", 1.2)


## Fades to black and shows ending_lines one at a time, in the same style as
## the story's other black-screen text (Level 3 nightfall).
func _play_ending() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	var black := ColorRect.new()
	black.color = Color(0.03, 0.03, 0.06, 0.0)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(black)
	var label := Label.new()
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.offset_left = 160
	label.offset_right = -160
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", Level3Quest.FONT_REG)
	label.add_theme_font_size_override("font_size", 28)
	label.add_theme_color_override("font_color", Level3Quest.CREAM)
	label.modulate.a = 0.0
	layer.add_child(label)
	var fade := create_tween()
	fade.tween_property(black, "color:a", 1.0, 1.2)
	await fade.finished
	for line in ending_lines:
		label.text = line
		var tw := create_tween()
		tw.tween_property(label, "modulate:a", 1.0, 0.6)
		tw.tween_interval(1.4 + line.length() * 0.025)
		tw.tween_property(label, "modulate:a", 0.0, 0.6)
		await tw.finished
	await get_tree().create_timer(0.6).timeout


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
			var wave := sin(f * 9.0 - _t * 14.0) * 12.0 * sin(f * PI)
			pts.append(from.lerp(tip, f) + side * wave)
		for i in n:
			var w := lerpf(16.0, 5.0, float(i) / n)
			draw_line(pts[i], pts[i + 1], Color(0.14, 0.06, 0.2), w + 2.0)
			draw_line(pts[i], pts[i + 1], Color(0.45, 0.16, 0.6), w)
		draw_circle(tip, 9.0, Color(0.62, 0.18, 0.78))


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
		sh.radius = 16.0
		cs.shape = sh
		add_child(cs)
		body_entered.connect(_on_body)
		modulate.a = 0.0
		create_tween().tween_property(self, "modulate:a", 1.0, 0.5)

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var y := sin(_t * 3.0) * 3.0
		draw_circle(Vector2(0, 9), 8.0, Color(0, 0, 0, 0.25))
		draw_circle(Vector2(0, y), 15.0, Color(1, 0.3, 0.35, 0.2))
		if HEART and HEART.get_width() > 1:
			var s := 20.0 / HEART.get_height()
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
