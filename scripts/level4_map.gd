class_name Level4Map
extends Node2D
## Builds one Level 4 map (Coder 1): the designers' picture plus collision
## from their LDtk collision grid (baked into Level4MapData).
##
## Picture: whichever of MAP_PICTURES has the same shape as the LDtk level is
## used and stretched to fit, so it doesn't matter which file is the cave and
## which is the lab. If neither loads, the grid is drawn as simple shapes.
##
## world_scale draws the map bigger: 2.0 matches Nayah's maze and Aradhana's
## arena test, where the map pictures are used at their full 2x size.
##
## Cells marked "door" (value 2 in the lair) get their own body so a gate can
## be opened with open_doors().

const MAP_PICTURES := ["res://art/maps/level5-1_map.png", "res://art/maps/level5-2_map.png"]

const FALLBACK_COLORS := {
	"0": Color(0.12, 0.09, 0.15),
	"1": Color(0.32, 0.2, 0.4),
	"2": Color(0.2, 0.35, 0.6),
	"3": Color(0.38, 0.3, 0.26),
	"4": Color(0.25, 0.5, 0.25),
}

var data: Dictionary
var cell := 16
var size_px := Vector2.ZERO
var world_scale := 1.0
var picture: Sprite2D
var _walls: StaticBody2D
var _doors: StaticBody2D
var _fallback := false
var _door_char := ""


## solid: which grid digits block movement. door: digit for gates (or "").
func build(p_data: Dictionary, solid := "123", door := "", p_world_scale := 1.0) -> void:
	data = p_data
	_door_char = door
	world_scale = p_world_scale
	cell = int(round(float(data.cell) * world_scale))
	size_px = data.size * world_scale
	z_index = -10
	_add_picture()
	_walls = _body("MazeWalls")
	_doors = _body("Doors") if door != "" else null
	var grid: Array = data.grid
	for y in grid.size():
		var row: String = grid[y]
		var x := 0
		while x < row.length():
			var ch := row[x]
			var target: StaticBody2D = null
			if door != "" and ch == door:
				target = _doors
			elif solid.contains(ch):
				target = _walls
			if target == null:
				x += 1
				continue
			var start := x
			while x < row.length() and row[x] == ch:
				x += 1
			_add_box(target, Rect2(start * cell, y * cell, (x - start) * cell, cell))
	queue_redraw()


func open_doors() -> void:
	if _doors:
		_doors.queue_free()
		_doors = null
		queue_redraw()


func is_open(world_pos: Vector2, solid := "123") -> bool:
	var c := Vector2i(world_pos / cell)
	var grid: Array = data.grid
	if c.y < 0 or c.y >= grid.size() or c.x < 0 or c.x >= String(grid[0]).length():
		return false
	return not solid.contains(String(grid[c.y])[c.x])


## All entities with this LDtk name (each has name, pos, size).
## Positions and sizes are already in world pixels (scaled by world_scale).
func entities(entity_name: String) -> Array:
	var out := []
	for e in data.entities:
		if e.name == entity_name:
			out.append({"name": e.name, "pos": e.pos * world_scale, "size": e.size * world_scale})
	return out


func entity_pos(entity_name: String, fallback := Vector2.ZERO) -> Vector2:
	var list := entities(entity_name)
	return list[0].pos if not list.is_empty() else fallback


func entity_rect(entity_name: String) -> Rect2:
	var list := entities(entity_name)
	if list.is_empty():
		return Rect2()
	return Rect2(list[0].pos - list[0].size / 2.0, list[0].size)


func _add_picture() -> void:
	var want: float = size_px.x / size_px.y
	var best: Texture2D = null
	var best_err := 0.03
	for path in MAP_PICTURES:
		if not ResourceLoader.exists(path):
			continue
		var tex := load(path) as Texture2D
		if tex == null or tex.get_width() < 32:
			continue
		var err := absf(float(tex.get_width()) / tex.get_height() - want)
		if err < best_err:
			best_err = err
			best = tex
	if best == null:
		_fallback = true
		return
	picture = Sprite2D.new()
	picture.name = "Picture"
	picture.texture = best
	picture.centered = false
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	picture.scale = size_px / Vector2(best.get_size())
	add_child(picture)


func _body(body_name: String) -> StaticBody2D:
	var b := StaticBody2D.new()
	b.name = body_name
	b.collision_layer = 1
	b.collision_mask = 0
	add_child(b)
	return b


func _add_box(body: StaticBody2D, r: Rect2) -> void:
	var cs := CollisionShape2D.new()
	var sh := RectangleShape2D.new()
	sh.size = r.size
	cs.shape = sh
	cs.position = r.get_center()
	body.add_child(cs)


func _draw() -> void:
	if not _fallback and _doors == null:
		return
	var grid: Array = data.grid
	for y in grid.size():
		var row: String = grid[y]
		for x in row.length():
			var ch := row[x]
			var r := Rect2(x * cell, y * cell, cell, cell)
			var is_door := ch == _door_char
			if _fallback:
				var col: Color = FALLBACK_COLORS.get(ch, FALLBACK_COLORS["1"])
				if is_door:
					col = FALLBACK_COLORS["0"]
				draw_rect(r, col)
			if is_door and _doors != null:
				# Closed gate: purple bars, drawn on top of the picture.
				for i in 3:
					draw_rect(Rect2(r.position + Vector2((2 + i * 5) * world_scale, 0), Vector2(2 * world_scale, cell)), Color(0.62, 0.18, 0.78))
