class_name EnemyVisual
extends Node2D

## Detailed retro-modern 3-tier mischievous aviator birds (~1.25x visual presence)
## with crisp #141824 outlines, arcing feathered wings, beaks, crests, tier gear,
## billowed paneled parachute, puffed inflate pump animation, and a static
## GPU-transformed BalloonVisual2D child node. Uses discrete pose-key quantization (~10 Hz).

const OUTLINE_COLOR: Color = Color("#141824")
const POSE_FPS: float = 10.0

static var _luts_ready: bool = false
static var _unit_oval_10: PackedVector2Array = PackedVector2Array()
static var _unit_half_dome_8: PackedVector2Array = PackedVector2Array()

@export_range(1, 3) var tier: int = 1 : set = _set_tier

var state_name: StringName = &"INFLATE"
var inflate_progress: float = 0.0
var facing_dir: float = 1.0
var anim_time: float = 0.0
var flap_timer: float = 0.0
var velocity: Vector2 = Vector2.ZERO

var _balloon_ready: bool = false
var _balloon_node: BalloonVisual2D = null
var _last_pose_key: int = -1
var _draw_count: int = 0


func _init() -> void:
	_ensure_balloon()


func _ready() -> void:
	_ensure_balloon()
	_refresh_balloon_config()
	_update_balloon()
	_sync_pose_redraw(true)


func _ensure_balloon() -> void:
	if _balloon_ready:
		return
	_balloon_ready = true
	_balloon_node = BalloonVisual2D.new()
	_balloon_node.name = "Balloon"
	_balloon_node.z_index = -1
	add_child(_balloon_node)
	_refresh_balloon_config()


func _refresh_balloon_config() -> void:
	if _balloon_node != null:
		_balloon_node.configure(get_balloon_color(), 8.0, 12.0, tier == 3)


func _set_tier(value: int) -> void:
	var clamped: int = clampi(value, 1, 3)
	if tier == clamped:
		return
	tier = clamped
	_refresh_balloon_config()
	_sync_pose_redraw(true)


func get_body_color() -> Color:
	match tier:
		2:
			return Color("#D92B3A")
		3:
			return Color("#6C3CE0")
		_:
			return Color("#1EB886")


func get_balloon_color() -> Color:
	match tier:
		2:
			return Color("#F533A5")
		3:
			return Color("#2CE4EB")
		_:
			return Color("#FF9A26")


func get_draw_count() -> int:
	return _draw_count


func get_pose_key() -> int:
	return _compute_pose_key()


func get_balloon_node() -> BalloonVisual2D:
	_ensure_balloon()
	return _balloon_node


func sync_from(other: EnemyVisual) -> void:
	tier = other.tier
	state_name = other.state_name
	inflate_progress = other.inflate_progress
	facing_dir = other.facing_dir
	anim_time = other.anim_time
	flap_timer = other.flap_timer
	velocity = other.velocity
	_refresh_balloon_config()
	_update_balloon()
	_sync_pose_redraw(false)


func _process(delta: float) -> void:
	if not visible:
		return
	anim_time += delta
	if flap_timer > 0.0:
		flap_timer = maxf(0.0, flap_timer - delta)
	_update_balloon()
	_sync_pose_redraw(false)


func _update_balloon() -> void:
	_ensure_balloon()
	if _balloon_node == null:
		return
	var show_b: bool = (state_name == &"INFLATE" or state_name == &"FLY")
	_balloon_node.visible = show_b
	if not show_b:
		return
	var vel_sway_x: float = clampf(-velocity.x * 0.03, -3.6, 3.6)
	var b_scale: float = clampf(inflate_progress, 0.20, 1.0) if state_name == &"INFLATE" else 1.0
	_balloon_node.apply_float_transform(Vector2(0.0, -19.5), anim_time, float(tier) * 0.9, vel_sway_x, b_scale)


func _sync_pose_redraw(force: bool) -> void:
	var new_key: int = _compute_pose_key()
	if force or new_key != _last_pose_key:
		_last_pose_key = new_key
		queue_redraw()


func _compute_pose_key() -> int:
	var dir_key: int = 1 if facing_dir >= 0.0 else 0
	var state_id: int = 0
	match state_name:
		&"FLY":
			state_id = 1
		&"PARACHUTE":
			state_id = 2
		&"LANDED":
			state_id = 3
		&"DEFEATED":
			state_id = 4

	var wing_frame: int = 0
	if state_name == &"FLY":
		var rate: float = POSE_FPS if flap_timer > 0.0 else 5.0
		wing_frame = int(floorf(anim_time * rate)) % 3
	elif state_name == &"PARACHUTE":
		wing_frame = int(floorf(anim_time * POSE_FPS)) % 3
	elif state_name == &"INFLATE":
		wing_frame = int(floorf(anim_time * 6.0)) % 2
	elif state_name == &"DEFEATED":
		wing_frame = int(floorf(anim_time * POSE_FPS)) % 3

	var inflate_step: int = clampi(int(floorf(inflate_progress * 4.0)), 0, 4) if state_name == &"INFLATE" else 0
	var h: int = tier
	h = h * 31 + state_id
	h = h * 31 + dir_key
	h = h * 31 + wing_frame
	h = h * 31 + inflate_step
	return h


func _draw() -> void:
	_draw_count += 1
	var dir: float = 1.0 if facing_dir >= 0.0 else -1.0
	var body_color: Color = get_body_color()
	var balloon_color: Color = get_balloon_color()
	var belly_color: Color = _get_belly_color()
	var feet_color: Color = _get_feet_color()
	var outline_color: Color = OUTLINE_COLOR

	var wing_frame: int = 0
	if state_name == &"FLY":
		var rate: float = POSE_FPS if flap_timer > 0.0 else 5.0
		wing_frame = int(floorf(anim_time * rate)) % 3
	elif state_name == &"PARACHUTE" or state_name == &"DEFEATED":
		wing_frame = int(floorf(anim_time * POSE_FPS)) % 3
	elif state_name == &"INFLATE":
		wing_frame = int(floorf(anim_time * 6.0)) % 2

	var body_offset_y: float = 0.0
	var pump_pulse: float = 0.0
	if state_name == &"INFLATE":
		pump_pulse = 1.0 if (wing_frame == 1) else 0.0
		body_offset_y = pump_pulse * 1.1

	# 1. Inflate bellows / Parachute canopy
	if state_name == &"INFLATE":
		_draw_inflate_puffs(dir, body_offset_y, pump_pulse)
	elif state_name == &"PARACHUTE":
		_draw_parachute_canopy(balloon_color, outline_color, wing_frame)

	# 2. Tier 3 royal flowing cape or Tier 2 ace bandana tail behind body
	if tier == 3:
		_draw_baron_cape(dir, body_offset_y, outline_color, wing_frame)
	elif tier == 2:
		_draw_ace_bandana_tail(dir, body_offset_y, outline_color, wing_frame)

	# 3. Tail feathers poking behind torso
	_draw_tail_feathers(dir, body_color, outline_color, body_offset_y)

	# 4. Arcing feathered wings
	_draw_feathered_wings(body_color, outline_color, body_offset_y, wing_frame)

	# 5. Taloned aviator bird feet
	_draw_feet(dir, feet_color, outline_color, body_offset_y, wing_frame)

	# 6. Plump rounded bird torso, feathered belly & tier chest trim
	_draw_bird_torso(dir, body_color, belly_color, outline_color, body_offset_y, pump_pulse)

	# 7. Rounded bird head + crest feathers
	_draw_bird_head(dir, body_color, outline_color, body_offset_y)

	# 8. Tier headgear & signature accessories
	_draw_tier_headgear(dir, body_offset_y, outline_color)

	# 9. Expressive eyes, brows, cheeks & articulated beak
	_draw_face_expression(dir, body_offset_y, pump_pulse, wing_frame, outline_color)


func _get_belly_color() -> Color:
	match tier:
		2:
			return Color("#FFE2A8")
		3:
			return Color("#FFD95A")
		_:
			return Color("#B8FAD8")


func _get_feet_color() -> Color:
	match tier:
		2:
			return Color("#FFB833")
		3:
			return Color("#FFD84D")
		_:
			return Color("#FF9429")


func _draw_inflate_puffs(dir: float, offset_y: float, pump_pulse: float) -> void:
	var pump_base: Vector2 = Vector2(dir * 5.8, -1.5 + offset_y)
	var bellows_h: float = 3.8 - pump_pulse * 1.4
	draw_rect(Rect2(pump_base.x - 2.2, pump_base.y - bellows_h, 4.4, bellows_h), OUTLINE_COLOR)
	draw_rect(Rect2(pump_base.x - 1.5, pump_base.y - bellows_h + 0.6, 3.0, maxf(0.8, bellows_h - 1.2)), Color("#F2A83B"))
	var puff_y: float = -12.0 if pump_pulse > 0.5 else -14.8
	draw_rect(Rect2(dir * 1.2 - 1.1, puff_y - 1.1, 2.2, 2.2), Color(0.95, 0.99, 1.0, 0.78))


func _draw_parachute_canopy(accent_color: Color, outline_color: Color, wing_frame: int) -> void:
	var sway_x: float = (-1.6 if wing_frame == 0 else (1.6 if wing_frame == 2 else 0.0))
	var canopy_center: Vector2 = Vector2(sway_x, -17.0)
	var rx: float = 15.0
	var ry: float = 12.6
	var rim_y: float = canopy_center.y - 0.8

	var cord_col: Color = Color(0.94, 0.96, 1.0, 0.92)
	draw_line(Vector2(-4.8, -5.5), Vector2(canopy_center.x - rx * 0.92, rim_y), outline_color, 1.7, false)
	draw_line(Vector2(-4.8, -5.5), Vector2(canopy_center.x - rx * 0.92, rim_y), cord_col, 0.95, false)
	draw_line(Vector2(-1.6, -6.2), Vector2(canopy_center.x - rx * 0.34, rim_y - 0.6), cord_col, 0.9, false)
	draw_line(Vector2(1.6, -6.2), Vector2(canopy_center.x + rx * 0.34, rim_y - 0.6), cord_col, 0.9, false)
	draw_line(Vector2(4.8, -5.5), Vector2(canopy_center.x + rx * 0.92, rim_y), outline_color, 1.7, false)
	draw_line(Vector2(4.8, -5.5), Vector2(canopy_center.x + rx * 0.92, rim_y), cord_col, 0.95, false)

	var inner_rim: PackedVector2Array = PackedVector2Array([
		Vector2(canopy_center.x - rx, rim_y),
		Vector2(canopy_center.x, rim_y + 2.6),
		Vector2(canopy_center.x + rx, rim_y),
		Vector2(canopy_center.x, rim_y - 2.6),
	])
	draw_colored_polygon(inner_rim, accent_color.darkened(0.55))

	var cream: Color = Color("#FFF7E4")
	var panel_colors: Array[Color] = [
		accent_color,
		cream,
		accent_color.lightened(0.08),
		cream,
		accent_color,
	]
	var panel_count: int = panel_colors.size()
	var outer_arch: PackedVector2Array = PackedVector2Array()
	for s: int in range(panel_count):
		var a0: float = PI + (float(s) / float(panel_count)) * PI
		var a1: float = PI + (float(s + 1) / float(panel_count)) * PI
		var a_mid: float = (a0 + a1) * 0.5
		var p0: Vector2 = canopy_center + Vector2(cos(a0) * rx, sin(a0) * ry)
		var pm: Vector2 = canopy_center + Vector2(cos(a_mid) * rx, sin(a_mid) * ry * 1.04)
		var p1: Vector2 = canopy_center + Vector2(cos(a1) * rx, sin(a1) * ry)
		var b0: Vector2 = Vector2(canopy_center.x + cos(a0) * rx * 0.96, rim_y)
		var b1: Vector2 = Vector2(canopy_center.x + cos(a1) * rx * 0.96, rim_y)

		var panel_poly: PackedVector2Array = PackedVector2Array([p0, pm, p1, b1, b0])
		draw_colored_polygon(panel_poly, panel_colors[s])
		draw_line(p0, b0, outline_color, 0.85, false)
		if s == 0:
			outer_arch.append(p0)
		outer_arch.append(pm)
		outer_arch.append(p1)

	draw_polyline(outer_arch, outline_color, 1.65, false)
	draw_line(Vector2(canopy_center.x - rx, rim_y), Vector2(canopy_center.x + rx, rim_y), outline_color, 1.35, false)
	draw_rect(Rect2(canopy_center.x - 1.5, canopy_center.y - ry - 1.7, 3.0, 3.0), outline_color)
	draw_rect(Rect2(canopy_center.x - 0.9, canopy_center.y - ry - 1.1, 1.8, 1.8), Color("#FFD84D"))


func _draw_ace_bandana_tail(dir: float, offset_y: float, outline_color: Color, wing_frame: int) -> void:
	var anchor: Vector2 = Vector2(-dir * 5.2, -10.4 + offset_y)
	var flutter: float = -1.6 if wing_frame == 0 else (1.6 if wing_frame == 2 else 0.0)
	var mid: Vector2 = anchor + Vector2(-dir * 5.6, -1.0 + flutter)
	var tip: Vector2 = anchor + Vector2(-dir * 10.8, 0.8 - flutter)
	var tail_pts: PackedVector2Array = PackedVector2Array([anchor, mid, tip])
	draw_polyline(tail_pts, outline_color, 4.2, false)
	draw_polyline(tail_pts, Color("#FF3355"), 2.5, false)


func _draw_baron_cape(dir: float, offset_y: float, outline_color: Color, wing_frame: int) -> void:
	var shoulder_back: Vector2 = Vector2(-dir * 4.6, -5.0 + offset_y)
	var billow: float = -1.5 if wing_frame == 0 else (1.5 if wing_frame == 2 else 0.0)
	var tail_reach: float = clampf(9.2 - dir * velocity.x * 0.03, 6.2, 12.6)
	var cape_poly: PackedVector2Array = PackedVector2Array([
		shoulder_back,
		shoulder_back + Vector2(-dir * (tail_reach * 0.78), 2.2 + billow * 0.5),
		shoulder_back + Vector2(-dir * tail_reach, 9.8 + billow),
		shoulder_back + Vector2(-dir * (tail_reach * 0.42), 11.4 + billow * 0.4),
		Vector2(-dir * 2.0, 5.2 + offset_y),
	])
	draw_colored_polygon(cape_poly, Color("#B81D4E"))
	draw_line(cape_poly[2], cape_poly[3], Color("#FFD84D"), 1.6, false)
	var loop: PackedVector2Array = PackedVector2Array([
		cape_poly[0], cape_poly[1], cape_poly[2], cape_poly[3], cape_poly[4], cape_poly[0]
	])
	draw_polyline(loop, outline_color, 1.2, false)


func _draw_tail_feathers(dir: float, body_color: Color, outline_color: Color, offset_y: float) -> void:
	var base: Vector2 = Vector2(-dir * 5.2, 2.0 + offset_y)
	var tail: PackedVector2Array = PackedVector2Array([
		base + Vector2(0.0, -2.2),
		base + Vector2(-dir * 5.2, -2.8),
		base + Vector2(-dir * 4.0, -0.4),
		base + Vector2(-dir * 5.8, 1.8),
		base + Vector2(0.0, 2.6),
	])
	draw_colored_polygon(tail, body_color.darkened(0.22))
	var loop: PackedVector2Array = PackedVector2Array([
		tail[0], tail[1], tail[2], tail[3], tail[4], tail[0]
	])
	draw_polyline(loop, outline_color, 1.1, false)


func _draw_feathered_wings(body_color: Color, outline_color: Color, offset_y: float, wing_frame: int) -> void:
	var wing_color: Color = body_color.darkened(0.14)
	var wing_tip_hi: Color = body_color.lightened(0.18)
	var angle_rad: float = 0.0
	var reach: float = 11.8

	match state_name:
		&"FLY":
			var fly_angles: Array[float] = [-0.62, -0.14, 0.34]
			angle_rad = fly_angles[wing_frame % 3]
			reach = 13.4 if flap_timer > 0.0 else 12.2
		&"PARACHUTE":
			var para_angles: Array[float] = [-0.90, -0.58, -0.24]
			angle_rad = para_angles[wing_frame % 3]
			reach = 11.6
		&"INFLATE":
			angle_rad = 0.25 if wing_frame == 1 else 0.05
			reach = 10.2
		&"LANDED":
			angle_rad = 0.45
			reach = 9.0
		&"DEFEATED":
			angle_rad = -0.72
			reach = 12.8

	var ca: float = cos(angle_rad)
	var sa: float = sin(angle_rad)
	for side: float in [-1.0, 1.0]:
		var shoulder: Vector2 = Vector2(side * 5.6, -2.8 + offset_y)
		var tip_main: Vector2 = shoulder + Vector2(side * reach * ca, reach * sa)
		var mid_top: Vector2 = shoulder + Vector2(side * reach * 0.56 * ca, reach * 0.56 * sa - 2.4)
		var feather_2: Vector2 = shoulder + Vector2(side * (reach - 1.6) * ca, (reach - 1.6) * sa + 2.8)
		var feather_3: Vector2 = shoulder + Vector2(side * (reach - 3.8) * ca, (reach - 3.8) * sa + 4.4)
		var under_root: Vector2 = Vector2(side * 5.0, 2.2 + offset_y)

		var wing_poly: PackedVector2Array = PackedVector2Array([
			shoulder,
			mid_top,
			tip_main,
			feather_2,
			feather_3,
			under_root,
		])
		draw_colored_polygon(wing_poly, wing_color)
		draw_line(shoulder, mid_top.lerp(tip_main, 0.7), wing_tip_hi, 1.25, false)

		var loop: PackedVector2Array = PackedVector2Array([
			wing_poly[0], wing_poly[1], wing_poly[2], wing_poly[3], wing_poly[4], wing_poly[5], wing_poly[0]
		])
		draw_polyline(loop, outline_color, 1.25, false)


func _draw_bird_torso(
	dir: float,
	body_color: Color,
	belly_color: Color,
	outline_color: Color,
	offset_y: float,
	pump_pulse: float
) -> void:
	var puff_x: float = pump_pulse * 1.1 if state_name == &"INFLATE" else 0.0
	var center: Vector2 = Vector2(0.0, offset_y)
	var outer: PackedVector2Array = _build_oval_poly(center, 7.6 + puff_x, 7.0, 10)
	var inner: PackedVector2Array = _build_oval_poly(center, 6.4 + puff_x, 5.8, 10)
	draw_colored_polygon(outer, outline_color)
	draw_colored_polygon(inner, body_color)

	var belly: PackedVector2Array = _build_oval_poly(Vector2(dir * 0.8, 1.2 + offset_y), 4.3 + puff_x * 0.6, 4.1, 10)
	draw_colored_polygon(belly, belly_color)

	if tier == 1:
		draw_line(Vector2(-4.5, -3.4 + offset_y), Vector2(4.4, 3.6 + offset_y), Color("#5E3A22"), 1.6, false)
		draw_rect(Rect2(-0.8, -0.8 + offset_y, 2.0, 2.0), Color("#FFD84D"))
	elif tier == 2:
		draw_line(Vector2(-5.4, -4.6 + offset_y), Vector2(5.4, -4.6 + offset_y), outline_color, 2.8, false)
		draw_line(Vector2(-4.8, -4.6 + offset_y), Vector2(4.8, -4.6 + offset_y), Color("#FF3355"), 1.5, false)
	elif tier == 3:
		draw_line(Vector2(-5.6, -4.2 + offset_y), Vector2(5.6, -4.2 + offset_y), Color("#FFD84D"), 2.0, false)
		draw_rect(Rect2(-1.6, -5.0 + offset_y, 3.2, 3.2), outline_color)
		draw_rect(Rect2(-1.0, -4.4 + offset_y, 2.0, 2.0), Color("#FF2E54"))


func _draw_bird_head(dir: float, body_color: Color, outline_color: Color, offset_y: float) -> void:
	var head_center: Vector2 = Vector2(0.0, -8.8 + offset_y)
	var head_outer: PackedVector2Array = _build_oval_poly(head_center, 6.4, 4.9, 10)
	var head_inner: PackedVector2Array = _build_oval_poly(head_center, 5.3, 3.85, 10)
	draw_colored_polygon(head_outer, outline_color)
	draw_colored_polygon(head_inner, body_color.lightened(0.08))

	if tier == 1 or tier == 2:
		var tuft_scale: float = 1.45 if tier == 2 else 1.0
		var tuft_color: Color = Color("#FF4757") if tier == 2 else body_color.lightened(0.22)
		var upper_feather: PackedVector2Array = PackedVector2Array([
			Vector2(-dir * 1.4, -12.4 + offset_y),
			Vector2(-dir * (4.6 * tuft_scale), -15.6 + offset_y),
			Vector2(-dir * 3.8, -11.4 + offset_y),
		])
		var lower_feather: PackedVector2Array = PackedVector2Array([
			Vector2(-dir * 3.0, -11.8 + offset_y),
			Vector2(-dir * (5.6 * tuft_scale), -13.0 + offset_y),
			Vector2(-dir * 4.4, -10.0 + offset_y),
		])
		draw_colored_polygon(lower_feather, tuft_color.darkened(0.12))
		draw_polyline(PackedVector2Array([lower_feather[0], lower_feather[1], lower_feather[2], lower_feather[0]]), outline_color, 1.0, false)
		draw_colored_polygon(upper_feather, tuft_color)
		draw_polyline(PackedVector2Array([upper_feather[0], upper_feather[1], upper_feather[2], upper_feather[0]]), outline_color, 1.0, false)


func _draw_tier_headgear(dir: float, offset_y: float, outline_color: Color) -> void:
	match tier:
		1:
			var cap_center: Vector2 = Vector2(0.0, -10.8 + offset_y)
			var cap_outer: PackedVector2Array = _build_half_dome(cap_center, 6.3, 4.2)
			var cap_inner: PackedVector2Array = _build_half_dome(cap_center, 5.2, 3.2)
			draw_colored_polygon(cap_outer, outline_color)
			draw_colored_polygon(cap_inner, Color("#734526"))
			draw_line(Vector2(-5.4, -10.8 + offset_y), Vector2(5.4, -10.8 + offset_y), Color("#F5E7C6"), 1.35, false)
			var gx: float = dir * 1.1
			for offset_x: float in [-1.5, 2.0]:
				var gc: Vector2 = Vector2(offset_x + gx, -12.2 + offset_y)
				draw_circle(gc, 2.2, outline_color)
				draw_circle(gc, 1.6, Color("#D8A648"))
				draw_circle(gc, 1.1, Color("#96F2FF"))
				draw_rect(Rect2(gc.x - 0.6, gc.y - 0.6, 0.7, 0.7), Color.WHITE)
		2:
			draw_rect(Rect2(-5.8, -13.0 + offset_y, 11.6, 3.0), outline_color)
			draw_rect(Rect2(-5.0, -12.4 + offset_y, 10.0, 1.9), Color("#FF2E4D"))
			draw_line(Vector2(-4.4, -11.5 + offset_y), Vector2(4.4, -11.5 + offset_y), Color("#FFF7E4"), 0.8, false)
			var gx2: float = dir * 1.2
			for offset_x2: float in [-1.4, 2.2]:
				var gc2: Vector2 = Vector2(offset_x2 + gx2, -11.9 + offset_y)
				draw_circle(gc2, 2.35, outline_color)
				draw_circle(gc2, 1.65, Color("#24293D"))
				draw_circle(gc2, 1.15, Color("#FFE14D"))
				draw_rect(Rect2(gc2.x - 0.6, gc2.y - 0.6, 0.7, 0.7), Color.WHITE)
		3:
			var helm_center: Vector2 = Vector2(0.0, -10.8 + offset_y)
			var helm_outer: PackedVector2Array = _build_half_dome(helm_center, 6.6, 5.2)
			var helm_inner: PackedVector2Array = _build_half_dome(helm_center, 5.5, 4.1)
			draw_colored_polygon(helm_outer, outline_color)
			draw_colored_polygon(helm_inner, Color("#F5C231"))
			draw_line(Vector2(-3.2, -13.6 + offset_y), Vector2(1.4, -14.2 + offset_y), Color("#FFF6BD"), 1.2, false)
			for w_side: float in [-1.0, 1.0]:
				var h_wing: PackedVector2Array = PackedVector2Array([
					Vector2(w_side * 5.2, -11.4 + offset_y),
					Vector2(w_side * 9.8, -15.4 + offset_y),
					Vector2(w_side * 8.4, -12.6 + offset_y),
					Vector2(w_side * 10.2, -12.2 + offset_y),
					Vector2(w_side * 5.6, -9.8 + offset_y),
				])
				draw_colored_polygon(h_wing, Color("#FFF7E0"))
				draw_polyline(h_wing, outline_color, 1.0, false)
			draw_rect(Rect2(-1.8, -14.0 + offset_y, 3.6, 3.6), outline_color)
			draw_rect(Rect2(-1.1, -13.3 + offset_y, 2.2, 2.2), Color("#FF294D"))
			draw_rect(Rect2(-0.7, -12.9 + offset_y, 0.7, 0.7), Color.WHITE)


func _draw_face_expression(dir: float, offset_y: float, pump_pulse: float, wing_frame: int, ink: Color) -> void:
	var fx: float = dir * 1.15
	var left_eye: Vector2 = Vector2(-1.6 + fx, -8.8 + offset_y)
	var right_eye: Vector2 = Vector2(2.3 + fx, -8.8 + offset_y)
	var beak_root: Vector2 = Vector2(dir * 4.5, -7.8 + offset_y)
	var beak_col: Color = Color("#FFBF24")
	var beak_shade: Color = Color("#E68A19")

	match state_name:
		&"INFLATE":
			var cheek_r: float = 1.9 + pump_pulse * 1.35
			draw_circle(Vector2(-3.6 + fx * 0.4, -6.9 + offset_y), cheek_r, Color(0.99, 0.52, 0.54, 0.92))
			draw_circle(Vector2(3.6 + fx * 0.4, -6.9 + offset_y), cheek_r, Color(0.99, 0.52, 0.54, 0.92))
			draw_line(left_eye + Vector2(-1.3, -0.1), left_eye + Vector2(1.1, 0.1), ink, 1.45, false)
			draw_line(right_eye + Vector2(-1.1, 0.1), right_eye + Vector2(1.3, -0.1), ink, 1.45, false)
			draw_rect(Rect2(beak_root.x + dir * 0.6 - 1.8, beak_root.y - 1.8, 3.6, 3.6), ink)
			draw_rect(Rect2(beak_root.x + dir * 0.6 - 1.2, beak_root.y - 1.2, 2.4, 2.4), beak_col)

		&"FLY":
			draw_rect(Rect2(left_eye.x - 1.6, left_eye.y - 1.6, 3.2, 3.2), ink)
			draw_rect(Rect2(right_eye.x - 1.6, right_eye.y - 1.6, 3.2, 3.2), ink)
			draw_rect(Rect2(left_eye.x - 1.2, left_eye.y - 1.2, 2.4, 2.4), Color.WHITE)
			draw_rect(Rect2(right_eye.x - 1.2, right_eye.y - 1.2, 2.4, 2.4), Color.WHITE)
			draw_rect(Rect2(left_eye.x + 0.35 * dir - 0.65, left_eye.y - 0.55, 1.3, 1.3), ink)
			draw_rect(Rect2(right_eye.x + 0.35 * dir - 0.65, right_eye.y - 0.55, 1.3, 1.3), ink)
			draw_line(left_eye + Vector2(-1.6, -1.9), left_eye + Vector2(1.3, -0.8), ink, 1.35, false)
			draw_line(right_eye + Vector2(1.6, -1.9), right_eye + Vector2(-1.3, -0.8), ink, 1.35, false)
			_draw_closed_beak(beak_root, dir, beak_col, beak_shade, ink)

		&"PARACHUTE":
			draw_rect(Rect2(left_eye.x - 1.9, left_eye.y - 1.9, 3.8, 3.8), ink)
			draw_rect(Rect2(right_eye.x - 1.9, right_eye.y - 1.9, 3.8, 3.8), ink)
			draw_rect(Rect2(left_eye.x - 1.4, left_eye.y - 1.4, 2.8, 2.8), Color.WHITE)
			draw_rect(Rect2(right_eye.x - 1.4, right_eye.y - 1.4, 2.8, 2.8), Color.WHITE)
			var jitter: float = -0.3 if wing_frame == 0 else (0.3 if wing_frame == 2 else 0.0)
			draw_rect(Rect2(left_eye.x + jitter - 0.6, left_eye.y - 0.4, 1.2, 1.2), ink)
			draw_rect(Rect2(right_eye.x + jitter - 0.6, right_eye.y - 0.4, 1.2, 1.2), ink)
			var upper_beak: PackedVector2Array = PackedVector2Array([
				beak_root + Vector2(-dir * 0.5, -1.4),
				beak_root + Vector2(dir * 4.5, -1.6),
				beak_root + Vector2(dir * 1.2, -0.2),
			])
			var lower_beak: PackedVector2Array = PackedVector2Array([
				beak_root + Vector2(-dir * 0.5, 0.4),
				beak_root + Vector2(dir * 4.0, 1.6),
				beak_root + Vector2(dir * 0.8, 1.8),
			])
			draw_colored_polygon(PackedVector2Array([beak_root + Vector2(0.0, -0.8), beak_root + Vector2(dir * 3.4, 0.0), beak_root + Vector2(0.0, 1.0)]), ink)
			draw_colored_polygon(upper_beak, beak_col)
			draw_colored_polygon(lower_beak, beak_shade)
			draw_polyline(upper_beak, ink, 0.95, false)
			draw_polyline(lower_beak, ink, 0.95, false)

		&"LANDED":
			draw_rect(Rect2(left_eye.x - 1.5, left_eye.y - 1.5, 3.0, 3.0), ink)
			draw_rect(Rect2(right_eye.x - 1.5, right_eye.y - 1.5, 3.0, 3.0), ink)
			draw_rect(Rect2(left_eye.x - 1.1, left_eye.y - 1.1, 2.2, 2.2), Color.WHITE)
			draw_rect(Rect2(right_eye.x - 1.1, right_eye.y - 1.1, 2.2, 2.2), Color.WHITE)
			draw_rect(Rect2(left_eye.x + 0.25 * dir - 0.6, left_eye.y - 0.55, 1.2, 1.2), ink)
			draw_rect(Rect2(right_eye.x + 0.25 * dir - 0.6, right_eye.y - 0.55, 1.2, 1.2), ink)
			draw_line(left_eye + Vector2(-1.4, -1.4), left_eye + Vector2(1.2, -1.1), ink, 1.2, false)
			draw_line(right_eye + Vector2(-1.2, -1.1), right_eye + Vector2(1.4, -1.4), ink, 1.2, false)
			_draw_closed_beak(beak_root, dir, beak_col, beak_shade, ink)

		&"DEFEATED":
			_draw_spiral_eye(left_eye, 1.9, float(wing_frame) * 1.4, ink)
			_draw_spiral_eye(right_eye, 1.9, -float(wing_frame) * 1.4, ink)
			_draw_closed_beak(beak_root, dir, beak_col, beak_shade, ink)
			draw_rect(Rect2(beak_root.x + dir * 1.8 - 0.9, beak_root.y + 0.7, 1.8, 1.8), Color("#FF4D6A"))


func _draw_closed_beak(root: Vector2, dir: float, beak_col: Color, beak_shade: Color, ink: Color) -> void:
	var beak_poly: PackedVector2Array = PackedVector2Array([
		root + Vector2(-dir * 0.6, -1.4),
		root + Vector2(dir * 4.6, -0.3),
		root + Vector2(dir * 3.6, 1.3),
		root + Vector2(-dir * 0.6, 1.5),
	])
	draw_colored_polygon(beak_poly, beak_col)
	var lower: PackedVector2Array = PackedVector2Array([
		root + Vector2(-dir * 0.5, 0.2),
		root + Vector2(dir * 4.0, 0.1),
		root + Vector2(dir * 3.4, 1.2),
		root + Vector2(-dir * 0.5, 1.4),
	])
	draw_colored_polygon(lower, beak_shade)
	var loop: PackedVector2Array = PackedVector2Array([
		beak_poly[0], beak_poly[1], beak_poly[2], beak_poly[3], beak_poly[0]
	])
	draw_polyline(loop, ink, 1.05, false)
	draw_line(root + Vector2(0.0, 0.2), root + Vector2(dir * 3.8, -0.1), ink, 0.85, false)


func _draw_feet(dir: float, feet_color: Color, outline_color: Color, offset_y: float, wing_frame: int) -> void:
	var kick_l: float = 0.0
	var kick_r: float = 0.0
	if state_name == &"PARACHUTE":
		kick_l = -2.4 if wing_frame == 0 else (2.4 if wing_frame == 2 else 0.0)
		kick_r = -kick_l
	elif state_name == &"FLY":
		kick_l = -0.9 if wing_frame == 0 else 0.9
		kick_r = -kick_l

	var bias: float = dir * 0.65
	var left_foot: Vector2 = Vector2(-3.6 + bias, 6.8 + offset_y + kick_l)
	var right_foot: Vector2 = Vector2(3.6 + bias, 6.8 + offset_y + kick_r)
	for foot_pos: Vector2 in [left_foot, right_foot]:
		var foot_poly: PackedVector2Array = PackedVector2Array([
			foot_pos + Vector2(-1.6, -1.6),
			foot_pos + Vector2(1.6, -1.6),
			foot_pos + Vector2(2.6 + dir * 0.8, 1.6),
			foot_pos + Vector2(0.0, 1.2),
			foot_pos + Vector2(-2.6 + dir * 0.4, 1.6),
		])
		draw_colored_polygon(foot_poly, feet_color)
		var loop: PackedVector2Array = PackedVector2Array([
			foot_poly[0], foot_poly[1], foot_poly[2], foot_poly[3], foot_poly[4], foot_poly[0]
		])
		draw_polyline(loop, outline_color, 1.15, false)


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


static func _ensure_luts() -> void:
	if _luts_ready:
		return
	_luts_ready = true
	var o_steps: int = 10
	_unit_oval_10.resize(o_steps)
	for i: int in range(o_steps):
		var a: float = (float(i) / float(o_steps)) * TAU
		_unit_oval_10[i] = Vector2(cos(a), sin(a))
	var d_steps: int = 8
	_unit_half_dome_8.resize(d_steps + 1)
	for j: int in range(d_steps + 1):
		var a2: float = PI + (float(j) / float(d_steps)) * PI
		_unit_half_dome_8[j] = Vector2(cos(a2), sin(a2))


static func _build_oval_poly(center: Vector2, rx: float, ry: float, _steps: int) -> PackedVector2Array:
	_ensure_luts()
	var count: int = _unit_oval_10.size()
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(count)
	for i: int in range(count):
		var u: Vector2 = _unit_oval_10[i]
		pts[i] = Vector2(center.x + u.x * rx, center.y + u.y * ry)
	return pts


static func _build_half_dome(center: Vector2, rx: float, ry: float) -> PackedVector2Array:
	_ensure_luts()
	var count: int = _unit_half_dome_8.size()
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(count)
	for i: int in range(count):
		var u: Vector2 = _unit_half_dome_8[i]
		pts[i] = Vector2(center.x + u.x * rx, center.y + u.y * ry)
	return pts
