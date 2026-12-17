class_name PlayerVisual
extends Node2D

## Procedural retro-modern aviator with dynamic scarf, flapping arms, boots,
## 5 facial expressions, and glossy balloons via BalloonVisual2D.

enum FaceExpression { HAPPY, EFFORT, NERVOUS, VICTORY, PANIC }

const P1_BALLOON_COLOR: Color = Color("#FA4757")
const P1_HELMET_COLOR: Color = Color("#FA4757")
const P1_SCARF_COLOR: Color = Color("#FFD93D")
const P1_SUIT_COLOR: Color = Color("#2563EB")

const P2_BALLOON_COLOR: Color = Color("#26B8FF")
const P2_HELMET_COLOR: Color = Color("#26B8FF")
const P2_SCARF_COLOR: Color = Color("#7CFF5B")
const P2_SUIT_COLOR: Color = Color("#5B3FD1")

@export var player_index: int = 1

var balloon_count: int = 2 : set = _set_balloon_count
var facing_dir: float = 1.0
var flap_timer: float = 0.0 : set = _set_flap_timer
var victory_timer: float = 0.0 : set = _set_victory_timer
var anim_time: float = 0.0
var is_invulnerable: bool = false
var velocity: Vector2 = Vector2.ZERO
var scarf_sway: Vector2 = Vector2(-6.0, 1.5)
var current_expression: FaceExpression = FaceExpression.HAPPY


func _set_balloon_count(value: int) -> void:
	balloon_count = value
	update_expression()


func _set_flap_timer(value: float) -> void:
	flap_timer = maxf(0.0, value)
	update_expression()


func _set_victory_timer(value: float) -> void:
	victory_timer = maxf(0.0, value)
	update_expression()


func trigger_flap(duration: float = 0.16) -> void:
	flap_timer = maxf(flap_timer, duration)


func trigger_victory(duration: float = 0.6) -> void:
	if balloon_count <= 0:
		return
	victory_timer = maxf(victory_timer, duration)


func update_expression() -> void:
	if balloon_count <= 0:
		current_expression = FaceExpression.PANIC
	elif victory_timer > 0.0:
		current_expression = FaceExpression.VICTORY
	elif flap_timer > 0.0:
		current_expression = FaceExpression.EFFORT
	elif balloon_count == 1:
		current_expression = FaceExpression.NERVOUS
	else:
		current_expression = FaceExpression.HAPPY


func get_balloon_color() -> Color:
	return P1_BALLOON_COLOR if player_index == 1 else P2_BALLOON_COLOR


func get_helmet_color() -> Color:
	return P1_HELMET_COLOR if player_index == 1 else P2_HELMET_COLOR


func get_scarf_color() -> Color:
	return P1_SCARF_COLOR if player_index == 1 else P2_SCARF_COLOR


func get_suit_color() -> Color:
	return P1_SUIT_COLOR if player_index == 1 else P2_SUIT_COLOR


func get_badge_text() -> String:
	return "P1" if player_index == 1 else "P2"


func sync_from(other: PlayerVisual) -> void:
	player_index = other.player_index
	balloon_count = other.balloon_count
	facing_dir = other.facing_dir
	flap_timer = other.flap_timer
	victory_timer = other.victory_timer
	anim_time = other.anim_time
	is_invulnerable = other.is_invulnerable
	velocity = other.velocity
	scarf_sway = other.scarf_sway
	current_expression = other.current_expression
	queue_redraw()


func _process(delta: float) -> void:
	anim_time += delta
	if flap_timer > 0.0:
		flap_timer = maxf(0.0, flap_timer - delta)
	if victory_timer > 0.0:
		victory_timer = maxf(0.0, victory_timer - delta)
	_update_scarf_sway(delta)
	update_expression()
	queue_redraw()


func _update_scarf_sway(delta: float) -> void:
	var dir_sign: float = 1.0 if facing_dir >= 0.0 else -1.0
	var idle_x: float = -dir_sign * 6.5
	var target_x: float = clampf(idle_x - velocity.x * 0.075, -13.0, 13.0)
	var target_y: float = clampf(1.5 - velocity.y * 0.05, -7.5, 8.0)
	var target: Vector2 = Vector2(target_x, target_y)
	var blend: float = clampf(delta * 12.0, 0.0, 1.0)
	scarf_sway = scarf_sway.lerp(target, blend)


func _draw() -> void:
	if is_invulnerable and fmod(anim_time * 14.0, 1.0) > 0.55:
		return

	var dir: float = 1.0 if facing_dir >= 0.0 else -1.0
	var primary_balloon: Color = get_balloon_color()
	var suit_color: Color = get_suit_color()
	var suit_dark: Color = suit_color.darkened(0.32)
	var scarf_color: Color = get_scarf_color()
	var helmet_color: Color = get_helmet_color()
	var helmet_trim: Color = Color(0.98, 0.94, 0.82)
	var goggle_lens: Color = Color(0.98, 0.92, 0.45) if player_index == 1 else Color(0.68, 1.0, 0.72)
	var skin_color: Color = Color(0.98, 0.83, 0.68)
	var boot_color: Color = Color(0.34, 0.20, 0.12)
	var outline_color: Color = Color(0.10, 0.11, 0.18)

	# 1. Balloons (rendered via shared BalloonVisual2D helper)
	var vel_sway_x: float = clampf(-velocity.x * 0.03, -3.5, 3.5)
	if balloon_count >= 1:
		var bob1: float = sin(anim_time * 4.5) * 1.4
		var b1_pos: Vector2 = Vector2(-5.5 + vel_sway_x * 0.5, -18.5 + bob1) if balloon_count == 2 else Vector2(vel_sway_x * 0.5, -19.5 + bob1)
		var b1_anchor: Vector2 = Vector2(-2.0, -6.5) if balloon_count == 2 else Vector2(0.0, -6.5)
		BalloonVisual2D.draw_balloon(self, b1_anchor, b1_pos, 6.5, primary_balloon, anim_time, 0.0, vel_sway_x)
	if balloon_count >= 2:
		var bob2: float = sin(anim_time * 4.5 + 1.4) * 1.4
		var b2_pos: Vector2 = Vector2(5.5 + vel_sway_x * 0.5, -18.5 + bob2)
		var b2_anchor: Vector2 = Vector2(2.0, -6.5)
		BalloonVisual2D.draw_balloon(self, b2_anchor, b2_pos, 6.5, primary_balloon.lightened(0.10), anim_time, 1.4, vel_sway_x)

	# 2. Dynamic trailing scarf behind body
	_draw_scarf(dir, scarf_color)

	# 3. Flapping arms (back & front)
	_draw_arms(dir, suit_color, skin_color, outline_color)

	# 4. Aviator torso / jumpsuit + harness straps + belt
	draw_rect(Rect2(-5.8, -5.8, 11.6, 11.6), outline_color)
	draw_rect(Rect2(-5.0, -5.0, 10.0, 10.0), suit_color)
	# Harness straps
	draw_line(Vector2(-2.5, -5.0), Vector2(-2.5, 2.5), Color(0.92, 0.86, 0.72), 1.4)
	draw_line(Vector2(2.5, -5.0), Vector2(2.5, 2.5), Color(0.92, 0.86, 0.72), 1.4)
	# Belt & brass buckle
	draw_rect(Rect2(-5.0, 2.0, 10.0, 2.0), suit_dark)
	draw_rect(Rect2(-1.5, 1.8, 3.0, 2.4), Color(0.98, 0.82, 0.28))

	# 5. Scarf collar wrap around neck
	draw_rect(Rect2(-5.0, -6.2, 10.0, 2.4), scarf_color)
	draw_line(Vector2(-4.5, -4.0), Vector2(4.5, -4.0), scarf_color.darkened(0.28), 1.0)

	# 6. Boots / feet (kick playfully when flapping or panicking)
	_draw_boots(dir, boot_color, outline_color)

	# 7. Head, helmet, goggles, and facial expression
	draw_rect(Rect2(-4.8, -11.8, 9.6, 6.8), outline_color)
	draw_rect(Rect2(-4.0, -11.0, 8.0, 5.6), skin_color)

	# Leather aviator helmet dome + ear flap
	var helmet_poly: PackedVector2Array = PackedVector2Array([
		Vector2(-5.2, -9.2),
		Vector2(-4.8, -12.6),
		Vector2(-2.2, -13.8),
		Vector2(2.2, -13.8),
		Vector2(4.8, -12.6),
		Vector2(5.2, -9.2),
		Vector2(4.2, -9.8),
		Vector2(-4.2, -9.8),
	])
	draw_colored_polygon(helmet_poly, helmet_color)
	draw_line(Vector2(-4.6, -9.6), Vector2(4.6, -9.6), helmet_trim, 1.2)
	# Back ear flap
	var flap_x: float = -5.2 if dir >= 0.0 else 3.4
	draw_rect(Rect2(flap_x, -9.6, 1.8, 3.2), helmet_color.darkened(0.16))

	# Aviator goggles on helmet brow
	var g_offset: float = 1.2 * dir
	draw_line(Vector2(-4.8, -11.4), Vector2(4.8, -11.4), Color(0.24, 0.22, 0.28), 1.4)
	draw_circle(Vector2(-1.2 + g_offset, -11.4), 2.1, Color(0.84, 0.72, 0.36))
	draw_circle(Vector2(-1.2 + g_offset, -11.4), 1.4, goggle_lens)
	draw_circle(Vector2(-1.6 + g_offset, -11.8), 0.5, Color(1.0, 1.0, 1.0, 0.9))
	draw_circle(Vector2(2.2 + g_offset, -11.4), 2.1, Color(0.84, 0.72, 0.36))
	draw_circle(Vector2(2.2 + g_offset, -11.4), 1.4, goggle_lens)
	draw_circle(Vector2(1.8 + g_offset, -11.8), 0.5, Color(1.0, 1.0, 1.0, 0.9))

	# 8. Expression (eyes, mouth, sweat drop, victory sparkles)
	_draw_expression(dir, outline_color)

	# 9. Subtle P1 / P2 badge indicator above balloons or head
	_draw_player_badge(primary_balloon, scarf_color)


func _draw_scarf(dir: float, scarf_color: Color) -> void:
	var anchor: Vector2 = Vector2(-dir * 3.0, -5.0)
	var speed_factor: float = clampf(velocity.length() / 120.0, 0.35, 1.5)
	var flutter_1: float = sin(anim_time * 12.0) * 1.4 * speed_factor
	var flutter_2: float = sin(anim_time * 12.0 - 1.3) * 2.1 * speed_factor
	var mid_pt: Vector2 = anchor + scarf_sway * 0.55 + Vector2(0.0, flutter_1)
	var tip_pt: Vector2 = anchor + scarf_sway + Vector2(0.0, flutter_2)

	var pts: PackedVector2Array = PackedVector2Array([anchor, mid_pt, tip_pt])
	draw_polyline(pts, scarf_color.darkened(0.32), 3.6, false)
	draw_polyline(pts, scarf_color, 2.4, false)
	# Striped accent near scarf tail
	var stripe_pt: Vector2 = mid_pt.lerp(tip_pt, 0.68)
	draw_circle(stripe_pt, 1.1, Color(1.0, 0.96, 0.85, 0.9))


func _draw_arms(dir: float, suit_color: Color, skin_color: Color, outline_color: Color) -> void:
	var arm_tip_y: float = 1.2 + sin(anim_time * 4.0) * 0.6
	var arm_reach: float = 9.2
	if current_expression == FaceExpression.PANIC:
		# Flailing overhead in panic!
		var flail: float = sin(anim_time * 24.0) * 2.5
		arm_tip_y = -8.5 + flail
		arm_reach = 8.4
	elif flap_timer > 0.0:
		# Active energetic wing-like flap stroke
		var progress: float = 1.0 - clampf(flap_timer / 0.16, 0.0, 1.0)
		var stroke: float = sin(progress * PI)
		arm_tip_y = lerpf(-6.5, 2.2, progress) - stroke * 1.8
		arm_reach = 10.4
	elif current_expression == FaceExpression.VICTORY:
		# One celebratory fist pump!
		var pump_dir: float = dir
		var back_shoulder: Vector2 = Vector2(-pump_dir * 4.5, -2.5)
		var back_hand: Vector2 = Vector2(-pump_dir * 8.8, 1.0)
		draw_line(back_shoulder, back_hand, outline_color, 3.6)
		draw_line(back_shoulder, back_hand, suit_color, 2.2)
		draw_circle(back_hand, 1.6, skin_color)

		var front_shoulder: Vector2 = Vector2(pump_dir * 4.5, -2.5)
		var front_hand: Vector2 = Vector2(pump_dir * 8.4, -7.8 + sin(anim_time * 14.0) * 0.8)
		draw_line(front_shoulder, front_hand, outline_color, 3.6)
		draw_line(front_shoulder, front_hand, suit_color, 2.2)
		draw_circle(front_hand, 1.7, skin_color)
		return

	var left_shoulder: Vector2 = Vector2(-4.6, -2.5)
	var left_hand: Vector2 = Vector2(-arm_reach, arm_tip_y)
	var right_shoulder: Vector2 = Vector2(4.6, -2.5)
	var right_hand: Vector2 = Vector2(arm_reach, arm_tip_y)

	draw_line(left_shoulder, left_hand, outline_color, 3.6)
	draw_line(left_shoulder, left_hand, suit_color, 2.2)
	draw_circle(left_hand, 1.6, skin_color)

	draw_line(right_shoulder, right_hand, outline_color, 3.6)
	draw_line(right_shoulder, right_hand, suit_color, 2.2)
	draw_circle(right_hand, 1.6, skin_color)


func _draw_boots(dir: float, boot_color: Color, outline_color: Color) -> void:
	var kick_l: float = 0.0
	var kick_r: float = 0.0
	if current_expression == FaceExpression.PANIC:
		kick_l = sin(anim_time * 22.0) * 2.2
		kick_r = -kick_l
	elif flap_timer > 0.0:
		kick_l = -1.2
		kick_r = -1.2
	elif absf(velocity.x) > 15.0:
		kick_l = sin(anim_time * 10.0) * 1.0
		kick_r = -kick_l

	var toe_bias: float = 0.8 * dir
	# Left boot
	draw_rect(Rect2(-5.4 + toe_bias * 0.4, 4.6 + kick_l, 4.6, 4.4), outline_color)
	draw_rect(Rect2(-4.8 + toe_bias * 0.4, 5.2 + kick_l, 3.6, 3.2), boot_color)
	draw_line(Vector2(-4.8 + toe_bias * 0.4, 5.4 + kick_l), Vector2(-1.2 + toe_bias * 0.4, 5.4 + kick_l), Color(0.68, 0.48, 0.30), 1.0)
	# Right boot
	draw_rect(Rect2(0.8 + toe_bias * 0.4, 4.6 + kick_r, 4.6, 4.4), outline_color)
	draw_rect(Rect2(1.2 + toe_bias * 0.4, 5.2 + kick_r, 3.6, 3.2), boot_color)
	draw_line(Vector2(1.2 + toe_bias * 0.4, 5.4 + kick_r), Vector2(4.8 + toe_bias * 0.4, 5.4 + kick_r), Color(0.68, 0.48, 0.30), 1.0)


func _draw_expression(dir: float, ink: Color) -> void:
	var fx: float = dir * 1.1
	var left_eye: Vector2 = Vector2(-1.4 + fx, -8.1)
	var right_eye: Vector2 = Vector2(2.0 + fx, -8.1)
	var mouth_pos: Vector2 = Vector2(0.3 + fx, -6.4)

	match current_expression:
		FaceExpression.HAPPY:
			# Bright playful eyes with sparkle + cheerful smile
			draw_circle(left_eye, 1.1, ink)
			draw_circle(right_eye, 1.1, ink)
			draw_circle(left_eye + Vector2(-0.3, -0.3), 0.35, Color.WHITE)
			draw_circle(right_eye + Vector2(-0.3, -0.3), 0.35, Color.WHITE)
			draw_arc(mouth_pos + Vector2(0.0, -0.5), 1.6, 0.25, PI - 0.25, 6, ink, 1.1)

		FaceExpression.EFFORT:
			# Determined effort brows/squinted eyes + puffed cheeks / tight mouth
			draw_line(left_eye + Vector2(-1.1, -0.6), left_eye + Vector2(0.8, 0.2), ink, 1.2)
			draw_line(left_eye + Vector2(-1.0, 0.7), left_eye + Vector2(0.8, 0.2), ink, 1.1)
			draw_line(right_eye + Vector2(1.1, -0.6), right_eye + Vector2(-0.8, 0.2), ink, 1.2)
			draw_line(right_eye + Vector2(1.0, 0.7), right_eye + Vector2(-0.8, 0.2), ink, 1.1)
			# Rosy effort cheeks + small puff mouth
			draw_circle(Vector2(-2.6 + fx, -6.7), 1.0, Color(0.98, 0.52, 0.50, 0.75))
			draw_circle(Vector2(3.1 + fx, -6.7), 1.0, Color(0.98, 0.52, 0.50, 0.75))
			draw_circle(mouth_pos, 0.9, ink)

		FaceExpression.NERVOUS:
			# Wide worried eyes + trembling wavy mouth
			draw_circle(left_eye, 1.45, Color.WHITE)
			draw_circle(right_eye, 1.45, Color.WHITE)
			draw_circle(left_eye + Vector2(0.2 * dir, 0.1), 0.75, ink)
			draw_circle(right_eye + Vector2(0.2 * dir, 0.1), 0.75, ink)
			var tremor: float = sin(anim_time * 22.0) * 0.35
			var m_pts: PackedVector2Array = PackedVector2Array([
				mouth_pos + Vector2(-1.6, 0.3 + tremor),
				mouth_pos + Vector2(-0.5, -0.4 - tremor),
				mouth_pos + Vector2(0.5, 0.4 + tremor),
				mouth_pos + Vector2(1.6, -0.3 - tremor),
			])
			draw_polyline(m_pts, ink, 1.0, false)

		FaceExpression.VICTORY:
			# Joyful ^ ^ eyes + beaming grin + tiny golden celebration sparkles
			draw_arc(left_eye + Vector2(0.0, 0.5), 1.2, PI + 0.35, TAU - 0.35, 6, ink, 1.2)
			draw_arc(right_eye + Vector2(0.0, 0.5), 1.2, PI + 0.35, TAU - 0.35, 6, ink, 1.2)
			draw_arc(mouth_pos + Vector2(0.0, -0.7), 1.9, 0.15, PI - 0.15, 7, ink, 1.3)
			var spark_a: float = 0.65 + 0.35 * sin(anim_time * 18.0)
			var spark_color: Color = Color(1.0, 0.92, 0.32, spark_a)
			_draw_tiny_sparkle(Vector2(-7.0, -13.5), 2.1, spark_color)
			_draw_tiny_sparkle(Vector2(7.0, -12.5), 1.8, spark_color)

		FaceExpression.PANIC:
			# Spinning spiral eyes + screaming O mouth!
			_draw_spiral_eye(left_eye, 1.65, anim_time * 14.0, ink)
			_draw_spiral_eye(right_eye, 1.65, -anim_time * 14.0, ink)
			draw_circle(mouth_pos + Vector2(0.0, 0.2), 1.45, ink)
			draw_circle(mouth_pos + Vector2(0.0, 0.4), 0.75, Color(0.95, 0.35, 0.40))

	# Animated sweat drop whenever flying dangerously with 1 balloon!
	if balloon_count == 1:
		var drop_cycle: float = fmod(anim_time * 2.2, 1.0)
		var drop_x: float = -4.6 if dir >= 0.0 else 4.6
		var drop_y: float = -10.4 + drop_cycle * 4.2
		var drop_alpha: float = 1.0 - maxf(0.0, (drop_cycle - 0.72) / 0.28)
		var drop_color: Color = Color(0.45, 0.88, 1.0, drop_alpha)
		var drop_poly: PackedVector2Array = PackedVector2Array([
			Vector2(drop_x, drop_y - 2.1),
			Vector2(drop_x - 1.2, drop_y + 0.3),
			Vector2(drop_x, drop_y + 1.4),
			Vector2(drop_x + 1.2, drop_y + 0.3),
		])
		draw_colored_polygon(drop_poly, drop_color)
		draw_circle(Vector2(drop_x - 0.3, drop_y - 0.1), 0.35, Color(1.0, 1.0, 1.0, drop_alpha))


func _draw_spiral_eye(center: Vector2, radius: float, phase: float, ink: Color) -> void:
	draw_circle(center, radius, Color.WHITE)
	var pts: PackedVector2Array = PackedVector2Array()
	var steps: int = 12
	for i: int in range(steps):
		var t: float = float(i) / float(steps - 1)
		var angle: float = phase + t * TAU * 1.45
		var r: float = t * (radius * 0.92)
		pts.append(center + Vector2(cos(angle) * r, sin(angle) * r))
	draw_polyline(pts, ink, 0.95, false)


func _draw_tiny_sparkle(center: Vector2, size: float, color: Color) -> void:
	draw_line(center + Vector2(-size, 0.0), center + Vector2(size, 0.0), color, 1.0)
	draw_line(center + Vector2(0.0, -size), center + Vector2(0.0, size), color, 1.0)


func _draw_player_badge(accent_color: Color, text_color: Color) -> void:
	var badge_y: float = -32.0 if balloon_count > 0 else -20.0
	var pill_rect: Rect2 = Rect2(-7.5, badge_y - 4.0, 15.0, 7.5)
	draw_rect(pill_rect, Color(0.06, 0.08, 0.16, 0.72))
	draw_rect(pill_rect, Color(accent_color.r, accent_color.g, accent_color.b, 0.85), false, 1.0)

	# Crisp micro vector glyph "P" at left half
	var px: float = -5.0
	var py: float = badge_y - 2.2
	draw_line(Vector2(px, py), Vector2(px, py + 4.0), text_color, 1.0)
	draw_line(Vector2(px, py), Vector2(px + 2.5, py), text_color, 1.0)
	draw_line(Vector2(px + 2.5, py), Vector2(px + 2.5, py + 2.0), text_color, 1.0)
	draw_line(Vector2(px, py + 2.0), Vector2(px + 2.5, py + 2.0), text_color, 1.0)

	# Crisp micro vector glyph "1" or "2" at right half
	var dx: float = 1.0
	if player_index == 1:
		draw_line(Vector2(dx + 1.5, py), Vector2(dx + 1.5, py + 4.0), text_color, 1.0)
		draw_line(Vector2(dx + 0.5, py + 1.0), Vector2(dx + 1.5, py), text_color, 1.0)
		draw_line(Vector2(dx, py + 4.0), Vector2(dx + 3.0, py + 4.0), text_color, 1.0)
	else:
		draw_line(Vector2(dx, py), Vector2(dx + 3.0, py), text_color, 1.0)
		draw_line(Vector2(dx + 3.0, py), Vector2(dx + 3.0, py + 2.0), text_color, 1.0)
		draw_line(Vector2(dx, py + 2.0), Vector2(dx + 3.0, py + 2.0), text_color, 1.0)
		draw_line(Vector2(dx, py + 2.0), Vector2(dx, py + 4.0), text_color, 1.0)
		draw_line(Vector2(dx, py + 4.0), Vector2(dx + 3.0, py + 4.0), text_color, 1.0)
