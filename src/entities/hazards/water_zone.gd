class_name WaterZone
extends Node2D

## Bottom water surface kill zone + open-water Giant Fish hover hazard (Layer 7).

enum FishPhase { IDLE, TELEGRAPH, LUNGE }

const WATER_SURFACE_Y: float = 336.0
const WATER_VISUAL_MIN_X: float = -360.0
const WATER_VISUAL_MAX_X: float = 1000.0
const WATER_VISUAL_WIDTH: float = WATER_VISUAL_MAX_X - WATER_VISUAL_MIN_X
const FISH_BASE_Y: float = 354.0
const FISH_LEAP_HEIGHT: float = 62.0
const WAVE_STEP_BACK_X: float = 32.0
const WAVE_STEP_FORE_X: float = 28.0
const WATER_IDLE_REDRAW_INTERVAL: float = 0.033

@export var fish_trigger_time: float = 1.2
@export var fish_telegraph_duration: float = 0.45
@export var fish_lunge_duration: float = 0.55
@export var fish_bite_radius_x: float = 38.0

var _wave_time: float = 0.0
var _water_redraw_accum: float = 0.0
var _dwell_timers: Dictionary = {}
var _fish_phase: FishPhase = FishPhase.IDLE
var _fish_locked_x: float = 320.0
var _fish_pos: Vector2 = Vector2(320.0, FISH_BASE_Y)
var _fish_timer: float = 0.0
var _fish_lunge_progress: float = 0.0
var _fish_target: Node2D = null
var _fish_bite_checked: bool = false
var _splash_droplets: Array[Dictionary] = []

var _back_crest_pts: PackedVector2Array = PackedVector2Array()
var _back_poly_pts: PackedVector2Array = PackedVector2Array()
var _mid_crest_pts: PackedVector2Array = PackedVector2Array()
var _mid_poly_pts: PackedVector2Array = PackedVector2Array()
var _fore_crest_pts: PackedVector2Array = PackedVector2Array()
var _fore_poly_pts: PackedVector2Array = PackedVector2Array()

@onready var _surface_area: Area2D = $SurfaceKillArea as Area2D
@onready var _hover_area: Area2D = $FishHoverArea as Area2D


func _ready() -> void:
	_init_wave_buffers()
	_surface_area.body_entered.connect(_on_surface_body_entered)
	_hover_area.body_exited.connect(_on_hover_body_exited)


func _init_wave_buffers() -> void:
	var back_count: int = int(ceilf(WATER_VISUAL_WIDTH / WAVE_STEP_BACK_X)) + 1
	_back_crest_pts.resize(back_count)
	_back_poly_pts.resize(back_count + 2)
	_mid_crest_pts.resize(back_count)
	_mid_poly_pts.resize(back_count + 2)

	var fore_count: int = int(ceilf(WATER_VISUAL_WIDTH / WAVE_STEP_FORE_X)) + 1
	_fore_crest_pts.resize(fore_count)
	_fore_poly_pts.resize(fore_count + 2)


func get_fish_phase() -> FishPhase:
	return _fish_phase


func get_fish_position() -> Vector2:
	return _fish_pos


func get_active_splash_count() -> int:
	return _splash_droplets.size()


func _physics_process(delta: float) -> void:
	_wave_time += delta
	_update_splash_droplets(delta)

	if _fish_phase == FishPhase.IDLE:
		var bodies: Array[Node2D] = _hover_area.get_overlapping_bodies()
		for body: Node2D in bodies:
			if not is_instance_valid(body):
				continue
			if _is_body_dead(body):
				_dwell_timers.erase(body.get_instance_id())
				continue
			var id: int = body.get_instance_id()
			var t: float = float(_dwell_timers.get(id, 0.0)) + delta
			_dwell_timers[id] = t
			if t >= fish_trigger_time and _fish_phase == FishPhase.IDLE:
				_start_fish_telegraph(body)
				break

	match _fish_phase:
		FishPhase.TELEGRAPH:
			_fish_timer += delta
			_fish_pos = Vector2(_fish_locked_x, FISH_BASE_Y)
			if _fish_timer >= maxf(0.05, fish_telegraph_duration):
				_start_fish_lunge()
		FishPhase.LUNGE:
			_fish_timer += delta
			var progress: float = clampf(_fish_timer / maxf(0.05, fish_lunge_duration), 0.0, 1.0)
			_fish_lunge_progress = progress
			var arc_y: float = sin(progress * PI) * FISH_LEAP_HEIGHT
			_fish_pos = Vector2(_fish_locked_x, FISH_BASE_Y - arc_y)
			if progress >= 0.45 and not _fish_bite_checked:
				_fish_bite_checked = true
				_try_fish_bite()
			if progress >= 1.0:
				_finish_fish_lunge()
		_:
			pass

	if _fish_phase != FishPhase.IDLE or not _splash_droplets.is_empty():
		_water_redraw_accum = 0.0
		queue_redraw()
	else:
		_water_redraw_accum += delta
		if _water_redraw_accum >= WATER_IDLE_REDRAW_INTERVAL:
			_water_redraw_accum = 0.0
			queue_redraw()


func _is_body_dead(body: Node) -> bool:
	var dead_val: Variant = body.get("is_dead")
	return dead_val is bool and bool(dead_val)


func _start_fish_telegraph(target: Node2D) -> void:
	_fish_phase = FishPhase.TELEGRAPH
	_fish_timer = 0.0
	_fish_lunge_progress = 0.0
	_fish_bite_checked = false
	_fish_target = target
	_fish_locked_x = clampf(target.global_position.x, 156.0, 484.0)
	_fish_pos = Vector2(_fish_locked_x, FISH_BASE_Y)
	_dwell_timers[target.get_instance_id()] = 0.0

	var surface_pos: Vector2 = Vector2(_fish_locked_x, WATER_SURFACE_Y)
	if EventBus.has_signal("fish_attack_started"):
		EventBus.emit_signal("fish_attack_started", target, surface_pos)
	EventBus.hazard_triggered.emit(&"giant_fish", target, surface_pos)


func _start_fish_lunge() -> void:
	_fish_phase = FishPhase.LUNGE
	_fish_timer = 0.0
	_fish_lunge_progress = 0.0
	_fish_bite_checked = false
	_spawn_splash_droplets(Vector2(_fish_locked_x, WATER_SURFACE_Y), 10, 1.0)


func _try_fish_bite() -> void:
	if not is_instance_valid(_fish_target):
		return
	if _is_body_dead(_fish_target):
		return
	if not _hover_area.overlaps_body(_fish_target):
		return
	if absf(_fish_target.global_position.x - _fish_locked_x) > fish_bite_radius_x:
		return
	if _fish_target.has_method("on_water_entered"):
		_fish_target.call("on_water_entered")


func _finish_fish_lunge() -> void:
	_spawn_splash_droplets(Vector2(_fish_locked_x, WATER_SURFACE_Y), 14, 1.15)
	_fish_phase = FishPhase.IDLE
	_fish_timer = 0.0
	_fish_lunge_progress = 0.0
	_fish_bite_checked = false
	_fish_target = null
	_fish_pos = Vector2(_fish_locked_x, FISH_BASE_Y)
	_dwell_timers.clear()


func _spawn_splash_droplets(origin: Vector2, count: int, power: float) -> void:
	for i: int in range(count):
		var frac: float = (float(i) / maxf(1.0, float(count - 1))) * 2.0 - 1.0
		var vx: float = frac * 68.0 * power
		var vy: float = -(82.0 + (1.0 - absf(frac)) * 64.0) * power
		_splash_droplets.append({
			"pos": origin + Vector2(frac * 10.0, -2.0),
			"vel": Vector2(vx, vy),
			"age": 0.0,
			"lifetime": 0.42 + (1.0 - absf(frac)) * 0.14,
			"size": 2.4 if (i % 2 == 0) else 3.2,
		})


func _update_splash_droplets(delta: float) -> void:
	if _splash_droplets.is_empty():
		return
	var idx: int = _splash_droplets.size() - 1
	while idx >= 0:
		var drop: Dictionary = _splash_droplets[idx]
		var age: float = float(drop["age"]) + delta
		var lifetime: float = float(drop["lifetime"])
		if age >= lifetime:
			_splash_droplets.remove_at(idx)
		else:
			var vel: Vector2 = drop["vel"] as Vector2
			vel.y += 320.0 * delta
			var pos: Vector2 = (drop["pos"] as Vector2) + vel * delta
			drop["age"] = age
			drop["vel"] = vel
			drop["pos"] = pos
		idx -= 1


func trigger_surface_hit(body: Node2D) -> void:
	if body == null:
		return
	_spawn_splash_droplets(Vector2(body.global_position.x, WATER_SURFACE_Y), 10, 0.9)
	EventBus.hazard_triggered.emit(&"water_splash", body, body.global_position)
	if body.has_method("on_water_entered"):
		body.call("on_water_entered")


func _on_surface_body_entered(body: Node2D) -> void:
	trigger_surface_hit(body)


func _on_hover_body_exited(body: Node2D) -> void:
	if body != null:
		_dwell_timers.erase(body.get_instance_id())


func _draw() -> void:
	# 1. Back translucent wave band across [-360, 1000] (behind leaping Giant Fish)
	_draw_wave_band(
		_back_crest_pts,
		_back_poly_pts,
		WATER_SURFACE_Y - 1.8,
		2.0,
		2.8,
		0.022,
		0.7,
		Color(0.09, 0.34, 0.68, 0.78),
		Color(0.46, 0.84, 1.0, 0.45),
		1.4
	)

	# 2. Giant fish leaps cleanly between back and foreground wave bands
	if _fish_phase == FishPhase.LUNGE:
		_draw_giant_fish()

	# 3. Deep ocean base gradient body across [-360, 1000]
	draw_rect(Rect2(WATER_VISUAL_MIN_X, WATER_SURFACE_Y + 2.0, WATER_VISUAL_WIDTH, 42.0), Color(0.04, 0.16, 0.42, 0.96))
	draw_rect(Rect2(WATER_VISUAL_MIN_X, WATER_SURFACE_Y + 14.0, WATER_VISUAL_WIDTH, 30.0), Color(0.03, 0.11, 0.32, 0.96))

	# 4. Mid phase-shifted wave band across [-360, 1000]
	_draw_wave_band(
		_mid_crest_pts,
		_mid_poly_pts,
		WATER_SURFACE_Y + 1.5,
		2.5,
		3.7,
		0.030,
		2.1,
		Color(0.06, 0.24, 0.56, 0.90),
		Color(0.32, 0.76, 0.98, 0.72),
		1.8
	)

	# 5. Foreground vibrant wave band with animated white foam crests
	_draw_foreground_wave_and_foam()

	# 6. Gentle animated underwater reflections & caustic shimmer lines
	_draw_water_reflections()

	# 7. Agitated telegraph bubbles & expanding ripple rings at locked X
	if _fish_phase == FishPhase.TELEGRAPH:
		_draw_fish_telegraph()

	# 8. Splash droplets from lunge breach, re-entry, and surface hits
	_draw_splash_droplets()


func _draw_wave_band(
	crest_pts: PackedVector2Array,
	poly_pts: PackedVector2Array,
	base_y: float,
	amp: float,
	speed: float,
	freq: float,
	phase: float,
	fill_color: Color,
	crest_color: Color,
	crest_width: float
) -> void:
	if crest_pts.is_empty():
		_init_wave_buffers()
	var count: int = crest_pts.size()
	for i: int in range(count):
		var x: float = minf(WATER_VISUAL_MAX_X, WATER_VISUAL_MIN_X + float(i) * WAVE_STEP_BACK_X)
		var y: float = base_y + sin(_wave_time * speed + x * freq + phase) * amp
		var pt: Vector2 = Vector2(x, y)
		crest_pts[i] = pt
		poly_pts[i] = pt

	poly_pts[count] = Vector2(WATER_VISUAL_MAX_X, WATER_SURFACE_Y + 44.0)
	poly_pts[count + 1] = Vector2(WATER_VISUAL_MIN_X, WATER_SURFACE_Y + 44.0)
	draw_colored_polygon(poly_pts, fill_color)
	draw_polyline(crest_pts, crest_color, crest_width, false)


func _draw_foreground_wave_and_foam() -> void:
	if _fore_crest_pts.is_empty():
		_init_wave_buffers()
	var count: int = _fore_crest_pts.size()
	for i: int in range(count):
		var x: float = minf(WATER_VISUAL_MAX_X, WATER_VISUAL_MIN_X + float(i) * WAVE_STEP_FORE_X)
		var primary: float = sin(_wave_time * 4.2 + x * 0.032) * 2.5
		var secondary: float = cos(_wave_time * 2.7 - x * 0.019) * 1.1
		var y: float = WATER_SURFACE_Y + 3.8 + primary + secondary
		var pt: Vector2 = Vector2(x, y)
		_fore_crest_pts[i] = pt
		_fore_poly_pts[i] = pt

	_fore_poly_pts[count] = Vector2(WATER_VISUAL_MAX_X, WATER_SURFACE_Y + 44.0)
	_fore_poly_pts[count + 1] = Vector2(WATER_VISUAL_MIN_X, WATER_SURFACE_Y + 44.0)
	draw_colored_polygon(_fore_poly_pts, Color(0.06, 0.22, 0.52, 0.88))

	# Crisp dark contour + vibrant cyan-white wave crest line
	draw_polyline(_fore_crest_pts, Color(0.08, 0.10, 0.16, 0.55), 3.6, false)
	draw_polyline(_fore_crest_pts, Color(0.42, 0.84, 1.0, 0.94), 2.3, false)

	# Animated bright white foam caps riding wave peaks across [-360, 1000]
	for i: int in range(1, count - 1):
		var prev_y: float = _fore_crest_pts[i - 1].y
		var curr_pt: Vector2 = _fore_crest_pts[i]
		var next_y: float = _fore_crest_pts[i + 1].y
		if curr_pt.y <= prev_y and curr_pt.y <= next_y:
			var foam_w: float = 7.5 + 3.0 * sin(_wave_time * 3.8 + curr_pt.x * 0.05)
			draw_line(
				curr_pt + Vector2(-foam_w, -0.4),
				curr_pt + Vector2(foam_w, -0.4),
				Color(0.95, 0.99, 1.0, 0.92),
				2.0,
				false
			)
			draw_circle(curr_pt + Vector2(foam_w + 3.5, 0.8), 1.25, Color(0.92, 0.98, 1.0, 0.72))


func _draw_water_reflections() -> void:
	# Soft drifting reflection glints across [-360, 1000]
	var shimmer_count: int = 16
	for i: int in range(shimmer_count):
		var frac: float = float(i) / float(shimmer_count)
		var base_x: float = lerpf(WATER_VISUAL_MIN_X + 20.0, WATER_VISUAL_MAX_X - 20.0, frac)
		var drift_x: float = sin(_wave_time * 1.9 + float(i) * 1.6) * 12.0
		var y_row: float = WATER_SURFACE_Y + 9.5 + fmod(float(i) * 5.3, 14.5)
		var half_len: float = 8.0 + 7.0 * (0.5 + 0.5 * sin(_wave_time * 3.1 + float(i) * 2.1))
		var alpha: float = 0.16 + 0.24 * (0.5 + 0.5 * sin(_wave_time * 2.5 + float(i) * 1.3))
		draw_line(
			Vector2(base_x + drift_x - half_len, y_row),
			Vector2(base_x + drift_x + half_len, y_row),
			Color(0.68, 0.94, 1.0, alpha),
			1.4,
			false
		)


func _draw_fish_telegraph() -> void:
	var t: float = clampf(_fish_timer / maxf(0.05, fish_telegraph_duration), 0.0, 1.0)
	var center: Vector2 = Vector2(_fish_locked_x, WATER_SURFACE_Y)

	# Expanding surface ripple rings
	for ring_i: int in range(3):
		var ring_phase: float = fposmod(t * 2.2 + float(ring_i) * 0.33, 1.0)
		var rx: float = lerpf(8.0, 34.0, ring_phase)
		var alpha: float = (1.0 - ring_phase) * 0.90
		draw_line(
			center + Vector2(-rx, 1.0),
			center + Vector2(rx, 1.0),
			Color(0.75, 0.97, 1.0, alpha),
			2.0
		)
		draw_arc(
			center + Vector2(0.0, 2.0),
			rx * 0.65,
			PI * 1.05,
			PI * 1.95,
			14,
			Color(0.45, 0.90, 1.0, alpha * 0.85),
			1.5
		)

	# Agitated bubbling foam beads rising around target X
	for b_i: int in range(7):
		var spread: float = (float(b_i) - 3.0) * 7.5
		var bob_phase: float = fposmod(_wave_time * 6.5 + float(b_i) * 0.37, 1.0)
		var bx: float = _fish_locked_x + spread + sin(_wave_time * 14.0 + float(b_i)) * 2.5
		var by: float = WATER_SURFACE_Y - bob_phase * (10.0 + t * 10.0)
		var br: float = 2.0 + (1.0 - bob_phase) * 2.4
		draw_circle(Vector2(bx, by), br, Color(0.86, 0.98, 1.0, 0.85 * (1.0 - bob_phase * 0.5)))
		draw_arc(Vector2(bx, by), br, 0.0, TAU, 10, Color(0.35, 0.85, 1.0, 0.9), 1.0)

	# Ominous peeking coral-red snout glow just beneath the surface
	var glow_alpha: float = 0.25 + 0.55 * t
	draw_circle(Vector2(_fish_locked_x, WATER_SURFACE_Y + 6.0 - t * 4.0), 8.0 + t * 4.0, Color(0.95, 0.32, 0.20, glow_alpha * 0.55))


func _draw_giant_fish() -> void:
	var p: float = _fish_lunge_progress
	var body_col: Color = Color(0.95, 0.32, 0.20)
	var dorsal_col: Color = Color(0.76, 0.16, 0.16)
	var belly_col: Color = Color(1.0, 0.84, 0.62)
	var outline_col: Color = Color(0.22, 0.05, 0.08)

	# Fish pitches slightly right while ascending, snaps upright at apex, tilts down on dive
	var tilt: float = lerpf(-0.18, 0.22, p)
	var jaw_open: float = 0.0
	if p < 0.45:
		jaw_open = lerpf(0.35, 1.0, p / 0.45)
	elif p < 0.62:
		jaw_open = lerpf(1.0, 0.08, (p - 0.45) / 0.17)
	else:
		jaw_open = 0.08

	var tail_wag: float = sin(_wave_time * 28.0) * 4.0
	var c: Vector2 = _fish_pos

	# Helper transform around fish center
	var cos_t: float = cos(tilt)
	var sin_t: float = sin(tilt)

	# Forked tail fin (below body)
	var tail_pts: PackedVector2Array = PackedVector2Array([
		c + _rot(Vector2(-5.0, 16.0), cos_t, sin_t),
		c + _rot(Vector2(-18.0 + tail_wag, 32.0), cos_t, sin_t),
		c + _rot(Vector2(0.0 + tail_wag * 0.5, 25.0), cos_t, sin_t),
		c + _rot(Vector2(18.0 + tail_wag, 32.0), cos_t, sin_t),
		c + _rot(Vector2(5.0, 16.0), cos_t, sin_t),
	])
	draw_colored_polygon(tail_pts, dorsal_col)

	# Side pectoral fins
	var left_fin: PackedVector2Array = PackedVector2Array([
		c + _rot(Vector2(-14.0, 2.0), cos_t, sin_t),
		c + _rot(Vector2(-28.0, 11.0), cos_t, sin_t),
		c + _rot(Vector2(-12.0, 14.0), cos_t, sin_t),
	])
	var right_fin: PackedVector2Array = PackedVector2Array([
		c + _rot(Vector2(14.0, 2.0), cos_t, sin_t),
		c + _rot(Vector2(28.0, 11.0), cos_t, sin_t),
		c + _rot(Vector2(12.0, 14.0), cos_t, sin_t),
	])
	draw_colored_polygon(left_fin, dorsal_col)
	draw_colored_polygon(right_fin, dorsal_col)

	# Main plump oval body + outline + lighter belly
	draw_circle(c + _rot(Vector2(0.0, 2.0), cos_t, sin_t), 19.5, outline_col)
	draw_circle(c + _rot(Vector2(0.0, 2.0), cos_t, sin_t), 18.0, body_col)
	draw_circle(c + _rot(Vector2(0.0, 6.0), cos_t, sin_t), 12.0, belly_col)

	# Dark cavernous mouth interior when jaws open upward
	var jaw_spread: float = 4.0 + jaw_open * 13.0
	var mouth_pts: PackedVector2Array = PackedVector2Array([
		c + _rot(Vector2(-jaw_spread, -14.0 - jaw_open * 6.0), cos_t, sin_t),
		c + _rot(Vector2(0.0, -3.0), cos_t, sin_t),
		c + _rot(Vector2(jaw_spread, -14.0 - jaw_open * 6.0), cos_t, sin_t),
	])
	draw_colored_polygon(mouth_pts, Color(0.28, 0.04, 0.10))

	# Upper left & right snapping jaw plates
	var left_jaw: PackedVector2Array = PackedVector2Array([
		c + _rot(Vector2(-17.0, -4.0), cos_t, sin_t),
		c + _rot(Vector2(-jaw_spread - 3.0, -16.0 - jaw_open * 6.0), cos_t, sin_t),
		c + _rot(Vector2(-jaw_spread + 4.0, -14.0 - jaw_open * 4.0), cos_t, sin_t),
		c + _rot(Vector2(-4.0, -4.0), cos_t, sin_t),
	])
	var right_jaw: PackedVector2Array = PackedVector2Array([
		c + _rot(Vector2(17.0, -4.0), cos_t, sin_t),
		c + _rot(Vector2(jaw_spread + 3.0, -16.0 - jaw_open * 6.0), cos_t, sin_t),
		c + _rot(Vector2(jaw_spread - 4.0, -14.0 - jaw_open * 4.0), cos_t, sin_t),
		c + _rot(Vector2(4.0, -4.0), cos_t, sin_t),
	])
	draw_colored_polygon(left_jaw, body_col)
	draw_colored_polygon(right_jaw, body_col)

	# Sharp white arcade teeth along both jaws
	if jaw_open > 0.12:
		for ti: int in range(3):
			var frac: float = float(ti) / 2.0
			var lx: float = lerpf(-jaw_spread + 1.0, -4.0, frac)
			var ly: float = lerpf(-15.0 - jaw_open * 5.0, -6.0, frac)
			var l_tooth: PackedVector2Array = PackedVector2Array([
				c + _rot(Vector2(lx - 1.5, ly), cos_t, sin_t),
				c + _rot(Vector2(lx + 3.0, ly + 1.5), cos_t, sin_t),
				c + _rot(Vector2(lx, ly + 3.5), cos_t, sin_t),
			])
			draw_colored_polygon(l_tooth, Color(1.0, 0.98, 0.92))

			var rx: float = -lx
			var r_tooth: PackedVector2Array = PackedVector2Array([
				c + _rot(Vector2(rx + 1.5, ly), cos_t, sin_t),
				c + _rot(Vector2(rx - 3.0, ly + 1.5), cos_t, sin_t),
				c + _rot(Vector2(rx, ly + 3.5), cos_t, sin_t),
			])
			draw_colored_polygon(r_tooth, Color(1.0, 0.98, 0.92))

	# Big expressive eyes with fierce brows
	for side: float in [-1.0, 1.0]:
		var eye_pos: Vector2 = c + _rot(Vector2(side * 8.0, -2.0), cos_t, sin_t)
		draw_circle(eye_pos, 4.6, outline_col)
		draw_circle(eye_pos, 3.8, Color(1.0, 0.98, 0.92))
		draw_circle(eye_pos + _rot(Vector2(0.0, -1.2), cos_t, sin_t), 2.0, Color(0.08, 0.08, 0.14))
		draw_circle(eye_pos + _rot(Vector2(-1.0, -2.0), cos_t, sin_t), 0.9, Color(1.0, 1.0, 1.0))
		draw_line(
			c + _rot(Vector2(side * 12.0, -6.5), cos_t, sin_t),
			c + _rot(Vector2(side * 4.0, -4.5), cos_t, sin_t),
			outline_col,
			1.8
		)


func _rot(v: Vector2, cos_a: float, sin_a: float) -> Vector2:
	return Vector2(v.x * cos_a - v.y * sin_a, v.x * sin_a + v.y * cos_a)


func _draw_splash_droplets() -> void:
	for drop: Dictionary in _splash_droplets:
		var age: float = float(drop["age"])
		var lifetime: float = maxf(0.01, float(drop["lifetime"]))
		var t: float = clampf(age / lifetime, 0.0, 1.0)
		var pos: Vector2 = drop["pos"] as Vector2
		var sz: float = float(drop["size"]) * (1.0 - 0.35 * t)
		var alpha: float = 1.0 - t
		draw_circle(pos, sz, Color(0.58, 0.92, 1.0, alpha * 0.92))
		draw_circle(pos + Vector2(-0.8, -0.8), maxf(0.8, sz * 0.35), Color(1.0, 1.0, 1.0, alpha * 0.85))
