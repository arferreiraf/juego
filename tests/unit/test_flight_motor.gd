extends GutTest

var _cfg: FlightConfig


func before_each() -> void:
	_cfg = load("res://src/resources/presets/player_flight.tres") as FlightConfig


func test_gravity_scales_with_balloon_count() -> void:
	var dt: float = 0.1
	var v2: Vector2 = FlightMotor2D.step_velocity(Vector2.ZERO, 0.0, false, false, 2, _cfg, dt)
	var v1: Vector2 = FlightMotor2D.step_velocity(Vector2.ZERO, 0.0, false, false, 1, _cfg, dt)
	var v0: Vector2 = FlightMotor2D.step_velocity(Vector2.ZERO, 0.0, false, false, 0, _cfg, dt)
	assert_lt(v2.y, v1.y, "2 balloons should fall slower than 1 balloon")
	assert_lt(v1.y, v0.y, "1 balloon should fall slower than 0 balloons")


func test_flap_impulse_and_zero_balloon_lock() -> void:
	var dt: float = 1.0 / 60.0
	var v2: Vector2 = FlightMotor2D.step_velocity(Vector2.ZERO, 0.0, true, false, 2, _cfg, dt)
	var v1: Vector2 = FlightMotor2D.step_velocity(Vector2.ZERO, 0.0, true, false, 1, _cfg, dt)
	var v0: Vector2 = FlightMotor2D.step_velocity(Vector2.ZERO, 0.0, true, false, 0, _cfg, dt)
	assert_lt(v2.y, 0.0, "Flap with 2 balloons should move upward")
	assert_lt(v2.y, v1.y, "2 balloons flap should be stronger than 1 balloon")
	assert_gt(v0.y, 0.0, "0 balloons cannot flap and must fall")


func test_terminal_fall_and_upward_clamps() -> void:
	var dt: float = 0.5
	var fall_2: Vector2 = FlightMotor2D.step_velocity(Vector2(0.0, 500.0), 0.0, false, false, 2, _cfg, dt)
	var fall_1: Vector2 = FlightMotor2D.step_velocity(Vector2(0.0, 500.0), 0.0, false, false, 1, _cfg, dt)
	var up_2: Vector2 = FlightMotor2D.step_velocity(Vector2(0.0, -500.0), 0.0, true, false, 2, _cfg, dt)
	assert_almost_eq(fall_2.y, _cfg.terminal_fall_two, 0.01)
	assert_almost_eq(fall_1.y, _cfg.terminal_fall_one, 0.01)
	assert_almost_eq(up_2.y, _cfg.max_upward_speed_two, 0.01)


func test_horizontal_accel_drag_and_ground_friction() -> void:
	var dt: float = 0.1
	var accel: Vector2 = FlightMotor2D.step_velocity(Vector2.ZERO, 1.0, false, false, 2, _cfg, dt)
	assert_almost_eq(accel.x, _cfg.air_horizontal_accel * dt, 0.01)

	var drag: Vector2 = FlightMotor2D.step_velocity(Vector2(100.0, 0.0), 0.0, false, false, 2, _cfg, dt)
	assert_almost_eq(drag.x, 100.0 - _cfg.air_horizontal_drag * dt, 0.01)

	var capped: Vector2 = FlightMotor2D.step_velocity(Vector2(999.0, 0.0), 1.0, false, false, 2, _cfg, dt)
	assert_almost_eq(capped.x, _cfg.max_horizontal_speed_two, 0.01)

	var ground_stop: Vector2 = FlightMotor2D.step_velocity(Vector2(40.0, 0.0), 0.0, false, true, 2, _cfg, dt)
	assert_almost_eq(ground_stop.x, 0.0, 0.01)


func test_body_and_stomp_bounce() -> void:
	var bounced: Vector2 = FlightMotor2D.compute_body_bounce(Vector2(100.0, 0.0), Vector2(-100.0, 0.0), Vector2.LEFT, _cfg)
	assert_lt(bounced.x, -_cfg.body_bounce_min_speed + 0.01, "Elastic bounce should separate along normal")

	var stomp: Vector2 = FlightMotor2D.compute_stomp_bounce(Vector2(30.0, 120.0), _cfg)
	assert_almost_eq(stomp.y, _cfg.stomp_bounce_impulse, 0.01)
	assert_almost_eq(stomp.x, 30.0, 0.01)
