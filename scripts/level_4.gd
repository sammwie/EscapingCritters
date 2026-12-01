extends Node2D
## Minimal Level 4 (FALLBACK): lair start -> short maze with a sword -> exit
## triggers the Knows All boss fight -> ending scene.
## Everything is drawn in code (placeholder). Replace with the real maze
## whenever Coder 1's version is ready: the only thing the real one needs is
## to call KnowsAllArena.start(...) from its exit trigger.

@export_file("*.tscn") var ending_scene_path := ""
@export var camera_zoom := 2.5

const TILE := 32
const MAZE := [
	"#########################",
	"#S..#...........#P....#P#",
	"###.#.#######.#.###.#.#.#",
	"#...#.#W#.....#.....#.#.#",
	"#.###.#.#.#.#########.#.#",
	"#.#...#...#.#.......#...#",
	"#...#.#####.#.###.#.###.#",
	"#.#.#.#...#.#.#P..#...#.#",
	"#.#.#.#.#.#.#.###.###.#.#",
	"#.#.#.#.....#.......#...#",
	"#.###.#.###########.#####",
	"#.....#................X#",
	"#########################",
]

const FLOOR_COL := Color(0.10, 0.07, 0.14)
const WALL_COL := Color(0.30, 0.18, 0.38)

var player: CharacterBody2D
var _spawn := Vector2(48, 48)
var _exit_pos := Vector2.ZERO
var _sword_pos := Vector2.ZERO
var _potion_positions: Array[Vector2] = []
var _thrower: PotionThrower
var _potion_label: Label
var _started := false
var _toast_label: Label
var _arena_rect := Rect2()


func _ready() -> void:
	GameState.set_flag("pond_lost", true)
	SFX.play("level_3_done")
	_build_maze()
	_build_arena_floor()
	_spawn_player()
	_add_ui()
	_toast("Knows All's lair... find a weapon, then reach the far end.", 4.0)


# ---------------------------------------------------------------- maze
func _build_maze() -> void:
	var rows: Array = MAZE
	var w: int = String(rows[0]).length() * TILE
	var h: int = rows.size() * TILE

	var floor_rect := ColorRect.new()
	floor_rect.color = FLOOR_COL
	floor_rect.size = Vector2(w, h)
	floor_rect.z_index = -20
	add_child(floor_rect)

	var walls := StaticBody2D.new()
	walls.collision_layer = 1
	walls.collision_mask = 0
	add_child(walls)

	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			var ch := row[x]
			var center := Vector2(x * TILE + TILE / 2.0, y * TILE + TILE / 2.0)
			match ch:
				"#":
					var vis := ColorRect.new()
					vis.color = WALL_COL
					vis.position = Vector2(x * TILE, y * TILE)
					vis.size = Vector2(TILE, TILE)
					vis.z_index = -10
					add_child(vis)
					var cs := CollisionShape2D.new()
					var sh := RectangleShape2D.new()
					sh.size = Vector2(TILE, TILE)
					cs.shape = sh
					cs.position = center
					walls.add_child(cs)
				"S":
					_spawn = center
				"W":
					_sword_pos = center
				"P":
					_potion_positions.append(center)
				"X":
					_exit_pos = center

	_add_sword()
	for p in _potion_positions:
		_add_potion(p)
	_add_exit()
	_arena_rect = Rect2(Vector2(190, h + 160), Vector2(420, 280))


func _build_arena_floor() -> void:
	# Plain floor under the boss arena (the arena draws its own fence).
	var r := ColorRect.new()
	r.color = FLOOR_COL
	r.position = _arena_rect.position - Vector2(60, 60)
	r.size = _arena_rect.size + Vector2(120, 120)
	r.z_index = -20
	add_child(r)


# ---------------------------------------------------------------- sword
class SwordPickup extends Interactable:
	signal taken

	func _on_interact(by) -> void:
		GameState.add_item(&"sword")
		taken.emit()
		queue_free()

	func _draw() -> void:
		draw_line(Vector2(-8, 8), Vector2(8, -8), Color(0.85, 0.9, 1.0), 3.0)
		draw_line(Vector2(-6, 2), Vector2(-2, 6), Color(0.7, 0.5, 0.2), 3.0)
		draw_circle(Vector2.ZERO, 14.0, Color(1, 1, 0.6, 0.15))


func _add_sword() -> void:
	var s := SwordPickup.new()
	s.prompt_text = "Take the sword"
	s.collision_layer = 2
	s.collision_mask = 0
	var cs := CollisionShape2D.new()
	var sh := CircleShape2D.new()
	sh.radius = 18.0
	cs.shape = sh
	s.add_child(cs)
	s.position = _sword_pos
	s.taken.connect(func(): _toast("You got a sword! (2 damage per hit)", 3.0))
	add_child(s)


# ---------------------------------------------------------------- potions
class PotionPickup extends Interactable:
	signal taken

	func _on_interact(by) -> void:
		PotionThrower.add(1)
		taken.emit()
		queue_free()

	func _draw() -> void:
		draw_circle(Vector2(0, 2), 7.0, Color(0.85, 0.1, 0.15))
		draw_rect(Rect2(-2.5, -9, 5, 6), Color(0.8, 0.8, 0.85))
		draw_circle(Vector2.ZERO, 16.0, Color(1, 0.3, 0.4, 0.12))


func _add_potion(pos: Vector2) -> void:
	var p := PotionPickup.new()
	p.prompt_text = "Take the red potion"
	p.collision_layer = 2
	p.collision_mask = 0
	var cs := CollisionShape2D.new()
	var sh := CircleShape2D.new()
	sh.radius = 16.0
	cs.shape = sh
	p.add_child(cs)
	p.position = pos
	p.taken.connect(func():
		_refresh_potion_label()
		_toast("Red potion! Press Q to throw it at Knows All.", 3.0))
	add_child(p)


func _refresh_potion_label(n: int = 0) -> void:
	if _potion_label:
		_potion_label.text = "Red potions: %d   (Q to throw)" % PotionThrower.count
		_potion_label.visible = PotionThrower.count > 0


# ---------------------------------------------------------------- exit
func _add_exit() -> void:
	var a := Area2D.new()
	a.collision_layer = 0
	a.collision_mask = 4 # player is on layer 3
	var cs := CollisionShape2D.new()
	var sh := RectangleShape2D.new()
	sh.size = Vector2(TILE, TILE)
	cs.shape = sh
	a.add_child(cs)
	a.position = _exit_pos
	a.body_entered.connect(_on_exit_entered)
	add_child(a)

	var glow := ColorRect.new()
	glow.color = Color(0.7, 0.2, 0.9, 0.5)
	glow.size = Vector2(TILE, TILE)
	glow.position = _exit_pos - Vector2(TILE, TILE) / 2.0
	glow.z_index = -9
	add_child(glow)


func _on_exit_entered(body: Node) -> void:
	if _started or body != player:
		return
	_started = true
	KnowsAllArena.start(self, player, _arena_rect, ending_scene_path)


# ---------------------------------------------------------------- player / UI
func _spawn_player() -> void:
	var packed: PackedScene = load("res://scenes/player.tscn")
	player = packed.instantiate()
	player.position = _spawn
	add_child(player)

	PotionThrower.count = 0
	_thrower = PotionThrower.new()
	_thrower.player = player
	_thrower.count_changed.connect(_refresh_potion_label)
	add_child(_thrower)

	var cam: Camera2D = null
	for c in player.get_children():
		if c is Camera2D:
			cam = c
	if cam == null:
		cam = Camera2D.new()
		player.add_child(cam)
	cam.zoom = Vector2(camera_zoom, camera_zoom)
	cam.enabled = true
	cam.make_current()


func _add_ui() -> void:
	var dlg: PackedScene = load("res://scenes/dialogue_box.tscn")
	add_child(dlg.instantiate())
	var prompt: PackedScene = load("res://scenes/interact_prompt.tscn")
	if prompt:
		add_child(prompt.instantiate())

	var layer := CanvasLayer.new()
	layer.layer = 40
	add_child(layer)
	_toast_label = Label.new()
	_toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_label.position.y = 24
	_toast_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast_label.add_theme_font_size_override("font_size", 18)
	_toast_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_toast_label.add_theme_constant_override("outline_size", 6)
	_toast_label.visible = false
	layer.add_child(_toast_label)

	_potion_label = Label.new()
	_potion_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_potion_label.position = Vector2(16, -40)
	_potion_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_potion_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_potion_label.add_theme_constant_override("outline_size", 6)
	_potion_label.visible = false
	layer.add_child(_potion_label)


func _toast(text: String, seconds: float) -> void:
	if _toast_label == null:
		return
	_toast_label.text = text
	_toast_label.visible = true
	var t := create_tween()
	t.tween_interval(seconds)
	t.tween_callback(func(): _toast_label.visible = false)
