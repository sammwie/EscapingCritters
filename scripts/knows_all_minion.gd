class_name KnowsAllMinion
extends CharacterBody2D
## Maze enemy. Uses the existing PlayerCombat damage and sword interfaces.

signal defeated(at: Vector2)

enum State { PATROL, CHASE, WINDUP, RECOVER, HURT, DEAD }

const DIRECTIONS := ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"]

@export var max_hp := 3
@export var patrol_speed := 23.8
@export var chase_speed := 52.7
@export_range(0.0, 1.0, 0.01) var speed_variance := 0.07
@export var detection_range := 180.0
@export var lose_range := 220.0
@export var search_time := 2.0
@export var attack_range := 24.0
@export var attack_windup := 0.4
@export var attack_recovery := 0.85
@export var patrol_offsets: Array[Vector2] = [Vector2.ZERO, Vector2(64, 0)]

var navigation: AStarGrid2D
var hp := 3
var hit_radius := 7.0
var state := State.PATROL

var _player: Node2D
var _combat: PlayerCombat
var _patrol_points: Array[Vector2] = []
var _patrol_index := 0
var _last_seen := Vector2.ZERO
var _lost_time := 0.0
var _timer := 0.0
var _path := PackedVector2Array()
var _path_goal := Vector2i(-1, -1)
var _path_timer := 0.0
var _knockback := Vector2.ZERO
var _facing := "south"
var _speed_multiplier := 1.0

@onready var _sprite: AnimatedSprite2D = $AnimatedSprite2D

func _ready() -> void:
	add_to_group("enemy")
	hp = max_hp
	_speed_multiplier = randf_range(1.0 - speed_variance, 1.0 + speed_variance)
	for offset in patrol_offsets:
		_patrol_points.append(global_position + offset)
	if _patrol_points.is_empty():
		_patrol_points.append(global_position)
	_patrol_index = mini(1, _patrol_points.size() - 1)
	_animate()

func _physics_process(delta: float) -> void:
	if state == State.DEAD or Dialogue.active:
		velocity = Vector2.ZERO
		_sprite.pause()
		return
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node2D
	if is_instance_valid(_player) and not is_instance_valid(_combat):
		_combat = _player.get_node_or_null("PlayerCombat") as PlayerCombat
	_timer = maxf(0.0, _timer - delta)
	_path_timer -= delta
	velocity = Vector2.ZERO
	match state:
		State.HURT:
			velocity = _knockback
			_knockback = _knockback.move_toward(Vector2.ZERO, 600.0 * delta)
			if _timer <= 0.0:
				_sprite.modulate = Color.WHITE
				_change_state(State.CHASE)
		State.WINDUP:
			if _timer <= 0.0:
				SFX.play("butcher_charge")
				if _can_see_player(attack_range + 4.0) and is_instance_valid(_combat):
					_combat.take_damage(1, global_position)
				_change_state(State.RECOVER)
				_timer = attack_recovery
		State.RECOVER:
			if _timer <= 0.0:
				_change_state(State.CHASE)
		_:
			_update_pursuit(delta)
			if state == State.PATROL:
				_patrol(delta)
			elif state == State.CHASE:
				if _can_see_player(attack_range):
					_face(_player.global_position - global_position)
					_change_state(State.WINDUP)
					_timer = attack_windup
				else:
					_move_toward(_last_seen, chase_speed, delta)
	move_and_slide()
	if velocity.length_squared() > 1.0 and state != State.HURT:
		_face(velocity)
	_animate()
	queue_redraw()

func _update_pursuit(delta: float) -> void:
	var sight_range := lose_range if state == State.CHASE else detection_range
	if _can_see_player(sight_range):
		_last_seen = _player.global_position
		_lost_time = 0.0
		if state != State.CHASE:
			_change_state(State.CHASE)
	elif state == State.CHASE:
		_lost_time += delta
		if _lost_time >= search_time:
			_change_state(State.PATROL)

func _can_see_player(distance: float) -> bool:
	if not is_instance_valid(_player) or _player.get_meta("hidden", false):
		return false
	if is_instance_valid(_combat) and (not _combat.enabled or _combat.hearts <= 0):
		return false
	if global_position.distance_to(_player.global_position) > distance:
		return false
	var ray := PhysicsRayQueryParameters2D.create(global_position, _player.global_position, 1)
	return get_world_2d().direct_space_state.intersect_ray(ray).is_empty()

func _patrol(delta: float) -> void:
	if global_position.distance_to(_patrol_points[_patrol_index]) <= 3.0:
		_patrol_index = (_patrol_index + 1) % _patrol_points.size()
		_timer = 0.6
		_path.clear()
	if _timer <= 0.0:
		_move_toward(_patrol_points[_patrol_index], patrol_speed, delta)

func _move_toward(destination: Vector2, speed: float, delta: float) -> void:
	speed *= _speed_multiplier
	if navigation == null:
		velocity = (destination - global_position).limit_length(speed * delta) / delta
		return
	var goal := Vector2i(((destination - navigation.offset) / navigation.cell_size).round())
	if _path_timer <= 0.0 and (_path.is_empty() or goal != _path_goal):
		_path_timer = 0.25
		_path_goal = goal
		_path.clear()
		var start := Vector2i(((global_position - navigation.offset) / navigation.cell_size).round())
		if navigation.is_in_boundsv(start) and navigation.is_in_boundsv(goal) \
				and not navigation.is_point_solid(start) and not navigation.is_point_solid(goal):
			_path = navigation.get_point_path(start, goal)
			if not _path.is_empty():
				_path.append(destination)
			if _path.size() > 1:
				var direction := (_path[1] - _path[0]).normalized()
				var offset := global_position - _path[0]
				if offset.dot(direction) >= 0.0 and absf(offset.cross(direction)) <= 2.0:
					_path.remove_at(0)
	while not _path.is_empty() and global_position.distance_to(_path[0]) <= 2.0:
		_path.remove_at(0)
	if not _path.is_empty():
		velocity = (_path[0] - global_position).limit_length(speed * delta) / delta

func _change_state(next: State) -> void:
	state = next
	_path.clear()
	_path_timer = 0.0
	queue_redraw()

func _face(direction: Vector2) -> void:
	_facing = DIRECTIONS[wrapi(roundi(direction.angle() / (PI / 4.0)), 0, 8)]

func _animate() -> void:
	var kind := "idle"
	if state == State.WINDUP:
		kind = "attack"
	elif state == State.RECOVER and _sprite.animation.begins_with("attack_") and _sprite.is_playing():
		return
	elif state == State.HURT and _sprite.sprite_frames.has_animation("hurt_" + _facing):
		kind = "hurt"
	elif velocity.length_squared() > 1.0 and state != State.HURT:
		kind = "run" if state == State.CHASE else "walk"
	_sprite.play(kind + "_" + _facing)

func take_hit(damage: int, from_pos: Vector2) -> void:
	if state == State.DEAD or damage <= 0:
		return
	SFX.play("hit_minion")
	hp = maxi(0, hp - damage)
	if hp == 0:
		_change_state(State.DEAD)
		remove_from_group("enemy")
		collision_layer = 0
		velocity = Vector2.ZERO
		set_physics_process(false)
		_sprite.stop()
		defeated.emit(global_position)
		var fade := create_tween()
		fade.tween_property(_sprite, "modulate:a", 0.0, 0.4)
		fade.parallel().tween_property(_sprite, "rotation", PI / 2.0, 0.4)
		fade.chain().tween_callback(queue_free)
		return
	_last_seen = from_pos
	_lost_time = 0.0
	_face(from_pos - global_position)
	_change_state(State.HURT)
	_timer = 0.25
	_knockback = (global_position - from_pos).normalized() * 100.0
	_sprite.modulate = Color(2.0, 0.6, 0.7)
	_animate()

func _draw() -> void:
	if state == State.WINDUP:
		draw_arc(Vector2.ZERO, attack_range, 0.0, TAU, 24, Color(0.9, 0.2, 0.5), 1.5)
