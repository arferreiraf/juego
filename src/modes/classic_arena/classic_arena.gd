class_name ClassicArena
extends Node2D

## Multi-level Classic Arena with procedural atmospheres, dynamic platforms/flippers,
## enemy tier escalation, and optional VFX/SFX system hooks.

const PLAYER_SCENE: PackedScene = preload("res://src/entities/player/player.tscn")
const ENEMY_SCENE: PackedScene = preload("res://src/entities/enemy/enemy.tscn")

const VIEWPORT_WIDTH: float = 640.0
const VIEWPORT_HEIGHT: float = 360.0
const WATER_SURFACE_Y: float = 336.0
const DEFAULT_PLAYER_SPAWN: Vector2 = Vector2(72.0, 294.0)

const VFX_MANAGER_PATH: String = "res://src/systems/vfx_manager.gd"
const SFX_SYNTH_PATH: String = "res://src/systems/sfx_synthesizer.gd"

var _stars: Array[Dictionary] = []
var _clouds: Array[Dictionary] = []
var _anim_time: float = 0.0
var _lightning_alpha: float = 0.0
var _lightning_cooldown: float = 3.5

var _player: Player = null
var _current_wave: int = 1
var _current_level: LevelDefinition = null
var _wave_pending: bool = false
var _wave_token: int = 0
var _dynamic_platforms: Array[StaticBody2D] = []
var _active_flippers: Array[FlipperBumper] = []

@onready var _platforms_root: Node2D = $Platforms as Node2D
@onready var _flippers_root: Node2D = $Flippers as Node2D
@onready var _entities_root: Node2D = $Entities as Node2D
@onready var _hud: HUD = $HUD as HUD
@onready var _water_zone: WaterZone = $WaterZone as WaterZone


func _ready() -> void:
	_generate_atmosphere_props()
	_attach_optional_systems()
	EventBus.player_died.connect(_on_player_died)
	EventBus.wave_cleared.connect(_on_wave_cleared)
	EventBus.enemy_defeated.connect(_on_enemy_defeated)
	start_new_game()


func _exit_tree() -> void:
	if EventBus.player_died.is_connected(_on_player_died):
		EventBus.player_died.disconnect(_on_player_died)
	if EventBus.wave_cleared.is_connected(_on_wave_cleared):
		EventBus.wave_cleared.disconnect(_on_wave_cleared)
	if EventBus.enemy_defeated.is_connected(_on_enemy_defeated):
		EventBus.enemy_defeated.disconnect(_on_enemy_defeated)


func _attach_optional_systems() -> void:
	if ResourceLoader.exists(VFX_MANAGER_PATH):
		var vfx_script: Script = load(VFX_MANAGER_PATH) as Script
		if vfx_script != null and vfx_script.can_instantiate():
			var vfx_node: Node = vfx_script.new() as Node
			if vfx_node != null:
				vfx_node.name = "VFXManager"
				add_child(vfx_node)
				if vfx_node.has_method("set_shake_target"):
					vfx_node.call("set_shake_target", self)

	if ResourceLoader.exists(SFX_SYNTH_PATH):
		var sfx_script: Script = load(SFX_SYNTH_PATH) as Script
		if sfx_script != null and sfx_script.can_instantiate():
			var sfx_node: Node = sfx_script.new() as Node
			if sfx_node != null:
				sfx_node.name = "SFXSynthesizer"
				add_child(sfx_node)


func _generate_atmosphere_props() -> void:
	_stars.clear()
	_clouds.clear()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1984
	for i: int in range(54):
		_stars.append({
			"pos": Vector2(rng.randf_range(8.0, VIEWPORT_WIDTH - 8.0), rng.randf_range(16.0, 270.0)),
			"phase": rng.randf_range(0.0, TAU),
			"speed": rng.randf_range(1.6, 4.2),
			"size": 2.0 if rng.randf() > 0.35 else 1.5,
		})

	for j: int in range(7):
		_clouds.append({
			"x": rng.randf_range(0.0, VIEWPORT_WIDTH),
			"y": rng.randf_range(38.0, 178.0),
			"width": rng.randf_range(52.0, 112.0),
			"height": rng.randf_range(16.0, 26.0),
			"speed": rng.randf_range(7.0, 18.0),
		})


func _process(delta: float) -> void:
	_anim_time += delta

	for cloud: Dictionary in _clouds:
		var cx: float = float(cloud["x"]) + float(cloud["speed"]) * delta
		var cw: float = float(cloud["width"])
		if cx - cw * 0.6 > VIEWPORT_WIDTH:
			cx = -cw * 0.6
		cloud["x"] = cx

	if _current_level != null and _current_level.atmosphere_theme == &"storm":
		_lightning_cooldown -= delta
		if _lightning_cooldown <= 0.0:
			_lightning_alpha = 0.28
			_lightning_cooldown = 4.2 + fmod(_anim_time * 1.7, 3.6)
		if _lightning_alpha > 0.0:
			_lightning_alpha = maxf(0.0, _lightning_alpha - delta * 1.4)
	else:
		_lightning_alpha = 0.0

	queue_redraw()


func start_new_game() -> void:
	_wave_pending = false
	_wave_token += 1
	_clear_entities()
	GameManager.reset_game()
	_current_level = LevelCatalog.get_level_for_wave(1)
	_hud.set_level_name(_current_level.level_name)
	_hud.refresh_from_manager()
	_spawn_player(_current_level.player_spawn)
	_spawn_wave(1)


func load_wave_for_test(wave_num: int) -> void:
	_wave_pending = false
	_wave_token += 1
	_spawn_wave(wave_num)


func _clear_entities() -> void:
	var children: Array[Node] = _entities_root.get_children()
	for child: Node in children:
		_entities_root.remove_child(child)
		child.queue_free()
	_player = null


func _clear_enemies() -> void:
	var children: Array[Node] = _entities_root.get_children()
	for child: Node in children:
		if child.is_in_group("enemies"):
			_entities_root.remove_child(child)
			child.queue_free()


func _spawn_player(spawn_pos: Vector2) -> void:
	_player = PLAYER_SCENE.instantiate() as Player
	_player.add_to_group("players")
	_entities_root.add_child(_player)
	_player.reset_for_spawn(spawn_pos, true)


func _rebuild_level_geometry(level: LevelDefinition) -> void:
	# Remove previous dynamic platforms while keeping Ceiling intact
	var plat_children: Array[Node] = _platforms_root.get_children()
	for child: Node in plat_children:
		if child.name == "Ceiling":
			continue
		_platforms_root.remove_child(child)
		child.queue_free()
	_dynamic_platforms.clear()

	# Remove previous flippers
	var flip_children: Array[Node] = _flippers_root.get_children()
	for child: Node in flip_children:
		_flippers_root.remove_child(child)
		child.queue_free()
	_active_flippers.clear()

	# Build StaticBody2D platforms (Layer 1, Mask 0)
	for i: int in range(level.platforms.size()):
		var rect: Rect2 = level.platforms[i]
		var body: StaticBody2D = StaticBody2D.new()
		body.name = "Platform_%d" % i
		body.position = rect.position + rect.size * 0.5
		body.collision_layer = 1
		body.collision_mask = 0

		var shape_node: CollisionShape2D = CollisionShape2D.new()
		shape_node.name = "CollisionShape2D"
		var box: RectangleShape2D = RectangleShape2D.new()
		box.size = rect.size
		shape_node.shape = box
		body.add_child(shape_node)

		_platforms_root.add_child(body)
		_dynamic_platforms.append(body)

	# Build spinning FlipperBumpers
	for j: int in range(level.flipper_positions.size()):
		var flipper: FlipperBumper = FlipperBumper.new()
		flipper.name = "FlipperBumper_%d" % j
		flipper.position = level.flipper_positions[j]
		_flippers_root.add_child(flipper)
		_active_flippers.append(flipper)

	queue_redraw()


func _spawn_wave(wave_num: int) -> void:
	_wave_pending = false
	_current_wave = maxi(1, wave_num)
	_current_level = LevelCatalog.get_level_for_wave(_current_wave)

	_clear_enemies()
	_rebuild_level_geometry(_current_level)

	if is_instance_valid(_player) and not _player.is_dead:
		_player.reset_for_spawn(_current_level.player_spawn, true)

	var spawns: Array[Vector2] = LevelCatalog.get_wave_enemy_spawns(_current_wave)
	var tiers: Array[int] = LevelCatalog.get_wave_enemy_tiers(_current_wave)

	GameManager.start_wave(_current_wave, spawns.size())
	_hud.set_level_name(_current_level.level_name)
	_hud.refresh_from_manager()
	_hud.show_banner("WAVE %d - %s" % [_current_wave, _current_level.level_name], 1.6)

	for i: int in range(spawns.size()):
		var tier_id: int = tiers[i] if i < tiers.size() else 1
		var tier_cfg: FlightConfig = LevelCatalog.get_tier_config(tier_id)
		var enemy: Enemy = ENEMY_SCENE.instantiate() as Enemy
		enemy.position = spawns[i]
		enemy.flight_config = tier_cfg
		if enemy.has_method("configure_tier"):
			enemy.call("configure_tier", tier_id, tier_cfg)
		enemy.add_to_group("enemies")
		_entities_root.add_child(enemy)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart_game"):
		start_new_game()


func _on_player_died(_player_node: Node, _cause: String) -> void:
	if GameManager.consume_player_life():
		var token_snapshot: int = _wave_token
		var t: SceneTreeTimer = get_tree().create_timer(1.0)
		t.timeout.connect(func() -> void:
			if is_instance_valid(_player) and token_snapshot == _wave_token and not GameManager.is_game_over:
				var spawn_pos: Vector2 = _current_level.player_spawn if _current_level != null else DEFAULT_PLAYER_SPAWN
				_player.reset_for_spawn(spawn_pos, true)
		)


func _on_wave_cleared(wave_number: int) -> void:
	if _wave_pending or GameManager.is_game_over:
		return
	_wave_pending = true
	var token_snapshot: int = _wave_token
	var t: SceneTreeTimer = get_tree().create_timer(1.6)
	t.timeout.connect(func() -> void:
		if is_inside_tree() and token_snapshot == _wave_token and not GameManager.is_game_over:
			_spawn_wave(wave_number + 1)
	)


func _on_enemy_defeated(enemy: Node, _attacker: Node, points: int) -> void:
	if not (enemy is Node2D):
		return
	var e2d: Node2D = enemy as Node2D
	var popup: Label = Label.new()
	popup.text = "+%d" % points
	popup.position = e2d.global_position + Vector2(-14.0, -24.0)
	add_child(popup)
	var tw: Tween = create_tween()
	tw.tween_property(popup, "position:y", popup.position.y - 22.0, 0.7)
	tw.parallel().tween_property(popup, "modulate:a", 0.0, 0.7)
	tw.tween_callback(popup.queue_free)


func _draw() -> void:
	var level: LevelDefinition = _current_level
	var top_col: Color = level.sky_top_color if level != null else Color(0.04, 0.06, 0.14)
	var bot_col: Color = level.sky_bottom_color if level != null else Color(0.10, 0.14, 0.28)
	var theme: StringName = level.atmosphere_theme if level != null else &"night"

	# 1. Vertical sky gradient
	var sky_pts: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(VIEWPORT_WIDTH, 0.0),
		Vector2(VIEWPORT_WIDTH, VIEWPORT_HEIGHT),
		Vector2(0.0, VIEWPORT_HEIGHT),
	])
	var sky_cols: PackedColorArray = PackedColorArray([top_col, top_col, bot_col, bot_col])
	draw_polygon(sky_pts, sky_cols)

	# 2. Theme atmosphere details
	if theme == &"night":
		_draw_twinkling_stars(1.0)
		_draw_night_celestials(level)
	elif theme == &"storm":
		_draw_twinkling_stars(0.45)
		_draw_clouds(Color(0.18, 0.24, 0.32, 0.55), Color(0.10, 0.15, 0.22, 0.45))
		_draw_storm_rain()
		if _lightning_alpha > 0.01:
			draw_rect(Rect2(0.0, 0.0, VIEWPORT_WIDTH, VIEWPORT_HEIGHT), Color(0.85, 0.95, 1.0, _lightning_alpha))
	elif theme == &"sunset":
		_draw_twinkling_stars(0.35)
		_draw_sunset_sun()
		_draw_clouds(Color(1.0, 0.76, 0.54, 0.48), Color(0.86, 0.44, 0.38, 0.36))
	else:
		# &"day"
		_draw_day_sun()
		_draw_clouds(Color(1.0, 1.0, 1.0, 0.72), Color(0.84, 0.92, 1.0, 0.48))

	# 3. Subtle water shimmer reflections near y = 336
	_draw_water_shimmer(theme, bot_col)

	# 4. Procedural platforms matching active StaticBody2D colliders
	if level != null:
		for rect: Rect2 in level.platforms:
			_draw_platform(rect, level.platform_body_color, level.platform_top_color)


func _draw_twinkling_stars(alpha_scale: float) -> void:
	for star: Dictionary in _stars:
		var pos: Vector2 = star["pos"] as Vector2
		var phase: float = float(star["phase"])
		var speed: float = float(star["speed"])
		var sz: float = float(star["size"])
		var twinkle: float = 0.38 + 0.62 * (0.5 + 0.5 * sin(_anim_time * speed + phase))
		draw_rect(Rect2(pos, Vector2(sz, sz)), Color(0.90, 0.94, 1.0, twinkle * alpha_scale))


func _draw_night_celestials(level: LevelDefinition) -> void:
	# Crescent moon
	var moon_pos: Vector2 = Vector2(548.0, 62.0)
	draw_circle(moon_pos, 14.0, Color(0.96, 0.94, 0.78, 0.85))
	var mask_col: Color = level.sky_top_color.lerp(level.sky_bottom_color, 0.18) if level != null else Color(0.05, 0.07, 0.16)
	draw_circle(moon_pos + Vector2(5.0, -3.0), 12.0, mask_col)

	# Subtle aurora ribbon on Balloon Fortress
	if level != null and level.level_name == "Balloon Fortress":
		for band: int in range(2):
			var pts: PackedVector2Array = PackedVector2Array()
			var base_y: float = 54.0 + float(band) * 26.0
			for i: int in range(17):
				var x: float = float(i) * 40.0
				var y: float = base_y + sin(_anim_time * 1.1 + float(i) * 0.45 + float(band) * 1.4) * 10.0
				pts.append(Vector2(x, y))
			var col: Color = Color(0.22, 0.92, 0.76, 0.14) if band == 0 else Color(0.76, 0.38, 0.95, 0.12)
			draw_polyline(pts, col, 6.0)


func _draw_day_sun() -> void:
	var sun_pos: Vector2 = Vector2(556.0, 62.0)
	draw_circle(sun_pos, 26.0, Color(1.0, 0.96, 0.72, 0.18))
	draw_circle(sun_pos, 16.0, Color(1.0, 0.95, 0.68, 0.90))


func _draw_sunset_sun() -> void:
	var sun_pos: Vector2 = Vector2(320.0, 296.0)
	draw_circle(sun_pos, 52.0, Color(1.0, 0.66, 0.30, 0.18))
	draw_circle(sun_pos, 32.0, Color(1.0, 0.76, 0.36, 0.65))


func _draw_clouds(top_color: Color, base_color: Color) -> void:
	for cloud: Dictionary in _clouds:
		var cx: float = float(cloud["x"])
		var cy: float = float(cloud["y"])
		var w: float = float(cloud["width"])
		var h: float = float(cloud["height"])
		# Flat retro layered cloud silhouette
		draw_rect(Rect2(cx - w * 0.5, cy, w, h * 0.55), base_color)
		draw_rect(Rect2(cx - w * 0.38, cy - h * 0.35, w * 0.76, h * 0.55), top_color)
		draw_rect(Rect2(cx - w * 0.18, cy - h * 0.62, w * 0.42, h * 0.38), top_color)


func _draw_storm_rain() -> void:
	var rain_col: Color = Color(0.62, 0.80, 0.94, 0.16)
	for i: int in range(22):
		var rx: float = fposmod(float(i) * 31.0 - _anim_time * 95.0, VIEWPORT_WIDTH)
		var ry: float = fposmod(float(i) * 47.0 + _anim_time * 240.0, WATER_SURFACE_Y)
		draw_line(Vector2(rx, ry), Vector2(rx - 4.0, ry + 11.0), rain_col, 1.0)


func _draw_water_shimmer(theme: StringName, sky_bottom: Color) -> void:
	var glint_col: Color = sky_bottom.lightened(0.35)
	if theme == &"sunset":
		glint_col = Color(1.0, 0.78, 0.42)
	elif theme == &"night":
		glint_col = Color(0.55, 0.82, 1.0)
	elif theme == &"storm":
		glint_col = Color(0.45, 0.88, 0.95)

	for i: int in range(12):
		var sx: float = 152.0 + float(i) * 29.0 + sin(_anim_time * 2.2 + float(i) * 0.9) * 6.0
		var sy: float = WATER_SURFACE_Y - 3.0 + float(i % 3) * 3.0
		var sw: float = 10.0 + 6.0 * (0.5 + 0.5 * sin(_anim_time * 3.1 + float(i)))
		var alpha: float = 0.14 + 0.16 * (0.5 + 0.5 * cos(_anim_time * 2.6 + float(i) * 1.1))
		draw_rect(Rect2(sx, sy, sw, 2.0), Color(glint_col.r, glint_col.g, glint_col.b, alpha))


func _draw_platform(rect: Rect2, body_color: Color, top_color: Color) -> void:
	# Main body
	draw_rect(rect, body_color)
	# Subtle bottom shadow lip
	draw_rect(
		Rect2(rect.position.x, rect.position.y + rect.size.y - 3.0, rect.size.x, 3.0),
		body_color.darkened(0.32)
	)
	# Subtle vertical retro block seams
	var seam_col: Color = body_color.darkened(0.18)
	var seam_x: float = rect.position.x + 24.0
	while seam_x < rect.position.x + rect.size.x - 8.0:
		draw_line(
			Vector2(seam_x, rect.position.y + 4.0),
			Vector2(seam_x, rect.position.y + rect.size.y - 3.0),
			seam_col,
			1.0
		)
		seam_x += 24.0
	# Top cap strip + 1px highlight
	draw_rect(Rect2(rect.position.x, rect.position.y, rect.size.x, 4.0), top_color)
	draw_rect(Rect2(rect.position.x, rect.position.y, rect.size.x, 1.0), top_color.lightened(0.28))


func get_water_zone() -> WaterZone:
	return _water_zone


func get_current_level() -> LevelDefinition:
	return _current_level


func get_current_wave() -> int:
	return _current_wave


func get_dynamic_platforms() -> Array[StaticBody2D]:
	return _dynamic_platforms


func get_active_flippers() -> Array[FlipperBumper]:
	return _active_flippers


func get_hud() -> HUD:
	return _hud
