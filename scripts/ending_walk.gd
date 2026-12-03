extends Node2D
## Final scene: the player walks across the (cold, imperfect) real town while
## the ending lines fade in one at a time, then the credits load.
## Everything is built in code. The map is just a picture, so none of the
## Level 1-3 quest scripts run here. Run this scene on its own with F6 to test.

@export_file("*.png") var map_path := "res://art/maps/level1_map.png"
@export_file("*.tscn") var next_scene := "res://credits.tscn"
## Where the walk starts and ends, as a fraction of the map (0..1 across, 0..1 down).
@export var start_frac := Vector2(0.08, 0.5)
@export var end_frac := Vector2(0.92, 0.5)
@export var camera_zoom := 2.5
## Cold, slightly dull look: "colder out here, and nothing is perfect".
@export var tint := Color(0.92, 0.95, 1.0)
@export var line_in := 0.7
@export var line_hold := 2.4
@export var line_out := 0.7
@export var last_line_hold := 3.0
@export var lines: PackedStringArray = [
	"The vault door groans open.",
	"There is no treasure inside. Only a second door, and a light you have never seen.",
	"The sun that never set. The friends who said the same words every day.",
	"Knows All built all of it to keep you happy, and to keep you here forever.",
	"You step through anyway.",
	"It is colder out here, and nothing is perfect. But it is real.",
	"You escaped.",
]

## Villagers wandering the town, dazed and a little worse for wear.
## Positions are fractions of the map, like Start Frac / End Frac.
@export var villager_spots: PackedVector2Array = [
	Vector2(0.22, 0.38), Vector2(0.32, 0.66), Vector2(0.45, 0.34),
	Vector2(0.55, 0.62), Vector2(0.68, 0.36), Vector2(0.80, 0.64),
	Vector2(0.90, 0.42),
]
@export var wander_radius := 40.0
@export var villager_speed := 10.0
## 0 = normal colours, 1 = fully corrupted. A low value looks drained and off.
@export var villager_dullness := 0.35

## Run-down look. 0 = untouched map, 1 = as worn out as it gets.
@export_range(0.0, 1.0) var desaturate := 0.3
@export_range(0.0, 1.0) var darken := 0.0
@export_range(0.0, 1.0) var grime := 0.5
@export_range(0.0, 1.0) var vignette := 0.35
@export_range(0.0, 1.0) var haze := 0.06
@export_range(0.0, 0.3) var film_grain := 0.05
## Drifting dust and ash in the air (0 turns it off).
@export var dust_amount := 45

const MAP_SHADER := """
shader_type canvas_item;
uniform float desat = 0.6;
uniform float darken = 0.15;
uniform float grime = 0.6;
uniform vec3 grime_color : source_color = vec3(0.16, 0.12, 0.08);
uniform float cell = 4.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p *= 2.0;
		a *= 0.5;
	}
	return v;
}
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec2 world = floor(UV / TEXTURE_PIXEL_SIZE / cell);
	float l = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	vec3 col = mix(c.rgb, vec3(l), desat) * (1.0 - darken);
	float stains = smoothstep(0.45, 0.75, fbm(world * 0.08));
	float specks = step(0.84, hash(world));
	col = mix(col, grime_color, stains * grime * 0.6);
	col = mix(col, grime_color * 0.6, specks * grime * 0.25);
	COLOR = vec4(col, c.a);
}
"""

const OVERLAY_SHADER := """
shader_type canvas_item;
uniform float vignette = 0.55;
uniform float haze = 0.12;
uniform float grain = 0.05;
uniform vec3 haze_color : source_color = vec3(0.62, 0.68, 0.72);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	float d = distance(UV, vec2(0.5));
	float v = smoothstep(0.35, 0.85, d) * vignette;
	float ba = clamp(v + haze, 0.0, 1.0);
	vec3 base = (haze_color * haze) / max(ba, 0.0001);
	float n = hash(floor(FRAGCOORD.xy / 2.0) + floor(TIME * 10.0));
	float ga = grain;
	float out_a = ga + ba * (1.0 - ga);
	vec3 out_rgb = (vec3(n) * ga + base * ba * (1.0 - ga)) / max(out_a, 0.0001);
	COLOR = vec4(out_rgb, out_a);
}
"""

const ACTIONS := ["move_left", "move_right", "move_up", "move_down"]

var player: CharacterBody2D
var _target := Vector2.ZERO
var _walking := false
var _arrived := false
var _cap: Control
var _label: Label
var _black: ColorRect


func _ready() -> void:
	SFX.set_outro_music(true)
	var tex: Texture2D = load(map_path)
	var size := tex.get_size()

	var bg := Sprite2D.new()
	bg.texture = tex
	bg.centered = false
	bg.z_index = -20
	var map_mat := ShaderMaterial.new()
	map_mat.shader = Shader.new()
	map_mat.shader.code = MAP_SHADER
	map_mat.set_shader_parameter("desat", desaturate)
	map_mat.set_shader_parameter("darken", darken)
	map_mat.set_shader_parameter("grime", grime)
	bg.material = map_mat
	add_child(bg)

	var cm := CanvasModulate.new()
	cm.color = tint
	add_child(cm)

	_target = size * end_frac
	_spawn_villagers(size) # before the player, so they draw behind it
	_spawn_player(size * start_frac, size)
	_build_overlay()
	_run()


# ---------------------------------------------------------------- villagers
func _spawn_villagers(map_size: Vector2) -> void:
	var npc_scene: PackedScene = load("res://scenes/npc.tscn")
	for i in villager_spots.size():
		var v := npc_scene.instantiate() as Node2D
		v.name = "EndingVillager_%d" % i
		var look := NPCLook.new()
		look.art_folder = Level3Quest.VILLAGER_ART[i % Level3Quest.VILLAGER_ART.size()]
		look.face_range = 0.0 # not staring at you this time: lost in their own heads
		v.add_child(look)
		var home := map_size * villager_spots[i]
		v.position = home
		add_child(v)
		if "enabled" in v:
			v.enabled = false # no talking, no "Press E"
		for child in v.get_children():
			if child is StaticBody2D:
				child.queue_free()
			elif child is Interactable:
				child.enabled = false
				child.set_process(false)
		_dull(v, villager_dullness)
		_wander(v, home)


## Drained, slightly wrong colours, using the game's own corruption shader.
func _dull(v: Node, amount: float) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(v):
		return
	var sprite := v.get_node_or_null("Sprite2D") as CanvasItem
	if sprite == null:
		return
	var mat := ShaderMaterial.new()
	mat.shader = Level3Quest.CORRUPT_SHADER
	mat.set_shader_parameter("amount", amount)
	sprite.material = mat


## Drifts to a nearby spot, stops, sways like they forgot where they were going.
func _wander(v: Node2D, home: Vector2) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	await get_tree().create_timer(rng.randf_range(0.0, 2.0)).timeout
	while is_instance_valid(v):
		var dest := home + Vector2(
			rng.randf_range(-wander_radius, wander_radius),
			rng.randf_range(-wander_radius, wander_radius))
		var dist := v.global_position.distance_to(dest)
		var move := create_tween()
		move.tween_property(v, "global_position", dest, maxf(dist / villager_speed, 0.5)) \
			.set_trans(Tween.TRANS_SINE)
		await move.finished
		if not is_instance_valid(v):
			return
		# Sway on the spot, slumped to one side.
		var lean := rng.randf_range(-7.0, 7.0)
		var sway := create_tween()
		sway.tween_property(v, "rotation_degrees", lean, 0.8)
		sway.tween_property(v, "rotation_degrees", -lean * 0.5, 0.9)
		sway.tween_property(v, "rotation_degrees", 0.0, 0.7)
		await sway.finished
		await get_tree().create_timer(rng.randf_range(0.6, 2.2)).timeout


func _spawn_player(start: Vector2, map_size: Vector2) -> void:
	var packed: PackedScene = load("res://scenes/player.tscn")
	player = packed.instantiate()
	player.position = start
	add_child(player)
	# No attacking during the ending.
	var combat := player.get_node_or_null("PlayerCombat")
	if combat and combat.has_method("disable"):
		combat.disable()
	if "facing" in player:
		player.facing = "east"

	var cam: Camera2D = null
	for c in player.get_children():
		if c is Camera2D:
			cam = c
	if cam == null:
		cam = Camera2D.new()
		player.add_child(cam)
	cam.zoom = Vector2.ONE * camera_zoom
	cam.enabled = true
	cam.limit_left = 0
	cam.limit_top = 0
	cam.limit_right = int(map_size.x)
	cam.limit_bottom = int(map_size.y)
	cam.make_current()

	_add_dust()

	# Some player scripts move the body to a spawn marker on the first frame.
	await get_tree().process_frame
	player.global_position = start


## Dust and ash blowing past, centred on the player so it follows the camera.
func _add_dust() -> void:
	if dust_amount <= 0:
		return
	var p := CPUParticles2D.new()
	p.amount = dust_amount
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.local_coords = false
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(360, 220)
	p.direction = Vector2(1, 0.25)
	p.spread = 45.0
	p.gravity = Vector2(2, 3)
	p.initial_velocity_min = 8.0
	p.initial_velocity_max = 26.0
	p.scale_amount_min = 1.5
	p.scale_amount_max = 3.0
	p.color = Color(0.82, 0.8, 0.72, 0.45)
	p.z_index = 10
	player.add_child(p)


func _build_overlay() -> void:
	var cap_layer := CanvasLayer.new()
	cap_layer.layer = 40
	add_child(cap_layer)

	_cap = Control.new()
	_cap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cap.modulate.a = 0.0
	cap_layer.add_child(_cap)

	var bar := ColorRect.new()
	bar.color = Color(0.03, 0.03, 0.06, 0.55)
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -150.0
	bar.offset_bottom = 0.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cap.add_child(bar)

	_label = Label.new()
	_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_label.offset_top = -150.0
	_label.offset_bottom = 0.0
	_label.offset_left = 120.0
	_label.offset_right = -120.0
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_override("font", Level3Quest.FONT_REG)
	_label.add_theme_font_size_override("font_size", 24)
	_label.add_theme_color_override("font_color", Level3Quest.CREAM)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cap.add_child(_label)

	var decay_layer := CanvasLayer.new()
	decay_layer.layer = 30
	add_child(decay_layer)
	var decay := ColorRect.new()
	decay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	decay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var decay_mat := ShaderMaterial.new()
	decay_mat.shader = Shader.new()
	decay_mat.shader.code = OVERLAY_SHADER
	decay_mat.set_shader_parameter("vignette", vignette)
	decay_mat.set_shader_parameter("haze", haze)
	decay_mat.set_shader_parameter("grain", film_grain)
	decay.material = decay_mat
	decay_layer.add_child(decay)

	var black_layer := CanvasLayer.new()
	black_layer.layer = 60
	add_child(black_layer)
	_black = ColorRect.new()
	_black.color = Color(0.03, 0.03, 0.06, 1.0)
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	black_layer.add_child(_black)


# ---------------------------------------------------------------- sequence
func _run() -> void:
	var fade_in := create_tween()
	fade_in.tween_property(_black, "color:a", 0.0, 1.2)
	await fade_in.finished

	_walking = true
	await _play_lines()

	var waited := 0.0
	while not _arrived and waited < 60.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
	_stop_walking()

	await get_tree().create_timer(1.0).timeout
	var out := create_tween()
	out.tween_property(_black, "color:a", 1.0, 1.4)
	await out.finished
	GameState.change_scene(next_scene, "", 1.0)


func _play_lines() -> void:
	for i in lines.size():
		_label.text = lines[i]
		var last := i == lines.size() - 1
		var tw := create_tween()
		tw.tween_property(_cap, "modulate:a", 1.0, line_in)
		tw.tween_interval(last_line_hold if last else line_hold)
		if not last:
			tw.tween_property(_cap, "modulate:a", 0.0, line_out)
		await tw.finished


# ---------------------------------------------------------------- walking
## The player walks using its own input, so its walk animation and footsteps
## play exactly like in the game.
func _physics_process(_delta: float) -> void:
	if not _walking or _arrived or player == null:
		return
	var to := _target - player.global_position
	if to.length() < 6.0:
		_arrived = true
		_stop_walking()
		return
	var d := to.normalized()
	_press("move_right", maxf(d.x, 0.0))
	_press("move_left", maxf(-d.x, 0.0))
	_press("move_down", maxf(d.y, 0.0))
	_press("move_up", maxf(-d.y, 0.0))


func _press(action: String, strength: float) -> void:
	if not InputMap.has_action(action):
		return
	if strength > 0.05:
		Input.action_press(action, strength)
	else:
		Input.action_release(action)


func _stop_walking() -> void:
	_walking = false
	for a in ACTIONS:
		if InputMap.has_action(a):
			Input.action_release(a)


func _exit_tree() -> void:
	_stop_walking()
