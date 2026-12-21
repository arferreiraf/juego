class_name Player
extends CharacterBody2D

## Kinematic arcade player with 2-1-0 balloon flight, screen wrap, and combat zones.

const FEET_MASK_ENEMIES_ONLY: int = 32
const FEET_MASK_WITH_FRIENDLY_POP: int = 36 # enemy_balloons (32) | player_balloons (4)

@export var player_index: int = 1 : set = _set_player_index
@export var friendly_fire_pop: bool = true : set = set_friendly_fire_pop
@export var flight_config: FlightConfig
@export var invulnerability_duration: float = 2.0

var player_id: int:
	get:
		return player_index
	set(value):
		player_index = value

var balloon_count: int = 2
var is_dead: bool = false
var is_invulnerable: bool = false
var _invuln_timer: float = 0.0
var _flap_tween: Tween

@onready var _flight_motor: FlightMotor2D = $FlightMotor2D as FlightMotor2D
@onready var _screen_wrap: ScreenWrap2D = $ScreenWrap2D as ScreenWrap2D
@onready var _hurtbox: BalloonHurtbox = $BalloonHurtbox as BalloonHurtbox
@onready var _feet: FeetHitbox = $FeetHitbox as FeetHitbox
@onready var _visual: PlayerVisual = $Visual as PlayerVisual
@onready var _mirror_visual: PlayerVisual = $MirrorVisual as PlayerVisual


func _set_player_index(value: int) -> void:
	player_index = clampi(value, 1, 2)
	if _visual != null:
		_visual.player_index = player_index
		_visual.queue_redraw()
	if _mirror_visual != null:
		_mirror_visual.player_index = player_index
		_mirror_visual.queue_redraw()


func get_input_prefix() -> String:
	return "p1_" if player_index == 1 else "p2_"


func set_friendly_fire_pop(enabled: bool) -> void:
	friendly_fire_pop = enabled
	_apply_friendly_fire_mask()


func _apply_friendly_fire_mask() -> void:
	if _feet == null:
		return
	var target_mask: int = FEET_MASK_WITH_FRIENDLY_POP if friendly_fire_pop else FEET_MASK_ENEMIES_ONLY
	_feet.set_deferred("collision_mask", target_mask)


func can_pop_target(target_owner: Node) -> bool:
	if target_owner == null or target_owner == self:
		return false
	if target_owner is Player:
		var other_player: Player = target_owner as Player
		return friendly_fire_pop and other_player.friendly_fire_pop
	return true


func can_be_popped_by(attacker: Node) -> bool:
	if attacker == self:
		return false
	if attacker is Player:
		var other_player: Player = attacker as Player
		return friendly_fire_pop and other_player.friendly_fire_pop
	return true


func _ready() -> void:
	if flight_config == null:
		flight_config = load("res://src/resources/presets/player_flight.tres") as FlightConfig
	_flight_motor.config = flight_config
	_feet.flight_config = flight_config

	_visual.player_index = player_index
	_mirror_visual.player_index = player_index
	_mirror_visual.visible = false
	_mirror_visual.set_process(false)
	_apply_friendly_fire_mask()

	_hurtbox.max_balloons = 2
	_hurtbox.reset_balloons(2)
	_hurtbox.popped.connect(_on_balloon_popped)
	_feet.balloon_stomped.connect(_on_balloon_stomped)
	if not EventBus.enemy_defeated.is_connected(_on_enemy_defeated):
		EventBus.enemy_defeated.connect(_on_enemy_defeated)
	reset_for_spawn(global_position, true)


func _exit_tree() -> void:
	if EventBus.enemy_defeated.is_connected(_on_enemy_defeated):
		EventBus.enemy_defeated.disconnect(_on_enemy_defeated)


func reset_for_spawn(spawn_pos: Vector2, grant_invuln: bool = true) -> void:
	global_position = spawn_pos
	velocity = Vector2.ZERO
	balloon_count = 2
	is_dead = false
	collision_layer = 2
	collision_mask = 19
	_hurtbox.reset_balloons(2)
	_hurtbox.set_vulnerable(not grant_invuln)
	_feet.set_active(true)
	_apply_friendly_fire_mask()
	_flight_motor.reset_cooldown()
	_visual.flap_timer = 0.0
	_visual.victory_timer = 0.0
	_visual.velocity = Vector2.ZERO
	_visual.balloon_count = 2
	_visual.scale = Vector2.ONE
	_visual.update_expression()
	if grant_invuln:
		is_invulnerable = true
		_invuln_timer = invulnerability_duration
	else:
		is_invulnerable = false
		_invuln_timer = 0.0
	_visual.is_invulnerable = is_invulnerable


func _physics_process(delta: float) -> void:
	if is_dead:
		return

	if is_invulnerable:
		_invuln_timer -= delta
		if _invuln_timer <= 0.0:
			is_invulnerable = false
			_visual.is_invulnerable = false
			if balloon_count > 0:
				_hurtbox.set_vulnerable(true)

	var prefix: String = get_input_prefix()
	var input_x: float = 0.0
	var flap_pressed: bool = false
	if balloon_count > 0:
		input_x = Input.get_axis(prefix + "left", prefix + "right")
		flap_pressed = Input.is_action_pressed(prefix + "flap")

	if absf(input_x) > 0.05:
		_visual.facing_dir = signf(input_x)

	velocity = _flight_motor.step_with_cooldown(
		velocity,
		input_x,
		flap_pressed,
		is_on_floor(),
		balloon_count,
		delta
	)

	if _flight_motor.did_flap_this_step:
		_play_flap_squash()
		if EventBus.has_signal("entity_flapped"):
			EventBus.emit_signal("entity_flapped", self, global_position)

	move_and_slide()
	_handle_slide_collisions()

	_visual.velocity = velocity
	_visual.balloon_count = balloon_count
	_screen_wrap.update_wrap(self, _visual, _mirror_visual)

	if global_position.y > 385.0:
		die("fell_out_of_arena")


func _handle_slide_collisions() -> void:
	if balloon_count <= 0:
		return
	var bounced_bodies: Array[Object] = []
	for i: int in get_slide_collision_count():
		var col: KinematicCollision2D = get_slide_collision(i)
		var collider: Object = col.get_collider()
		if collider == null:
			continue
		if collider.has_method("on_player_body_contact"):
			var handled: bool = bool(collider.call("on_player_body_contact", self, col.get_normal()))
			if handled:
				continue
		if collider is CharacterBody2D:
			var other_body: CharacterBody2D = collider as CharacterBody2D
			velocity = FlightMotor2D.compute_body_bounce(
				velocity,
				other_body.velocity,
				col.get_normal(),
				flight_config
			)
			if not bounced_bodies.has(other_body):
				bounced_bodies.append(other_body)
				if EventBus.has_signal("body_bounced"):
					EventBus.emit_signal("body_bounced", self, other_body, global_position)


func on_water_entered() -> void:
	die("water")


func die(cause: String) -> void:
	if is_dead:
		return
	is_dead = true
	balloon_count = 0
	_visual.balloon_count = 0
	_visual.velocity = velocity
	set_deferred("collision_mask", 0)
	_hurtbox.set_vulnerable(false)
	_feet.set_active(false)
	EventBus.player_died.emit(self, cause)


func _on_balloon_popped(attacker: Node, remaining: int) -> void:
	if attacker != null and not can_be_popped_by(attacker):
		_hurtbox.reset_balloons(balloon_count)
		return
	balloon_count = remaining
	_visual.balloon_count = remaining
	if remaining <= 0:
		set_deferred("collision_mask", 0)
		_hurtbox.set_vulnerable(false)
		_feet.set_active(false)


func _on_balloon_stomped(_hurtbox_hit: BalloonHurtbox, bounce_vel: Vector2) -> void:
	velocity = bounce_vel
	if not is_dead and balloon_count > 0:
		_visual.trigger_victory(0.6)


func _on_enemy_defeated(_enemy: Node, attacker: Node, _points: int) -> void:
	if attacker == self and not is_dead and balloon_count > 0:
		_visual.trigger_victory(0.6)


func _play_flap_squash() -> void:
	_visual.trigger_flap(0.16)
	if _flap_tween != null and _flap_tween.is_valid():
		_flap_tween.kill()
	_visual.scale = Vector2(1.18, 0.84)
	_flap_tween = create_tween()
	_flap_tween.tween_property(_visual, "scale", Vector2.ONE, 0.12)
