class_name Bed
extends Interactable
## Press E to sleep. Fades to black, starts a new day, and grows watered
## crops through Level1Quest, since the field lives in the village scene.
## Scene: Area2D (this script) > CollisionShape2D. Layer 2, mask empty.
## Emits `slept` while the screen is still black (for story/scene hooks) and
## sets the story flag "slept".

signal slept

var _sleeping := false

func _ready() -> void:
	prompt_text = "Sleep"

## Sleeping only works when the story says to go to bed:
##   Level 1 after planting and watering, Level 2's evening after the
##   delivery, and Level 3 after the Butcher's note.
static func can_sleep() -> bool:
	if Level1Quest.stage == Level1Quest.Stage.SLEEP:
		return true
	if Level1Quest.stage == Level1Quest.Stage.DONE and \
			(Level2Quest.stage == Level2Quest.Stage.INACTIVE or Level2Quest.stage == Level2Quest.Stage.EVENING):
		return true
	if Level3Quest.stage == Level3Quest.Stage.GO_TO_BED:
		return true
	return false

func _not_tired() -> void:
	if Dialogue.active:
		return
	var data := DialogueData.new()
	data.npc_id = "bed_not_tired"
	var line := DialogueLine.new()
	line.speaker = "You"
	line.text = "(I can't sleep yet. There's still something I need to do.)"
	data.lines.append(line)
	data.repeat_lines.append(line)
	Dialogue.start(data)

func _on_interact(by: Node) -> void:
	# Like NPCs and signs: pressing E while the "can't sleep" line is up
	# moves past it.
	if Dialogue.active:
		Dialogue.request_advance()
		return
	if _sleeping:
		return
	if not can_sleep():
		_not_tired()
		return
	_sleeping = true
	enabled = false
	if by:
		by.set_physics_process(false)

	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	var black := ColorRect.new()
	black.color = Color(0.08, 0.06, 0.05, 0.0)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(black)
	var label := Label.new()
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", Level1Quest.FONT_BOLD)
	label.add_theme_font_size_override("font_size", 64)
	label.add_theme_color_override("font_color", Level1Quest.CREAM)
	label.modulate.a = 0.0
	layer.add_child(label)

	var fade_in := create_tween()
	fade_in.tween_property(black, "color:a", 1.0, 1.0)
	await fade_in.finished

	Level1Quest.sleep_through_night()
	Level2Quest.wake_up()  # starts Level 2's morning once Level 1 is done
	if GameState.has_method("set_flag"):
		GameState.call("set_flag", "slept", true)
	label.text = "Day %d" % GameState.current_day
	var show_day := create_tween()
	show_day.tween_property(label, "modulate:a", 1.0, 0.5)
	show_day.tween_interval(1.2)
	show_day.tween_property(label, "modulate:a", 0.0, 0.5)
	await show_day.finished

	slept.emit()  # still black here, so a scene/map swap is hidden

	var fade_out := create_tween()
	fade_out.tween_property(black, "color:a", 0.0, 1.0)
	await fade_out.finished

	layer.queue_free()
	if is_instance_valid(by):
		by.set_physics_process(true)
	enabled = true
	_sleeping = false
