class_name BalloonVisual2D
extends Node2D

## Procedural retro-modern glossy teardrop balloon renderer.
## Supports both mountable static Node2D instances (drawn once and animated via
## cheap GPU position/rotation/scale transforms) and static draw_balloon() calls.

const OUTLINE_COLOR: Color = Color("#141824")

static var _luts_ready: bool = false
static var _unit_teardrop_10: PackedVector2Array = PackedVector2Array()
static var _unit_dome_8: PackedVector2Array = PackedVector2Array()
static var _unit_spec_8: PackedVector2Array = PackedVector2Array()

var _balloon_color: Color = Color("#FA4757")
var _balloon_radius: float = 7.6
var _string_length: float = 13.5
var _has_gold_band: bool = false
var _configured: bool = false
var _draw_count: int = 0


static func _ensure_luts() -> void:
	if _luts_ready:
		return
	_luts_ready = true
	_unit_teardrop_10 = _build_unit_teardrop(10)
	_unit_dome_8 = _build_unit_teardrop(8)
	_unit_spec_8 = _build_unit_tilted_ellipse(-0.52, 8)


func _init() -> void:
	set_process(false)


func configure(
	color: Color,
	radius: float = 7.6,
	string_len: float = 13.5,
	gold_band: bool = false
) -> void:
	if (
		_configured
		and _balloon_color == color
		and is_equal_approx(_balloon_radius, radius)
		and is_equal_approx(_string_length, string_len)
		and _has_gold_band == gold_band
	):
		return
	_configured = true
	_balloon_color = color
	_balloon_radius = radius
	_string_length = string_len
	_has_gold_band = gold_band
	queue_redraw()


func apply_float_transform(
	base_pos: Vector2,
	anim_time: float,
	phase: float,
	sway_x: float,
	uniform_scale: float = 1.0
) -> void:
	var bob_y: float = sin(anim_time * 4.5 + phase) * 1.4
	position = base_pos + Vector2(sway_x * 0.45, bob_y)
	rotation = clampf(sway_x * 0.045 + sin(anim_time * 3.2 + phase) * 0.04, -0.22, 0.22)
	scale = Vector2(uniform_scale, uniform_scale)


func get_draw_count() -> int:
	return _draw_count


func _draw() -> void:
	_draw_count += 1
	var center: Vector2 = Vector2.ZERO
	var anchor: Vector2 = Vector2(0.0, _string_length)
	draw_balloon(self, anchor, center, _balloon_radius, _balloon_color, 0.0, 0.0, 0.0)
	if _has_gold_band and _balloon_radius >= 3.2:
		var band_y: float = _balloon_radius * 0.14
		draw_line(
			Vector2(-_balloon_radius * 0.80, band_y),
			Vector2(_balloon_radius * 0.80, band_y),
			Color("#FFD84D", 0.92),
			1.9,
			false
		)
		draw_rect(Rect2(-1.2, band_y - 1.2, 2.4, 2.4), Color("#FFF4B8"))


static func draw_balloon(
	canvas: CanvasItem,
	anchor: Vector2,
	center: Vector2,
	radius: float,
	base_color: Color,
	anim_time: float,
	phase: float = 0.0,
	sway_x: float = 0.0
) -> void:
	if canvas == null or radius <= 0.05:
		return
	_ensure_luts()

	var rx: float = radius * 0.96
	var ry: float = radius * 1.12
	var knot_top: Vector2 = center + Vector2(0.0, ry * 0.92)
	var knot_bottom: Vector2 = center + Vector2(0.0, ry + maxf(1.5, radius * 0.30))
	var outline_pad: float = clampf(radius * 0.14, 0.75, 1.25)

	# 1. Curved string connecting anchor to balloon knot
	var string_pts: PackedVector2Array = _build_string_points(anchor, knot_bottom, radius, anim_time, phase, sway_x)
	canvas.draw_polyline(string_pts, Color(0.08, 0.10, 0.16, 0.45), 2.1, false)
	canvas.draw_polyline(string_pts, Color(0.95, 0.96, 0.99, 0.90), 1.05, false)

	# 2. Outlined bottom knot triangle + collar pinch
	var knot_half_w: float = maxf(1.0, radius * 0.27)
	var knot_outline: PackedVector2Array = PackedVector2Array([
		knot_top + Vector2(0.0, -0.5),
		knot_bottom + Vector2(-knot_half_w - outline_pad * 0.75, outline_pad * 0.55),
		knot_bottom + Vector2(knot_half_w + outline_pad * 0.75, outline_pad * 0.55),
	])
	canvas.draw_colored_polygon(knot_outline, OUTLINE_COLOR)

	var knot_poly: PackedVector2Array = PackedVector2Array([
		knot_top,
		knot_bottom + Vector2(-knot_half_w, 0.0),
		knot_bottom + Vector2(knot_half_w, 0.0),
	])
	canvas.draw_colored_polygon(knot_poly, base_color.darkened(0.24))

	# 3. Crisp #141824 outer teardrop silhouette
	var outline_poly: PackedVector2Array = _scale_lut(_unit_teardrop_10, center, rx + outline_pad, ry + outline_pad)
	canvas.draw_colored_polygon(outline_poly, OUTLINE_COLOR)

	# 4. Rich shadowed base body
	var body_poly: PackedVector2Array = _scale_lut(_unit_teardrop_10, center, rx, ry)
	canvas.draw_colored_polygon(body_poly, base_color.darkened(0.28))

	# 5. Primary lit body offset toward upper-left light source
	var main_center: Vector2 = center + Vector2(-rx * 0.09, -ry * 0.07)
	var main_poly: PackedVector2Array = _scale_lut(_unit_teardrop_10, main_center, rx * 0.89, ry * 0.90)
	canvas.draw_colored_polygon(main_poly, base_color)

	# 6. Upper-left soft dome highlight
	var dome_center: Vector2 = center + Vector2(-rx * 0.19, -ry * 0.21)
	var dome_poly: PackedVector2Array = _scale_lut(_unit_dome_8, dome_center, rx * 0.58, ry * 0.56)
	var dome_color: Color = base_color.lightened(0.26)
	dome_color.a = 0.62
	canvas.draw_colored_polygon(dome_poly, dome_color)

	# 7. Subtle reflected bounce light crescent along lower-right curve
	if radius >= 3.5:
		var bounce_color: Color = base_color.lightened(0.32)
		bounce_color.a = 0.34
		canvas.draw_arc(
			center + Vector2(rx * 0.04, ry * 0.05),
			radius * 0.76,
			0.25,
			1.18,
			5,
			bounce_color,
			maxf(0.8, radius * 0.14)
		)

	# 8. Double specular highlight: glossy bean + crisp glint rect
	var spec_center: Vector2 = center + Vector2(-rx * 0.36, -ry * 0.36)
	var spec_rx: float = maxf(0.65, radius * 0.24)
	var spec_ry: float = maxf(0.9, radius * 0.36)
	var spec_poly: PackedVector2Array = _scale_spec_lut(_unit_spec_8, spec_center, spec_rx, spec_ry)
	canvas.draw_colored_polygon(spec_poly, Color(1.0, 1.0, 1.0, 0.92))

	if radius >= 2.8:
		var glint_pos: Vector2 = center + Vector2(-rx * 0.50, -ry * 0.04)
		var glint_r: float = maxf(0.55, radius * 0.12)
		canvas.draw_rect(Rect2(glint_pos.x - glint_r, glint_pos.y - glint_r, glint_r * 2.0, glint_r * 2.0), Color(1.0, 1.0, 1.0, 0.80))

	# 9. Tiny dark collar tie band where balloon meets knot
	var collar_w: float = maxf(0.85, radius * 0.22)
	canvas.draw_line(
		knot_top + Vector2(-collar_w, 0.2),
		knot_top + Vector2(collar_w, 0.2),
		OUTLINE_COLOR,
		maxf(0.9, radius * 0.14),
		false
	)


static func _build_string_points(
	anchor: Vector2,
	knot_bottom: Vector2,
	radius: float,
	anim_time: float,
	phase: float,
	sway_x: float
) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	var segments: int = 4
	pts.resize(segments + 1)
	var wave_amp: float = clampf(radius * 0.20, 0.4, 1.65)
	var mid_ctrl: Vector2 = anchor.lerp(knot_bottom, 0.5) + Vector2(sway_x * 0.75, 0.0)
	for i: int in range(segments + 1):
		var t: float = float(i) / float(segments)
		var omt: float = 1.0 - t
		var curve_pt: Vector2 = (omt * omt) * anchor + (2.0 * omt * t) * mid_ctrl + (t * t) * knot_bottom
		var envelope: float = sin(t * PI)
		var wave_x: float = sin(anim_time * 5.0 + phase + t * 4.2) * wave_amp * envelope
		pts[i] = curve_pt + Vector2(wave_x, 0.0)
	return pts


static func _scale_lut(lut: PackedVector2Array, center: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	var count: int = lut.size()
	pts.resize(count)
	for i: int in range(count):
		var u: Vector2 = lut[i]
		pts[i] = Vector2(center.x + u.x * rx, center.y + u.y * ry)
	return pts


static func _scale_spec_lut(lut: PackedVector2Array, center: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	var count: int = lut.size()
	pts.resize(count)
	var c_t: float = cos(-0.52)
	var s_t: float = sin(-0.52)
	for i: int in range(count):
		var u: Vector2 = lut[i]
		var lx: float = u.x * rx
		var ly: float = u.y * ry
		pts[i] = Vector2(center.x + lx * c_t - ly * s_t, center.y + lx * s_t + ly * c_t)
	return pts


static func _build_unit_teardrop(steps: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(steps)
	for i: int in range(steps):
		var angle: float = (float(i) / float(steps)) * TAU
		var cos_a: float = cos(angle)
		var sin_a: float = sin(angle)
		var width_mod: float = 1.0 - pow(sin_a, 1.35) * 0.24 if sin_a > 0.0 else 1.0 + (-sin_a) * 0.05
		var y_stretch: float = 1.03 if sin_a > 0.0 else 0.97
		pts[i] = Vector2(cos_a * width_mod, sin_a * y_stretch)
	return pts


static func _build_unit_tilted_ellipse(_tilt_rad: float, steps: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(steps)
	for i: int in range(steps):
		var angle: float = (float(i) / float(steps)) * TAU
		pts[i] = Vector2(cos(angle), sin(angle))
	return pts
