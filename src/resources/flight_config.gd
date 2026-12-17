class_name FlightConfig
extends Resource

## Decoupled tuning parameters for arcade flight, bounce, and enemy state timings.

@export_group("Gravity & Terminal Fall")
@export var gravity_two_balloons: float = 180.0
@export var gravity_one_balloon: float = 260.0
@export var gravity_no_balloons: float = 680.0
@export var terminal_fall_two: float = 165.0
@export var terminal_fall_one: float = 220.0
@export var terminal_fall_no_balloons: float = 360.0

@export_group("Flap & Vertical Limits")
@export var flap_impulse_two_balloons: float = -115.0
@export var flap_impulse_one_balloon: float = -90.0
@export var max_upward_speed_two: float = -195.0
@export var max_upward_speed_one: float = -155.0
@export var flap_cooldown_sec: float = 0.10

@export_group("Horizontal Air & Ground")
@export var air_horizontal_accel: float = 280.0
@export var air_horizontal_drag: float = 45.0
@export var max_horizontal_speed_two: float = 145.0
@export var max_horizontal_speed_one: float = 120.0
@export var ground_walk_speed: float = 110.0
@export var ground_friction: float = 520.0

@export_group("Bounces")
@export var body_bounce_restitution: float = 0.85
@export var body_bounce_min_speed: float = 130.0
@export var stomp_bounce_impulse: float = -140.0

@export_group("Enemy & Parachute Timings")
@export var inflate_duration_sec: float = 1.6
@export var landed_reinflate_delay_sec: float = 3.0
@export var parachute_fall_speed: float = 48.0
@export var parachute_sway_speed: float = 3.2
@export var parachute_sway_amplitude: float = 36.0
@export var ai_flap_interval_sec: float = 0.42
