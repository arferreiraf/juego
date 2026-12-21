class_name PlayerVisual
extends Node2D

## Detailed retro-modern aviator (~1.25x visual presence) with crisp #141824 outlines,
## specular helmet & metallic reflective goggles, multi-segment trailing scarf,
## fluid flapping arms, belted flight jacket & boots, 5 facial expressions,
## and glossy balloons via BalloonVisual2D.

enum FaceExpression { HAPPY, EFFORT, NERVOUS, VICTORY, PANIC }

const OUTLINE_COLOR: Color = Color("#141824")
const IDLE_REDRAW_INTERVAL: float = 0.036

static var _luts_ready: bool = false
static var _unit_helmet_10: PackedVector2Array = PackedVector2Array()
static var _unit_circle_8: PackedVector2Array = PackedVector2Array()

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
var _redraw_accum: float = 0.0


func _set_balloon_count(value: int) -> void:
	if balloon_count == value:
		return
	balloon_count = value
	update_expression()
	queue_redraw()


func _set_flap_timer(value: float) -> void:
	var clamped: float = maxf(0.0, value)
	if is_equal_approx(flap_timer, clamped):
		return
	flap_timer = clamped
	update_expression()
	queue_redraw()


func _set_victory_timer(value: float) -> void:
	var clamped: float = maxf(0.0, value)
	if is_equal_approx(victory_timer, clamped):
		return
	victory_timer = clamped
	update_expression()
	queue_redraw()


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
	if not visible:
		return
	anim_time += delta
	if flap_timer > 0.0:
		flap_timer = maxf(0.0, flap_timer - delta)
	if victory_timer > 0.0:
		victory_timer = maxf(0.0, victory_timer - delta)
	_update_scarf_sway(delta)
	update_expression()

	var is_idle: bool = (
		velocity.length_squared() <= 25.0
		and flap_timer <= 0.0
		and victory_timer <= 0.0
		and not is_invulnerable
		and balloon_count > 0
	)
	if not is_idle:
		_redraw_accum = 0.0
		queue_redraw()
	else:
		_redraw_accum += delta
		if _redraw_accum >= IDLE_REDRAW_INTERVAL:
			_redraw_accum = 0.0
			queue_redraw()


func _update_scarf_sway(delta: float) -> void:
	var dir_sign: float = 1.0 if facing_dir >= 0.0 else -1.0
	var idle_x: float = -dir_sign * 7.5
	var target_x: float = clampf(idle_x - velocity.x * 0.08, -15.0, 15.0)
	var target_y: float = clampf(1.8 - velocity.y * 0.055, -8.5, 9.0)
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
	var suit_light: Color = suit_color.lightened(0.22)
	var scarf_color: Color = get_scarf_color()
	var helmet_color: Color = get_helmet_color()
	var helmet_trim: Color = Color("#FFF4D6")
	var goggle_lens: Color = Color("#FFE359") if player_index == 1 else Color("#7CFFB2")
	var skin_color: Color = Color("#FFD6B3")
	var skin_shade: Color = Color("#E8AE85")
	var boot_color: Color = Color("#633B22")
	var leather_color: Color = Color("#462818")
	var outline_color: Color = OUTLINE_COLOR

	# 1. Balloons rendered via BalloonVisual2D (~1.2x presence, centered on hurtbox)
	var vel_sway_x: float = clampf(-velocity.x * 0.032, -4.0, 4.0)
	if balloon_count >= 1:
		var bob1: float = sin(anim_time * 4.5) * 1.5
		var b1_pos: Vector2 = Vector2(-6.4 + vel_sway_x * 0.5, -21.0 + bob1) if balloon_count == 2 else Vector2(vel_sway_x * 0.5, -22.2 + bob1)
		var b1_anchor: Vector2 = Vector2(-2.4, -7.2) if balloon_count == 2 else Vector2(0.0, -7.2)
		BalloonVisual2D.draw_balloon(self, b1_anchor, b1_pos, 7.6, primary_balloon, anim_time, 0.0, vel_sway_x)
	if balloon_count >= 2:
		var bob2: float = sin(anim_time * 4.5 + 1.4) * 1.5
		var b2_pos: Vector2 = Vector2(6.4 + vel_sway_x * 0.5, -21.0 + bob2)
		var b2_anchor: Vector2 = Vector2(2.4, -7.2)
		BalloonVisual2D.draw_balloon(self, b2_anchor, b2_pos, 7.6, primary_balloon.lightened(0.10), anim_time, 1.4, vel_sway_x)

	# 2. Articulated multi-segment trailing scarf behind torso
	_draw_articulated_scarf(dir, scarf_color, outline_color)

	# 3. Back flapping arm/wing (drawn behind torso for clean depth)
	_draw_arms(dir, suit_color, suit_light, skin_color, outline_color, true)

	# 4. Chunky aviator boots (drawn just under jacket hem)
	_draw_boots(dir, boot_color, outline_color)

	# 5. Rounded belted flight jacket & harness straps
	_draw_flight_jacket(dir, suit_color, suit_dark, suit_light, leather_color, outline_color)

	# 6. Front flapping arm/wing (subtle motion swoosh when flapping)
	_draw_arms(dir, suit_color, suit_light, skin_color, outline_color, false)

	# 7. Cozy wrapped neck scarf collar
	_draw_scarf_collar(scarf_color, outline_color)

	# 8. Head, rounded specular aviator helmet, ear flaps & metallic goggles
	_draw_head_and_helmet(dir, skin_color, skin_shade, helmet_color, helmet_trim, goggle_lens, outline_color)

	# 9. Expressive brows, eyes, mouth, sweat drop & victory sparkles
	_draw_expression(dir, outline_color)

	# 10. Crisp P1 / P2 badge indicator above balloons or helmet
	_draw_player_badge(primary_balloon, scarf_color)


func _draw_articulated_scarf(dir: float, scarf_color: Color, outline_color: Color) -> void:
	var anchor: Vector2 = Vector2(-dir * 3.8, -5.8)
	var speed_factor: float = clampf(velocity.length() / 115.0, 0.4, 1.6)
	var seg_count: int = 4
	var spine: PackedVector2Array = PackedVector2Array()
	for i: int in range(seg_count + 1):
		var t: float = float(i) / float(seg_count)
		var wave_y: float = sin(anim_time * 12.5 - t * 3.4) * (2.6 * t) * speed_factor
		var wave_x: float = cos(anim_time * 9.0 - t * 2.2) * (0.9 * t) * speed_factor
		var pt: Vector2 = anchor if i == 0 else anchor + scarf_sway * (0.28 + 0.96 * t) + Vector2(wave_x, wave_y)
		spine.append(pt)

	# Articulated tapered multi-segment scarf with crisp #141824 outline (guaranteed triangulation-safe)
	var scarf_dark: Color = scarf_color.darkened(0.24)
	var scarf_light: Color = scarf_color.lightened(0.24)

	# Pass 1: Outer dark outline segments + rounded joints
	for i: int in range(seg_count):
		var t: float = float(i) / float(seg_count)
		var width_out: float = lerpf(6.0, 3.6, t)
		draw_line(spine[i], spine[i + 1], outline_color, width_out)
		draw_circle(spine[i + 1], width_out * 0.5, outline_color)

	# Pass 2: Shaded under-layer along the ribbon
	for i: int in range(seg_count):
		var t: float = float(i) / float(seg_count)
		var width_fill: float = lerpf(4.0, 2.0, t)
		draw_line(spine[i] + Vector2(0.0, 0.55), spine[i + 1] + Vector2(0.0, 0.55), scarf_dark, width_fill)

	# Pass 3: Bright main scarf fill + upper highlight edge
	for i: int in range(seg_count):
		var t: float = float(i) / float(seg_count)
		var width_fill: float = lerpf(3.6, 1.8, t)
		draw_line(spine[i], spine[i + 1], scarf_color, width_fill)
		draw_circle(spine[i + 1], width_fill * 0.5, scarf_color)
	draw_line(spine[0] + Vector2(0.0, -0.7), spine[2] + Vector2(0.0, -0.7), scarf_light, 0.95)

	# Bright tail accent stripes & fluttering fringe notch
	var stripe_a: Vector2 = spine[2].lerp(spine[3], 0.55)
	var stripe_b: Vector2 = spine[3].lerp(spine[4], 0.45)
	draw_circle(stripe_a, 1.25, Color("#FFF7E0"))
	draw_circle(stripe_b, 1.0, scarf_light)


func _draw_flight_jacket(
	dir: float,
	suit_color: Color,
	suit_dark: Color,
	suit_light: Color,
	leather_color: Color,
	outline_color: Color
) -> void:
	# Rounded trapezoidal aviator torso (~1.25x presence: 13.6w x 12.6h)
	var outer_torso: PackedVector2Array = _build_rounded_rect_poly(Rect2(-6.8, -6.2, 13.6, 12.6), 2.8)
	var inner_torso: PackedVector2Array = _build_rounded_rect_poly(Rect2(-5.7, -5.2, 11.4, 10.6), 2.2)
	draw_colored_polygon(outer_torso, outline_color)
	draw_colored_polygon(inner_torso, suit_color)

	# Side directional shading & bright shoulder highlight
	var shade_x: float = -5.7 if dir >= 0.0 else 2.2
	draw_rect(Rect2(shade_x, -4.6, 3.5, 9.4), suit_dark)
	var hi_x: float = 1.6 if dir >= 0.0 else -4.6
	draw_rect(Rect2(hi_x, -4.4, 3.0, 4.2), suit_light)

	# Center flight jacket zipper seam
	var zip_x: float = dir * 0.9
	draw_line(Vector2(zip_x, -4.8), Vector2(zip_x, 2.0), suit_dark.darkened(0.20), 1.0)

	# Cream parachute/balloon harness straps over shoulders
	draw_line(Vector2(-3.0, -5.2), Vector2(-2.8, 2.5), Color("#F2E5C8"), 1.6)
	draw_line(Vector2(3.0, -5.2), Vector2(2.8, 2.5), Color("#F2E5C8"), 1.6)
	draw_circle(Vector2(-2.9, -1.6), 0.75, Color("#FFD95A"))
	draw_circle(Vector2(2.9, -1.6), 0.75, Color("#FFD95A"))

	# Leather aviator belt & metallic brass buckle
	draw_rect(Rect2(-6.0, 2.0, 12.0, 2.6), outline_color)
	draw_rect(Rect2(-5.4, 2.3, 10.8, 2.0), leather_color)
	draw_rect(Rect2(-2.0 + dir * 0.5, 1.9, 4.0, 2.8), outline_color)
	draw_rect(Rect2(-1.4 + dir * 0.5, 2.3, 2.8, 2.0), Color("#FFD24C"))
	draw_rect(Rect2(-0.5 + dir * 0.5, 2.7, 1.1, 1.1), leather_color)


func _draw_scarf_collar(scarf_color: Color, outline_color: Color) -> void:
	var outer: PackedVector2Array = _build_rounded_rect_poly(Rect2(-6.5, -7.2, 13.0, 3.6), 1.6)
	var inner: PackedVector2Array = _build_rounded_rect_poly(Rect2(-5.5, -6.4, 11.0, 2.2), 1.1)
	draw_colored_polygon(outer, outline_color)
	draw_colored_polygon(inner, scarf_color)
	draw_line(Vector2(-4.4, -5.8), Vector2(4.4, -5.8), scarf_color.lightened(0.25), 0.9)


func _draw_arms(
	dir: float,
	suit_color: Color,
	suit_light: Color,
	skin_color: Color,
	outline_color: Color,
	back_pass: bool
) -> void:
	# Back arm sits on -dir side; front arm sits on +dir side
	var side: float = -dir if back_pass else dir
	var shoulder: Vector2 = Vector2(side * 5.2, -2.8)
	var elbow: Vector2
	var hand: Vector2
	var draw_flap_swoosh: bool = false

	if current_expression == FaceExpression.PANIC:
		var phase_offset: float = 0.0 if side < 0.0 else PI * 0.5
		var flail: float = sin(anim_time * 24.0 + phase_offset) * 3.0
		elbow = Vector2(side * 8.6, -6.2 + flail * 0.5)
		hand = Vector2(side * 10.2, -10.8 + flail)
	elif current_expression == FaceExpression.VICTORY:
		if not back_pass:
			var pump: float = sin(anim_time * 15.0) * 1.1
			elbow = Vector2(side * 8.8, -5.4 + pump * 0.5)
			hand = Vector2(side * 10.4, -10.4 + pump)
		else:
			elbow = Vector2(side * 8.2, -0.2)
			hand = Vector2(side * 10.2, 1.8)
	elif flap_timer > 0.0:
		var progress: float = 1.0 - clampf(flap_timer / 0.16, 0.0, 1.0)
		var sweep: float = sin(progress * PI)
		var tip_y: float = lerpf(-7.8, 3.2, progress) - sweep * 2.4
		var reach: float = 12.6 + sweep * 1.6
		elbow = Vector2(side * (reach * 0.68), tip_y * 0.58 - 1.4)
		hand = Vector2(side * reach, tip_y)
		draw_flap_swoosh = true
	else:
		var idle_bob: float = sin(anim_time * 4.4 + (0.0 if side < 0.0 else 0.7)) * 0.9
		elbow = Vector2(side * 8.4, -0.5 + idle_bob * 0.5)
		hand = Vector2(side * 11.2, 1.6 + idle_bob)

	# Subtle crisp motion arc while actively flapping
	if draw_flap_swoosh:
		var arc_center: Vector2 = Vector2(side * 5.2, -2.4)
		var arc_start: float = -1.2 if side > 0.0 else PI + 0.25
		var arc_end: float = 0.25 if side > 0.0 else PI + 1.2
		draw_arc(arc_center, 11.8, arc_start, arc_end, 8, Color(1.0, 1.0, 1.0, 0.42), 1.4)

	var arm_pts: PackedVector2Array = PackedVector2Array([shoulder, elbow, hand])
	var arm_fill: Color = suit_color.darkened(0.14) if back_pass else suit_color
	draw_polyline(arm_pts, outline_color, 5.2, false)
	draw_polyline(arm_pts, arm_fill, 3.2, false)
	if not back_pass:
		draw_line(shoulder, elbow, suit_light, 1.1)

	# Shearling cuff + aviator glove/hand
	var cuff_pos: Vector2 = elbow.lerp(hand, 0.68)
	draw_circle(cuff_pos, 1.8, outline_color)
	draw_circle(cuff_pos, 1.25, Color("#FFF4D6"))
	draw_circle(hand, 2.45, outline_color)
	draw_circle(hand, 1.75, skin_color)


func _draw_boots(dir: float, boot_color: Color, outline_color: Color) -> void:
	var kick_l: float = 0.0
	var kick_r: float = 0.0
	if current_expression == FaceExpression.PANIC:
		kick_l = sin(anim_time * 22.0) * 2.6
		kick_r = -kick_l
	elif flap_timer > 0.0:
		kick_l = -1.5
		kick_r = -1.5
	elif absf(velocity.x) > 15.0:
		kick_l = sin(anim_time * 10.5) * 1.4
		kick_r = -kick_l

	var toe_shift: float = dir * 1.1
	var boot_rects: Array[Rect2] = [
		Rect2(-6.2 + toe_shift * 0.45, 5.0 + kick_l, 5.6, 5.2),
		Rect2(0.6 + toe_shift * 0.45, 5.0 + kick_r, 5.6, 5.2),
	]
	for b_rect: Rect2 in boot_rects:
		var outer_b: PackedVector2Array = _build_rounded_rect_poly(b_rect, 1.8)
		var inner_b: PackedVector2Array = _build_rounded_rect_poly(b_rect.grow(-0.95), 1.3)
		draw_colored_polygon(outer_b, outline_color)
		draw_colored_polygon(inner_b, boot_color)
		# Lighter boot cuff & toe highlight + dark sole line
		draw_line(
			Vector2(b_rect.position.x + 1.2, b_rect.position.y + 1.3),
			Vector2(b_rect.end.x - 1.2, b_rect.position.y + 1.3),
			Color("#B58052"),
			1.1
		)
		draw_line(
			Vector2(b_rect.position.x + 1.0, b_rect.end.y - 1.2),
			Vector2(b_rect.end.x - 1.0, b_rect.end.y - 1.2),
			outline_color,
			1.2
		)


func _draw_head_and_helmet(
	dir: float,
	skin_color: Color,
	skin_shade: Color,
	helmet_color: Color,
	helmet_trim: Color,
	goggle_lens: Color,
	outline_color: Color
) -> void:
	# Rounded face silhouette (~11.6w x 8.4h)
	var face_outer: PackedVector2Array = _build_rounded_rect_poly(Rect2(-5.8, -14.0, 11.6, 8.6), 3.2)
	var face_inner: PackedVector2Array = _build_rounded_rect_poly(Rect2(-4.8, -13.0, 9.6, 6.8), 2.5)
	draw_colored_polygon(face_outer, outline_color)
	draw_colored_polygon(face_inner, skin_color)
	# Subtle chin/back cheek shadow for volume
	var shade_x: float = -4.6 if dir >= 0.0 else 2.2
	draw_rect(Rect2(shade_x, -11.4, 2.4, 4.6), Color(skin_shade.r, skin_shade.g, skin_shade.b, 0.55))

	# Rounded aviator helmet dome with crisp #141824 outline
	var dome_center: Vector2 = Vector2(0.0, -12.6)
	var helmet_outer: PackedVector2Array = _build_helmet_dome(dome_center, 7.6, 5.8)
	var helmet_inner: PackedVector2Array = _build_helmet_dome(dome_center, 6.4, 4.7)
	draw_colored_polygon(helmet_outer, outline_color)
	draw_colored_polygon(helmet_inner, helmet_color)

	# Helmet darker back shading + bright specular highlight arc on top crown
	var crown_hi: PackedVector2Array = _build_tilted_ellipse(Vector2(-1.6 * dir, -15.4), 2.8, 1.05, -0.25 * dir, 10)
	draw_colored_polygon(crown_hi, helmet_color.lightened(0.35))
	draw_circle(Vector2(-2.6 * dir, -15.6), 0.7, Color(1.0, 1.0, 1.0, 0.72))

	# Cream shearling helmet brow trim
	draw_line(Vector2(-6.2, -11.6), Vector2(6.2, -11.6), outline_color, 2.5)
	draw_line(Vector2(-5.8, -11.6), Vector2(5.8, -11.6), helmet_trim, 1.35)

	# Outlined aviator ear flap + brass rivet on trailing side
	var flap_x: float = -6.9 if dir >= 0.0 else 4.3
	draw_rect(Rect2(flap_x, -11.8, 2.7, 4.6), outline_color)
	draw_rect(Rect2(flap_x + 0.6, -11.2, 1.5, 3.4), helmet_color.darkened(0.18))
	draw_circle(Vector2(flap_x + 1.35, -9.2), 0.55, Color("#FFD24C"))

	# Reflective metallic aviator goggles perched on the brow
	var g_offset: float = 1.45 * dir
	draw_line(Vector2(-6.5, -13.6), Vector2(6.5, -13.6), outline_color, 2.4)
	draw_line(Vector2(-6.0, -13.6), Vector2(6.0, -13.6), Color("#464D63"), 1.2)

	var left_g: Vector2 = Vector2(-1.65 + g_offset, -13.7)
	var right_g: Vector2 = Vector2(2.45 + g_offset, -13.7)
	var g_centers: Array[Vector2] = [left_g, right_g]
	# Bridge between goggle rims
	draw_line(left_g + Vector2(1.8, 0.0), right_g + Vector2(-1.8, 0.0), Color("#B8C4D8"), 1.5)

	for gc: Vector2 in g_centers:
		# Outer dark ink rim
		draw_circle(gc, 2.95, outline_color)
		# Metallic silver/brass bezel
		draw_circle(gc, 2.35, Color("#CBD5E1"))
		draw_arc(gc, 2.2, 0.3, 2.4, 8, Color("#7A869E"), 0.85)
		# Reflective tinted lens
		draw_circle(gc, 1.65, goggle_lens.darkened(0.14))
		draw_circle(gc + Vector2(-0.25, -0.25), 1.2, goggle_lens)
		# Diagonal bright specular streak + glint dot
		draw_line(gc + Vector2(-1.0, -0.4), gc + Vector2(0.2, -1.2), Color(1.0, 1.0, 1.0, 0.92), 0.95)
		draw_circle(gc + Vector2(0.6, 0.55), 0.42, Color(1.0, 1.0, 1.0, 0.72))


func _draw_expression(dir: float, ink: Color) -> void:
	var fx: float = dir * 1.25
	var left_eye: Vector2 = Vector2(-1.7 + fx, -9.2)
	var right_eye: Vector2 = Vector2(2.3 + fx, -9.2)
	var mouth_pos: Vector2 = Vector2(0.35 + fx, -7.2)

	match current_expression:
		FaceExpression.HAPPY:
			# Soft rosy cheeks
			draw_circle(Vector2(-3.3 + fx, -7.7), 1.0, Color(0.98, 0.56, 0.56, 0.55))
			draw_circle(Vector2(3.7 + fx, -7.7), 1.0, Color(0.98, 0.56, 0.56, 0.55))
			# Bright expressive eyes with crisp catchlights & friendly brows
			draw_circle(left_eye, 1.35, ink)
			draw_circle(right_eye, 1.35, ink)
			draw_circle(left_eye + Vector2(-0.35, -0.4), 0.45, Color.WHITE)
			draw_circle(right_eye + Vector2(-0.35, -0.4), 0.45, Color.WHITE)
			draw_line(left_eye + Vector2(-1.1, -1.7), left_eye + Vector2(0.9, -1.9), ink, 0.95)
			draw_line(right_eye + Vector2(-0.9, -1.9), right_eye + Vector2(1.1, -1.7), ink, 0.95)
			# Cheerful curved smile
			draw_arc(mouth_pos + Vector2(0.0, -0.55), 1.85, 0.22, PI - 0.22, 8, ink, 1.2)

		FaceExpression.EFFORT:
			# Determined inward brows + energetic > < effort eyes
			draw_line(left_eye + Vector2(-1.3, -1.7), left_eye + Vector2(1.1, -0.9), ink, 1.2)
			draw_line(right_eye + Vector2(1.3, -1.7), right_eye + Vector2(-1.1, -0.9), ink, 1.2)
			draw_line(left_eye + Vector2(-1.2, -0.55), left_eye + Vector2(0.95, 0.15), ink, 1.25)
			draw_line(left_eye + Vector2(-1.1, 0.75), left_eye + Vector2(0.95, 0.15), ink, 1.15)
			draw_line(right_eye + Vector2(1.2, -0.55), right_eye + Vector2(-0.95, 0.15), ink, 1.25)
			draw_line(right_eye + Vector2(1.1, 0.75), right_eye + Vector2(-0.95, 0.15), ink, 1.15)
			# Puffed rosy cheeks & tight effort mouth
			draw_circle(Vector2(-3.2 + fx, -7.5), 1.2, Color(0.98, 0.48, 0.48, 0.78))
			draw_circle(Vector2(3.8 + fx, -7.5), 1.2, Color(0.98, 0.48, 0.48, 0.78))
			draw_circle(mouth_pos + Vector2(0.0, 0.1), 1.05, ink)
			draw_circle(mouth_pos + Vector2(0.0, 0.25), 0.45, Color("#F25C69"))

		FaceExpression.NERVOUS:
			# Raised worried brows + wide startled eyes with darting pupils
			draw_line(left_eye + Vector2(-1.3, -1.6), left_eye + Vector2(0.9, -2.1), ink, 1.0)
			draw_line(right_eye + Vector2(-0.9, -2.1), right_eye + Vector2(1.3, -1.6), ink, 1.0)
			draw_circle(left_eye, 1.75, ink)
			draw_circle(right_eye, 1.75, ink)
			draw_circle(left_eye, 1.35, Color.WHITE)
			draw_circle(right_eye, 1.35, Color.WHITE)
			var dart: float = sin(anim_time * 9.0) * 0.25
			draw_circle(left_eye + Vector2(0.25 * dir + dart, 0.15), 0.7, ink)
			draw_circle(right_eye + Vector2(0.25 * dir + dart, 0.15), 0.7, ink)
			# Trembling wavy nervous mouth
			var tremor: float = sin(anim_time * 22.0) * 0.4
			var m_pts: PackedVector2Array = PackedVector2Array([
				mouth_pos + Vector2(-1.9, 0.35 + tremor),
				mouth_pos + Vector2(-0.65, -0.45 - tremor),
				mouth_pos + Vector2(0.65, 0.45 + tremor),
				mouth_pos + Vector2(1.9, -0.35 - tremor),
			])
			draw_polyline(m_pts, ink, 1.15, false)

		FaceExpression.VICTORY:
			# Joyful ^ ^ eyes, rosy cheeks, beaming open smile & twinkling gold sparkles
			draw_circle(Vector2(-3.3 + fx, -7.6), 1.1, Color(0.98, 0.52, 0.54, 0.68))
			draw_circle(Vector2(3.8 + fx, -7.6), 1.1, Color(0.98, 0.52, 0.54, 0.68))
			draw_arc(left_eye + Vector2(0.0, 0.55), 1.4, PI + 0.30, TAU - 0.30, 8, ink, 1.35)
			draw_arc(right_eye + Vector2(0.0, 0.55), 1.4, PI + 0.30, TAU - 0.30, 8, ink, 1.35)
			# Open D-shaped beaming grin
			var grin_poly: PackedVector2Array = PackedVector2Array([
				mouth_pos + Vector2(-2.0, -0.45),
				mouth_pos + Vector2(2.0, -0.45),
				mouth_pos + Vector2(1.4, 1.05),
				mouth_pos + Vector2(0.0, 1.45),
				mouth_pos + Vector2(-1.4, 1.05),
			])
			draw_colored_polygon(grin_poly, ink)
			draw_line(mouth_pos + Vector2(-1.5, -0.1), mouth_pos + Vector2(1.5, -0.1), Color.WHITE, 0.9)
			var spark_a: float = 0.65 + 0.35 * sin(anim_time * 18.0)
			var spark_color: Color = Color(1.0, 0.92, 0.34, spark_a)
			_draw_tiny_sparkle(Vector2(-8.8, -16.5), 2.5, spark_color)
			_draw_tiny_sparkle(Vector2(8.8, -15.0), 2.1, spark_color)

		FaceExpression.PANIC:
			# High startled brows + spinning spiral eyes + wide screaming O mouth
			draw_line(left_eye + Vector2(-1.4, -2.0), left_eye + Vector2(0.8, -2.5), ink, 1.1)
			draw_line(right_eye + Vector2(-0.8, -2.5), right_eye + Vector2(1.4, -2.0), ink, 1.1)
			_draw_spiral_eye(left_eye, 1.9, anim_time * 15.0, ink)
			_draw_spiral_eye(right_eye, 1.9, -anim_time * 15.0, ink)
			draw_circle(mouth_pos + Vector2(0.0, 0.3), 1.75, ink)
			draw_circle(mouth_pos + Vector2(0.0, 0.65), 0.9, Color("#F54B5D"))

	# Animated teardrop sweat drop whenever flying with 1 balloon!
	if balloon_count == 1:
		var drop_cycle: float = fmod(anim_time * 2.2, 1.0)
		var drop_x: float = -5.8 if dir >= 0.0 else 5.8
		var drop_y: float = -12.0 + drop_cycle * 5.0
		var drop_alpha: float = 1.0 - maxf(0.0, (drop_cycle - 0.72) / 0.28)
		var drop_outline: Color = Color(ink.r, ink.g, ink.b, drop_alpha * 0.9)
		var drop_fill: Color = Color(0.42, 0.88, 1.0, drop_alpha)
		var outer_drop: PackedVector2Array = PackedVector2Array([
			Vector2(drop_x, drop_y - 2.9),
			Vector2(drop_x - 1.85, drop_y + 0.4),
			Vector2(drop_x, drop_y + 2.0),
			Vector2(drop_x + 1.85, drop_y + 0.4),
		])
		var inner_drop: PackedVector2Array = PackedVector2Array([
			Vector2(drop_x, drop_y - 2.1),
			Vector2(drop_x - 1.25, drop_y + 0.35),
			Vector2(drop_x, drop_y + 1.35),
			Vector2(drop_x + 1.25, drop_y + 0.35),
		])
		draw_colored_polygon(outer_drop, drop_outline)
		draw_colored_polygon(inner_drop, drop_fill)
		draw_circle(Vector2(drop_x - 0.35, drop_y - 0.1), 0.42, Color(1.0, 1.0, 1.0, drop_alpha))


func _draw_spiral_eye(center: Vector2, radius: float, phase: float, ink: Color) -> void:
	draw_circle(center, radius + 0.45, ink)
	draw_circle(center, radius, Color.WHITE)
	var pts: PackedVector2Array = PackedVector2Array()
	var steps: int = 14
	for i: int in range(steps):
		var t: float = float(i) / float(steps - 1)
		var angle: float = phase + t * TAU * 1.5
		var r: float = t * (radius * 0.90)
		pts.append(center + Vector2(cos(angle) * r, sin(angle) * r))
	draw_polyline(pts, ink, 1.0, false)


func _draw_tiny_sparkle(center: Vector2, size: float, color: Color) -> void:
	draw_line(center + Vector2(-size, 0.0), center + Vector2(size, 0.0), color, 1.15)
	draw_line(center + Vector2(0.0, -size), center + Vector2(0.0, size), color, 1.15)
	draw_circle(center, 0.7, Color(1.0, 1.0, 1.0, color.a))


func _draw_player_badge(accent_color: Color, text_color: Color) -> void:
	var badge_y: float = -36.5 if balloon_count > 0 else -23.0
	var pill_rect: Rect2 = Rect2(-8.0, badge_y - 4.2, 16.0, 8.0)
	draw_rect(pill_rect, Color(0.08, 0.09, 0.14, 0.80))
	draw_rect(pill_rect, Color(accent_color.r, accent_color.g, accent_color.b, 0.92), false, 1.1)

	# Crisp micro vector glyph "P" at left half
	var px: float = -5.2
	var py: float = badge_y - 2.2
	draw_line(Vector2(px, py), Vector2(px, py + 4.2), text_color, 1.1)
	draw_line(Vector2(px, py), Vector2(px + 2.6, py), text_color, 1.1)
	draw_line(Vector2(px + 2.6, py), Vector2(px + 2.6, py + 2.1), text_color, 1.1)
	draw_line(Vector2(px, py + 2.1), Vector2(px + 2.6, py + 2.1), text_color, 1.1)

	# Crisp micro vector glyph "1" or "2" at right half
	var dx: float = 1.2
	if player_index == 1:
		draw_line(Vector2(dx + 1.5, py), Vector2(dx + 1.5, py + 4.2), text_color, 1.1)
		draw_line(Vector2(dx + 0.5, py + 1.0), Vector2(dx + 1.5, py), text_color, 1.1)
		draw_line(Vector2(dx, py + 4.2), Vector2(dx + 3.0, py + 4.2), text_color, 1.1)
	else:
		draw_line(Vector2(dx, py), Vector2(dx + 3.0, py), text_color, 1.1)
		draw_line(Vector2(dx + 3.0, py), Vector2(dx + 3.0, py + 2.1), text_color, 1.1)
		draw_line(Vector2(dx, py + 2.1), Vector2(dx + 3.0, py + 2.1), text_color, 1.1)
		draw_line(Vector2(dx, py + 2.1), Vector2(dx, py + 4.2), text_color, 1.1)
		draw_line(Vector2(dx, py + 4.2), Vector2(dx + 3.0, py + 4.2), text_color, 1.1)


static func _ensure_luts() -> void:
	if _luts_ready:
		return
	_luts_ready = true
	var h_steps: int = 10
	_unit_helmet_10.resize(h_steps + 1)
	for i: int in range(h_steps + 1):
		var a: float = PI + (float(i) / float(h_steps)) * PI
		_unit_helmet_10[i] = Vector2(cos(a), sin(a))
	var c_steps: int = 8
	_unit_circle_8.resize(c_steps)
	for j: int in range(c_steps):
		var a2: float = (float(j) / float(c_steps)) * TAU
		_unit_circle_8[j] = Vector2(cos(a2), sin(a2))


static func _build_rounded_rect_poly(rect: Rect2, corner_r: float) -> PackedVector2Array:
	var r: float = minf(corner_r, minf(rect.size.x * 0.45, rect.size.y * 0.45))
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(8)
	pts[0] = Vector2(rect.position.x + r, rect.position.y)
	pts[1] = Vector2(rect.end.x - r, rect.position.y)
	pts[2] = Vector2(rect.end.x, rect.position.y + r)
	pts[3] = Vector2(rect.end.x, rect.end.y - r)
	pts[4] = Vector2(rect.end.x - r, rect.end.y)
	pts[5] = Vector2(rect.position.x + r, rect.end.y)
	pts[6] = Vector2(rect.position.x, rect.end.y - r)
	pts[7] = Vector2(rect.position.x, rect.position.y + r)
	return pts


static func _build_helmet_dome(center: Vector2, rx: float, ry: float) -> PackedVector2Array:
	_ensure_luts()
	var count: int = _unit_helmet_10.size()
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(count + 2)
	for i: int in range(count):
		var u: Vector2 = _unit_helmet_10[i]
		pts[i] = Vector2(center.x + u.x * rx, center.y + u.y * ry)
	pts[count] = center + Vector2(rx * 0.94, 1.2)
	pts[count + 1] = center + Vector2(-rx * 0.94, 1.2)
	return pts


static func _build_tilted_ellipse(
	center: Vector2,
	rx: float,
	ry: float,
	tilt_rad: float,
	_steps: int
) -> PackedVector2Array:
	_ensure_luts()
	var count: int = _unit_circle_8.size()
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(count)
	var c_t: float = cos(tilt_rad)
	var s_t: float = sin(tilt_rad)
	for i: int in range(count):
		var u: Vector2 = _unit_circle_8[i]
		var lx: float = u.x * rx
		var ly: float = u.y * ry
		pts[i] = Vector2(center.x + lx * c_t - ly * s_t, center.y + lx * s_t + ly * c_t)
	return pts
