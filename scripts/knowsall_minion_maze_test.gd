extends Node2D
## Enemy test using the cave artwork and its LDtk collision grid.
## Edit minion instances and patrol offsets in the scene. Press R to restart.

signal maze_completed

@export var grid_size := Vector2i(33, 45)
@export var cell_size := 32.0
@export_file("*.tscn") var exit_scene_path := "res://levels/knows_all_test.tscn"
@export_range(0.1, 2.0, 0.05) var exit_fade_duration := 0.8

var _navigation := AStarGrid2D.new()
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
	_status.text = "Find the exit."
	$Player/Camera2D.reset_smoothing()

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
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R:
		get_viewport().set_input_as_handled()
		get_tree().reload_current_scene()
