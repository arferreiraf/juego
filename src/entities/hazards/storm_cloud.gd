class_name StormCloud
extends Node2D

## Drifting upper-sky storm cloud that telegraphs and launches bouncing LightningSparks.

signal spark_spawned(spark: LightningSpark)

const DEFAULT_SPARK_SCENE: PackedScene = preload("res://src/entities/hazards/lightning_spark.tscn")

@export var spawn_interval_sec: float = 8.0
@export var telegraph_duration_sec: float = 1.2
@export var max_active_sparks: int = 3
@export var spark_speed: float = 115.0
@export var drift_speed: float = 16.0
@export var drift_direction: float = 1.0
@export var bob_amplitude: float = 4.0
@export var bob_speed: float = 1.25
@export var viewport_width: float = 640.0
@export var min_sky_y: float = 48.0
@export var max_sky_y: float = 76.0
@export var spark_scene: PackedScene
@export var spark_container: Node

var _base_y: float = 60.0
var _anim_time: float = 0.0
var _cooldown_timer: float = 0.0
var _telegraphing: bool = false
var _telegraph_timer: float = 0.0
var _bolt_flash_timer: float = 0.0
var _active_sparks: Array[LightningSpark] = []


func _ready() -> void:
	if spark_scene == null:
		spark_scene = DEFAULT_SPARK_SCENE
	if position.y < min_sky_y or position.y > max_sky_y:
		position.y = clampf(position.y, min_sky_y, max_sky_y)
	_base_y = position.y
	_cooldown_timer = maxf(0.1, spawn_interval_sec)


func is_telegraphing() -> bool:
	return _telegraphing


func get_telegraph_progress() -> float:
	if not _telegraphing:
		return 0.0
	return clampf(_telegraph_timer / maxf(0.01, telegraph_duration_sec), 0.0, 1.0)


func get_active_spark_count() -> int:
	_prune_active_sparks()
	return _active_sparks.size()


func force_start_telegraph() -> void:
	_telegraphing = true
	_telegraph_timer = 0.0
	queue_redraw()


func _physics_process(delta: float) -> void:
	_prune_active_sparks()
	_anim_time += delta

	var dir_sign: float = 1.0 if drift_direction >= 0.0 else -1.0
	position.x = wrapf(position.x + drift_speed * dir_sign * delta, 0.0, viewport_width)
	position.y = clampf(_base_y + sin(_anim_time * bob_speed) * bob_amplitude, min_sky_y, max_sky_y)

	if _bolt_flash_timer > 0.0:
		_bolt_flash_timer = maxf(0.0, _bolt_flash_timer - delta)

	if _telegraphing:
		_telegraph_timer += delta
		if _telegraph_timer >= maxf(0.01, telegraph_duration_sec):
			_telegraphing = false
			_telegraph_timer = 0.0
			_cooldown_timer = maxf(0.1, spawn_interval_sec)
			if get_active_spark_count() < max_active_sparks:
				_spawn_lightning_spark()
	else:
		if get_active_spark_count() < max_active_sparks:
			_cooldown_timer -= delta
			if _cooldown_timer <= 0.0:
				force_start_telegraph()

	queue_redraw()


func _prune_active_sparks() -> void:
	var idx: int = _active_sparks.size() - 1
	while idx >= 0:
		var spark: LightningSpark = _active_sparks[idx]
		if not is_instance_valid(spark) or spark.is_queued_for_deletion():
			_active_sparks.remove_at(idx)
		idx -= 1


func _spawn_lightning_spark() -> LightningSpark:
	_prune_active_sparks()
	if _active_sparks.size() >= max_active_sparks:
		return null

	var scene_to_use: PackedScene = spark_scene if spark_scene != null else DEFAULT_SPARK_SCENE
	var spark: LightningSpark = null
	if scene_to_use != null:
		spark = scene_to_use.instantiate() as LightningSpark
	if spark == null:
		spark = LightningSpark.new()

	var spawn_pos: Vector2 = global_position + Vector2(0.0, 14.0)
	var aim_dir: Vector2 = _compute_aim_direction(spawn_pos)

	var parent_node: Node = spark_container if (spark_container != null and is_instance_valid(spark_container)) else get_parent()
	if parent_node == null:
		parent_node = self
	parent_node.add_child(spark)
	spark.global_position = spawn_pos
	spark.launch(aim_dir, spark_speed)

	_active_sparks.append(spark)
	_bolt_flash_timer = 0.25

	spark_spawned.emit(spark)
	EventBus.hazard_triggered.emit(&"lightning_spark", spark, spawn_pos)
	if EventBus.has_signal("lightning_spark_spawned"):
		EventBus.emit_signal("lightning_spark_spawned", spark, spawn_pos)

	return spark


func _compute_aim_direction(origin: Vector2) -> Vector2:
	var nearest: Node2D = null
	var nearest_dist_sq: float = INF
	if is_inside_tree():
		var players: Array[Node] = get_tree().get_nodes_in_group("players")
		for node: Node in players:
			if not is_instance_valid(node) or not (node is Node2D):
				continue
			var dead_val: Variant = node.get("is_dead")
			if dead_val is bool and bool(dead_val):
				continue
			var p2d: Node2D = node as Node2D
			var d_sq: float = origin.distance_squared_to(p2d.global_position)
			if d_sq < nearest_dist_sq:
				nearest_dist_sq = d_sq
				nearest = p2d

	if nearest != null:
		var to_player: Vector2 = nearest.global_position - origin
		if to_player.length_squared() > 1.0:
			return to_player.normalized()

	var fallback_x: float = 0.55 if drift_direction >= 0.0 else -0.55
	return Vector2(fallback_x, 0.83).normalized()


func _draw() -> void:
	var tele_prog: float = get_telegraph_progress()
	var flash_ratio: float = clampf(_bolt_flash_timer / 0.25, 0.0, 1.0)
	var charge_pulse: float = 0.0
	if _telegraphing:
		var freq: float = lerpf(10.0, 28.0, tele_prog)
		charge_pulse = 0.5 + 0.5 * sin(_anim_time * freq)

	# Outer electric glow behind cloud during telegraph or post-spawn discharge
	if _telegraphing or flash_ratio > 0.01:
		var glow_alpha: float = maxf(flash_ratio * 0.45, (0.14 + 0.26 * charge_pulse) * (0.4 + 0.6 * tele_prog))
		draw_circle(Vector2(0.0, 2.0), 34.0 + charge_pulse * 4.0, Color(0.28, 0.85, 1.0, glow_alpha))

	# Dark layered cumulus cloud silhouette
	var shadow_col: Color = Color(0.11, 0.14, 0.23, 0.96)
	var body_col: Color = Color(0.19, 0.24, 0.36, 0.98)
	var upper_col: Color = Color(0.29, 0.36, 0.50, 0.98)
	var rim_col: Color = Color(0.48, 0.62, 0.80, 0.72)

	if _telegraphing or flash_ratio > 0.01:
		var tint_t: float = maxf(flash_ratio * 0.65, charge_pulse * tele_prog * 0.42)
		body_col = body_col.lerp(Color(0.32, 0.58, 0.86, 0.98), tint_t)
		upper_col = upper_col.lerp(Color(0.68, 0.90, 1.0, 0.98), tint_t)

	# Flat dark thunderhead underbelly
	draw_rect(Rect2(-26.0, 2.0, 52.0, 10.0), shadow_col)
	draw_circle(Vector2(-24.0, 5.0), 9.0, shadow_col)
	draw_circle(Vector2(24.0, 5.0), 9.0, shadow_col)

	# Mid cumulus puffs
	draw_circle(Vector2(-19.0, 1.0), 11.5, body_col)
	draw_circle(Vector2(0.0, 0.0), 14.5, body_col)
	draw_circle(Vector2(19.0, 1.0), 11.5, body_col)

	# Upper billowing crown puffs
	draw_circle(Vector2(-10.0, -7.0), 10.5, upper_col)
	draw_circle(Vector2(8.0, -8.0), 11.0, upper_col)
	draw_circle(Vector2(-1.0, -11.0), 9.5, upper_col)

	# Crisp top highlight arcs
	draw_arc(Vector2(-1.0, -11.0), 9.0, PI * 1.15, PI * 1.85, 10, rim_col, 1.5)
	draw_arc(Vector2(8.0, -8.0), 10.5, PI * 1.35, PI * 1.90, 10, rim_col, 1.2)

	# Internal crackling electric veins during telegraph
	if _telegraphing:
		var core_alpha: float = 0.45 + 0.55 * charge_pulse
		draw_circle(Vector2(0.0, 3.0), 6.0 + tele_prog * 4.5, Color(0.45, 0.95, 1.0, core_alpha * 0.55))
		draw_circle(Vector2(0.0, 4.0), 3.0 + tele_prog * 2.5, Color(1.0, 0.98, 0.55, core_alpha * 0.85))

		# Crackling horizontal arcs inside cloud
		var arc_col: Color = Color(0.70, 0.97, 1.0, core_alpha)
		var jitter: float = 2.0 * sin(_anim_time * 36.0)
		var vein_pts: PackedVector2Array = PackedVector2Array([
			Vector2(-16.0, 2.0 + jitter * 0.5),
			Vector2(-8.0, -3.0 - jitter * 0.4),
			Vector2(0.0, 3.0 + jitter * 0.3),
			Vector2(9.0, -2.0 - jitter * 0.5),
			Vector2(17.0, 3.0 + jitter * 0.4),
		])
		draw_polyline(vein_pts, arc_col, 1.5)

		# Flashing warning lightning bolt below cloud belly
		if charge_pulse > 0.32 or tele_prog > 0.72:
			var bolt_len: float = lerpf(10.0, 22.0, tele_prog)
			var bx: float = sin(_anim_time * 42.0) * 2.5
			var bolt_pts: PackedVector2Array = PackedVector2Array([
				Vector2(0.0, 6.0),
				Vector2(-4.0 + bx, 6.0 + bolt_len * 0.38),
				Vector2(2.5 + bx, 6.0 + bolt_len * 0.55),
				Vector2(-2.0 + bx * 0.5, 6.0 + bolt_len),
			])
			draw_polyline(bolt_pts, Color(0.30, 0.90, 1.0, 0.85), 3.2)
			draw_polyline(bolt_pts, Color(1.0, 0.96, 0.48, 1.0), 1.6)

	# Discharge flash right after launching a spark
	if flash_ratio > 0.01:
		draw_circle(Vector2(0.0, 12.0), 8.0 * flash_ratio, Color(1.0, 1.0, 0.85, flash_ratio * 0.9))
