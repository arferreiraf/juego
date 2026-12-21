class_name WaterZone
extends Node2D

## Bottom water surface kill zone + open-water Giant Fish hover hazard (Layer 7).
## Draws the water surface once statically; dynamic Giant Fish telegraph/lunge and
## splash droplets render inside a dedicated _FishFxLayer that stays hidden/idle otherwise.

enum FishPhase { IDLE, TELEGRAPH, LUNGE }

const WATER_SURFACE_Y: float = 336.0
const WATER_VISUAL_MIN_X: float = -360.0
const WATER_VISUAL_MAX_X: float = 1000.0
const WATER_VISUAL_WIDTH: float = WATER_VISUAL_MAX_X - WATER_VISUAL_MIN_X
const WATER_BASE_MIN_X: float = -424.0
const WATER_BASE_MAX_X: float = 1064.0
const WATER_BASE_WIDTH: float = WATER_BASE_MAX_X - WATER_BASE_MIN_X
const WAVE_PERIOD: float = 64.0
const WAVE_STRIP_MIN_X: float = -448.0
const WAVE_STRIP_MAX_X: float = 1088.0
const WAVE_STRIP_WIDTH: float = WAVE_STRIP_MAX_X - WAVE_STRIP_MIN_X
const WAVE_STEP_X: float = 8.0
const WAVE_BACK_SPEED_PX: float = 18.0
const WAVE_FORE_SPEED_PX: float = 26.0
const FISH_BASE_Y: float = 354.0
const FISH_LEAP_HEIGHT: float = 62.0

@export var fish_trigger_time: float = 1.2
@export var fish_telegraph_duration: float = 0.45
@export var fish_lunge_duration: float = 0.55
@export var fish_bite_radius_x: float = 38.0

var _fx_time: float = 0.0
var _wave_time: float = 0.0
var _wave_back_offset: float = 0.0
var _wave_fore_offset: float = 0.0
var _static_water_draw_count: int = 0
var _dwell_timers: Dictionary = {}
var _fish_phase: FishPhase = FishPhase.IDLE
var _fish_locked_x: float = 320.0
var _fish_pos: Vector2 = Vector2(320.0, FISH_BASE_Y)
var _fish_timer: float = 0.0
var _fish_lunge_progress: float = 0.0
var _fish_target: Node2D = null
var _fish_bite_checked: bool = false
var _splash_droplets: Array[Dictionary] = []

var _wave_back_layer: _WaveBandLayer = null
var _wave_fore_layer: _WaveBandLayer = null
var _fish_fx_layer: _FishFxLayer = null

@onready var _surface_area: Area2D = $SurfaceKillArea as Area2D
@onready var _hover_area: Area2D = $FishHoverArea as Area2D


class _WaveBandLayer:
	extends Node2D

	var owner_water: WaterZone = null
	var is_foreground: bool = false
	var draw_count: int = 0

	func _init() -> void:
		set_process(false)

	func _draw() -> void:
		draw_count += 1
		if owner_water != null:
			owner_water._draw_wave_band_layer(self, is_foreground)


class _FishFxLayer:
	extends Node2D

	var owner_water: WaterZone = null

	func _init() -> void:
		set_process(false)

	func _draw() -> void:
		if owner_water != null:
			owner_water._draw_dynamic_fish_fx(self)


func _ready() -> void:
	set_process(true)
	_ensure_wave_layers()
	_ensure_fish_fx_layer()
	_surface_area.body_entered.connect(_on_surface_body_entered)
	_hover_area.body_exited.connect(_on_hover_body_exited)
	queue_redraw()
	if _wave_back_layer != null:
		_wave_back_layer.queue_redraw()
	if _wave_fore_layer != null:
		_wave_fore_layer.queue_redraw()


func _ensure_wave_layers() -> void:
	if _wave_back_layer == null:
		_wave_back_layer = _WaveBandLayer.new()
		_wave_back_layer.name = "WaveBackLayer"
		_wave_back_layer.z_index = 0
		_wave_back_layer.is_foreground = false
		_wave_back_layer.owner_water = self
		add_child(_wave_back_layer)
	if _wave_fore_layer == null:
		_wave_fore_layer = _WaveBandLayer.new()
		_wave_fore_layer.name = "WaveForeLayer"
		_wave_fore_layer.z_index = 1
		_wave_fore_layer.is_foreground = true
		_wave_fore_layer.owner_water = self
		add_child(_wave_fore_layer)


func _ensure_fish_fx_layer() -> void:
	if _fish_fx_layer != null:
		return
	_fish_fx_layer = _FishFxLayer.new()
	_fish_fx_layer.name = "FishFxLayer"
	_fish_fx_layer.z_index = 2
	_fish_fx_layer.visible = false
	_fish_fx_layer.set_process(false)
	_fish_fx_layer.owner_water = self
	add_child(_fish_fx_layer)


func get_fish_phase() -> FishPhase:
	return _fish_phase


func get_fish_position() -> Vector2:
	return _fish_pos


func get_active_splash_count() -> int:
	return _splash_droplets.size()


func get_static_water_draw_count() -> int:
	return _static_water_draw_count


func get_wave_draw_count() -> int:
	var total: int = 0
	if _wave_back_layer != null:
		total += _wave_back_layer.draw_count
	if _wave_fore_layer != null:
		total += _wave_fore_layer.draw_count
	return total


func get_wave_band_layers() -> Array[Node2D]:
	var layers: Array[Node2D] = []
	if _wave_back_layer != null:
		layers.append(_wave_back_layer)
	if _wave_fore_layer != null:
		layers.append(_wave_fore_layer)
	return layers


func get_fish_fx_layer() -> Node2D:
	return _fish_fx_layer


func _process(delta: float) -> void:
	# Zero queue_redraw() calls: animate waves strictly via periodic transforms.
	_wave_time += delta
	_wave_back_offset = fposmod(_wave_back_offset + WAVE_BACK_SPEED_PX * delta, WAVE_PERIOD)
	_wave_fore_offset = fposmod(_wave_fore_offset + WAVE_FORE_SPEED_PX * delta, WAVE_PERIOD)
	if _wave_back_layer != null:
		_wave_back_layer.position = Vector2(-_wave_back_offset, sin(_wave_time * 1.45) * 1.0)
	if _wave_fore_layer != null:
		_wave_fore_layer.position = Vector2(_wave_fore_offset, sin(_wave_time * 2.15 + 1.3) * 1.35)


func _physics_process(delta: float) -> void:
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

	var fx_active: bool = (_fish_phase != FishPhase.IDLE) or (not _splash_droplets.is_empty())
	if _fish_fx_layer != null:
		if fx_active:
			_fx_time += delta
			_fish_fx_layer.visible = true
			_fish_fx_layer.queue_redraw()
		elif _fish_fx_layer.visible:
			_fish_fx_layer.visible = false
			_fish_fx_layer.set_process(false)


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
	_static_water_draw_count += 1

	# Deep ocean base gradient body across [-424, 1064] (drawn once statically)
	draw_rect(Rect2(WATER_BASE_MIN_X, WATER_SURFACE_Y + 2.0, WATER_BASE_WIDTH, 42.0), Color(0.04, 0.16, 0.42, 0.96))
	draw_rect(Rect2(WATER_BASE_MIN_X, WATER_SURFACE_Y + 14.0, WATER_BASE_WIDTH, 30.0), Color(0.03, 0.11, 0.32, 0.96))
	_draw_static_water_reflections()


func _draw_wave_band_layer(canvas: CanvasItem, is_foreground: bool) -> void:
	if is_foreground:
		_draw_periodic_foreground_wave(canvas)
	else:
		_draw_periodic_back_wave(canvas)


func _draw_periodic_back_wave(canvas: CanvasItem) -> void:
	var count: int = int(roundf(WAVE_STRIP_WIDTH / WAVE_STEP_X)) + 1
	var crest_pts: PackedVector2Array = PackedVector2Array()
	var poly_pts: PackedVector2Array = PackedVector2Array()
	crest_pts.resize(count)
	poly_pts.resize(count + 2)

	for i: int in range(count):
		var x: float = WAVE_STRIP_MIN_X + float(i) * WAVE_STEP_X
		var phase: float = (x / WAVE_PERIOD) * TAU
		var y: float = WATER_SURFACE_Y - 1.2 + sin(phase + 0.8) * 2.2
		var pt: Vector2 = Vector2(x, y)
		crest_pts[i] = pt
		poly_pts[i] = pt

	poly_pts[count] = Vector2(WAVE_STRIP_MAX_X, WATER_SURFACE_Y + 44.0)
	poly_pts[count + 1] = Vector2(WAVE_STRIP_MIN_X, WATER_SURFACE_Y + 44.0)
	canvas.draw_colored_polygon(poly_pts, Color(0.08, 0.28, 0.62, 0.80))
	canvas.draw_polyline(crest_pts, Color(0.42, 0.82, 1.0, 0.56), 1.6, false)


func _draw_periodic_foreground_wave(canvas: CanvasItem) -> void:
	var count: int = int(roundf(WAVE_STRIP_WIDTH / WAVE_STEP_X)) + 1
	var crest_pts: PackedVector2Array = PackedVector2Array()
	var poly_pts: PackedVector2Array = PackedVector2Array()
	crest_pts.resize(count)
	poly_pts.resize(count + 2)

	for i: int in range(count):
		var x: float = WAVE_STRIP_MIN_X + float(i) * WAVE_STEP_X
		var phase: float = (x / WAVE_PERIOD) * TAU
		var y: float = WATER_SURFACE_Y + 3.2 + sin(phase) * 2.4 + cos(phase * 2.0) * 0.7
		var pt: Vector2 = Vector2(x, y)
		crest_pts[i] = pt
		poly_pts[i] = pt

	poly_pts[count] = Vector2(WAVE_STRIP_MAX_X, WATER_SURFACE_Y + 44.0)
	poly_pts[count + 1] = Vector2(WAVE_STRIP_MIN_X, WATER_SURFACE_Y + 44.0)
	canvas.draw_colored_polygon(poly_pts, Color(0.06, 0.22, 0.52, 0.88))

	canvas.draw_polyline(crest_pts, Color(0.08, 0.10, 0.16, 0.55), 3.6, false)
	canvas.draw_polyline(crest_pts, Color(0.42, 0.84, 1.0, 0.94), 2.3, false)

	# Repeating crisp white foam caps at every WAVE_PERIOD peak so wrapping is invisible
	var period_count: int = int(roundf(WAVE_STRIP_WIDTH / WAVE_PERIOD))
	for p_i: int in range(period_count):
		var peak_x: float = WAVE_STRIP_MIN_X + (float(p_i) + 0.25) * WAVE_PERIOD
		var peak_phase: float = (peak_x / WAVE_PERIOD) * TAU
		var peak_y: float = WATER_SURFACE_Y + 3.2 + sin(peak_phase) * 2.4 + cos(peak_phase * 2.0) * 0.7
		var foam_pt: Vector2 = Vector2(peak_x, peak_y)
		canvas.draw_line(
			foam_pt + Vector2(-8.0, -0.4),
			foam_pt + Vector2(8.0, -0.4),
			Color(0.95, 0.99, 1.0, 0.92),
			2.0,
			false
		)
		canvas.draw_circle(foam_pt + Vector2(11.5, 0.8), 1.25, Color(0.92, 0.98, 1.0, 0.72))


func _draw_static_water_reflections() -> void:
	var shimmer_count: int = 18
	for i: int in range(shimmer_count):
		var frac: float = float(i) / float(shimmer_count)
		var base_x: float = lerpf(WATER_BASE_MIN_X + 24.0, WATER_BASE_MAX_X - 24.0, frac)
		var y_row: float = WATER_SURFACE_Y + 9.5 + fmod(float(i) * 5.3, 14.5)
		var half_len: float = 8.0 + 7.0 * (0.5 + 0.5 * sin(float(i) * 2.1))
		var alpha: float = 0.20 + 0.16 * (0.5 + 0.5 * sin(float(i) * 1.3))
		draw_line(
			Vector2(base_x - half_len, y_row),
			Vector2(base_x + half_len, y_row),
			Color(0.68, 0.94, 1.0, alpha),
			1.4,
			false
		)


func _draw_dynamic_fish_fx(canvas: CanvasItem) -> void:
	if _fish_phase == FishPhase.LUNGE:
		_draw_giant_fish(canvas)
	elif _fish_phase == FishPhase.TELEGRAPH:
		_draw_fish_telegraph(canvas)
	_draw_splash_droplets(canvas)


func _draw_fish_telegraph(canvas: CanvasItem) -> void:
	var t: float = clampf(_fish_timer / maxf(0.05, fish_telegraph_duration), 0.0, 1.0)
	var center: Vector2 = Vector2(_fish_locked_x, WATER_SURFACE_Y)

	for ring_i: int in range(3):
		var ring_phase: float = fposmod(t * 2.2 + float(ring_i) * 0.33, 1.0)
		var rx: float = lerpf(8.0, 34.0, ring_phase)
		var alpha: float = (1.0 - ring_phase) * 0.90
		canvas.draw_line(
			center + Vector2(-rx, 1.0),
			center + Vector2(rx, 1.0),
			Color(0.75, 0.97, 1.0, alpha),
			2.0,
			false
		)
		canvas.draw_arc(
			center + Vector2(0.0, 2.0),
			rx * 0.65,
			PI * 1.05,
			PI * 1.95,
			12,
			Color(0.45, 0.90, 1.0, alpha * 0.85),
			1.5
		)

	for b_i: int in range(7):
		var spread: float = (float(b_i) - 3.0) * 7.5
		var bob_phase: float = fposmod(_fx_time * 6.5 + float(b_i) * 0.37, 1.0)
		var bx: float = _fish_locked_x + spread + sin(_fx_time * 14.0 + float(b_i)) * 2.5
		var by: float = WATER_SURFACE_Y - bob_phase * (10.0 + t * 10.0)
		var br: float = 2.0 + (1.0 - bob_phase) * 2.4
		canvas.draw_circle(Vector2(bx, by), br, Color(0.86, 0.98, 1.0, 0.85 * (1.0 - bob_phase * 0.5)))
		canvas.draw_arc(Vector2(bx, by), br, 0.0, TAU, 8, Color(0.35, 0.85, 1.0, 0.9), 1.0)

	var glow_alpha: float = 0.25 + 0.55 * t
	canvas.draw_circle(Vector2(_fish_locked_x, WATER_SURFACE_Y + 6.0 - t * 4.0), 8.0 + t * 4.0, Color(0.95, 0.32, 0.20, glow_alpha * 0.55))


func _draw_giant_fish(canvas: CanvasItem) -> void:
	var p: float = _fish_lunge_progress
	var body_col: Color = Color(0.95, 0.32, 0.20)
	var dorsal_col: Color = Color(0.76, 0.16, 0.16)
	var belly_col: Color = Color(1.0, 0.84, 0.62)
	var outline_col: Color = Color(0.22, 0.05, 0.08)

	var tilt: float = lerpf(-0.18, 0.22, p)
	var jaw_open: float = 0.0
	if p < 0.45:
		jaw_open = lerpf(0.35, 1.0, p / 0.45)
	elif p < 0.62:
		jaw_open = lerpf(1.0, 0.08, (p - 0.45) / 0.17)
	else:
		jaw_open = 0.08

	var tail_wag: float = sin(_fx_time * 28.0) * 4.0
	var c: Vector2 = _fish_pos
	var cos_t: float = cos(tilt)
	var sin_t: float = sin(tilt)

	var tail_pts: PackedVector2Array = PackedVector2Array([
		c + _rot(Vector2(-5.0, 16.0), cos_t, sin_t),
		c + _rot(Vector2(-18.0 + tail_wag, 32.0), cos_t, sin_t),
		c + _rot(Vector2(0.0 + tail_wag * 0.5, 25.0), cos_t, sin_t),
		c + _rot(Vector2(18.0 + tail_wag, 32.0), cos_t, sin_t),
		c + _rot(Vector2(5.0, 16.0), cos_t, sin_t),
	])
	canvas.draw_colored_polygon(tail_pts, dorsal_col)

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
	canvas.draw_colored_polygon(left_fin, dorsal_col)
	canvas.draw_colored_polygon(right_fin, dorsal_col)

	canvas.draw_circle(c + _rot(Vector2(0.0, 2.0), cos_t, sin_t), 19.5, outline_col)
	canvas.draw_circle(c + _rot(Vector2(0.0, 2.0), cos_t, sin_t), 18.0, body_col)
	canvas.draw_circle(c + _rot(Vector2(0.0, 6.0), cos_t, sin_t), 12.0, belly_col)

	var jaw_spread: float = 4.0 + jaw_open * 13.0
	var mouth_pts: PackedVector2Array = PackedVector2Array([
		c + _rot(Vector2(-jaw_spread, -14.0 - jaw_open * 6.0), cos_t, sin_t),
		c + _rot(Vector2(0.0, -3.0), cos_t, sin_t),
		c + _rot(Vector2(jaw_spread, -14.0 - jaw_open * 6.0), cos_t, sin_t),
	])
	canvas.draw_colored_polygon(mouth_pts, Color(0.28, 0.04, 0.10))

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
	canvas.draw_colored_polygon(left_jaw, body_col)
	canvas.draw_colored_polygon(right_jaw, body_col)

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
			canvas.draw_colored_polygon(l_tooth, Color(1.0, 0.98, 0.92))

			var rx: float = -lx
			var r_tooth: PackedVector2Array = PackedVector2Array([
				c + _rot(Vector2(rx + 1.5, ly), cos_t, sin_t),
				c + _rot(Vector2(rx - 3.0, ly + 1.5), cos_t, sin_t),
				c + _rot(Vector2(rx, ly + 3.5), cos_t, sin_t),
			])
			canvas.draw_colored_polygon(r_tooth, Color(1.0, 0.98, 0.92))

	for side: float in [-1.0, 1.0]:
		var eye_pos: Vector2 = c + _rot(Vector2(side * 8.0, -2.0), cos_t, sin_t)
		canvas.draw_circle(eye_pos, 4.6, outline_col)
		canvas.draw_circle(eye_pos, 3.8, Color(1.0, 0.98, 0.92))
		canvas.draw_circle(eye_pos + _rot(Vector2(0.0, -1.2), cos_t, sin_t), 2.0, Color(0.08, 0.08, 0.14))
		canvas.draw_circle(eye_pos + _rot(Vector2(-1.0, -2.0), cos_t, sin_t), 0.9, Color(1.0, 1.0, 1.0))
		canvas.draw_line(
			c + _rot(Vector2(side * 12.0, -6.5), cos_t, sin_t),
			c + _rot(Vector2(side * 4.0, -4.5), cos_t, sin_t),
			outline_col,
			1.8,
			false
		)


func _rot(v: Vector2, cos_a: float, sin_a: float) -> Vector2:
	return Vector2(v.x * cos_a - v.y * sin_a, v.x * sin_a + v.y * cos_a)


func _draw_splash_droplets(canvas: CanvasItem) -> void:
	for drop: Dictionary in _splash_droplets:
		var age: float = float(drop["age"])
		var lifetime: float = maxf(0.01, float(drop["lifetime"]))
		var t: float = clampf(age / lifetime, 0.0, 1.0)
		var pos: Vector2 = drop["pos"] as Vector2
		var sz: float = float(drop["size"]) * (1.0 - 0.35 * t)
		var alpha: float = 1.0 - t
		canvas.draw_circle(pos, sz, Color(0.58, 0.92, 1.0, alpha * 0.92))
		canvas.draw_circle(pos + Vector2(-0.8, -0.8), maxf(0.8, sz * 0.35), Color(1.0, 1.0, 1.0, alpha * 0.85))
