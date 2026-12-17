class_name EnemyVisual
extends Node2D

## Procedural retro-modern enemy rider with inflate, fly, parachute, landed, and defeated visuals.

var state_name: StringName = &"INFLATE"
var inflate_progress: float = 0.0
var facing_dir: float = 1.0
var anim_time: float = 0.0


func sync_from(other: EnemyVisual) -> void:
	state_name = other.state_name
	inflate_progress = other.inflate_progress
	facing_dir = other.facing_dir
	anim_time = other.anim_time
	queue_redraw()


func _process(delta: float) -> void:
	anim_time += delta
	queue_redraw()


func _draw() -> void:
	var body_color: Color = Color(0.32, 0.85, 0.45)
	var balloon_color: Color = Color(1.0, 0.62, 0.14)

	if state_name == &"INFLATE" or state_name == &"FLY":
		var scale_b: float = clampf(inflate_progress, 0.18, 1.0) if state_name == &"INFLATE" else 1.0
		var bob: float = sin(anim_time * 5.0) * 1.2 if state_name == &"FLY" else 0.0
		var b_pos: Vector2 = Vector2(0.0, -17.0 + bob)
		draw_line(Vector2(0.0, -7.0), b_pos + Vector2(0.0, 5.0 * scale_b), Color(0.9, 0.9, 0.95, 0.75), 1.0)
		draw_circle(b_pos, 7.0 * scale_b, balloon_color)
		draw_circle(b_pos + Vector2(-2.0 * scale_b, -2.0 * scale_b), 2.0 * scale_b, Color(1.0, 1.0, 1.0, 0.7))
	elif state_name == &"PARACHUTE":
		# Parachute canopy
		draw_line(Vector2(-5.0, -5.0), Vector2(-10.0, -16.0), Color(0.9, 0.9, 0.95), 1.0)
		draw_line(Vector2(5.0, -5.0), Vector2(10.0, -16.0), Color(0.9, 0.9, 0.95), 1.0)
		draw_arc(Vector2(0.0, -15.0), 11.0, PI, TAU, 10, Color(0.98, 0.35, 0.45), 4.0)
		draw_arc(Vector2(0.0, -15.0), 7.5, PI, TAU, 8, Color(0.98, 0.95, 0.85), 2.5)

	# Enemy body (playful mischievous bird-imp)
	draw_rect(Rect2(-5.0, -6.0, 10.0, 11.0), body_color)
	draw_rect(Rect2(-4.0, -10.0, 8.0, 5.0), body_color.lightened(0.12))
	var beak_x: float = 4.0 if facing_dir >= 0.0 else -7.0
	draw_rect(Rect2(beak_x, -8.0, 3.0, 2.0), Color(1.0, 0.85, 0.2))
	var eye_x: float = 1.5 if facing_dir >= 0.0 else -3.5
	draw_rect(Rect2(eye_x, -9.0, 2.0, 2.0), Color(0.1, 0.1, 0.15))
	draw_rect(Rect2(-5.0, 5.0, 4.0, 3.5), Color(0.95, 0.55, 0.15))
	draw_rect(Rect2(1.0, 5.0, 4.0, 3.5), Color(0.95, 0.55, 0.15))
