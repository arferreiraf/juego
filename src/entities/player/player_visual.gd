class_name PlayerVisual
extends Node2D

## Detailed retro-modern aviator (~1.25x visual presence) with crisp #141824 outlines,
## specular helmet & metallic reflective goggles, multi-segment trailing scarf,
## fluid flapping arms, belted flight jacket & boots, 5 facial expressions,
## and static GPU-transformed BalloonVisual2D child nodes.
## Uses discrete pose-key quantization (~10 Hz) to eliminate per-frame _draw() overhead.

enum FaceExpression { HAPPY, EFFORT, NERVOUS, VICTORY, PANIC }

const OUTLINE_COLOR: Color = Color("#141824")
const POSE_FPS: float = 10.0

const P1_BALLOON_COLOR: Color = Color("#FA4757")
const P1_HELMET_COLOR: Color = Color("#FA4757")
const P1_SCARF_COLOR: Color = Color("#FFD93D")
const P1_SUIT_COLOR: Color = Color("#2563EB")

const P2_BALLOON_COLOR: Color = Color("#26B8FF")
const P2_HELMET_COLOR: Color = Color("#26B8FF")
const P2_SCARF_COLOR: Color = Color("#7CFF5B")
const P2_SUIT_COLOR: Color = Color("#5B3FD1")

static var _luts_ready: bool = false
static var _unit_helmet_10: PackedVector2Array = PackedVector2Array()
static var _unit_circle_8: PackedVector2Array = PackedVector2Array()

@export var player_index: int = 1 : set = _set_player_index

var balloon_count: int = 2 : set = _set_balloon_count
var facing_dir: float = 1.0
var flap_timer: float = 0.0 : set = _set_flap_timer
var victory_timer: float = 0.0 : set = _set_victory_timer
var anim_time: float = 0.0
var is_invulnerable: bool = false
var velocity: Vector2 = Vector2.ZERO
var scarf_sway: Vector2 = Vector2(-6.0, 1.5)
var current_expression: FaceExpression = FaceExpression.HAPPY

var _balloons_ready: bool = false
var _balloon_1: BalloonVisual2D = null
var _balloon_2: BalloonVisual2D = null
var _last_pose_key: int = -1
var _draw_count: int = 0


func _init() -> void:
	_ensure_balloons()


func _ready() -> void:
	_ensure_balloons()
	_refresh_balloon_configs()
	_update_balloons()
	_sync_pose_redraw(true)


func _ensure_balloons() -> void:
	if _balloons_ready:
		return
	_balloons_ready = true

	_balloon_1 = BalloonVisual2D.new()
	_balloon_1.name = "Balloon1"
	_balloon_1.z_index = -1
	add_child(_balloon_1)

	_balloon_2 = BalloonVisual2D.new()
	_balloon_2.name = "Balloon2"
	_balloon_2.z_index = -1
	add_child(_balloon_2)

	_refresh_balloon_configs()


func _refresh_balloon_configs() -> void:
	var primary_balloon: Color = get_balloon_color()
	if _balloon_1 != null:
		_balloon_1.configure(primary_balloon, 7.6, 13.8, false)
	if _balloon_2 != null:
		_balloon_2.configure(primary_balloon.lightened(0.10), 7.6, 13.8, false)


func _set_player_index(value: int) -> void:
	var clamped: int = clampi(value, 1, 2)
	if player_index == clamped:
		return
	player_index = clamped
	_refresh_balloon_configs()
	_sync_pose_redraw(true)


func _set_balloon_count(value: int) -> void:
	if balloon_count == value:
		return
	balloon_count = value
	update_expression()
	_update_balloons()
	_sync_pose_redraw(true)


func _set_flap_timer(value: float) -> void:
	var clamped: float = maxf(0.0, value)
	if is_equal_approx(flap_timer, clamped):
		return
	flap_timer = clamped
	update_expression()
	_sync_pose_redraw(false)


func _set_victory_timer(value: float) -> void:
	var clamped: float = maxf(0.0, value)
	if is_equal_approx(victory_timer, clamped):
		return
	victory_timer = clamped
	update_expression()
	_sync_pose_redraw(false)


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


func get_draw_count() -> int:
	return _draw_count


func get_pose_key() -> int:
	return _compute_pose_key()


func get_balloon_nodes() -> Array[BalloonVisual2D]:
	_ensure_balloons()
	return [_balloon_1, _balloon_2]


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
	_refresh_balloon_configs()
	_update_balloons()
	_sync_pose_redraw(false)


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

	# Cheap GPU transforms for flight tilt & floating balloons (0 redraws)
	rotation = clampf(velocity.x * 0.0007, -0.09, 0.09) if balloon_count > 0 else 0.0
	_update_balloons()

	# Only redraw character body when discrete quantized pose key changes
	_sync_pose_redraw(false)


func _update_balloons() -> void:
	_ensure_balloons()
	var blink_hidden: bool = is_invulnerable and fmod(anim_time * 14.0, 1.0) > 0.55
	var vel_sway_x: float = clampf(-velocity.x * 0.032, -4.0, 4.0)

	if _balloon_1 != null:
		_balloon_1.visible = (balloon_count >= 1) and not blink_hidden
		if _balloon_1.visible:
			var base_x1: float = -6.4 if balloon_count >= 2 else 0.0
			_balloon_1.apply_float_transform(Vector2(base_x1, -21.0), anim_time, 0.0, vel_sway_x, 1.0)

	if _balloon_2 != null:
		_balloon_2.visible = (balloon_count >= 2) and not blink_hidden
		if _balloon_2.visible:
			_balloon_2.apply_float_transform(Vector2(6.4, -21.0), anim_time, 1.4, vel_sway_x, 1.0)


func _sync_pose_redraw(force: bool) -> void:
	var new_key: int = _compute_pose_key()
	if force or new_key != _last_pose_key:
		_last_pose_key = new_key
		queue_redraw()


func _compute_pose_key() -> int:
	var dir_key: int = 1 if facing_dir >= 0.0 else 0
	var blink_hidden: int = 1 if (is_invulnerable and fmod(anim_time * 14.0, 1.0) > 0.55) else 0

	var wing_frame: int = 0
	if current_expression == FaceExpression.PANIC:
		wing_frame = int(floorf(anim_time * POSE_FPS)) % 3
	elif current_expression == FaceExpression.VICTORY:
		wing_frame = int(floorf(anim_time * 8.0)) % 2
	elif flap_timer > 0.0:
		var prog: float = 1.0 - clampf(flap_timer / 0.16, 0.0, 1.0)
		wing_frame = clampi(int(floorf(prog * 3.0)), 0, 2)
	else:
		wing_frame = int(floorf(anim_time * 3.0)) % 2

	var scarf_x_q: int = int(roundf(scarf_sway.x * 0.5))
	var scarf_y_q: int = int(roundf(scarf_sway.y * 0.5))
	var scarf_flutter: int = int(floorf(anim_time * POSE_FPS)) % 3 if velocity.length_squared() > 900.0 else (int(floorf(anim_time * 3.0)) % 2)
	var sweat_frame: int = int(floorf(anim_time * 6.0)) % 3 if balloon_count == 1 else 0
	var boot_frame: int = int(floorf(anim_time * 8.0)) % 2 if (absf(velocity.x) > 15.0 or current_expression == FaceExpression.PANIC) else 0

	var h: int = player_index
	h = h * 31 + balloon_count
	h = h * 31 + int(current_expression)
	h = h * 31 + dir_key
	h = h * 31 + blink_hidden
	h = h * 31 + wing_frame
	h = h * 31 + scarf_x_q
	h = h * 31 + scarf_y_q
	h = h * 31 + scarf_flutter
	h = h * 31 + sweat_frame
	h = h * 31 + boot_frame
	return h


func _update_scarf_sway(delta: float) -> void:
	var dir_sign: float = 1.0 if facing_dir >= 0.0 else -1.0
	var idle_x: float = -dir_sign * 7.5
	var target_x: float = clampf(idle_x - velocity.x * 0.08, -15.0, 15.0)
	var target_y: float = clampf(1.8 - velocity.y * 0.055, -8.5, 9.0)
	var target: Vector2 = Vector2(target_x, target_y)
	var blend: float = clampf(delta * 12.0, 0.0, 1.0)
	scarf_sway = scarf_sway.lerp(target, blend)


func _draw() -> void:
	_draw_count += 1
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

	var scarf_flutter: int = int(floorf(anim_time * POSE_FPS)) % 3 if velocity.length_squared() > 900.0 else (int(floorf(anim_time * 3.0)) % 2)
	var boot_frame: int = int(floorf(anim_time * 8.0)) % 2 if (absf(velocity.x) > 15.0 or current_expression == FaceExpression.PANIC) else 0
	var sweat_frame: int = int(floorf(anim_time * 6.0)) % 3

	# 1. Articulated multi-segment trailing scarf behind torso
	_draw_articulated_scarf(dir, scarf_color, outline_color, scarf_flutter)

	# 2. Back flapping arm/wing (drawn behind torso for clean depth)
	_draw_arms(dir, suit_color, suit_light, skin_color, outline_color, true)

	# 3. Chunky aviator boots (drawn just under jacket hem)
	_draw_boots(dir, boot_color, outline_color, boot_frame)

	# 4. Rounded belted flight jacket & harness straps
	_draw_flight_jacket(dir, suit_color, suit_dark, suit_light, leather_color, outline_color)

	# 5. Front flapping arm/wing
	_draw_arms(dir, suit_color, suit_light, skin_color, outline_color, false)

	# 6. Cozy wrapped neck scarf collar
	_draw_scarf_collar(scarf_color, outline_color)

	# 7. Head, rounded specular aviator helmet, ear flaps & metallic goggles
	_draw_head_and_helmet(dir, skin_color, skin_shade, helmet_color, helmet_trim, goggle_lens, outline_color)

	# 8. Expressive brows, eyes, mouth, sweat drop & victory sparkles
	_draw_expression(dir, outline_color, sweat_frame)

	# 9. Crisp P1 / P2 badge indicator
	_draw_player_badge(primary_balloon, scarf_color)


func _draw_articulated_scarf(dir: float, scarf_color: Color, outline_color: Color, flutter_idx: int) -> void:
	var anchor: Vector2 = Vector2(-dir * 3.8, -5.8)
	var speed_factor: float = clampf(velocity.length() / 115.0, 0.4, 1.5)
	var wave_offsets: Array[float] = [-1.8, 0.4, 1.8]
	var w_off: float = wave_offsets[flutter_idx % 3] * speed_factor
	var seg_count: int = 3
	var spine: PackedVector2Array = PackedVector2Array()
	spine.resize(seg_count + 1)
	for i: int in range(seg_count + 1):
		var t: float = float(i) / float(seg_count)
		var wy: float = w_off * t * (1.0 if (i % 2 == 1) else -0.6)
		spine[i] = anchor if i == 0 else anchor + scarf_sway * (0.30 + 0.92 * t) + Vector2(0.0, wy)

	var scarf_dark: Color = scarf_color.darkened(0.24)
	var scarf_light: Color = scarf_color.lightened(0.24)

	for i: int in range(seg_count):
		var t: float = float(i) / float(seg_count)
		var width_out: float = lerpf(5.8, 3.6, t)
		draw_line(spine[i], spine[i + 1], outline_color, width_out, false)

	for i: int in range(seg_count):
		var t: float = float(i) / float(seg_count)
		var width_fill: float = lerpf(3.8, 2.0, t)
		draw_line(spine[i] + Vector2(0.0, 0.5), spine[i + 1] + Vector2(0.0, 0.5), scarf_dark, width_fill, false)
		draw_line(spine[i], spine[i + 1], scarf_color, width_fill * 0.92, false)

	draw_line(spine[0] + Vector2(0.0, -0.7), spine[2] + Vector2(0.0, -0.7), scarf_light, 0.95, false)
	var stripe_a: Vector2 = spine[2].lerp(spine[3], 0.5)
	draw_rect(Rect2(stripe_a.x - 1.1, stripe_a.y - 1.1, 2.2, 2.2), Color("#FFF7E0"))


func _draw_flight_jacket(
	dir: float,
	suit_color: Color,
	suit_dark: Color,
	suit_light: Color,
	leather_color: Color,
	outline_color: Color
) -> void:
	var outer_torso: PackedVector2Array = _build_rounded_rect_poly(Rect2(-6.8, -6.2, 13.6, 12.6), 2.8)
	var inner_torso: PackedVector2Array = _build_rounded_rect_poly(Rect2(-5.7, -5.2, 11.4, 10.6), 2.2)
	draw_colored_polygon(outer_torso, outline_color)
	draw_colored_polygon(inner_torso, suit_color)

	var shade_x: float = -5.7 if dir >= 0.0 else 2.2
	draw_rect(Rect2(shade_x, -4.6, 3.5, 9.4), suit_dark)
	var hi_x: float = 1.6 if dir >= 0.0 else -4.6
	draw_rect(Rect2(hi_x, -4.4, 3.0, 4.2), suit_light)

	var zip_x: float = dir * 0.9
	draw_line(Vector2(zip_x, -4.8), Vector2(zip_x, 2.0), suit_dark.darkened(0.20), 1.0, false)

	draw_line(Vector2(-3.0, -5.2), Vector2(-2.8, 2.5), Color("#F2E5C8"), 1.6, false)
	draw_line(Vector2(3.0, -5.2), Vector2(2.8, 2.5), Color("#F2E5C8"), 1.6, false)
	draw_rect(Rect2(-3.6, -2.3, 1.4, 1.4), Color("#FFD95A"))
	draw_rect(Rect2(2.2, -2.3, 1.4, 1.4), Color("#FFD95A"))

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
	draw_line(Vector2(-4.4, -5.8), Vector2(4.4, -5.8), scarf_color.lightened(0.25), 0.9, false)


func _draw_arms(
	dir: float,
	suit_color: Color,
	suit_light: Color,
	skin_color: Color,
	outline_color: Color,
	back_pass: bool
) -> void:
	var side: float = -dir if back_pass else dir
	var shoulder: Vector2 = Vector2(side * 5.2, -2.8)
	var elbow: Vector2
	var hand: Vector2
	var draw_flap_swoosh: bool = false

	if current_expression == FaceExpression.PANIC:
		var flail_step: int = int(floorf(anim_time * POSE_FPS)) % 3
		var flail: float = (-2.6 if flail_step == 0 else (2.6 if flail_step == 2 else 0.0)) * (1.0 if side > 0.0 else -1.0)
		elbow = Vector2(side * 8.6, -6.2 + flail * 0.5)
		hand = Vector2(side * 10.2, -10.8 + flail)
	elif current_expression == FaceExpression.VICTORY:
		if not back_pass:
			var pump_step: int = int(floorf(anim_time * 8.0)) % 2
			var pump: float = -1.2 if pump_step == 0 else 1.0
			elbow = Vector2(side * 8.8, -5.4 + pump * 0.5)
			hand = Vector2(side * 10.4, -10.4 + pump)
		else:
			elbow = Vector2(side * 8.2, -0.2)
			hand = Vector2(side * 10.2, 1.8)
	elif flap_timer > 0.0:
		var progress: float = 1.0 - clampf(flap_timer / 0.16, 0.0, 1.0)
		var q_prog: float = float(clampi(int(floorf(progress * 3.0)), 0, 2)) / 2.0
		var sweep: float = sin(q_prog * PI)
		var tip_y: float = lerpf(-7.8, 3.2, q_prog) - sweep * 2.4
		var reach: float = 12.6 + sweep * 1.6
		elbow = Vector2(side * (reach * 0.68), tip_y * 0.58 - 1.4)
		hand = Vector2(side * reach, tip_y)
		draw_flap_swoosh = true
	else:
		var idle_step: int = int(floorf(anim_time * 3.0)) % 2
		var idle_bob: float = -0.8 if idle_step == 0 else 0.8
		elbow = Vector2(side * 8.4, -0.5 + idle_bob * 0.5)
		hand = Vector2(side * 11.2, 1.6 + idle_bob)

	if draw_flap_swoosh:
		var arc_center: Vector2 = Vector2(side * 5.2, -2.4)
		var arc_start: float = -1.2 if side > 0.0 else PI + 0.25
		var arc_end: float = 0.25 if side > 0.0 else PI + 1.2
		draw_arc(arc_center, 11.8, arc_start, arc_end, 6, Color(1.0, 1.0, 1.0, 0.42), 1.4)

	var arm_pts: PackedVector2Array = PackedVector2Array([shoulder, elbow, hand])
	var arm_fill: Color = suit_color.darkened(0.14) if back_pass else suit_color
	draw_polyline(arm_pts, outline_color, 5.2, false)
	draw_polyline(arm_pts, arm_fill, 3.2, false)
	if not back_pass:
		draw_line(shoulder, elbow, suit_light, 1.1, false)

	var cuff_pos: Vector2 = elbow.lerp(hand, 0.68)
	draw_rect(Rect2(cuff_pos.x - 1.6, cuff_pos.y - 1.6, 3.2, 3.2), outline_color)
	draw_rect(Rect2(cuff_pos.x - 1.0, cuff_pos.y - 1.0, 2.0, 2.0), Color("#FFF4D6"))
	draw_circle(hand, 2.3, outline_color)
	draw_circle(hand, 1.6, skin_color)


func _draw_boots(dir: float, boot_color: Color, outline_color: Color, boot_frame: int) -> void:
	var kick_l: float = 0.0
	var kick_r: float = 0.0
	if current_expression == FaceExpression.PANIC:
		kick_l = -2.2 if boot_frame == 0 else 2.2
		kick_r = -kick_l
	elif flap_timer > 0.0:
		kick_l = -1.5
		kick_r = -1.5
	elif absf(velocity.x) > 15.0:
		kick_l = -1.2 if boot_frame == 0 else 1.2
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
		draw_line(
			Vector2(b_rect.position.x + 1.2, b_rect.position.y + 1.3),
			Vector2(b_rect.end.x - 1.2, b_rect.position.y + 1.3),
			Color("#B58052"),
			1.1,
			false
		)
		draw_line(
			Vector2(b_rect.position.x + 1.0, b_rect.end.y - 1.2),
			Vector2(b_rect.end.x - 1.0, b_rect.end.y - 1.2),
			outline_color,
			1.2,
			false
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
	var face_outer: PackedVector2Array = _build_rounded_rect_poly(Rect2(-5.8, -14.0, 11.6, 8.6), 3.2)
	var face_inner: PackedVector2Array = _build_rounded_rect_poly(Rect2(-4.8, -13.0, 9.6, 6.8), 2.5)
	draw_colored_polygon(face_outer, outline_color)
	draw_colored_polygon(face_inner, skin_color)
	var shade_x: float = -4.6 if dir >= 0.0 else 2.2
	draw_rect(Rect2(shade_x, -11.4, 2.4, 4.6), Color(skin_shade.r, skin_shade.g, skin_shade.b, 0.55))

	var dome_center: Vector2 = Vector2(0.0, -12.6)
	var helmet_outer: PackedVector2Array = _build_helmet_dome(dome_center, 7.6, 5.8)
	var helmet_inner: PackedVector2Array = _build_helmet_dome(dome_center, 6.4, 4.7)
	draw_colored_polygon(helmet_outer, outline_color)
	draw_colored_polygon(helmet_inner, helmet_color)

	var crown_hi: PackedVector2Array = _build_tilted_ellipse(Vector2(-1.6 * dir, -15.4), 2.8, 1.05, -0.25 * dir, 8)
	draw_colored_polygon(crown_hi, helmet_color.lightened(0.35))
	draw_rect(Rect2(-3.2 * dir, -16.2, 1.3, 1.3), Color(1.0, 1.0, 1.0, 0.72))

	draw_line(Vector2(-6.2, -11.6), Vector2(6.2, -11.6), outline_color, 2.5, false)
	draw_line(Vector2(-5.8, -11.6), Vector2(5.8, -11.6), helmet_trim, 1.35, false)

	var flap_x: float = -6.9 if dir >= 0.0 else 4.3
	draw_rect(Rect2(flap_x, -11.8, 2.7, 4.6), outline_color)
	draw_rect(Rect2(flap_x + 0.6, -11.2, 1.5, 3.4), helmet_color.darkened(0.18))
	draw_rect(Rect2(flap_x + 0.85, -9.7, 1.0, 1.0), Color("#FFD24C"))

	var g_offset: float = 1.45 * dir
	draw_line(Vector2(-6.5, -13.6), Vector2(6.5, -13.6), outline_color, 2.4, false)
	draw_line(Vector2(-6.0, -13.6), Vector2(6.0, -13.6), Color("#464D63"), 1.2, false)

	var left_g: Vector2 = Vector2(-1.65 + g_offset, -13.7)
	var right_g: Vector2 = Vector2(2.45 + g_offset, -13.7)
	var g_centers: Array[Vector2] = [left_g, right_g]
	draw_line(left_g + Vector2(1.8, 0.0), right_g + Vector2(-1.8, 0.0), Color("#B8C4D8"), 1.5, false)

	for gc: Vector2 in g_centers:
		draw_circle(gc, 2.95, outline_color)
		draw_circle(gc, 2.35, Color("#CBD5E1"))
		draw_circle(gc, 1.65, goggle_lens.darkened(0.14))
		draw_circle(gc + Vector2(-0.25, -0.25), 1.2, goggle_lens)
		draw_line(gc + Vector2(-1.0, -0.4), gc + Vector2(0.2, -1.2), Color(1.0, 1.0, 1.0, 0.92), 0.95, false)
		draw_rect(Rect2(gc.x + 0.3, gc.y + 0.2, 0.8, 0.8), Color(1.0, 1.0, 1.0, 0.72))


func _draw_expression(dir: float, ink: Color, sweat_frame: int) -> void:
	var fx: float = dir * 1.25
	var left_eye: Vector2 = Vector2(-1.7 + fx, -9.2)
	var right_eye: Vector2 = Vector2(2.3 + fx, -9.2)
	var mouth_pos: Vector2 = Vector2(0.35 + fx, -7.2)

	match current_expression:
		FaceExpression.HAPPY:
			draw_rect(Rect2(-4.2 + fx, -8.5, 1.8, 1.6), Color(0.98, 0.56, 0.56, 0.55))
			draw_rect(Rect2(2.8 + fx, -8.5, 1.8, 1.6), Color(0.98, 0.56, 0.56, 0.55))
			draw_rect(Rect2(left_eye.x - 1.2, left_eye.y - 1.2, 2.4, 2.4), ink)
			draw_rect(Rect2(right_eye.x - 1.2, right_eye.y - 1.2, 2.4, 2.4), ink)
			draw_rect(Rect2(left_eye.x - 0.8, left_eye.y - 0.8, 0.9, 0.9), Color.WHITE)
			draw_rect(Rect2(right_eye.x - 0.8, right_eye.y - 0.8, 0.9, 0.9), Color.WHITE)
			draw_line(left_eye + Vector2(-1.1, -1.7), left_eye + Vector2(0.9, -1.9), ink, 0.95, false)
			draw_line(right_eye + Vector2(-0.9, -1.9), right_eye + Vector2(1.1, -1.7), ink, 0.95, false)
			draw_arc(mouth_pos + Vector2(0.0, -0.55), 1.85, 0.22, PI - 0.22, 6, ink, 1.2)

		FaceExpression.EFFORT:
			draw_line(left_eye + Vector2(-1.3, -1.7), left_eye + Vector2(1.1, -0.9), ink, 1.2, false)
			draw_line(right_eye + Vector2(1.3, -1.7), right_eye + Vector2(-1.1, -0.9), ink, 1.2, false)
			draw_line(left_eye + Vector2(-1.2, -0.55), left_eye + Vector2(0.95, 0.15), ink, 1.25, false)
			draw_line(left_eye + Vector2(-1.1, 0.75), left_eye + Vector2(0.95, 0.15), ink, 1.15, false)
			draw_line(right_eye + Vector2(1.2, -0.55), right_eye + Vector2(-0.95, 0.15), ink, 1.25, false)
			draw_line(right_eye + Vector2(1.1, 0.75), right_eye + Vector2(-0.95, 0.15), ink, 1.15, false)
			draw_rect(Rect2(-4.3 + fx, -8.5, 2.2, 2.0), Color(0.98, 0.48, 0.48, 0.78))
			draw_rect(Rect2(2.7 + fx, -8.5, 2.2, 2.0), Color(0.98, 0.48, 0.48, 0.78))
			draw_rect(Rect2(mouth_pos.x - 1.0, mouth_pos.y - 0.9, 2.0, 2.0), ink)
			draw_rect(Rect2(mouth_pos.x - 0.45, mouth_pos.y - 0.2, 0.9, 0.9), Color("#F25C69"))

		FaceExpression.NERVOUS:
			draw_line(left_eye + Vector2(-1.3, -1.6), left_eye + Vector2(0.9, -2.1), ink, 1.0, false)
			draw_line(right_eye + Vector2(-0.9, -2.1), right_eye + Vector2(1.3, -1.6), ink, 1.0, false)
			draw_rect(Rect2(left_eye.x - 1.6, left_eye.y - 1.6, 3.2, 3.2), ink)
			draw_rect(Rect2(right_eye.x - 1.6, right_eye.y - 1.6, 3.2, 3.2), ink)
			draw_rect(Rect2(left_eye.x - 1.2, left_eye.y - 1.2, 2.4, 2.4), Color.WHITE)
			draw_rect(Rect2(right_eye.x - 1.2, right_eye.y - 1.2, 2.4, 2.4), Color.WHITE)
			var dart: float = -0.25 if (sweat_frame == 0) else (0.25 if sweat_frame == 2 else 0.0)
			draw_rect(Rect2(left_eye.x + 0.25 * dir + dart - 0.6, left_eye.y - 0.5, 1.2, 1.2), ink)
			draw_rect(Rect2(right_eye.x + 0.25 * dir + dart - 0.6, right_eye.y - 0.5, 1.2, 1.2), ink)
			var tremor: float = -0.35 if (sweat_frame % 2 == 0) else 0.35
			var m_pts: PackedVector2Array = PackedVector2Array([
				mouth_pos + Vector2(-1.9, 0.35 + tremor),
				mouth_pos + Vector2(-0.65, -0.45 - tremor),
				mouth_pos + Vector2(0.65, 0.45 + tremor),
				mouth_pos + Vector2(1.9, -0.35 - tremor),
			])
			draw_polyline(m_pts, ink, 1.15, false)

		FaceExpression.VICTORY:
			draw_rect(Rect2(-4.3 + fx, -8.6, 2.0, 1.8), Color(0.98, 0.52, 0.54, 0.68))
			draw_rect(Rect2(2.8 + fx, -8.6, 2.0, 1.8), Color(0.98, 0.52, 0.54, 0.68))
			draw_arc(left_eye + Vector2(0.0, 0.55), 1.4, PI + 0.30, TAU - 0.30, 5, ink, 1.35)
			draw_arc(right_eye + Vector2(0.0, 0.55), 1.4, PI + 0.30, TAU - 0.30, 5, ink, 1.35)
			var grin_poly: PackedVector2Array = PackedVector2Array([
				mouth_pos + Vector2(-2.0, -0.45),
				mouth_pos + Vector2(2.0, -0.45),
				mouth_pos + Vector2(1.4, 1.05),
				mouth_pos + Vector2(0.0, 1.45),
				mouth_pos + Vector2(-1.4, 1.05),
			])
			draw_colored_polygon(grin_poly, ink)
			draw_line(mouth_pos + Vector2(-1.5, -0.1), mouth_pos + Vector2(1.5, -0.1), Color.WHITE, 0.9, false)
			var spark_a: float = 0.95 if (sweat_frame % 2 == 0) else 0.55
			var spark_color: Color = Color(1.0, 0.92, 0.34, spark_a)
			_draw_tiny_sparkle(Vector2(-8.8, -16.5), 2.5, spark_color)
			_draw_tiny_sparkle(Vector2(8.8, -15.0), 2.1, spark_color)

		FaceExpression.PANIC:
			draw_line(left_eye + Vector2(-1.4, -2.0), left_eye + Vector2(0.8, -2.5), ink, 1.1, false)
			draw_line(right_eye + Vector2(-0.8, -2.5), right_eye + Vector2(1.4, -2.0), ink, 1.1, false)
			_draw_spiral_eye(left_eye, 1.9, float(sweat_frame) * 1.4, ink)
			_draw_spiral_eye(right_eye, 1.9, -float(sweat_frame) * 1.4, ink)
			draw_circle(mouth_pos + Vector2(0.0, 0.3), 1.75, ink)
			draw_rect(Rect2(mouth_pos.x - 0.8, mouth_pos.y - 0.1, 1.6, 1.6), Color("#F54B5D"))

	if balloon_count == 1:
		var drop_cycle: float = float(sweat_frame) * 0.34
		var drop_x: float = -5.8 if dir >= 0.0 else 5.8
		var drop_y: float = -12.0 + drop_cycle * 4.5
		var drop_alpha: float = 1.0 - maxf(0.0, (drop_cycle - 0.65) / 0.35)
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


func _draw_spiral_eye(center: Vector2, radius: float, phase: float, ink: Color) -> void:
	draw_circle(center, radius + 0.45, ink)
	draw_circle(center, radius, Color.WHITE)
	var pts: PackedVector2Array = PackedVector2Array()
	var steps: int = 8
	for i: int in range(steps):
		var t: float = float(i) / float(steps - 1)
		var angle: float = phase + t * TAU * 1.4
		var r: float = t * (radius * 0.90)
		pts.append(center + Vector2(cos(angle) * r, sin(angle) * r))
	draw_polyline(pts, ink, 1.0, false)


func _draw_tiny_sparkle(center: Vector2, size: float, color: Color) -> void:
	draw_line(center + Vector2(-size, 0.0), center + Vector2(size, 0.0), color, 1.15, false)
	draw_line(center + Vector2(0.0, -size), center + Vector2(0.0, size), color, 1.15, false)
	draw_rect(Rect2(center.x - 0.6, center.y - 0.6, 1.2, 1.2), Color(1.0, 1.0, 1.0, color.a))


func _draw_player_badge(accent_color: Color, text_color: Color) -> void:
	var badge_y: float = -36.5 if balloon_count > 0 else -23.0
	var pill_rect: Rect2 = Rect2(-8.0, badge_y - 4.2, 16.0, 8.0)
	draw_rect(pill_rect, Color(0.08, 0.09, 0.14, 0.80))
	draw_rect(pill_rect, Color(accent_color.r, accent_color.g, accent_color.b, 0.92), false, 1.1)

	var px: float = -5.2
	var py: float = badge_y - 2.2
	draw_line(Vector2(px, py), Vector2(px, py + 4.2), text_color, 1.1, false)
	draw_line(Vector2(px, py), Vector2(px + 2.6, py), text_color, 1.1, false)
	draw_line(Vector2(px + 2.6, py), Vector2(px + 2.6, py + 2.1), text_color, 1.1, false)
	draw_line(Vector2(px, py + 2.1), Vector2(px + 2.6, py + 2.1), text_color, 1.1, false)

	var dx: float = 1.2
	if player_index == 1:
		draw_line(Vector2(dx + 1.5, py), Vector2(dx + 1.5, py + 4.2), text_color, 1.1, false)
		draw_line(Vector2(dx + 0.5, py + 1.0), Vector2(dx + 1.5, py), text_color, 1.1, false)
		draw_line(Vector2(dx, py + 4.2), Vector2(dx + 3.0, py + 4.2), text_color, 1.1, false)
	else:
		draw_line(Vector2(dx, py), Vector2(dx + 3.0, py), text_color, 1.1, false)
		draw_line(Vector2(dx + 3.0, py), Vector2(dx + 3.0, py + 2.1), text_color, 1.1, false)
		draw_line(Vector2(dx, py + 2.1), Vector2(dx + 3.0, py + 2.1), text_color, 1.1, false)
		draw_line(Vector2(dx, py + 2.1), Vector2(dx, py + 4.2), text_color, 1.1, false)
		draw_line(Vector2(dx, py + 4.2), Vector2(dx + 3.0, py + 4.2), text_color, 1.1, false)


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
