class_name EnemyVisual
extends Node2D

## Procedural retro-modern 3-tier enemy rider with glossy balloons via BalloonVisual2D
## and distinct animations/expressions for INFLATE, FLY, PARACHUTE, LANDED, and DEFEATED.

@export_range(1, 3) var tier: int = 1 : set = _set_tier

var state_name: StringName = &"INFLATE"
var inflate_progress: float = 0.0
var facing_dir: float = 1.0
var anim_time: float = 0.0
var flap_timer: float = 0.0
var velocity: Vector2 = Vector2.ZERO


func _set_tier(value: int) -> void:
	tier = clampi(value, 1, 3)
	queue_redraw()


func get_body_color() -> Color:
	match tier:
		2:
			return Color(0.36, 0.35, 0.91)
		3:
			return Color(0.87, 0.17, 0.25)
		_:
			return Color(0.24, 0.83, 0.40)


func get_balloon_color() -> Color:
	match tier:
		2:
			return Color(0.95, 0.20, 0.66)
		3:
			return Color(0.18, 0.88, 0.92)
		_:
			return Color(1.0, 0.61, 0.14)


func sync_from(other: EnemyVisual) -> void:
	tier = other.tier
	state_name = other.state_name
	inflate_progress = other.inflate_progress
	facing_dir = other.facing_dir
	anim_time = other.anim_time
	flap_timer = other.flap_timer
	velocity = other.velocity
	queue_redraw()


func _process(delta: float) -> void:
	anim_time += delta
	if flap_timer > 0.0:
		flap_timer = maxf(0.0, flap_timer - delta)
	queue_redraw()


func _draw() -> void:
	var dir: float = 1.0 if facing_dir >= 0.0 else -1.0
	var body_color: Color = get_body_color()
	var balloon_color: Color = get_balloon_color()
	var belly_color: Color = _get_belly_color()
	var feet_color: Color = _get_feet_color()
	var outline_color: Color = Color(0.10, 0.10, 0.16)

	var body_offset_y: float = 0.0
	var pump_pulse: float = 0.0
	if state_name == &"INFLATE":
		pump_pulse = absf(sin(anim_time * 10.5))
		body_offset_y = pump_pulse * 0.9
	elif state_name == &"LANDED":
		body_offset_y = sin(anim_time * 6.5) * 0.65

	# 1. Overhead balloon or striped parachute canopy
	var vel_sway_x: float = clampf(-velocity.x * 0.028, -3.2, 3.2)
	if state_name == &"INFLATE" or state_name == &"FLY":
		var scale_b: float = clampf(inflate_progress, 0.18, 1.0) if state_name == &"INFLATE" else 1.0
		var bob: float = sin(anim_time * 5.0) * 1.3 if state_name == &"FLY" else -pump_pulse * 0.5
		var radius: float = 7.0 * scale_b + (pump_pulse * 0.35 if state_name == &"INFLATE" else 0.0)
		var b_pos: Vector2 = Vector2(vel_sway_x * 0.45, -17.5 + bob)
		var b_anchor: Vector2 = Vector2(0.0, -7.0 + body_offset_y)
		BalloonVisual2D.draw_balloon(self, b_anchor, b_pos, radius, balloon_color, anim_time, float(tier) * 0.9, vel_sway_x)
		# Tier 3 cyan-gold boss shimmer band on balloon
		if tier == 3 and radius >= 3.0:
			var band_y: float = b_pos.y + radius * 0.14
			draw_line(
				Vector2(b_pos.x - radius * 0.78, band_y),
				Vector2(b_pos.x + radius * 0.78, band_y),
				Color(1.0, 0.85, 0.28, 0.85),
				1.6
			)
		# Small air-puff stream while pumping balloon in INFLATE
		if state_name == &"INFLATE":
			var puff_y: float = -10.5 - fmod(anim_time * 18.0, 4.5)
			draw_circle(Vector2(dir * 1.4, puff_y), 1.1, Color(0.95, 0.98, 1.0, 0.72))
	elif state_name == &"PARACHUTE":
		_draw_parachute_canopy(balloon_color, outline_color)

	# 2. Tier 2 fluttering bandana tail behind head
	if tier == 2:
		_draw_ace_bandana_tail(dir, body_offset_y)

	# 3. Wings (state-specific flapping / resting / stunned)
	_draw_wings(body_color, outline_color, body_offset_y)

	# 4. Bird-imp body & belly
	draw_rect(Rect2(-5.8, -5.8 + body_offset_y, 11.6, 11.4), outline_color)
	draw_rect(Rect2(-5.0, -5.0 + body_offset_y, 10.0, 10.0), body_color)
	draw_rect(Rect2(-3.2, -2.5 + body_offset_y, 6.4, 6.2), belly_color)
	if tier == 3:
		# Gold royal chest trim for Tier 3 boss
		draw_line(Vector2(-4.5, -3.0 + body_offset_y), Vector2(4.5, -3.0 + body_offset_y), Color(1.0, 0.82, 0.25), 1.5)
		draw_rect(Rect2(-1.4, -3.6 + body_offset_y, 2.8, 2.4), Color(1.0, 0.86, 0.30))

	# 5. Head
	draw_rect(Rect2(-4.8, -10.8 + body_offset_y, 9.6, 5.8), outline_color)
	draw_rect(Rect2(-4.0, -10.0 + body_offset_y, 8.0, 4.8), body_color.lightened(0.10))

	# 6. Tier-specific headgear / accessory
	_draw_tier_headgear(dir, body_offset_y, outline_color)

	# 7. State-specific face, cheeks, beak, and eyes
	_draw_face_expression(dir, body_offset_y, pump_pulse, outline_color)

	# 8. Feet (kicking in PARACHUTE, tucked in FLY, planted in LANDED/INFLATE)
	_draw_feet(dir, feet_color, outline_color, body_offset_y)


func _get_belly_color() -> Color:
	match tier:
		2:
			return Color(0.76, 0.72, 0.99)
		3:
			return Color(0.99, 0.82, 0.34)
		_:
			return Color(0.64, 0.95, 0.65)


func _get_feet_color() -> Color:
	match tier:
		2:
			return Color(1.0, 0.72, 0.20)
		3:
			return Color(1.0, 0.84, 0.28)
		_:
			return Color(0.95, 0.56, 0.16)


func _draw_parachute_canopy(accent_color: Color, outline_color: Color) -> void:
	var sway_x: float = sin(anim_time * 5.0) * 1.4
	var canopy_center: Vector2 = Vector2(sway_x, -15.0)
	var radius: float = 12.0

	# Shroud lines from shoulders to canopy rim
	draw_line(Vector2(-4.5, -5.0), canopy_center + Vector2(-11.0, -1.0), Color(0.92, 0.94, 0.98), 1.0)
	draw_line(Vector2(-1.5, -5.5), canopy_center + Vector2(-4.0, -2.0), Color(0.92, 0.94, 0.98), 0.9)
	draw_line(Vector2(1.5, -5.5), canopy_center + Vector2(4.0, -2.0), Color(0.92, 0.94, 0.98), 0.9)
	draw_line(Vector2(4.5, -5.0), canopy_center + Vector2(11.0, -1.0), Color(0.92, 0.94, 0.98), 1.0)

	# Striped retro canopy dome (5 alternating wedges)
	var stripe_colors: Array[Color] = [
		accent_color,
		Color(0.98, 0.95, 0.86),
		accent_color.darkened(0.08),
		Color(0.98, 0.95, 0.86),
		accent_color,
	]
	var stripe_count: int = stripe_colors.size()
	for s: int in range(stripe_count):
		var a0: float = PI + (float(s) / float(stripe_count)) * PI
		var a1: float = PI + (float(s + 1) / float(stripe_count)) * PI
		var a_mid: float = (a0 + a1) * 0.5
		var poly: PackedVector2Array = PackedVector2Array([
			canopy_center + Vector2(cos(a0) * radius, sin(a0) * radius * 0.88),
			canopy_center + Vector2(cos(a_mid) * radius, sin(a_mid) * radius * 0.88),
			canopy_center + Vector2(cos(a1) * radius, sin(a1) * radius * 0.88),
			canopy_center + Vector2(cos(a1) * radius * 0.92, -1.2),
			canopy_center + Vector2(cos(a0) * radius * 0.92, -1.2),
		])
		draw_colored_polygon(poly, stripe_colors[s])

	# Crisp outer canopy arch
	draw_arc(canopy_center, radius, PI, TAU, 14, outline_color, 1.4)
	draw_line(canopy_center + Vector2(-radius, -1.0), canopy_center + Vector2(radius, -1.0), outline_color, 1.2)


func _draw_ace_bandana_tail(dir: float, offset_y: float) -> void:
	var anchor: Vector2 = Vector2(-dir * 4.2, -9.2 + offset_y)
	var flutter: float = sin(anim_time * 13.0) * 1.8
	var mid: Vector2 = anchor + Vector2(-dir * 4.5, -0.8 + flutter * 0.6)
	var tip: Vector2 = anchor + Vector2(-dir * 8.6, 0.6 + flutter)
	var pts: PackedVector2Array = PackedVector2Array([anchor, mid, tip])
	draw_polyline(pts, Color(0.98, 0.24, 0.42), 2.2, false)


func _draw_wings(body_color: Color, outline_color: Color, offset_y: float) -> void:
	var wing_color: Color = body_color.darkened(0.14)
	var tip_y: float = 0.0 + offset_y
	var reach: float = 9.5

	match state_name:
		&"FLY":
			var flap_speed: float = 22.0 if flap_timer > 0.0 else 10.0
			var flap_amp: float = 4.6 if flap_timer > 0.0 else 2.6
			tip_y = -2.2 + sin(anim_time * flap_speed) * flap_amp
			reach = 10.6 if flap_timer > 0.0 else 9.6
		&"PARACHUTE":
			tip_y = -4.5 + sin(anim_time * 20.0) * 2.5
			reach = 9.2
		&"INFLATE":
			tip_y = -0.8 + absf(sin(anim_time * 10.5)) * 1.4 + offset_y
			reach = 8.4
		&"LANDED":
			tip_y = 2.6 + offset_y
			reach = 7.4
		&"DEFEATED":
			tip_y = -5.5
			reach = 10.2

	var left_wing: PackedVector2Array = PackedVector2Array([
		Vector2(-5.0, -3.5 + offset_y),
		Vector2(-reach, tip_y - 1.4),
		Vector2(-reach + 1.5, tip_y + 2.2),
		Vector2(-5.0, 1.5 + offset_y),
	])
	var right_wing: PackedVector2Array = PackedVector2Array([
		Vector2(5.0, -3.5 + offset_y),
		Vector2(reach, tip_y - 1.4),
		Vector2(reach - 1.5, tip_y + 2.2),
		Vector2(5.0, 1.5 + offset_y),
	])
	draw_colored_polygon(left_wing, wing_color)
	draw_colored_polygon(right_wing, wing_color)
	draw_polyline(left_wing, outline_color, 1.0, false)
	draw_polyline(right_wing, outline_color, 1.0, false)


func _draw_tier_headgear(dir: float, offset_y: float, outline_color: Color) -> void:
	match tier:
		1:
			# Tier 1: Classic aviator cap with light trim
			var cap_poly: PackedVector2Array = PackedVector2Array([
				Vector2(-4.8, -9.6 + offset_y),
				Vector2(-4.4, -12.4 + offset_y),
				Vector2(4.4, -12.4 + offset_y),
				Vector2(4.8, -9.6 + offset_y),
			])
			draw_colored_polygon(cap_poly, Color(0.56, 0.34, 0.17))
			draw_line(Vector2(-4.8, -9.6 + offset_y), Vector2(4.8, -9.6 + offset_y), Color(0.95, 0.90, 0.78), 1.3)
			draw_circle(Vector2(dir * 1.5, -11.0 + offset_y), 1.0, Color(0.98, 0.85, 0.30))
		2:
			# Tier 2: Crimson bandana + spiked goggles
			draw_rect(Rect2(-4.8, -11.4 + offset_y, 9.6, 2.2), Color(0.95, 0.22, 0.40))
			# Metallic spikes on sides of goggles
			draw_line(Vector2(-4.8, -10.4 + offset_y), Vector2(-7.0, -12.2 + offset_y), Color(0.86, 0.90, 0.96), 1.4)
			draw_line(Vector2(4.8, -10.4 + offset_y), Vector2(7.0, -12.2 + offset_y), Color(0.86, 0.90, 0.96), 1.4)
			# Bright ace goggles
			var gx: float = dir * 0.9
			draw_circle(Vector2(-1.2 + gx, -10.5 + offset_y), 1.8, Color(0.16, 0.16, 0.24))
			draw_circle(Vector2(-1.2 + gx, -10.5 + offset_y), 1.1, Color(1.0, 0.90, 0.28))
			draw_circle(Vector2(2.0 + gx, -10.5 + offset_y), 1.8, Color(0.16, 0.16, 0.24))
			draw_circle(Vector2(2.0 + gx, -10.5 + offset_y), 1.1, Color(1.0, 0.90, 0.28))
		3:
			# Tier 3: Horned golden royal helmet / spiked crown
			var crown_poly: PackedVector2Array = PackedVector2Array([
				Vector2(-5.0, -9.6 + offset_y),
				Vector2(-5.2, -13.4 + offset_y),
				Vector2(-2.4, -11.4 + offset_y),
				Vector2(0.0, -14.4 + offset_y),
				Vector2(2.4, -11.4 + offset_y),
				Vector2(5.2, -13.4 + offset_y),
				Vector2(5.0, -9.6 + offset_y),
			])
			draw_colored_polygon(crown_poly, Color(1.0, 0.82, 0.22))
			draw_polyline(crown_poly, outline_color, 1.0, false)
			# Curved ivory horns flanking the crown
			var left_horn: PackedVector2Array = PackedVector2Array([
				Vector2(-4.8, -10.6 + offset_y),
				Vector2(-8.2, -13.8 + offset_y),
				Vector2(-5.4, -12.4 + offset_y),
			])
			var right_horn: PackedVector2Array = PackedVector2Array([
				Vector2(4.8, -10.6 + offset_y),
				Vector2(8.2, -13.8 + offset_y),
				Vector2(5.4, -12.4 + offset_y),
			])
			draw_colored_polygon(left_horn, Color(1.0, 0.96, 0.86))
			draw_colored_polygon(right_horn, Color(1.0, 0.96, 0.86))
			# Center ruby gem
			draw_circle(Vector2(0.0, -11.0 + offset_y), 1.1, Color(0.95, 0.18, 0.30))


func _draw_face_expression(dir: float, offset_y: float, pump_pulse: float, ink: Color) -> void:
	var fx: float = dir * 1.0
	var left_eye: Vector2 = Vector2(-1.4 + fx, -7.8 + offset_y)
	var right_eye: Vector2 = Vector2(2.0 + fx, -7.8 + offset_y)
	var beak_x: float = 4.0 if dir >= 0.0 else -7.2

	match state_name:
		&"INFLATE":
			# Puffed-up cheeks pumping air + squinted focusing eyes
			var cheek_r: float = 1.6 + pump_pulse * 1.1
			draw_circle(Vector2(-3.2 + fx * 0.4, -6.3 + offset_y), cheek_r, Color(0.98, 0.56, 0.56, 0.92))
			draw_circle(Vector2(3.2 + fx * 0.4, -6.3 + offset_y), cheek_r, Color(0.98, 0.56, 0.56, 0.92))
			# Squinted blowing eyes
			draw_line(left_eye + Vector2(-1.1, 0.0), left_eye + Vector2(1.0, 0.0), ink, 1.3)
			draw_line(right_eye + Vector2(-1.0, 0.0), right_eye + Vector2(1.1, 0.0), ink, 1.3)
			# Puckered blowing beak
			draw_circle(Vector2(dir * 3.8, -7.0 + offset_y), 1.3, Color(1.0, 0.85, 0.22))

		&"FLY":
			# Mischievous glare / angled eyebrows + sly beak grin
			draw_circle(left_eye, 1.3, Color.WHITE)
			draw_circle(right_eye, 1.3, Color.WHITE)
			draw_circle(left_eye + Vector2(0.3 * dir, 0.1), 0.75, ink)
			draw_circle(right_eye + Vector2(0.3 * dir, 0.1), 0.75, ink)
			# Mischievous inward-slanted eyebrows
			draw_line(left_eye + Vector2(-1.4, -1.6), left_eye + Vector2(1.2, -0.7), ink, 1.2)
			draw_line(right_eye + Vector2(1.4, -1.6), right_eye + Vector2(-1.2, -0.7), ink, 1.2)
			# Pointed beak with wicked grin line
			draw_rect(Rect2(beak_x, -7.6 + offset_y, 3.2, 2.2), Color(1.0, 0.84, 0.20))
			draw_line(Vector2(beak_x + 0.3, -6.4 + offset_y), Vector2(beak_x + 2.9, -6.8 + offset_y), ink, 0.9)

		&"PARACHUTE":
			# Scared wide eyes + trembling open beak!
			draw_circle(left_eye, 1.65, Color.WHITE)
			draw_circle(right_eye, 1.65, Color.WHITE)
			var jitter: float = sin(anim_time * 24.0) * 0.25
			draw_circle(left_eye + Vector2(jitter, 0.2), 0.65, ink)
			draw_circle(right_eye + Vector2(jitter, 0.2), 0.65, ink)
			# Open screaming beak
			draw_rect(Rect2(beak_x, -8.2 + offset_y, 3.2, 1.4), Color(1.0, 0.84, 0.20))
			draw_rect(Rect2(beak_x, -6.2 + offset_y, 3.0, 1.2), Color(1.0, 0.72, 0.16))
			draw_rect(Rect2(beak_x + 0.4, -6.8 + offset_y, 2.0, 0.9), ink)

		&"LANDED":
			# Focused / catching breath expression on platform
			draw_circle(left_eye, 1.2, Color.WHITE)
			draw_circle(right_eye, 1.2, Color.WHITE)
			draw_circle(left_eye + Vector2(0.2 * dir, 0.0), 0.7, ink)
			draw_circle(right_eye + Vector2(0.2 * dir, 0.0), 0.7, ink)
			draw_line(left_eye + Vector2(-1.2, -1.2), left_eye + Vector2(1.1, -1.0), ink, 1.1)
			draw_line(right_eye + Vector2(-1.1, -1.0), right_eye + Vector2(1.2, -1.2), ink, 1.1)
			draw_rect(Rect2(beak_x, -7.5 + offset_y, 3.0, 2.0), Color(1.0, 0.84, 0.20))
			# Subtle breath puff pulsing rhythmically
			var breath_cycle: float = fmod(anim_time * 1.8, 1.0)
			if breath_cycle < 0.6:
				var puff_alpha: float = 1.0 - (breath_cycle / 0.6)
				var puff_pos: Vector2 = Vector2(dir * (6.2 + breath_cycle * 4.5), -6.8 + offset_y - breath_cycle * 1.4)
				draw_circle(puff_pos, 1.2 + breath_cycle * 0.8, Color(0.95, 0.98, 1.0, puff_alpha * 0.7))

		&"DEFEATED":
			# Dizzy spinning spiral eyes + dazed open beak
			_draw_spiral_eye(left_eye, 1.65, anim_time * 15.0, ink)
			_draw_spiral_eye(right_eye, 1.65, -anim_time * 15.0, ink)
			draw_rect(Rect2(beak_x, -7.6 + offset_y, 3.0, 2.0), Color(1.0, 0.82, 0.20))
			draw_circle(Vector2(beak_x + 1.5, -5.6 + offset_y), 0.9, Color(0.96, 0.36, 0.48))


func _draw_feet(dir: float, feet_color: Color, outline_color: Color, offset_y: float) -> void:
	var kick_l: float = 0.0
	var kick_r: float = 0.0
	if state_name == &"PARACHUTE":
		# Frantic kicking legs under the parachute!
		kick_l = sin(anim_time * 20.0) * 2.6
		kick_r = -kick_l
	elif state_name == &"FLY":
		kick_l = sin(anim_time * 8.0) * 0.8
		kick_r = -kick_l

	var bias: float = dir * 0.5
	draw_rect(Rect2(-5.4 + bias, 4.6 + offset_y + kick_l, 4.4, 3.8), outline_color)
	draw_rect(Rect2(-4.8 + bias, 5.1 + offset_y + kick_l, 3.4, 2.8), feet_color)
	draw_rect(Rect2(1.0 + bias, 4.6 + offset_y + kick_r, 4.4, 3.8), outline_color)
	draw_rect(Rect2(1.4 + bias, 5.1 + offset_y + kick_r, 3.4, 2.8), feet_color)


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
