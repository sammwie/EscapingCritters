extends Node2D
## Enemy test using the cave artwork and its LDtk collision grid.
## Edit minion instances and patrol offsets in the scene. Press R to restart after dying.
##
## LEVEL 4 (Coder 1 additions): this is the real Level 4 maze. Knows All throws
## the player in from the lair (scenes/level4/lair.tscn). Every load empties the
## inventory and places the items below, so a restart starts the maze fresh.
## The exit goes back to the lair for the boss fight.

signal maze_completed

@export var grid_size := Vector2i(33, 45)
@export var cell_size := 32.0
@export_file("*.tscn") var exit_scene_path := "res://scenes/level4/lair.tscn"
@export_range(0.1, 2.0, 0.05) var exit_fade_duration := 0.8

## Level 4 items. Each cell is the top-left of a 2x2 open block in the
## designers' 16px LDtk grid (corridors are two cells wide); the item sits in
## the middle of the block. Note this scene's world is drawn at 2x (32px cells).
const SWORD_CELL := Vector2i(2, 2)
const RED_POTION_CELLS := [Vector2i(14, 2), Vector2i(2, 27), Vector2i(14, 33)]
const BLUE_POTION_CELLS := [Vector2i(6, 29), Vector2i(23, 22)]

var _navigation := AStarGrid2D.new()
var _level4_hud: Level4Hud
var _completed := false

@onready var _player: CharacterBody2D = $Player
@onready var _combat: PlayerCombat = $Player/PlayerCombat
@onready var _hud: CombatHUD = $CombatHUD
@onready var _status: Label = $TestUI/Panel/Content/Status

func _ready() -> void:
	GameSettings.load_and_apply()
	SFX.play_final_level_ambience()
	$MazeMusic.stream.loop = true
	$MazeMusic.play()
	_navigation.region = Rect2i(Vector2i.ZERO, grid_size)
	_navigation.cell_size = Vector2.ONE * cell_size
	_navigation.offset = global_position + Vector2.ONE * cell_size / 2.0
	_navigation.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	_navigation.update()
	for wall in $MazeCollision.get_children():
		var collision := wall as CollisionShape2D
		var rectangle := collision.shape as RectangleShape2D
		var bounds := Rect2(collision.position - rectangle.size / 2.0, rectangle.size)
		var first := Vector2i((bounds.position / cell_size).round())
		var end := Vector2i((bounds.end / cell_size).round())
		for y in range(first.y, end.y):
			for x in range(first.x, end.x):
				_navigation.set_point_solid(Vector2i(x, y))
	for minion in $Minions.get_children():
		minion.navigation = _navigation
	$TestUI/Minimap.setup(_navigation)
	_combat.hearts_changed.connect(_hud.set_hearts)
	_combat.died.connect(_on_player_died)
	_combat.attacked.connect(_on_player_attacked)
	_hud.set_hearts(_combat.hearts, _combat.max_hearts)
	_status.text = "Find a weapon. Find the exit."
	$Player/Camera2D.reset_smoothing()
	_setup_level4()


# ---------------------------------------------------------------- Level 4 (Coder 1)
func _setup_level4() -> void:
	Inventory.reset()
	_level4_hud = Level4Hud.new()
	add_child(_level4_hud)
	var items := Node2D.new()
	items.name = "Pickups"
	add_child(items)
	_add_pickup(items, &"sword", SWORD_CELL)
	for c in RED_POTION_CELLS:
		_add_pickup(items, &"red_potion", c)
	for c in BLUE_POTION_CELLS:
		_add_pickup(items, &"blue_potion", c)
	_drop_in()


func _add_pickup(parent: Node, id: StringName, block: Vector2i) -> void:
	# This scene's grid cells match the LDtk cells one to one, drawn at cell_size.
	for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		var c: Vector2i = block + d
		if not _navigation.is_in_boundsv(c) or _navigation.is_point_solid(c):
			push_warning("Level 4 maze: %s at cell %s is inside a wall, skipped" % [id, block])
			return
	var at := Vector2(block + Vector2i.ONE) * cell_size
	var p := Level4Pickup.new()
	p.item_id = id
	p.position = at
	p.scale = Vector2.ONE * (cell_size / 16.0)
	p.picked.connect(_on_item_picked)
	parent.add_child(p)


func _on_item_picked(id: StringName) -> void:
	match id:
		&"sword":
			_level4_hud.toast("You found a sword! It hits twice as hard.", 3.0)
			_status.text = "Find the exit."
		&"red_potion":
			_level4_hud.toast("Red potion! Save it for Knows All (Q to throw).", 3.0)
		&"blue_potion":
			_level4_hud.toast("Blue potion! Press R to heal.", 3.0)


## The player falls in from above after Knows All throws them.
func _drop_in() -> void:
	var sprite := _player.get_node_or_null("CritterSprite") as Node2D
	if sprite == null:
		return
	_player.set_physics_process(false)
	sprite.position.y = -240.0
	sprite.rotation = TAU
	var fall := create_tween().set_parallel(true)
	fall.tween_property(sprite, "position:y", 0.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_property(sprite, "rotation", 0.0, 0.55)
	await fall.finished
	CameraShake.go($Player/Camera2D, 4.0, 0.3)
	SFX.play("jump")
	if not _completed and _combat.hearts > 0:
		_player.set_physics_process(true)
	_level4_hud.toast("Find a weapon. Find the way out. Don't get caught.", 4.0)

func _on_player_attacked() -> void:
	SFX.play("butcher_charge")

func _exit_tree() -> void:
	SFX.stop("final_level_ambience")

func _on_exit_body_entered(body: Node2D) -> void:
	if body != _player or _completed or _combat.hearts <= 0:
		return
	_completed = true
	_combat.disable()
	_player.set_physics_process(false)
	$Minions.process_mode = Node.PROCESS_MODE_DISABLED
	maze_completed.emit()
	_enter_lair.call_deferred()

func _enter_lair() -> void:
	var music_fade := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	music_fade.tween_property($MazeMusic, "volume_db", -60.0, exit_fade_duration)
	if exit_scene_path.contains("level4/lair"):
		Level4Lair.visit = Level4Lair.Visit.FIGHT
	await GameState.change_scene(exit_scene_path, "", exit_fade_duration)

func _on_player_died() -> void:
	_combat.enabled = false
	_combat.set_physics_process(false)
	_player.set_physics_process(false)
	$Minions.process_mode = Node.PROCESS_MODE_DISABLED
	_status.text = "Defeated. Press R to restart."
	$TestUI/Panel.show()

func _unhandled_input(event: InputEvent) -> void:
	if _completed:
		return
	# R only restarts after dying. While alive, R drinks a blue potion (Level4Hud).
	if _combat.hearts > 0:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R:
		get_viewport().set_input_as_handled()
		get_tree().reload_current_scene()
