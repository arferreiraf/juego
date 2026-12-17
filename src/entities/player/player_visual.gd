class_name PlayerVisual
extends Node2D

## Procedural retro-modern aviator + 2 balloons with bobbing and flap animation.

@export var player_index: int = 1

var balloon_count: int = 2
var facing_dir: float = 1.0
var flap_timer: float = 0.0
var anim_time: float = 0.0
var is_invulnerable: bool = false


func sync_from(other: PlayerVisual) -> void:
	player_index = other.player_index
	balloon_count = other.balloon_count
	facing_dir = other.facing_dir
	flap_timer = other.flap_timer
	anim_time = other.anim_time
	is_invulnerable = other.is_invulnerable
	queue_redraw()


func _process(delta: float) -> void:
	anim_time += delta
	if flap_timer > 0.0:
		flap_timer = maxf(0.0, flap_timer - delta)
	queue_redraw()


func _draw() -> void:
	if is_invulnerable and fmod(anim_time * 14.0, 1.0) > 0.55:
		return

	var primary_balloon: Color = Color(0.98, 0.28, 0.34) if player_index == 1 else Color(0.22, 0.45, 0.98)
	var suit_color: Color = Color(0.20, 0.65, 0.95) if player_index == 1 else Color(0.95, 0.55, 0.18)

	# Balloons
	if balloon_count >= 1:
		var bob1: float = sin(anim_time * 4.5) * 1.4
		var b1_pos: Vector2 = Vector2(-5.5, -18.0 + bob1) if balloon_count == 2 else Vector2(0.0, -19.0 + bob1)
		_draw_balloon(b1_pos, primary_balloon)
	if balloon_count >= 2:
		var bob2: float = sin(anim_time * 4.5 + 1.4) * 1.4
		var b2_pos: Vector2 = Vector2(5.5, -18.0 + bob2)
		_draw_balloon(b2_pos, primary_balloon.lightened(0.08))

	# Body / Aviator
	var body_rect: Rect2 = Rect2(-5.0, -6.0, 10.0, 11.0)
	draw_rect(body_rect, suit_color)
	draw_rect(Rect2(-4.0, -10.0, 8.0, 6.0), Color(0.98, 0.84, 0.70))
	# Helmet & goggles
	draw_rect(Rect2(-5.0, -11.0, 10.0, 4.0), Color(0.95, 0.92, 0.80))
	var eye_x: float = 1.5 if facing_dir >= 0.0 else -3.5
	draw_rect(Rect2(eye_x, -9.0, 2.5, 2.0), Color(0.12, 0.14, 0.22))

	# Flapping arms
	var arm_y: float = -4.0 if flap_timer > 0.0 else 0.0
	draw_line(Vector2(-5.0, -2.0), Vector2(-9.0, arm_y), Color(0.98, 0.84, 0.70), 2.0)
	draw_line(Vector2(5.0, -2.0), Vector2(9.0, arm_y), Color(0.98, 0.84, 0.70), 2.0)

	# Feet
	draw_rect(Rect2(-5.0, 5.0, 4.0, 4.0), Color(0.32, 0.20, 0.12))
	draw_rect(Rect2(1.0, 5.0, 4.0, 4.0), Color(0.32, 0.20, 0.12))


func _draw_balloon(center: Vector2, color: Color) -> void:
	draw_line(Vector2(0.0, -7.0), center + Vector2(0.0, 6.0), Color(0.85, 0.88, 0.95, 0.8), 1.0)
	draw_circle(center, 6.5, color)
	draw_circle(center + Vector2(-2.0, -2.2), 1.8, Color(1.0, 1.0, 1.0, 0.75))
