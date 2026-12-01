class_name Level4Hud
extends CanvasLayer
## Level 4 HUD (Coder 1): a message banner at the top and the inventory in the
## bottom-left corner, in the same parchment and wood style as CombatHUD.
## Also handles R = drink a blue potion (heals 2 hearts). In the maze, R only
## restarts the scene after the player has died, so the two never clash.
##
## Add one to the level, then call toast("text").

const FONT_REG := preload("res://art/fonts/Silkscreen-Regular.ttf")
const FONT_BOLD := preload("res://art/fonts/Silkscreen-Bold.ttf")
const CREAM := Color(1, 0.972549, 0.9098039)
const WOOD := Color(0.6509804, 0.45490196, 0.28235295)
const INK := Color(0.22745098, 0.15686275, 0.11764706)
const HEAL_KEY := KEY_R
const HEAL_AMOUNT := 2

var _toast: Label
var _toast_tween: Tween
var _bag: PanelContainer
var _rows: VBoxContainer
var _last_snapshot := ""


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()


func _process(_delta: float) -> void:
	var snap := ""
	for id in Inventory.ORDER:
		snap += "%s=%d;" % [id, Inventory.count(id)]
	if snap != _last_snapshot:
		_last_snapshot = snap
		_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == HEAL_KEY:
		drink_blue_potion()


## Heals the player with a blue potion. Returns true if one was used.
func drink_blue_potion() -> bool:
	if not Inventory.has(&"blue_potion"):
		toast("No blue potions.", 1.5)
		return false
	var combat := _player_combat()
	if combat == null or not combat.enabled or combat.hearts <= 0:
		return false
	if combat.hearts >= combat.max_hearts:
		toast("You're already at full health.", 1.5)
		return false
	Inventory.use(&"blue_potion")
	combat.hearts = mini(combat.hearts + HEAL_AMOUNT, combat.max_hearts)
	combat.hearts_changed.emit(combat.hearts, combat.max_hearts)
	SFX.play("item_pickup")
	toast("You feel better.", 1.2)
	return true


func toast(text: String, seconds := 3.0) -> void:
	_toast.text = text
	_toast.visible = true
	_toast.modulate.a = 1.0
	if _toast_tween:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(seconds)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.4)
	_toast_tween.tween_callback(func(): _toast.visible = false)


func _player_combat() -> PlayerCombat:
	var p := get_tree().get_first_node_in_group("player")
	if p == null:
		return null
	return p.get_node_or_null("PlayerCombat") as PlayerCombat


# ---------------------------------------------------------------- building
func _build() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_toast = Label.new()
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toast.position.y = 150
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_font_override("font", FONT_BOLD)
	_toast.add_theme_font_size_override("font_size", 30)
	_toast.add_theme_color_override("font_color", CREAM)
	_toast.add_theme_color_override("font_outline_color", INK)
	_toast.add_theme_constant_override("outline_size", 10)
	_toast.visible = false
	root.add_child(_toast)

	_bag = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(CREAM, 0.94)
	style.border_color = WOOD
	style.set_border_width_all(5)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(12)
	_bag.add_theme_stylebox_override("panel", style)
	_bag.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_bag.position = Vector2(24, -24)
	_bag.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bag.visible = false
	root.add_child(_bag)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	_bag.add_child(col)
	var title := Label.new()
	title.text = "INVENTORY"
	title.add_theme_font_override("font", FONT_BOLD)
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", INK)
	col.add_child(title)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 4)
	col.add_child(_rows)


func _refresh() -> void:
	for c in _rows.get_children():
		c.queue_free()
	var any := false
	for id in Inventory.ORDER:
		var n := Inventory.count(id)
		if n <= 0:
			continue
		any = true
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var icon := _ItemIcon.new()
		icon.item_id = id
		icon.custom_minimum_size = Vector2(36, 36)
		row.add_child(icon)
		var label := Label.new()
		var info: Dictionary = Inventory.ITEMS[id]
		label.text = "%s%s   %s" % [info.name, "" if id == &"sword" else " x%d" % n, info.hint]
		label.add_theme_font_override("font", FONT_REG)
		label.add_theme_font_size_override("font_size", 24)
		label.add_theme_color_override("font_color", INK)
		row.add_child(label)
		_rows.add_child(row)
	_bag.visible = any


## Small code-drawn icon. Uses the designers' potion art when it is there.
class _ItemIcon extends Control:
	var item_id: StringName

	func _draw() -> void:
		var c := size / 2.0
		var tex := Level4Pickup.icon_texture(item_id)
		if tex:
			var s := minf(size.x / tex.get_width(), size.y / tex.get_height())
			var sz := Vector2(tex.get_width(), tex.get_height()) * s
			draw_texture_rect(tex, Rect2(c - sz / 2.0, sz), false)
			return
		Level4Pickup.draw_item(self, item_id, c, 1.4)
