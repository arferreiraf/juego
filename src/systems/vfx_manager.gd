class_name VFXManager
extends Node2D

## Procedural retro-modern VFX manager: balloon pop bursts, water splashes,
## rising defeat bubbles, bounce comic sparks, screen shake, and wall-clock hitstop.

const HITSTOP_DURATION_MSEC: int = 35
const HITSTOP_TIME_SCALE: float = 0.05
const MAX_PARTICLES: int = 40
const MAX_BUBBLES: int = 16

const COLOR_PLAYER_BALLOON_A: Color = Color(0.98, 0.30, 0.28, 1.0)
const COLOR_PLAYER_BALLOON_B: Color = Color(0.24, 0.66, 0.98, 1.0)
const COLOR_ENEMY_TIER1: Color = Color(1.0, 0.56, 0.14, 1.0)
const COLOR_ENEMY_TIER2: Color = Color(0.92, 0.22, 0.78, 1.0)
const COLOR_ENEMY_TIER3: Color = Color(0.20, 0.92, 0.96, 1.0)
const COLOR_ENEMY_TIER3_ACCENT: Color = Color(1.0, 0.84, 0.22, 1.0)
const COLOR_FALLBACK_BALLOON: Color = Color(0.98, 0.24, 0.30, 1.0)


enum ParticleKind { SHARD, DROPLET, SPARK, RING, STAR }


class ParticleData:
	var kind: int = ParticleKind.SHARD
	var position: Vector2 = Vector2.ZERO
	var velocity: Vector2 = Vector2.ZERO
	var gravity: float = 0.0
	var drag: float = 0.0
	var color: Color = Color.WHITE
	var size: float = 4.0
	var end_size: float = 16.0
	var rotation: float = 0.0
	var spin: float = 0.0
	var age: float = 0.0
	var lifetime: float = 0.4


class BubbleData:
	var origin_x: float = 0.0
	var position: Vector2 = Vector2.ZERO
	var rise_speed: float = 42.0
	var wobble_amp: float = 6.0
	var wobble_freq: float = 4.5
	var phase: float = 0.0
	var radius: float = 6.0
	var color: Color = Color(0.65, 0.94, 1.0, 0.45)
	var age: float = 0.0
	var lifetime: float = 1.6


var _particles: Array[ParticleData] = []
var _bubbles: Array[BubbleData] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _shake_target: Node2D = null
var _shake_intensity: float = 0.0
var _shake_duration: float = 0.0
var _shake_elapsed: float = 0.0

var _hitstop_active: bool = false
var _hitstop_end_msec: int = 0
var _signals_connected: bool = false


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = 50
	_rng.randomize()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = 50
	set_process(false)
	_connect_event_bus()


func _exit_tree() -> void:
	_disconnect_event_bus()
	_restore_hitstop()
	_reset_shake_target()
	_shake_intensity = 0.0
	_shake_duration = 0.0
	_shake_elapsed = 0.0


func set_shake_target(target: Node2D) -> void:
	if _shake_target != null and _shake_target != target and is_instance_valid(_shake_target):
		_apply_shake_offset(_shake_target, Vector2.ZERO)
	_shake_target = target
	if _shake_target != null and is_instance_valid(_shake_target) and not is_shaking():
		_apply_shake_offset(_shake_target, Vector2.ZERO)


func get_active_particle_count() -> int:
	return _particles.size()


func get_active_bubble_count() -> int:
	return _bubbles.size()


func is_shaking() -> bool:
	return _shake_duration > 0.0 and _shake_elapsed < _shake_duration and _shake_intensity > 0.01


func is_hitstop_active() -> bool:
	return _hitstop_active


func _connect_event_bus() -> void:
	if _signals_connected or EventBus == null:
		return
	if not EventBus.balloon_popped.is_connected(_on_balloon_popped):
		EventBus.balloon_popped.connect(_on_balloon_popped)
	if not EventBus.hazard_triggered.is_connected(_on_hazard_triggered):
		EventBus.hazard_triggered.connect(_on_hazard_triggered)
	if not EventBus.enemy_defeated.is_connected(_on_enemy_defeated):
		EventBus.enemy_defeated.connect(_on_enemy_defeated)
	if not EventBus.player_died.is_connected(_on_player_died):
		EventBus.player_died.connect(_on_player_died)
	if EventBus.has_signal("body_bounced") and not EventBus.is_connected("body_bounced", _on_body_bounced):
		EventBus.connect("body_bounced", _on_body_bounced)
	_signals_connected = true


func _disconnect_event_bus() -> void:
	if EventBus == null:
		_signals_connected = false
		return
	if EventBus.balloon_popped.is_connected(_on_balloon_popped):
		EventBus.balloon_popped.disconnect(_on_balloon_popped)
	if EventBus.hazard_triggered.is_connected(_on_hazard_triggered):
		EventBus.hazard_triggered.disconnect(_on_hazard_triggered)
	if EventBus.enemy_defeated.is_connected(_on_enemy_defeated):
		EventBus.enemy_defeated.disconnect(_on_enemy_defeated)
	if EventBus.player_died.is_connected(_on_player_died):
		EventBus.player_died.disconnect(_on_player_died)
	if EventBus.has_signal("body_bounced") and EventBus.is_connected("body_bounced", _on_body_bounced):
		EventBus.disconnect("body_bounced", _on_body_bounced)
	_signals_connected = false


func _process(delta: float) -> void:
	var needs_redraw: bool = false

	if _hitstop_active:
		if Time.get_ticks_msec() >= _hitstop_end_msec:
			_restore_hitstop()

	var unscaled_delta: float = delta
	if Engine.time_scale > 0.001 and Engine.time_scale < 0.999:
		unscaled_delta = clampf(delta / Engine.time_scale, 0.0, 0.1)

	if _shake_duration > 0.0 and _shake_elapsed < _shake_duration:
		_shake_elapsed += unscaled_delta
		if _shake_elapsed >= _shake_duration:
			_shake_intensity = 0.0
			_shake_duration = 0.0
			_shake_elapsed = 0.0
			_reset_shake_target()
		else:
			var remaining_ratio: float = 1.0 - (_shake_elapsed / _shake_duration)
			var mag: float = _shake_intensity * remaining_ratio
			if is_instance_valid(_shake_target):
				_apply_shake_offset(_shake_target, Vector2(
					_rng.randf_range(-mag, mag),
					_rng.randf_range(-mag, mag)
				))

	if not _particles.is_empty():
		needs_redraw = true
		var p_idx: int = _particles.size() - 1
		while p_idx >= 0:
			var p: ParticleData = _particles[p_idx]
			p.age += unscaled_delta
			if p.age >= p.lifetime:
				_particles.remove_at(p_idx)
			else:
				p.velocity.y += p.gravity * unscaled_delta
				if p.drag > 0.0:
					p.velocity *= maxf(0.0, 1.0 - p.drag * unscaled_delta)
				p.position += p.velocity * unscaled_delta
				p.rotation += p.spin * unscaled_delta
			p_idx -= 1

	if not _bubbles.is_empty():
		needs_redraw = true
		var b_idx: int = _bubbles.size() - 1
		while b_idx >= 0:
			var b: BubbleData = _bubbles[b_idx]
			b.age += unscaled_delta
			if b.age >= b.lifetime or b.position.y < -16.0:
				_bubbles.remove_at(b_idx)
			else:
				b.position.y -= b.rise_speed * unscaled_delta
				b.position.x = b.origin_x + sin(b.age * b.wobble_freq + b.phase) * b.wobble_amp
			b_idx -= 1

	if needs_redraw:
		queue_redraw()
	if _particles.is_empty() and _bubbles.is_empty() and not is_shaking() and not _hitstop_active:
		set_process(false)


func _trigger_shake(intensity: float, duration: float) -> void:
	if intensity > _shake_intensity or not is_shaking():
		_shake_intensity = intensity
		_shake_duration = duration
		_shake_elapsed = 0.0
	else:
		_shake_duration = maxf(_shake_duration - _shake_elapsed, duration)
		_shake_elapsed = 0.0


func _trigger_hitstop(duration_msec: int) -> void:
	var target_end: int = Time.get_ticks_msec() + duration_msec
	if not _hitstop_active or target_end > _hitstop_end_msec:
		_hitstop_end_msec = target_end
	_hitstop_active = true
	Engine.time_scale = HITSTOP_TIME_SCALE


func _restore_hitstop() -> void:
	if _hitstop_active or not is_equal_approx(Engine.time_scale, 1.0):
		Engine.time_scale = 1.0
	_hitstop_active = false
	_hitstop_end_msec = 0


func _reset_shake_target() -> void:
	if _shake_target != null and is_instance_valid(_shake_target):
		_apply_shake_offset(_shake_target, Vector2.ZERO)


func _apply_shake_offset(target: Node2D, offset_vec: Vector2) -> void:
	if target is Camera2D:
		var cam: Camera2D = target as Camera2D
		cam.offset = offset_vec
	else:
		target.position = offset_vec


func _get_node_world_pos(node: Node, offset: Vector2 = Vector2.ZERO) -> Vector2:
	if node != null and is_instance_valid(node) and node is Node2D:
		var node2d: Node2D = node as Node2D
		return node2d.global_position + offset
	return Vector2(320.0, 180.0) + offset


func _pick_balloon_colors(victim: Node, remaining_balloons: int) -> Array[Color]:
	if victim != null and is_instance_valid(victim):
		var script_res: Script = victim.get_script() as Script
		var script_path: String = script_res.resource_path if script_res != null else ""
		var is_player_node: bool = victim.is_in_group(&"player") or script_path.ends_with("/player.gd")
		if is_player_node:
			if remaining_balloons >= 1:
				return [COLOR_PLAYER_BALLOON_A, Color(1.0, 0.72, 0.68, 1.0), COLOR_PLAYER_BALLOON_B]
			return [COLOR_PLAYER_BALLOON_B, Color(0.75, 0.92, 1.0, 1.0), COLOR_PLAYER_BALLOON_A]

		var raw_tier: Variant = victim.get("tier")
		var is_enemy_node: bool = victim.is_in_group(&"enemy") or script_path.ends_with("/enemy.gd") or raw_tier != null
		if is_enemy_node:
			var tier_val: int = 1
			if raw_tier != null:
				tier_val = int(raw_tier)
			match tier_val:
				2:
					return [COLOR_ENEMY_TIER2, Color(1.0, 0.68, 0.94, 1.0), Color(0.68, 0.28, 0.98, 1.0)]
				3:
					return [COLOR_ENEMY_TIER3, COLOR_ENEMY_TIER3_ACCENT, Color(0.86, 1.0, 1.0, 1.0)]
				_:
					return [COLOR_ENEMY_TIER1, Color(1.0, 0.84, 0.45, 1.0), Color(0.98, 0.36, 0.16, 1.0)]
	return [COLOR_FALLBACK_BALLOON, Color(1.0, 0.78, 0.36, 1.0), Color(1.0, 0.96, 0.96, 1.0)]


func _append_particle(p: ParticleData) -> void:
	if _particles.size() >= MAX_PARTICLES:
		_particles.remove_at(0)
	_particles.append(p)


func _append_bubble(b: BubbleData) -> void:
	if _bubbles.size() >= MAX_BUBBLES:
		_bubbles.remove_at(0)
	_bubbles.append(b)


func _spawn_ring(origin: Vector2, color: Color, start_radius: float, end_radius: float, lifetime: float) -> void:
	var ring: ParticleData = ParticleData.new()
	ring.kind = ParticleKind.RING
	ring.position = origin
	ring.color = color
	ring.size = start_radius
	ring.end_size = end_radius
	ring.lifetime = lifetime
	_append_particle(ring)


func _on_balloon_popped(victim: Node, _attacker: Node, remaining_balloons: int) -> void:
	var origin: Vector2 = _get_node_world_pos(victim, Vector2(0.0, -14.0))
	var palette: Array[Color] = _pick_balloon_colors(victim, remaining_balloons)

	_spawn_ring(origin, palette[0], 4.0, 22.0, 0.20)

	var fragment_count: int = 10
	for i: int in range(fragment_count):
		var angle: float = (TAU * float(i) / float(fragment_count)) + _rng.randf_range(-0.22, 0.22)
		var speed: float = _rng.randf_range(58.0, 148.0)
		var shard: ParticleData = ParticleData.new()
		shard.kind = ParticleKind.SHARD
		shard.position = origin + Vector2.from_angle(angle) * _rng.randf_range(2.0, 6.0)
		shard.velocity = Vector2.from_angle(angle) * speed + Vector2(0.0, -24.0)
		shard.gravity = 240.0
		shard.drag = 2.4
		shard.color = palette[i % palette.size()]
		shard.size = _rng.randf_range(3.0, 5.5)
		shard.rotation = _rng.randf_range(0.0, TAU)
		shard.spin = _rng.randf_range(-11.0, 11.0)
		shard.lifetime = _rng.randf_range(0.28, 0.50)
		_append_particle(shard)

	_trigger_shake(3.4, 0.14)
	_trigger_hitstop(HITSTOP_DURATION_MSEC)
	set_process(true)
	queue_redraw()


func _on_hazard_triggered(hazard_type: StringName, _target: Node, world_position: Vector2) -> void:
	if hazard_type != &"water_splash" and hazard_type != &"giant_fish":
		return

	var origin: Vector2 = Vector2(world_position.x, minf(world_position.y, 338.0))
	var droplet_count: int = 10 if hazard_type == &"water_splash" else 12
	for i: int in range(droplet_count):
		var spread: float = _rng.randf_range(-0.95, 0.95)
		var up_speed: float = _rng.randf_range(85.0, 175.0)
		var drop: ParticleData = ParticleData.new()
		drop.kind = ParticleKind.DROPLET
		drop.position = origin + Vector2(_rng.randf_range(-10.0, 10.0), _rng.randf_range(-3.0, 3.0))
		drop.velocity = Vector2(spread * 95.0, -up_speed)
		drop.gravity = 360.0
		drop.drag = 0.6
		drop.color = Color(0.42, 0.85, 1.0, 0.95) if (i % 3 != 0) else Color(0.88, 0.98, 1.0, 0.95)
		drop.size = _rng.randf_range(2.2, 4.2)
		drop.lifetime = _rng.randf_range(0.35, 0.62)
		_append_particle(drop)

	_spawn_ring(origin, Color(0.55, 0.90, 1.0, 0.9), 5.0, 26.0, 0.26)

	for b_idx: int in range(3):
		var bubble: BubbleData = BubbleData.new()
		bubble.origin_x = origin.x + _rng.randf_range(-14.0, 14.0)
		bubble.position = Vector2(bubble.origin_x, origin.y - _rng.randf_range(2.0, 8.0))
		bubble.rise_speed = _rng.randf_range(26.0, 44.0)
		bubble.wobble_amp = _rng.randf_range(3.0, 6.0)
		bubble.wobble_freq = _rng.randf_range(3.5, 5.5)
		bubble.phase = _rng.randf_range(0.0, TAU)
		bubble.radius = _rng.randf_range(3.0, 5.5)
		bubble.color = Color(0.58, 0.92, 1.0, 0.42)
		bubble.lifetime = _rng.randf_range(0.8, 1.3)
		_append_bubble(bubble)

	var shake_mag: float = 3.2 if hazard_type == &"giant_fish" else 2.2
	_trigger_shake(shake_mag, 0.14)
	set_process(true)
	queue_redraw()


func _on_enemy_defeated(enemy: Node, _attacker: Node, _points: int) -> void:
	var origin: Vector2 = _get_node_world_pos(enemy)
	var bubble_tints: Array[Color] = [
		Color(0.55, 0.94, 1.0, 0.45),
		Color(0.82, 0.72, 1.0, 0.42),
		Color(0.60, 1.0, 0.86, 0.44),
	]

	var bubble_count: int = 5
	for i: int in range(bubble_count):
		var bubble: BubbleData = BubbleData.new()
		bubble.origin_x = origin.x + _rng.randf_range(-16.0, 16.0)
		bubble.position = Vector2(bubble.origin_x, origin.y + _rng.randf_range(-10.0, 10.0))
		bubble.rise_speed = _rng.randf_range(34.0, 62.0)
		bubble.wobble_amp = _rng.randf_range(5.0, 10.5)
		bubble.wobble_freq = _rng.randf_range(3.6, 6.2)
		bubble.phase = _rng.randf_range(0.0, TAU)
		bubble.radius = _rng.randf_range(4.0, 8.5)
		bubble.color = bubble_tints[i % bubble_tints.size()]
		bubble.lifetime = _rng.randf_range(1.2, 2.0)
		_append_bubble(bubble)

	for i: int in range(6):
		var angle: float = (TAU * float(i) / 6.0) + _rng.randf_range(-0.2, 0.2)
		var spark: ParticleData = ParticleData.new()
		spark.kind = ParticleKind.SPARK
		spark.position = origin
		spark.velocity = Vector2.from_angle(angle) * _rng.randf_range(48.0, 105.0)
		spark.gravity = 90.0
		spark.drag = 3.2
		spark.color = Color(1.0, 0.92, 0.42, 1.0) if (i % 2 == 0) else Color(1.0, 1.0, 1.0, 1.0)
		spark.size = _rng.randf_range(3.0, 5.0)
		spark.lifetime = _rng.randf_range(0.24, 0.40)
		_append_particle(spark)

	_trigger_shake(4.0, 0.18)
	set_process(true)
	queue_redraw()


func _on_body_bounced(_entity: Node, _other: Node, world_position: Vector2) -> void:
	var star: ParticleData = ParticleData.new()
	star.kind = ParticleKind.STAR
	star.position = world_position
	star.color = Color(1.0, 0.94, 0.45, 1.0)
	star.size = 6.5
	star.end_size = 11.5
	star.rotation = _rng.randf_range(0.0, PI * 0.5)
	star.spin = 4.5
	star.lifetime = 0.22
	_append_particle(star)

	for i: int in range(7):
		var angle: float = (TAU * float(i) / 7.0) + _rng.randf_range(-0.25, 0.25)
		var spark: ParticleData = ParticleData.new()
		spark.kind = ParticleKind.SPARK
		spark.position = world_position
		spark.velocity = Vector2.from_angle(angle) * _rng.randf_range(55.0, 115.0)
		spark.gravity = 70.0
		spark.drag = 4.2
		spark.color = Color(1.0, 0.84, 0.26, 1.0) if (i % 2 == 0) else Color(1.0, 1.0, 1.0, 1.0)
		spark.size = _rng.randf_range(2.6, 4.4)
		spark.lifetime = _rng.randf_range(0.18, 0.30)
		_append_particle(spark)

	_trigger_shake(1.8, 0.08)
	set_process(true)
	queue_redraw()


func _on_player_died(player: Node, _cause: String) -> void:
	var origin: Vector2 = _get_node_world_pos(player)
	var impact_colors: Array[Color] = [
		Color(1.0, 0.32, 0.24, 1.0),
		Color(1.0, 0.74, 0.20, 1.0),
		Color(1.0, 0.96, 0.88, 1.0),
		Color(0.35, 0.78, 1.0, 1.0),
	]

	_spawn_ring(origin, Color(1.0, 0.45, 0.28, 1.0), 6.0, 34.0, 0.30)

	for i: int in range(12):
		var angle: float = (TAU * float(i) / 12.0) + _rng.randf_range(-0.18, 0.18)
		var speed: float = _rng.randf_range(68.0, 175.0)
		var shard: ParticleData = ParticleData.new()
		shard.kind = ParticleKind.SHARD if (i % 3 != 0) else ParticleKind.SPARK
		shard.position = origin
		shard.velocity = Vector2.from_angle(angle) * speed
		shard.gravity = 220.0
		shard.drag = 2.0
		shard.color = impact_colors[i % impact_colors.size()]
		shard.size = _rng.randf_range(3.2, 6.2)
		shard.rotation = _rng.randf_range(0.0, TAU)
		shard.spin = _rng.randf_range(-10.0, 10.0)
		shard.lifetime = _rng.randf_range(0.35, 0.62)
		_append_particle(shard)

	_trigger_shake(6.5, 0.28)
	set_process(true)
	queue_redraw()


func _draw() -> void:
	for p: ParticleData in _particles:
		var t: float = clampf(p.age / maxf(0.001, p.lifetime), 0.0, 1.0)
		var alpha: float = 1.0 - t
		var col: Color = Color(p.color.r, p.color.g, p.color.b, p.color.a * alpha)

		match p.kind:
			ParticleKind.SHARD:
				var scale: float = p.size * (1.0 - 0.35 * t)
				var cos_r: float = cos(p.rotation)
				var sin_r: float = sin(p.rotation)
				var pts: PackedVector2Array = PackedVector2Array([
					p.position + Vector2(cos_r * scale, sin_r * scale),
					p.position + Vector2(-sin_r * scale * 0.65, cos_r * scale * 0.65),
					p.position + Vector2(-cos_r * scale * 0.85, -sin_r * scale * 0.85),
				])
				draw_colored_polygon(pts, col)
			ParticleKind.DROPLET:
				var r: float = p.size * (1.0 - 0.3 * t)
				draw_circle(p.position, r, col)
				var tail: Vector2 = p.position - p.velocity.normalized() * (r * 1.9)
				draw_line(p.position, tail, Color(col.r, col.g, col.b, col.a * 0.65), maxf(1.0, r * 0.7))
			ParticleKind.SPARK:
				var len_px: float = p.size * (1.2 - 0.5 * t)
				var dir: Vector2 = p.velocity.normalized() if p.velocity.length_squared() > 1.0 else Vector2.RIGHT
				var perp: Vector2 = Vector2(-dir.y, dir.x)
				draw_line(p.position - dir * len_px, p.position + dir * len_px, col, 1.8)
				draw_line(p.position - perp * (len_px * 0.55), p.position + perp * (len_px * 0.55), col, 1.4)
			ParticleKind.RING:
				var radius: float = lerpf(p.size, p.end_size, t)
				draw_arc(p.position, radius, 0.0, TAU, 12, col, maxf(1.0, 2.5 * alpha))
			ParticleKind.STAR:
				var radius: float = lerpf(p.size, p.end_size, t)
				_draw_comic_star(p.position, radius, p.rotation, col)

	for b: BubbleData in _bubbles:
		var t: float = clampf(b.age / maxf(0.001, b.lifetime), 0.0, 1.0)
		var fade: float = 1.0 if t < 0.72 else (1.0 - (t - 0.72) / 0.28)
		var fill: Color = Color(b.color.r, b.color.g, b.color.b, b.color.a * fade)
		var rim: Color = Color(0.92, 0.99, 1.0, 0.82 * fade)
		draw_circle(b.position, b.radius, fill)
		draw_arc(b.position, b.radius, 0.0, TAU, 12, rim, 1.2)
		var spec_offset: Vector2 = Vector2(-b.radius * 0.34, -b.radius * 0.34)
		draw_circle(b.position + spec_offset, maxf(1.0, b.radius * 0.24), Color(1.0, 1.0, 1.0, 0.85 * fade))


func _draw_comic_star(center: Vector2, outer_r: float, rot: float, color: Color) -> void:
	var inner_r: float = outer_r * 0.36
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(8):
		var angle: float = rot + float(i) * (PI * 0.25)
		var r: float = outer_r if (i % 2 == 0) else inner_r
		pts.append(center + Vector2.from_angle(angle) * r)
	draw_colored_polygon(pts, color)
	draw_circle(center, inner_r * 0.65, Color(1.0, 1.0, 1.0, color.a))
