extends Node2D
## Small floor marks behind the player, limited to three fading footprints.

const MAX_FOOTPRINTS := 3
const FOOT_SHAPE := [
	Vector2(-1.5, -3.5), Vector2(1.5, -3.5), Vector2(2.0, -1.0),
	Vector2(1.0, 3.0), Vector2(-1.0, 3.0), Vector2(-2.0, -1.0),
]

@export var player_path: NodePath
@export var step_distance := 22.0
@export var fade_time := 1.5

var _last_position := Vector2.ZERO
var _distance := 0.0
var _left_foot := false
var _footprints: Array[Polygon2D] = []

@onready var _player: CharacterBody2D = get_node(player_path) as CharacterBody2D

func _ready() -> void:
	_last_position = _player.global_position

func _physics_process(_delta: float) -> void:
	var displacement := _player.global_position - _last_position
	_last_position = _player.global_position
	if not _player.is_physics_processing() or Dialogue.active or displacement.length() > 64.0:
		_distance = 0.0
		return
	_distance += displacement.length()
	if _distance >= step_distance:
		_distance = fmod(_distance, step_distance)
		_add_footprint(displacement.normalized())

func _add_footprint(direction: Vector2) -> void:
	var footprint := Polygon2D.new()
	footprint.polygon = PackedVector2Array(FOOT_SHAPE)
	footprint.color = Color(0.0, 0.0, 0.0, 0.28)
	add_child(footprint)
	var side := -1.0 if _left_foot else 1.0
	footprint.global_position = _player.global_position + Vector2(0, 10) \
			- direction * 4.0 + direction.orthogonal() * side * 4.0
	footprint.rotation = direction.angle() + PI / 2.0
	_left_foot = not _left_foot
	_footprints.append(footprint)
	if _footprints.size() > MAX_FOOTPRINTS:
		var oldest := _footprints.pop_front() as Polygon2D
		remove_child(oldest)
		oldest.queue_free()
	var fade := footprint.create_tween()
	fade.tween_property(footprint, "modulate:a", 0.0, fade_time)
	fade.tween_callback(func() -> void:
		_footprints.erase(footprint)
		footprint.queue_free()
	)
