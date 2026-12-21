class_name BalloonVisual2D
extends RefCounted

## Shared procedural drawing helper for retro-modern glossy teardrop balloons
## with crisp dark outlines, directional volume shading, double specular highlights,
## tied bottom knot, and flexible curved string.

const OUTLINE_COLOR: Color = Color("#141824")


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

	var rx: float = radius * 0.96
	var ry: float = radius * 1.12
	var knot_top: Vector2 = center + Vector2(0.0, ry * 0.92)
	var knot_bottom: Vector2 = center + Vector2(0.0, ry + maxf(1.5, radius * 0.30))
	var outline_pad: float = clampf(radius * 0.14, 0.75, 1.25)

	# 1. Flexible curved string connecting anchor to balloon knot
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
	var outline_poly: PackedVector2Array = _build_teardrop_polygon(center, rx + outline_pad, ry + outline_pad, 20)
	canvas.draw_colored_polygon(outline_poly, OUTLINE_COLOR)

	# 4. Rich shadowed base body (creates deep right/bottom rim shade naturally)
	var body_poly: PackedVector2Array = _build_teardrop_polygon(center, rx, ry, 20)
	canvas.draw_colored_polygon(body_poly, base_color.darkened(0.28))

	# 5. Primary lit body offset slightly toward upper-left light source
	var main_center: Vector2 = center + Vector2(-rx * 0.09, -ry * 0.07)
	var main_poly: PackedVector2Array = _build_teardrop_polygon(main_center, rx * 0.89, ry * 0.90, 18)
	canvas.draw_colored_polygon(main_poly, base_color)

	# 6. Upper-left soft dome highlight for glossy latex curvature
	var dome_center: Vector2 = center + Vector2(-rx * 0.19, -ry * 0.21)
	var dome_poly: PackedVector2Array = _build_teardrop_polygon(dome_center, rx * 0.58, ry * 0.56, 14)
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
			8,
			bounce_color,
			maxf(0.8, radius * 0.14)
		)

	# 8. Double specular highlight: primary glossy bean + secondary glint dot
	var spec_center: Vector2 = center + Vector2(-rx * 0.36, -ry * 0.36)
	var spec_rx: float = maxf(0.65, radius * 0.24)
	var spec_ry: float = maxf(0.9, radius * 0.36)
	var spec_poly: PackedVector2Array = _build_tilted_ellipse(spec_center, spec_rx, spec_ry, -0.52, 12)
	canvas.draw_colored_polygon(spec_poly, Color(1.0, 1.0, 1.0, 0.92))

	if radius >= 2.8:
		var glint_pos: Vector2 = center + Vector2(-rx * 0.50, -ry * 0.04)
		var glint_r: float = maxf(0.55, radius * 0.12)
		canvas.draw_circle(glint_pos, glint_r, Color(1.0, 1.0, 1.0, 0.80))

	# 9. Tiny dark collar tie band where balloon meets knot
	var collar_w: float = maxf(0.85, radius * 0.22)
	canvas.draw_line(
		knot_top + Vector2(-collar_w, 0.2),
		knot_top + Vector2(collar_w, 0.2),
		OUTLINE_COLOR,
		maxf(0.9, radius * 0.14)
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
	var segments: int = 8
	var wave_amp: float = clampf(radius * 0.20, 0.4, 1.65)
	var mid_ctrl: Vector2 = anchor.lerp(knot_bottom, 0.5) + Vector2(sway_x * 0.75, 0.0)
	for i: int in range(segments + 1):
		var t: float = float(i) / float(segments)
		var omt: float = 1.0 - t
		var curve_pt: Vector2 = (omt * omt) * anchor + (2.0 * omt * t) * mid_ctrl + (t * t) * knot_bottom
		var envelope: float = sin(t * PI)
		var wave_x: float = sin(anim_time * 5.0 + phase + t * 4.2) * wave_amp * envelope
		pts.append(curve_pt + Vector2(wave_x, 0.0))
	return pts


static func _build_teardrop_polygon(center: Vector2, rx: float, ry: float, steps: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(steps):
		var angle: float = (float(i) / float(steps)) * TAU
		var cos_a: float = cos(angle)
		var sin_a: float = sin(angle)
		# Fuller dome above the equator and graceful teardrop taper toward the knot
		var width_mod: float = 1.0
		if sin_a > 0.0:
			width_mod = 1.0 - pow(sin_a, 1.35) * 0.24
		else:
			width_mod = 1.0 + (-sin_a) * 0.05
		var y_stretch: float = ry * (1.03 if sin_a > 0.0 else 0.97)
		pts.append(center + Vector2(cos_a * rx * width_mod, sin_a * y_stretch))
	return pts


static func _build_tilted_ellipse(
	center: Vector2,
	rx: float,
	ry: float,
	tilt_rad: float,
	steps: int
) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	var c_t: float = cos(tilt_rad)
	var s_t: float = sin(tilt_rad)
	for i: int in range(steps):
		var angle: float = (float(i) / float(steps)) * TAU
		var lx: float = cos(angle) * rx
		var ly: float = sin(angle) * ry
		var rx_rot: float = lx * c_t - ly * s_t
		var ry_rot: float = lx * s_t + ly * c_t
		pts.append(center + Vector2(rx_rot, ry_rot))
	return pts
