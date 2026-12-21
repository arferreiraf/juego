class_name FlipperBumper
extends Area2D

## Retro spinning arcade flipper/bumper hazard (Layer 7, masks player + enemy bodies).
## Draws blades once into a static child Node2D rotated by GPU transform (0 per-frame redraws).

@export var radius: float = 22.0
@export var min_bounce_speed: float = 175.0
@export var max_bounce_speed: float = 250.0
@export var bounce_multiplier: float = 1.15
@export var idle_spin_speed: float = 1.6
@export var hit_spin_speed: float = 18.0
@export var bounce_cooldown_sec: float = 0.18

var _angle: float = 0.0
var _spin_velocity: float = 1.6
var _flash_timer: float = 0.0
var _body_cooldowns: Dictionary = {}

var _blades_visual: _BladesVisual = null
var _flash_ring: _FlashRingVisual = null


class _BladesVisual:
	extends Node2D

	var bumper_radius: float = 22.0
	var draw_count: int = 0

	func _init() -> void:
		set_process(false)

	func _draw() -> void:
		draw_count += 1
		var blade_color: Color = Color(0.96, 0.44, 0.16)
		var tip_color: Color = Color(1.0, 0.84, 0.26)
		var outline_color: Color = Color(0.14, 0.08, 0.16)
		var hub_color: Color = Color(0.24, 0.82, 0.94)

		var blade_len: float = bumper_radius - 1.0
		var half_w: float = 3.2
		for i: int in range(4):
			var a: float = float(i) * (PI * 0.5)
			var fwd: Vector2 = Vector2(cos(a), sin(a))
			var side: Vector2 = Vector2(-fwd.y, fwd.x)

			var p0: Vector2 = side * half_w
			var p1: Vector2 = fwd * (blade_len - 4.0) + side * (half_w * 0.75)
			var p2: Vector2 = fwd * blade_len
			var p3: Vector2 = fwd * (blade_len - 4.0) - side * (half_w * 0.75)
			var p4: Vector2 = -side * half_w

			var poly: PackedVector2Array = PackedVector2Array([p0, p1, p2, p3, p4])
			draw_colored_polygon(poly, blade_color)
			draw_polyline(PackedVector2Array([p0, p1, p2, p3, p4, p0]), outline_color, 1.5, false)
			draw_circle(fwd * (blade_len - 3.0), 2.4, tip_color)

		draw_circle(Vector2.ZERO, 6.5, outline_color)
		draw_circle(Vector2.ZERO, 5.0, hub_color)
		draw_rect(Rect2(-2.2, -2.2, 2.2, 2.2), Color(1.0, 1.0, 1.0, 0.9))


class _FlashRingVisual:
	extends Node2D

	var bumper_radius: float = 22.0

	func _init() -> void:
		set_process(false)

	func _draw() -> void:
		draw_arc(Vector2.ZERO, bumper_radius + 4.0, 0.0, TAU, 16, Color(1.0, 0.92, 0.45, 0.88), 2.0)


func _init() -> void:
	set_process(false)
	collision_layer = 64
	collision_mask = 18
	monitoring = true
	monitorable = true


func _ready() -> void:
	set_process(false)
	_ensure_collision_shape()
	_ensure_visuals()
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)


func _ensure_visuals() -> void:
	if _blades_visual != null:
		return
	_blades_visual = _BladesVisual.new()
	_blades_visual.name = "BladesVisual"
	_blades_visual.bumper_radius = radius
	add_child(_blades_visual)

	_flash_ring = _FlashRingVisual.new()
	_flash_ring.name = "FlashRing"
	_flash_ring.bumper_radius = radius
	_flash_ring.visible = false
	add_child(_flash_ring)


func get_visual_draw_count() -> int:
	return _blades_visual.draw_count if _blades_visual != null else 0


func _ensure_collision_shape() -> void:
	if get_node_or_null("CollisionShape2D") != null:
		return
	var shape_node: CollisionShape2D = CollisionShape2D.new()
	shape_node.name = "CollisionShape2D"
	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = radius
	shape_node.shape = circle
	add_child(shape_node)


func _physics_process(delta: float) -> void:
	var target_spin: float = idle_spin_speed if _spin_velocity >= 0.0 else -idle_spin_speed
	_spin_velocity = move_toward(_spin_velocity, target_spin, 26.0 * delta)
	_angle = wrapf(_angle + _spin_velocity * delta, 0.0, TAU)

	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)

	if not _body_cooldowns.is_empty():
		var expired: Array[int] = []
		for key_var: Variant in _body_cooldowns.keys():
			var body_id: int = int(key_var)
			var remaining: float = float(_body_cooldowns[body_id]) - delta
			if remaining <= 0.0:
				expired.append(body_id)
			else:
				_body_cooldowns[body_id] = remaining
		for body_id: int in expired:
			_body_cooldowns.erase(body_id)

	if _blades_visual != null:
		_blades_visual.rotation = _angle
		var flash_ratio: float = clampf(_flash_timer / 0.28, 0.0, 1.0)
		_blades_visual.modulate = Color.WHITE.lerp(Color(1.4, 1.35, 1.0, 1.0), flash_ratio * 0.5)
	if _flash_ring != null:
		var flash_ratio2: float = clampf(_flash_timer / 0.28, 0.0, 1.0)
		_flash_ring.visible = flash_ratio2 > 0.01
		if _flash_ring.visible:
			var sc: float = 1.0 + (1.0 - flash_ratio2) * 0.22
			_flash_ring.scale = Vector2(sc, sc)
			_flash_ring.modulate.a = flash_ratio2


func _on_body_entered(body: Node2D) -> void:
	bounce_body(body)


func bounce_body(body: Node2D) -> bool:
	if body == null or not (body is CharacterBody2D):
		return false

	var body_id: int = body.get_instance_id()
	if _body_cooldowns.has(body_id):
		return false

	var is_dead_val: Variant = body.get("is_dead")
	if is_dead_val is bool and bool(is_dead_val):
		return false

	var cb: CharacterBody2D = body as CharacterBody2D
	var away: Vector2 = cb.global_position - global_position
	if away.length_squared() < 1.0:
		away = Vector2(1.0, -0.8)
	var dir: Vector2 = (away.normalized() + Vector2(0.0, -0.22)).normalized()
	var incoming_speed: float = cb.velocity.length() * bounce_multiplier
	var bounce_speed: float = clampf(maxf(min_bounce_speed, incoming_speed), min_bounce_speed, max_bounce_speed)
	cb.velocity = dir * bounce_speed

	_body_cooldowns[body_id] = bounce_cooldown_sec
	var spin_dir: float = 1.0 if dir.x >= 0.0 else -1.0
	_spin_velocity = hit_spin_speed * spin_dir
	_flash_timer = 0.28

	if EventBus.has_signal("body_bounced"):
		EventBus.emit_signal("body_bounced", cb, self, global_position)

	return true


func get_spin_speed() -> float:
	return absf(_spin_velocity)
