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

@export_group("Enemy Flight AI")
@export var ai_attack_height_offset: float = 34.0
@export var ai_altitude_hysteresis: float = 14.0
@export var ai_ceiling_margin: float = 42.0
@export var ai_ceiling_flap_block_y: float = 32.0
@export var ai_water_safe_y: float = 294.0
@export var ai_water_emergency_fall_speed: float = 45.0
@export var ai_swoop_horizontal_range: float = 55.0
@export var ai_swoop_min_height_above: float = 12.0
@export var ai_swoop_max_height_above: float = 75.0
@export var ai_swoop_duration_sec: float = 0.55
@export var ai_swoop_cooldown_sec: float = 1.05
@export var ai_platform_evade_duration_sec: float = 0.65
@export var ai_horizontal_deadzone: float = 8.0
@export var ai_lead_time_sec: float = 0.0
