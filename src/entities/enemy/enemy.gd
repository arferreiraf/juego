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


func _process_fly_ai(delta: float) -> void:
	var target: Node2D = _find_nearest_player()
	var input_x: float = 0.0
	var want_flap: bool = false

	_ai_flap_timer -= delta
	if target != null:
		var dx: float = target.global_position.x - global_position.x
		if absf(dx) > 320.0:
			dx = -signf(dx) * (640.0 - absf(dx))
		if absf(dx) > 8.0:
			input_x = signf(dx)
			_visual.facing_dir = input_x
		var desired_y: float = target.global_position.y - 26.0
		if _ai_flap_timer <= 0.0 and (global_position.y > desired_y or velocity.y > 35.0):
			want_flap = true
			_ai_flap_timer = flight_config.ai_flap_interval_sec
	elif _ai_flap_timer <= 0.0 and (global_position.y > 160.0 or velocity.y > 20.0):
		want_flap = true
		_ai_flap_timer = flight_config.ai_flap_interval_sec

	velocity = _flight_motor.step_with_cooldown(velocity, input_x, want_flap, is_on_floor(), 1, delta)
	if _flight_motor.did_flap_this_step:
		_visual.flap_timer = 0.16


func _handle_fly_collisions() -> void:
	var bounced_bodies: Array[Object] = []
	for i: int in get_slide_collision_count():
		var col: KinematicCollision2D = get_slide_collision(i)
		var collider: Object = col.get_collider()
		if collider is CharacterBody2D:
			var other: CharacterBody2D = collider as CharacterBody2D
			velocity = FlightMotor2D.compute_body_bounce(velocity, other.velocity, col.get_normal(), flight_config)
			if not bounced_bodies.has(other):
				bounced_bodies.append(other)
				if EventBus.has_signal("body_bounced"):
					EventBus.emit_signal("body_bounced", self, other, global_position)


func _find_nearest_player() -> Node2D:
	if not is_inside_tree():
		return null
	var players: Array[Node] = get_tree().get_nodes_in_group("players")
	var best: Node2D = null
	var best_dist: float = INF
	for n: Node in players:
		if n is Node2D:
			var p: Node2D = n as Node2D
			var d: float = global_position.distance_squared_to(p.global_position)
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
