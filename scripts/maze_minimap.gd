extends Control
## Read-only overview of the maze, player position, and exit.

@export var player_path: NodePath
@export var exit_path: NodePath

const FONT := preload("res://art/fonts/Silkscreen-Regular.ttf")
const CREAM := Color("fff8e8")
const PLAYER_COLOR := Color("fff8e8")
const EXIT_COLOR := Color("87dba5")

var _navigation: AStarGrid2D
var _map_texture: ImageTexture
var _map_rect := Rect2()

@onready var _player := get_node(player_path) as Node2D
@onready var _exit := get_node(exit_path) as Node2D

func setup(navigation: AStarGrid2D) -> void:
	_navigation = navigation
	var region := navigation.region
	var map_image := Image.create(region.size.x, region.size.y, false, Image.FORMAT_RGB8)
	for y in region.size.y:
		for x in region.size.x:
			var cell := region.position + Vector2i(x, y)
			map_image.set_pixel(x, y, Color("17151f") if navigation.is_point_solid(cell) else Color("62596f"))
	_map_texture = ImageTexture.create_from_image(map_image)
	queue_redraw()

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.06, 0.045, 0.085, 0.94))
	draw_rect(Rect2(Vector2.ONE, size - Vector2(2, 2)), Color("a67448"), false, 2.0)
	draw_string(FONT, Vector2(12, 27), "MAZE", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, CREAM)
	if _map_texture == null:
		return
	var grid_size := Vector2(_navigation.region.size)
	var pixels_per_cell := floorf(minf((size.x - 24.0) / grid_size.x, (size.y - 74.0) / grid_size.y))
	var map_size := grid_size * maxf(pixels_per_cell, 1.0)
	_map_rect = Rect2(Vector2((size.x - map_size.x) / 2.0, 42.0), map_size)
	draw_texture_rect(_map_texture, _map_rect, false)
	_draw_marker(_exit.global_position, EXIT_COLOR, 8.0)
	_draw_marker(_player.global_position, PLAYER_COLOR, 7.0)
	var legend_y := _map_rect.end.y + 23.0
	draw_rect(Rect2(12, legend_y - 8, 6, 6), PLAYER_COLOR)
	draw_string(FONT, Vector2(24, legend_y), "YOU", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, CREAM)
	draw_rect(Rect2(112, legend_y - 8, 6, 6), EXIT_COLOR)
	draw_string(FONT, Vector2(124, legend_y), "EXIT", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, CREAM)

func _draw_marker(world_position: Vector2, color: Color, width: float) -> void:
	var cell_size := _navigation.cell_size
	var origin := _navigation.offset - cell_size / 2.0 + Vector2(_navigation.region.position) * cell_size
	var normalized := (world_position - origin) / (Vector2(_navigation.region.size) * cell_size)
	normalized = normalized.clamp(Vector2.ZERO, Vector2.ONE)
	var center := (_map_rect.position + normalized * _map_rect.size).round()
	draw_rect(Rect2(center - Vector2.ONE * (width / 2.0 + 1.0), Vector2.ONE * (width + 2.0)), Color("17151f"))
	draw_rect(Rect2(center - Vector2.ONE * width / 2.0, Vector2.ONE * width), color)
