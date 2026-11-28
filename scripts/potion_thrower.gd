class_name PotionThrower
extends Node
## Throwable red potions that hurt Knows All.
## Add one to the level (level_4.gd does this). Pick potions up with
## PotionThrower.add(1); press Q to throw one at the nearest enemy.
## The splash calls take_hit(damage, from_pos) on every enemy in range, so
## the boss's phase shield and phase changes work exactly like a sword hit.

signal count_changed(count: int)
signal thrown

static var count := 0

@export var damage := 4
@export var splash_radius := 70.0
@export var flight_time := 0.45
@export var cooldown := 0.7
@export var throw_key: Key = KEY_Q

var player: Node2D
var _cd := 0.0


static func add(n: int = 1) -> void:
	count += n


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE


func _process(delta: float) -> void:
	_cd = maxf(_cd - delta, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == throw_key:
		_try_throw()


func _try_throw() -> void:
	if player == null or _cd > 0.0 or count <= 0:
		return
	var target := _nearest_enemy()
	if target == null:
		return
	count -= 1
	_cd = cooldown
	count_changed.emit(count)
	thrown.emit()
	_launch(target.global_position)


func _nearest_enemy() -> Node2D:
	var best: Node2D = null
	var best_d := INF
	for n in get_tree().get_nodes_in_group("enemy"):
		if n is Node2D and n.has_method("take_hit"):
			var d: float = player.global_position.distance_to(n.global_position)
			if d < best_d:
				best_d = d
				best = n
	return best


func _launch(dest: Vector2) -> void:
	var start := player.global_position
	var flask := _Flask.new()
	flask.global_position = start
	flask.z_index = 50
	get_tree().current_scene.add_child(flask)
	var tw := flask.create_tween()
	tw.tween_method(_move_flask.bind(flask, start, dest), 0.0, 1.0, flight_time)
	tw.tween_callback(_land.bind(flask, dest))


func _move_flask(t: float, flask: Node2D, start: Vector2, dest: Vector2) -> void:
	if not is_instance_valid(flask):
		return
	var p := start.lerp(dest, t)
	p.y -= sin(t * PI) * 40.0 # little arc
	flask.global_position = p
	flask.rotation = t * TAU * 2.0


func _land(flask: Node2D, dest: Vector2) -> void:
	if is_instance_valid(flask):
		flask.queue_free()
	_splash(dest)


func _splash(at: Vector2) -> void:
	var fx := _Splash.new()
	fx.radius = splash_radius
	fx.global_position = at
	fx.z_index = 50
	get_tree().current_scene.add_child(fx)
	for n in get_tree().get_nodes_in_group("enemy"):
		if n is Node2D and n.has_method("take_hit"):
			if n.global_position.distance_to(at) <= splash_radius + 20.0:
				n.take_hit(damage, at)


# --------------------------------------------------------------- visuals
class _Flask extends Node2D:
	func _draw() -> void:
		draw_circle(Vector2(0, 2), 7.0, Color(0.85, 0.1, 0.15))
		draw_rect(Rect2(-2.5, -9, 5, 6), Color(0.8, 0.8, 0.85))
		draw_circle(Vector2(-2, 0), 2.0, Color(1, 0.6, 0.6, 0.8))


class _Splash extends Node2D:
	var radius := 70.0
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta / 0.4
		queue_redraw()
		if _t >= 1.0:
			queue_free()

	func _draw() -> void:
		var r := radius * clampf(_t * 1.5, 0.0, 1.0)
		var a := 1.0 - _t
		draw_circle(Vector2.ZERO, r, Color(0.9, 0.1, 0.2, 0.35 * a))
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 40, Color(1, 0.4, 0.5, a), 3.0)
