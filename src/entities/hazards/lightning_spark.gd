class_name LightningSpark
extends Area2D

## Bouncing electric orb hazard spawned by StormCloud (Layer 7).
## Uses static pre-drawn child star nodes rotated by GPU transform (0 per-frame redraws).

@export var speed: float = 115.0
@export var radius: float = 7.0
@export var max_lifetime_sec: float = 18.0
@export var hit_cooldown_sec: float = 0.25
@export var platform_bounce_cooldown_sec: float = 0.08
@export var arena_bounds: Rect2 = Rect2(6.0, 6.0, 628.0, 324.0)

var velocity: Vector2 = Vector2.ZERO

var _bounce_count: int = 0
var _spin_angle: float = 0.0
var _pulse_time: float = 0.0
var _age: float = 0.0
var _last_player_hit_frame: int = -1
var _hit_cooldowns: Dictionary = {}
var _platform_bounce_cooldowns: Dictionary = {}

var _outer_star: _OuterStarVisual = null
var _inner_star: _InnerStarVisual = null


class _OuterStarVisual:
	extends Node2D

	var star_radius: float = 7.0
	var draw_count: int = 0

	func _init() -> void:
		set_process(false)

	func _draw() -> void:
		draw_count += 1
		draw_circle(Vector2.ZERO, star_radius + 4.5, Color(0.24, 0.88, 1.0, 0.26))
		draw_arc(Vector2.ZERO, star_radius + 2.5, 0.0, TAU, 14, Color(0.35, 0.94, 1.0, 0.72), 1.4)

		var outer_pts: PackedVector2Array = PackedVector2Array()
		var spike_count: int = 8
		outer_pts.resize(spike_count * 2)
		for i: int in range(spike_count * 2):
			var a: float = float(i) * (PI / float(spike_count))
			var r: float = (star_radius + 4.8) if (i % 2 == 0) else (star_radius * 0.52)
			outer_pts[i] = Vector2.from_angle(a) * r
		draw_colored_polygon(outer_pts, Color(0.30, 0.92, 1.0, 0.90))


class _InnerStarVisual:
	extends Node2D

	var star_radius: float = 7.0
	var draw_count: int = 0

	func _init() -> void:
		set_process(false)

	func _draw() -> void:
		draw_count += 1
		var inner_pts: PackedVector2Array = PackedVector2Array()
		var inner_count: int = 6
		inner_pts.resize(inner_count * 2)
		for j: int in range(inner_count * 2):
			var a: float = float(j) * (PI / float(inner_count))
			var r: float = (star_radius + 1.8) if (j % 2 == 0) else (star_radius * 0.42)
			inner_pts[j] = Vector2.from_angle(a) * r
		draw_colored_polygon(inner_pts, Color(1.0, 0.94, 0.34, 0.96))
		draw_circle(Vector2.ZERO, star_radius * 0.64, Color(1.0, 0.98, 0.65, 1.0))
		draw_circle(Vector2.ZERO, star_radius * 0.36, Color(1.0, 1.0, 1.0, 1.0))


func _init() -> void:
	set_process(false)
	collision_layer = 64
	collision_mask = 3
	monitoring = true
	monitorable = true


func _ready() -> void:
	set_process(false)
	collision_layer = 64
	collision_mask = 3
	_ensure_collision_shape()
	_ensure_visuals()
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if velocity.length_squared() < 0.01:
		launch(Vector2(0.6, 0.8), speed)


func _ensure_visuals() -> void:
	if _outer_star != null:
		return
	_outer_star = _OuterStarVisual.new()
	_outer_star.name = "OuterStar"
	_outer_star.star_radius = radius
	add_child(_outer_star)

	_inner_star = _InnerStarVisual.new()
	_inner_star.name = "InnerStar"
	_inner_star.star_radius = radius
	add_child(_inner_star)


func get_visual_draw_count() -> int:
	var total: int = 0
	if _outer_star != null:
		total += _outer_star.draw_count
	if _inner_star != null:
		total += _inner_star.draw_count
	return total


func _ensure_collision_shape() -> void:
	if get_node_or_null("CollisionShape2D") != null:
		return
	var shape_node: CollisionShape2D = CollisionShape2D.new()
	shape_node.name = "CollisionShape2D"
	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = radius
	shape_node.shape = circle
	add_child(shape_node)


func launch(dir: Vector2, launch_speed: float = -1.0) -> void:
	if launch_speed > 0.0:
		speed = launch_speed
	var norm_dir: Vector2 = dir.normalized() if dir.length_squared() > 0.0001 else Vector2(0.6, 0.8).normalized()
	velocity = norm_dir * speed


func get_bounce_count() -> int:
	return _bounce_count


func _physics_process(delta: float) -> void:
	_age += delta
	_pulse_time += delta
	_spin_angle = wrapf(_spin_angle + 8.5 * delta, 0.0, TAU)

	_tick_cooldowns(_hit_cooldowns, delta)
	_tick_cooldowns(_platform_bounce_cooldowns, delta)

	if max_lifetime_sec > 0.0 and _age >= max_lifetime_sec:
		queue_free()
		return

	if velocity.length_squared() < 0.01:
		launch(Vector2(0.6, 0.8), speed)
	else:
		velocity = velocity.normalized() * speed

	global_position += velocity * delta
	_enforce_arena_bounds()

	if _outer_star != null:
		_outer_star.rotation = _spin_angle
		var s: float = 0.94 + 0.12 * (0.5 + 0.5 * sin(_pulse_time * 18.0))
		_outer_star.scale = Vector2(s, s)
	if _inner_star != null:
		_inner_star.rotation = -_spin_angle * 1.35


func _tick_cooldowns(table: Dictionary, delta: float) -> void:
	if table.is_empty():
		return
	var expired: Array[int] = []
	for key_var: Variant in table.keys():
		var body_id: int = int(key_var)
		var remaining: float = float(table[body_id]) - delta
		if remaining <= 0.0:
			expired.append(body_id)
		else:
			table[body_id] = remaining
	for body_id: int in expired:
		table.erase(body_id)


func _enforce_arena_bounds() -> void:
	var min_x: float = arena_bounds.position.x
	var max_x: float = arena_bounds.end.x
	var min_y: float = arena_bounds.position.y
	var max_y: float = arena_bounds.end.y
	var bounced: bool = false

	if global_position.x <= min_x:
		global_position.x = min_x
		if velocity.x < 0.0:
			velocity.x = absf(velocity.x)
			_bounce_count += 1
			bounced = true
	elif global_position.x >= max_x:
		global_position.x = max_x
		if velocity.x > 0.0:
			velocity.x = -absf(velocity.x)
			_bounce_count += 1
			bounced = true

	if global_position.y <= min_y:
		global_position.y = min_y
		if velocity.y < 0.0:
			velocity.y = absf(velocity.y)
			_bounce_count += 1
			bounced = true
	elif global_position.y >= max_y:
		global_position.y = max_y
		if velocity.y > 0.0:
			velocity.y = -absf(velocity.y)
			_bounce_count += 1
			bounced = true

	if bounced and velocity.length_squared() > 0.0001:
		velocity = velocity.normalized() * speed


func _on_body_entered(body: Node2D) -> void:
	if body == null or not is_instance_valid(body):
		return

	if body is Player:
		_handle_player_hit(body as Player)
		return

	if body is PhysicsBody2D:
		var pb: PhysicsBody2D = body as PhysicsBody2D
		if (pb.collision_layer & 1) != 0:
			_bounce_off_world_body(pb)


func _handle_player_hit(player: Player) -> void:
	if player.is_dead or player.is_invulnerable:
		return

	var frame: int = int(Engine.get_physics_frames())
	if frame == _last_player_hit_frame:
		return

	var body_id: int = player.get_instance_id()
	if _hit_cooldowns.has(body_id):
		return

	_last_player_hit_frame = frame
	_hit_cooldowns[body_id] = hit_cooldown_sec

	var hurtbox: BalloonHurtbox = player.get_node_or_null("BalloonHurtbox") as BalloonHurtbox
	if hurtbox != null and hurtbox.current_balloons > 0:
		hurtbox.receive_hit(self)
	else:
		player.die("lightning")

	var away: Vector2 = global_position - player.global_position
	if away.length_squared() < 1.0:
		away = -velocity if velocity.length_squared() > 0.01 else Vector2(0.6, -0.8)
	velocity = away.normalized() * speed
	_bounce_count += 1


func _bounce_off_world_body(body: PhysicsBody2D) -> void:
	var body_id: int = body.get_instance_id()
	if _platform_bounce_cooldowns.has(body_id):
		return

	var normal: Vector2 = _compute_world_normal(body)
	if normal.length_squared() < 0.0001:
		return

	if velocity.dot(normal) >= 0.0:
		normal = -normal

	velocity = velocity.bounce(normal).normalized() * speed
	_bounce_count += 1
	_platform_bounce_cooldowns[body_id] = platform_bounce_cooldown_sec


func _compute_world_normal(body: PhysicsBody2D) -> Vector2:
	for child: Node in body.get_children():
		if child is CollisionShape2D:
			var cs: CollisionShape2D = child as CollisionShape2D
			if cs.shape is RectangleShape2D:
				var rect_shape: RectangleShape2D = cs.shape as RectangleShape2D
				var half: Vector2 = rect_shape.size * 0.5
				var delta_pos: Vector2 = global_position - cs.global_position
				var overlap_x: float = (half.x + radius) - absf(delta_pos.x)
				var overlap_y: float = (half.y + radius) - absf(delta_pos.y)
				if overlap_x < overlap_y:
					var nx: float = 1.0 if delta_pos.x >= 0.0 else -1.0
					return Vector2(nx, 0.0)
				var ny: float = 1.0 if delta_pos.y >= 0.0 else -1.0
				return Vector2(0.0, ny)

	var fallback: Vector2 = global_position - body.global_position
	if fallback.length_squared() < 0.01:
		return -velocity.normalized() if velocity.length_squared() > 0.01 else Vector2.UP
	if absf(fallback.x) > absf(fallback.y):
		return Vector2(1.0 if fallback.x >= 0.0 else -1.0, 0.0)
	return Vector2(0.0, 1.0 if fallback.y >= 0.0 else -1.0)
