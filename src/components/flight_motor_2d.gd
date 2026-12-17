class_name FlightMotor2D
extends Node

## Pure kinematic arcade flight solver driven by FlightConfig.

@export var config: FlightConfig

var did_flap_this_step: bool = false
var _flap_cooldown_timer: float = 0.0


func reset_cooldown() -> void:
	_flap_cooldown_timer = 0.0
	did_flap_this_step = false


func step_with_cooldown(
	current_vel: Vector2,
	input_x: float,
	flap_requested: bool,
	is_on_floor: bool,
	balloon_count: int,
	delta: float
) -> Vector2:
	if config == null:
		return current_vel
	_flap_cooldown_timer = maxf(0.0, _flap_cooldown_timer - delta)
	var can_flap: bool = flap_requested and _flap_cooldown_timer <= 0.0 and balloon_count > 0
	did_flap_this_step = can_flap
	if can_flap:
		_flap_cooldown_timer = config.flap_cooldown_sec
	return step_velocity(current_vel, input_x, can_flap, is_on_floor, balloon_count, config, delta)


static func step_velocity(
	current_vel: Vector2,
	input_x: float,
	flap_pressed: bool,
	is_on_floor: bool,
	balloon_count: int,
	cfg: FlightConfig,
	delta: float
) -> Vector2:
	var vel: Vector2 = current_vel

	if balloon_count <= 0:
		vel.y = minf(vel.y + cfg.gravity_no_balloons * delta, cfg.terminal_fall_no_balloons)
		vel.x = move_toward(vel.x, 0.0, cfg.air_horizontal_drag * delta)
		return vel

	var use_two: bool = balloon_count >= 2
	var gravity: float = cfg.gravity_two_balloons if use_two else cfg.gravity_one_balloon
	var flap_impulse: float = cfg.flap_impulse_two_balloons if use_two else cfg.flap_impulse_one_balloon
	var max_up: float = cfg.max_upward_speed_two if use_two else cfg.max_upward_speed_one
	var term_fall: float = cfg.terminal_fall_two if use_two else cfg.terminal_fall_one
	var max_horiz: float = cfg.max_horizontal_speed_two if use_two else cfg.max_horizontal_speed_one

	if is_on_floor and not flap_pressed:
		if absf(input_x) > 0.01:
			var target_x: float = signf(input_x) * cfg.ground_walk_speed
			vel.x = move_toward(vel.x, target_x, cfg.ground_friction * delta)
		else:
			vel.x = move_toward(vel.x, 0.0, cfg.ground_friction * delta)
	else:
		if absf(input_x) > 0.01:
			vel.x += signf(input_x) * cfg.air_horizontal_accel * delta
			vel.x = clampf(vel.x, -max_horiz, max_horiz)
		else:
			vel.x = move_toward(vel.x, 0.0, cfg.air_horizontal_drag * delta)

	vel.y += gravity * delta
	if flap_pressed:
		vel.y += flap_impulse

	vel.y = clampf(vel.y, max_up, term_fall)
	return vel


static func compute_body_bounce(
	my_vel: Vector2,
	other_vel: Vector2,
	normal: Vector2,
	cfg: FlightConfig
) -> Vector2:
	var n: Vector2 = normal.normalized()
	if n.is_zero_approx():
		n = Vector2.UP
	var rel_vel: Vector2 = my_vel - other_vel
	var rel_along_n: float = rel_vel.dot(n)
	var bounced: Vector2 = my_vel
	if rel_along_n < 0.0:
		bounced = my_vel - (1.0 + cfg.body_bounce_restitution) * rel_along_n * n
	else:
		bounced = my_vel.bounce(n) * cfg.body_bounce_restitution
	var speed_along_n: float = bounced.dot(n)
	if speed_along_n < cfg.body_bounce_min_speed:
		bounced += n * (cfg.body_bounce_min_speed - speed_along_n)
	return bounced


static func compute_stomp_bounce(current_vel: Vector2, cfg: FlightConfig) -> Vector2:
	return Vector2(current_vel.x, minf(current_vel.y, cfg.stomp_bounce_impulse))
