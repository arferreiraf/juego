class_name Enemy
extends CharacterBody2D

## Enemy CharacterBody2D with explicit FSM: INFLATE -> FLY -> PARACHUTE -> LANDED -> DEFEATED.

enum State { INFLATE, FLY, PARACHUTE, LANDED, DEFEATED }

const POINTS_GROUND_OR_INFLATE: int = 500
const POINTS_PARACHUTE_KICK: int = 750

@export var flight_config: FlightConfig
@export_range(1, 3) var tier: int = 1

var current_state: State = State.INFLATE
var _state_timer: float = 0.0
var _ai_flap_timer: float = 0.0
var _sway_time: float = 0.0
var _swoop_timer: float = 0.0
var _swoop_cooldown: float = 0.0
var _evade_timer: float = 0.0
var _evade_dir: float = 0.0
var _platform_block_count: int = 0
var _platform_block_reset_timer: float = 0.0

@onready var _flight_motor: FlightMotor2D = $FlightMotor2D as FlightMotor2D
@onready var _screen_wrap: ScreenWrap2D = $ScreenWrap2D as ScreenWrap2D
@onready var _hurtbox: BalloonHurtbox = $BalloonHurtbox as BalloonHurtbox
@onready var _feet: FeetHitbox = $FeetHitbox as FeetHitbox
@onready var _visual: EnemyVisual = $Visual as EnemyVisual
@onready var _mirror_visual: EnemyVisual = $MirrorVisual as EnemyVisual


func _ready() -> void:
	if flight_config == null:
		flight_config = load("res://src/resources/presets/enemy_tier1.tres") as FlightConfig
	tier = clampi(tier, 1, 3)
	_flight_motor.config = flight_config
	_feet.flight_config = flight_config
	_visual.tier = tier
	_mirror_visual.tier = tier
	_mirror_visual.visible = false
	_mirror_visual.set_process(false)

	_hurtbox.max_balloons = 1
	_hurtbox.popped.connect(_on_balloon_popped)
	_feet.balloon_stomped.connect(_on_balloon_stomped)
	_enter_state(State.INFLATE)


func configure_tier(new_tier: int, new_config: FlightConfig = null) -> void:
	tier = clampi(new_tier, 1, 3)
	if new_config != null:
		flight_config = new_config
	if is_node_ready():
		if _visual != null:
			_visual.tier = tier
		if _mirror_visual != null:
			_mirror_visual.tier = tier
		if new_config != null:
			if _flight_motor != null:
				_flight_motor.config = flight_config
			if _feet != null:
				_feet.flight_config = flight_config


func get_state_name(s: State = current_state) -> StringName:
	match s:
		State.INFLATE:
			return &"INFLATE"
		State.FLY:
			return &"FLY"
		State.PARACHUTE:
			return &"PARACHUTE"
		State.LANDED:
			return &"LANDED"
		State.DEFEATED:
			return &"DEFEATED"
	return &"INFLATE"


func _enter_state(next_state: State) -> void:
	var old_name: StringName = get_state_name(current_state)
	var new_name: StringName = get_state_name(next_state)
	current_state = next_state
	_state_timer = 0.0
	_visual.state_name = new_name
	if next_state != State.DEFEATED:
		_visual.rotation = 0.0

	match next_state:
		State.INFLATE:
			set_deferred("collision_layer", 16)
			set_deferred("collision_mask", 19)
			_hurtbox.reset_balloons(1)
			_hurtbox.set_vulnerable(false)
			_feet.set_active(false)
			_visual.inflate_progress = 0.1
		State.FLY:
			set_deferred("collision_layer", 16)
			set_deferred("collision_mask", 19)
			_hurtbox.reset_balloons(1)
			_hurtbox.set_vulnerable(true)
			_feet.set_active(true)
			_ai_flap_timer = 0.15
			_swoop_timer = 0.0
			_swoop_cooldown = 0.0
			_evade_timer = 0.0
			_evade_dir = 0.0
			_platform_block_count = 0
			_platform_block_reset_timer = 0.0
		State.PARACHUTE:
			set_deferred("collision_layer", 16)
			set_deferred("collision_mask", 19)
			_hurtbox.set_vulnerable(false)
			_feet.set_active(false)
			_sway_time = 0.0
		State.LANDED:
			set_deferred("collision_layer", 16)
			set_deferred("collision_mask", 19)
			_hurtbox.set_vulnerable(false)
			_feet.set_active(false)
			velocity = Vector2.ZERO
		State.DEFEATED:
			set_deferred("collision_layer", 0)
			set_deferred("collision_mask", 0)
			_hurtbox.set_vulnerable(false)
			_feet.set_active(false)
			velocity = Vector2(velocity.x * 0.4, -75.0)

	if old_name != new_name:
		EventBus.enemy_state_changed.emit(self, old_name, new_name)


func _physics_process(delta: float) -> void:
	_state_timer += delta

	match current_state:
		State.INFLATE:
			velocity = _flight_motor.step_with_cooldown(velocity, 0.0, false, is_on_floor(), 0, delta)
			var dur: float = maxf(0.1, flight_config.inflate_duration_sec)
			_visual.inflate_progress = clampf(_state_timer / dur, 0.1, 1.0)
			if _state_timer >= dur:
				_enter_state(State.FLY)
		State.FLY:
			_process_fly_ai(delta)
		State.PARACHUTE:
			_sway_time += delta
			velocity.y = flight_config.parachute_fall_speed
			velocity.x = sin(_sway_time * flight_config.parachute_sway_speed) * flight_config.parachute_sway_amplitude
		State.LANDED:
			velocity = _flight_motor.step_with_cooldown(velocity, 0.0, false, is_on_floor(), 0, delta)
			if _state_timer >= flight_config.landed_reinflate_delay_sec:
				_enter_state(State.INFLATE)
		State.DEFEATED:
			velocity.y = minf(velocity.y + flight_config.gravity_no_balloons * delta, flight_config.terminal_fall_no_balloons)
			_visual.rotation += 8.0 * delta

	move_and_slide()

	if current_state == State.PARACHUTE and is_on_floor():
		_enter_state(State.LANDED)
	elif current_state == State.FLY:
		_handle_fly_collisions()

	_visual.velocity = velocity
	_screen_wrap.update_wrap(self, _visual, _mirror_visual)

	if global_position.y > 410.0:
		if current_state != State.DEFEATED:
			defeat(null, POINTS_GROUND_OR_INFLATE)
		queue_free()


func is_swooping() -> bool:
	return _swoop_timer > 0.0


func is_evading_platform() -> bool:
	return _evade_timer > 0.0


static func compute_wrapped_delta_x(from_x: float, to_x: float, arena_width: float = 640.0) -> float:
	if arena_width <= 0.0:
		return to_x - from_x
	var half_w: float = arena_width * 0.5
	return fposmod(to_x - from_x + half_w, arena_width) - half_w


static func compute_target_y(player_y: float, cfg: FlightConfig) -> float:
	return clampf(player_y - cfg.ai_attack_height_offset, cfg.ai_ceiling_margin, cfg.ai_water_safe_y)


func _process_fly_ai(delta: float) -> void:
	var arena_w: float = _screen_wrap.arena_width if _screen_wrap != null else 640.0
	var target: Node2D = _find_nearest_player()
	var input_x: float = 0.0
	var want_flap: bool = false

	_ai_flap_timer = maxf(0.0, _ai_flap_timer - delta)
	_swoop_timer = maxf(0.0, _swoop_timer - delta)
	_swoop_cooldown = maxf(0.0, _swoop_cooldown - delta)
	_evade_timer = maxf(0.0, _evade_timer - delta)
	if _platform_block_reset_timer > 0.0:
		_platform_block_reset_timer = maxf(0.0, _platform_block_reset_timer - delta)
		if _platform_block_reset_timer <= 0.0:
			_platform_block_count = 0

	var raw_dx: float = 0.0
	var lead_dx: float = 0.0
	var target_y: float = clampf(160.0, flight_config.ai_ceiling_margin, flight_config.ai_water_safe_y)

	if target != null:
		raw_dx = compute_wrapped_delta_x(global_position.x, target.global_position.x, arena_w)
		var lead_x: float = target.global_position.x
		if flight_config.ai_lead_time_sec > 0.0 and target is CharacterBody2D:
			var target_body: CharacterBody2D = target as CharacterBody2D
			lead_x = ScreenWrap2D.wrap_x(lead_x + target_body.velocity.x * flight_config.ai_lead_time_sec, arena_w)
		lead_dx = compute_wrapped_delta_x(global_position.x, lead_x, arena_w)
		target_y = compute_target_y(target.global_position.y, flight_config)

		var height_above: float = target.global_position.y - global_position.y
		if (
			_swoop_timer <= 0.0
			and _swoop_cooldown <= 0.0
			and _evade_timer <= 0.0
			and absf(raw_dx) < flight_config.ai_swoop_horizontal_range
			and height_above >= flight_config.ai_swoop_min_height_above
			and height_above <= flight_config.ai_swoop_max_height_above
			and global_position.y < flight_config.ai_water_safe_y - 16.0
		):
			_swoop_timer = flight_config.ai_swoop_duration_sec
			_swoop_cooldown = flight_config.ai_swoop_duration_sec + flight_config.ai_swoop_cooldown_sec
		elif _swoop_timer > 0.0 and (height_above < -4.0 or global_position.y >= flight_config.ai_water_safe_y - 8.0):
			_swoop_timer = 0.0

	if _evade_timer > 0.0 and absf(_evade_dir) > 0.01:
		input_x = signf(_evade_dir)
		_visual.facing_dir = input_x
	elif target != null:
		var steer_dx: float = raw_dx if _swoop_timer > 0.0 else lead_dx
		var deadzone: float = flight_config.ai_horizontal_deadzone * (0.5 if _swoop_timer > 0.0 else 1.0)
		if absf(steer_dx) > deadzone:
			input_x = signf(steer_dx)
			_visual.facing_dir = input_x

	# Vertical flap decision: never blindly camp near the ceiling, protect water floor, swoop cleanly.
	if global_position.y < flight_config.ai_ceiling_flap_block_y or is_on_ceiling():
		want_flap = false
		velocity.y = maxf(velocity.y, 0.0)
	elif (
		global_position.y >= flight_config.ai_water_safe_y
		or (global_position.y >= flight_config.ai_water_safe_y - 24.0 and velocity.y > flight_config.ai_water_emergency_fall_speed)
	):
		_swoop_timer = 0.0
		if _ai_flap_timer <= 0.0:
			want_flap = true
			_ai_flap_timer = flight_config.flap_cooldown_sec
	elif _swoop_timer > 0.0:
		want_flap = false
	elif _evade_timer > 0.0 and target != null and target.global_position.y > global_position.y + 12.0:
		want_flap = false
	else:
		var upper_bound: float = target_y - flight_config.ai_altitude_hysteresis
		var lower_bound: float = target_y + flight_config.ai_altitude_hysteresis
		if global_position.y < upper_bound:
			want_flap = false
		elif global_position.y > lower_bound:
			if _ai_flap_timer <= 0.0 and (velocity.y > -45.0 or global_position.y > lower_bound + 28.0):
				want_flap = true
				_ai_flap_timer = flight_config.ai_flap_interval_sec
		else:
			if velocity.y > 60.0 and _ai_flap_timer <= 0.0:
				want_flap = true
				_ai_flap_timer = flight_config.ai_flap_interval_sec

	velocity = _flight_motor.step_with_cooldown(velocity, input_x, want_flap, is_on_floor(), 1, delta)
	if _flight_motor.did_flap_this_step:
		_visual.flap_timer = 0.16


func _handle_fly_collisions() -> void:
	var bounced_bodies: Array[Object] = []
	var target: Node2D = _find_nearest_player()
	var arena_w: float = _screen_wrap.arena_width if _screen_wrap != null else 640.0

	for i: int in get_slide_collision_count():
		var col: KinematicCollision2D = get_slide_collision(i)
		var collider: Object = col.get_collider()
		var normal: Vector2 = col.get_normal()
		if collider is CharacterBody2D:
			var other: CharacterBody2D = collider as CharacterBody2D
			velocity = FlightMotor2D.compute_body_bounce(velocity, other.velocity, normal, flight_config)
			if not bounced_bodies.has(other):
				bounced_bodies.append(other)
				if EventBus.has_signal("body_bounced"):
					EventBus.emit_signal("body_bounced", self, other, global_position)
		elif collider is StaticBody2D:
			if normal.y > 0.7 and global_position.y < flight_config.ai_ceiling_flap_block_y + 12.0:
				velocity.y = maxf(velocity.y, 12.0)
			elif target != null:
				var blocked_above: bool = normal.y < -0.7 and target.global_position.y > global_position.y + 16.0
				var blocked_below: bool = normal.y > 0.7 and global_position.y >= flight_config.ai_ceiling_flap_block_y + 12.0 and target.global_position.y < global_position.y - 16.0
				if blocked_above or blocked_below:
					_platform_block_count += 1
					_platform_block_reset_timer = 0.8
					if _platform_block_count >= 2 and _evade_timer <= 0.0:
						_evade_dir = _choose_platform_evade_dir(collider as StaticBody2D, arena_w)
						_evade_timer = flight_config.ai_platform_evade_duration_sec
						_platform_block_count = 0


func _choose_platform_evade_dir(platform: StaticBody2D, arena_width: float) -> float:
	for child: Node in platform.get_children():
		if child is CollisionShape2D:
			var shape_node: CollisionShape2D = child as CollisionShape2D
			if shape_node.shape is RectangleShape2D:
				var rect_shape: RectangleShape2D = shape_node.shape as RectangleShape2D
				var center_x: float = shape_node.global_position.x
				var half_w: float = rect_shape.size.x * 0.5
				var left_edge: float = center_x - half_w
				var right_edge: float = center_x + half_w
				var dist_left: float = absf(global_position.x - left_edge)
				var dist_right: float = absf(right_edge - global_position.x)
				if left_edge < 8.0:
					return 1.0
				if right_edge > arena_width - 8.0:
					return -1.0
				return -1.0 if dist_left < dist_right else 1.0
	return 1.0 if global_position.x < arena_width * 0.5 else -1.0


func _find_nearest_player() -> Node2D:
	if not is_inside_tree():
		return null
	var arena_w: float = _screen_wrap.arena_width if _screen_wrap != null else 640.0
	var players: Array[Node] = get_tree().get_nodes_in_group("players")
	var best: Node2D = null
	var best_dist: float = INF
	for n: Node in players:
		if n is Node2D:
			if n is Player and (n as Player).is_dead:
				continue
			var p: Node2D = n as Node2D
			var dx: float = compute_wrapped_delta_x(global_position.x, p.global_position.x, arena_w)
			var dy: float = p.global_position.y - global_position.y
			var d: float = dx * dx + dy * dy
			if d < best_dist:
				best_dist = d
				best = p
	return best


func on_player_body_contact(player: Node, _normal: Vector2) -> bool:
	if current_state == State.PARACHUTE:
		defeat(player, POINTS_PARACHUTE_KICK)
		return true
	if current_state == State.INFLATE or current_state == State.LANDED:
		defeat(player, POINTS_GROUND_OR_INFLATE)
		return true
	return false


func on_water_entered() -> void:
	var pts: int = POINTS_PARACHUTE_KICK if current_state == State.PARACHUTE else POINTS_GROUND_OR_INFLATE
	defeat(null, pts)


func defeat(attacker: Node, points: int = POINTS_GROUND_OR_INFLATE) -> void:
	if current_state == State.DEFEATED:
		return
	_enter_state(State.DEFEATED)
	EventBus.enemy_defeated.emit(self, attacker, points)


func _on_balloon_popped(_attacker: Node, remaining: int) -> void:
	if remaining <= 0 and current_state == State.FLY:
		_enter_state(State.PARACHUTE)


func _on_balloon_stomped(_hurtbox_hit: BalloonHurtbox, bounce_vel: Vector2) -> void:
	velocity = bounce_vel
