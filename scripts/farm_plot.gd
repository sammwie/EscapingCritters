class_name FarmPlot
extends Interactable
## One tile of farmland, drawn in code in the painted field's own colors:
## tilled soil, then sprouts, darker wet soil, and the wheat art when grown.
## Scene: Area2D (this script) > CollisionShape2D (RectangleShape2D, 32x32).
## Collision: Layer 2 only, Mask empty.
##
## Loop: EMPTY -> (plant) -> PLANTED -> (water) -> WATERED
##       -> (a day passes) -> grows a step -> PLANTED again, until GROWN
##       -> (harvest) -> EMPTY

signal planted(crop_id: StringName)
signal watered
signal harvested(crop_id: StringName)
signal state_changed(new_state: int)

enum State { EMPTY, PLANTED, WATERED, GROWN }

@export var crop_id: StringName = &"carrot"
@export var days_to_grow := 3
@export var size := Vector2(32, 32)

var state := State.EMPTY
var growth := 0

## Colors sampled from the painted field so plots look like part of it.
const SOIL := Color("946648")
const SOIL_DARK := Color("734e37")
const SOIL_LIGHT := Color("ac7e5a")
const SOIL_EDGE := Color("835a3f")
const WET := Color("6a4630")
const WET_DARK := Color("543724")
const WET_LIGHT := Color("7c5439")
const SPROUT := Color("8ec264")
const SPROUT_LIGHT := Color("aad676")
const SPROUT_DARK := Color("748b47")
const WHEAT_ART := preload("res://art/Inventory items/wheat.png")

func _ready() -> void:
	add_to_group("farm_plots")
	_refresh()

func _draw() -> void:
	var wet := state == State.WATERED
	var base := WET if wet else SOIL
	var dark := WET_DARK if wet else SOIL_DARK
	var light := WET_LIGHT if wet else SOIL_LIGHT
	var r := Rect2(-size / 2.0, size).abs()
	# Tilled patch with soft (cut) corners, like the field's own rows.
	draw_rect(Rect2(r.position + Vector2(1, 0), r.size - Vector2(2, 0)), base)
	draw_rect(Rect2(r.position + Vector2(0, 1), r.size - Vector2(0, 2)), base)
	var y := r.position.y + 1.0
	while y < r.end.y - 1.0:
		draw_rect(Rect2(r.position.x + 1, y, r.size.x - 2, 1), light)
		draw_rect(Rect2(r.position.x + 1, y + 2, r.size.x - 2, 1), dark)
		y += 4.0
	var edge := Color(SOIL_EDGE, 0.7)
	draw_rect(Rect2(r.position.x + 1, r.position.y, r.size.x - 2, 1), edge)
	draw_rect(Rect2(r.position.x + 1, r.end.y - 1, r.size.x - 2, 1), edge)
	draw_rect(Rect2(r.position.x, r.position.y + 1, 1, r.size.y - 2), edge)
	draw_rect(Rect2(r.end.x - 1, r.position.y + 1, 1, r.size.y - 2), edge)
	match state:
		State.PLANTED, State.WATERED:
			# Little sprouts, taller as they grow.
			var tall := 1 + mini(growth, 2)
			for spot in [Vector2(-4, -3), Vector2(3, -1), Vector2(-2, 4), Vector2(5, 5)]:
				var p: Vector2 = (spot * size.x / 16.0).floor()
				draw_rect(Rect2(p + Vector2(0, -tall), Vector2(1, tall + 1)), SPROUT_DARK)
				draw_rect(Rect2(p + Vector2(-1, -tall), Vector2(1, 1)), SPROUT)
				draw_rect(Rect2(p + Vector2(1, -tall - 1), Vector2(1, 1)), SPROUT_LIGHT)
		State.GROWN:
			if WHEAT_ART and WHEAT_ART.get_width() > 1:
				var h := size.y * 1.15
				var w := h * WHEAT_ART.get_width() / float(WHEAT_ART.get_height())
				draw_texture_rect(WHEAT_ART, Rect2(Vector2(-w / 2.0, size.y / 2.0 - h - 1), Vector2(w, h)), false)
			else:
				for i in 3:
					var x := -4.0 + i * 4.0
					draw_rect(Rect2(x, -5, 1, 9), Color("c9a24a"))
					draw_rect(Rect2(x - 1, -7, 3, 3), Color("e8c766"))

func _on_interact(_by: Node) -> void:
	match state:
		State.EMPTY:
			_set_state(State.PLANTED)
			growth = 0
			planted.emit(crop_id)
		State.PLANTED:
			_set_state(State.WATERED)
			watered.emit()
		State.GROWN:
			var id := crop_id
			_set_state(State.EMPTY)
			growth = 0
			harvested.emit(id)
		State.WATERED:
			pass  # already watered, wait for the day to pass

# Called by FarmManager (or whatever owns the day cycle).
func advance_day() -> void:
	if state == State.WATERED:
		growth += 1
		if growth >= days_to_grow:
			_set_state(State.GROWN)
		else:
			_set_state(State.PLANTED)  # needs watering again tomorrow

func _set_state(new_state: State) -> void:
	state = new_state
	_refresh()
	state_changed.emit(state)

func _refresh() -> void:
	match state:
		State.EMPTY: prompt_text = "Plant"
		State.PLANTED: prompt_text = "Water"
		State.WATERED: prompt_text = "Growing..."
		State.GROWN: prompt_text = "Harvest"
	queue_redraw()
