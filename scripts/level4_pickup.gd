class_name Level4Pickup
extends Area2D
## A maze pickup (Coder 1). Walk over it to grab it; no button needed, so
## the player can grab things while running from minions.
## Potions use the designers' animation in res://design/items/potions/<color>/
## when it exists; otherwise (and for the sword) a code-drawn icon is used.

signal picked(item_id: StringName)

const POTION_ART := {
	&"red_potion": "res://design/items/potions/red",
	&"blue_potion": "res://design/items/potions/blue",
}

@export var item_id: StringName = &"red_potion"
@export var amount := 1

var _t := 0.0
var _anim: AnimatedSprite2D
var _taken := false


func _ready() -> void:
	collision_layer = 0
	collision_mask = 4 # the player is on layer 3
	monitorable = false
	var cs := CollisionShape2D.new()
	var sh := CircleShape2D.new()
	sh.radius = 12.0
	cs.shape = sh
	add_child(cs)
	z_index = 2
	_t = randf() * TAU
	var frames := _potion_frames(item_id)
	if frames:
		_anim = AnimatedSprite2D.new()
		_anim.sprite_frames = frames
		_anim.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var tex := frames.get_frame_texture("default", 0)
		_anim.scale = Vector2.ONE * (14.0 / maxf(tex.get_height(), 1.0))
		_anim.play("default")
		add_child(_anim)
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	_t += delta
	if _anim:
		_anim.position.y = sin(_t * 3.0) * 2.0
	queue_redraw()


func _draw() -> void:
	var glow: Color = Inventory.ITEMS.get(item_id, {}).get("color", Color.WHITE)
	draw_circle(Vector2(0, 6), 6.0, Color(0, 0, 0, 0.25))
	draw_circle(Vector2.ZERO, 11.0 + sin(_t * 4.0) * 1.5, Color(glow, 0.18))
	if _anim == null:
		draw_item(self, item_id, Vector2(0, sin(_t * 3.0) * 2.0), 1.0)


func _on_body_entered(body: Node) -> void:
	if _taken or not body.is_in_group("player"):
		return
	_taken = true
	Inventory.add(item_id, amount)
	SFX.play("item_pickup")
	picked.emit(item_id)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "scale", Vector2.ONE * 1.8, 0.2)
	tw.tween_property(self, "modulate:a", 0.0, 0.2)
	tw.chain().tween_callback(queue_free)


static func _potion_frames(id: StringName) -> SpriteFrames:
	var folder: String = POTION_ART.get(id, "")
	if folder == "":
		return null
	var frames := SpriteFrames.new()
	frames.set_animation_speed("default", 10.0)
	var i := 0
	while true:
		var path := "%s/frame_%03d.png" % [folder, i]
		if not ResourceLoader.exists(path):
			break
		var tex := load(path) as Texture2D
		if tex == null or tex.get_width() <= 1:
			break
		frames.add_frame("default", tex)
		i += 1
	return frames if i > 0 else null


## First frame of an item's art, or null. Used by the inventory icons.
static func icon_texture(id: StringName) -> Texture2D:
	var frames := _potion_frames(id)
	return frames.get_frame_texture("default", 0) if frames else null


## Code-drawn fallback icon, shared with the inventory HUD.
static func draw_item(ci: CanvasItem, id: StringName, at: Vector2, s: float) -> void:
	match id:
		&"sword":
			ci.draw_line(at + Vector2(-7, 7) * s, at + Vector2(7, -7) * s, Color(0.85, 0.9, 1.0), 3.0 * s)
			ci.draw_line(at + Vector2(-6, 1) * s, at + Vector2(-1, 6) * s, Color(0.7, 0.5, 0.2), 3.0 * s)
			ci.draw_line(at + Vector2(-7, 7) * s, at + Vector2(-9, 9) * s, Color(0.45, 0.3, 0.15), 3.0 * s)
		_:
			var col: Color = Inventory.ITEMS.get(id, {}).get("color", Color.WHITE)
			ci.draw_circle(at + Vector2(0, 2) * s, 6.0 * s, col)
			ci.draw_rect(Rect2(at + Vector2(-2, -8) * s, Vector2(4, 5) * s), Color(0.8, 0.8, 0.85))
			ci.draw_circle(at + Vector2(-2, 0) * s, 1.8 * s, Color(1, 1, 1, 0.7))
