extends Node2D
## The Knows All screen between the pond (end of Level 3) and Level 4.
## Shows the "Knows All" title, then the player walks into the swirling
## mass in the middle, which takes them to Knows All's lair.
## Keep the Level3Quest node on the root.

const FONT_BOLD := preload("res://art/fonts/Silkscreen-Bold.ttf")
const FONT_REG := preload("res://art/fonts/Silkscreen-Regular.ttf")
const CREAM := Color(1, 0.972549, 0.9098039)
const LEVEL_4 := "res://scenes/level4/lair.tscn"
const CENTER := Vector2(256, 200)
## How close to the middle of the mass the player has to get.
const ENTER_RADIUS := 34.0

var _t := 0.0
var _player: Node2D
var _can_enter := false
var _entering := false

func _ready() -> void:
	_intro.call_deferred()

func _process(delta: float) -> void:
	_t += delta
	queue_redraw()
	if _can_enter and not _entering and is_instance_valid(_player) \
			and _player.global_position.distance_to(CENTER) <= ENTER_RADIUS:
		_enter()

func _draw() -> void:
	draw_rect(Rect2(-400, -300, 1312, 1000), Color(0.04, 0.02, 0.06))
	var center := CENTER
	if _can_enter:
		# A soft pulse so it reads as somewhere to go.
		var glow := 0.18 + 0.12 * sin(_t * 2.5)
		draw_circle(center, 62.0 + 6.0 * sin(_t * 2.5), Color(0.55, 0.2, 0.75, glow))
	for i in 7:
		var a := _t * 0.6 + i * TAU / 7.0
		var r := 34.0 + 10.0 * sin(_t * 1.3 + i)
		draw_circle(center + Vector2.from_angle(a) * 18.0, r, Color(0.22, 0.08, 0.3, 0.55))
	draw_circle(center, 30.0 + 4.0 * sin(_t * 2.0), Color(0.08, 0.02, 0.12))

func _intro() -> void:
	_player = get_tree().get_first_node_in_group("player") as Node2D
	if _player:
		_player.set_physics_process(false)
	var layer := CanvasLayer.new()
	layer.layer = 60
	add_child(layer)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.modulate.a = 0.0
	layer.add_child(box)
	for pair in [["Knows All", FONT_BOLD, 64]]:
		var label := Label.new()
		label.text = pair[0]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_override("font", pair[1])
		label.add_theme_font_size_override("font_size", pair[2])
		label.add_theme_color_override("font_color", CREAM)
		box.add_child(label)
	var tw := create_tween()
	tw.tween_property(box, "modulate:a", 1.0, 1.5)
	tw.tween_interval(3.0)
	tw.tween_property(box, "modulate:a", 0.0, 1.0)
	await tw.finished
	layer.queue_free()
	if _player:
		_player.set_physics_process(true)
	_can_enter = true

## Walking into the mass: it swallows the player and Level 4 begins.
func _enter() -> void:
	_entering = true
	_player.set_physics_process(false)
	get_tree().call_group("glitch_overlay", "flicker", 0.6, 1.0)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_player, "global_position", CENTER, 0.6)
	tw.tween_property(_player, "scale", Vector2.ONE * 0.2, 0.6)
	tw.tween_property(_player, "modulate:a", 0.0, 0.6)
	await tw.finished
	# Level 4 starts in Knows All's lair.
	Level4Lair.visit = Level4Lair.Visit.OPENING
	GameState.change_scene(LEVEL_4, "", 0.8)
