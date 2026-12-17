class_name BalloonVisual2D
extends RefCounted

## Shared procedural drawing helper for glossy retro-modern balloons with specular
## highlight, tied knot triangle, and smoothly oscillating string.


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

	var rx: float = radius * 0.94
	var ry: float = radius * 1.08
	var knot_top: Vector2 = center + Vector2(0.0, ry * 0.94)
	var knot_bottom: Vector2 = center + Vector2(0.0, ry + maxf(1.2, radius * 0.28))

	# 1. Smoothly oscillating wavy string connecting anchor to balloon knot
	var string_pts: PackedVector2Array = PackedVector2Array()
	var segments: int = 7
	var wave_amp: float = clampf(radius * 0.22, 0.4, 1.6)
	for i: int in range(segments + 1):
		var t: float = float(i) / float(segments)
		var base_pt: Vector2 = anchor.lerp(knot_bottom, t)
		var envelope: float = sin(t * PI)
		var wave_x: float = sin(anim_time * 5.2 + phase + t * 4.4) * wave_amp * envelope
		var drift_x: float = sway_x * 0.45 * envelope
		string_pts.append(base_pt + Vector2(wave_x + drift_x, 0.0))
	canvas.draw_polyline(string_pts, Color(0.90, 0.93, 0.98, 0.85), 1.0, false)

	# 2. Balloon knot triangle
	var knot_half_w: float = maxf(0.9, radius * 0.24)
	var knot_poly: PackedVector2Array = PackedVector2Array([
		knot_top,
		knot_bottom + Vector2(-knot_half_w, 0.0),
		knot_bottom + Vector2(knot_half_w, 0.0),
	])
	canvas.draw_colored_polygon(knot_poly, base_color.darkened(0.26))

	# 3. Crisp dark outline silhouette for high contrast over any sky
	var outline_poly: PackedVector2Array = _build_balloon_polygon(center, rx + 0.85, ry + 0.85, 16)
	canvas.draw_colored_polygon(outline_poly, base_color.darkened(0.48))

	# 4. Glossy main body
	var body_poly: PackedVector2Array = _build_balloon_polygon(center, rx, ry, 16)
	canvas.draw_colored_polygon(body_poly, base_color)

	# 5. Subtle upper-left lit dome & lower-right shade for 3D roundness
	var sheen_center: Vector2 = center + Vector2(-rx * 0.16, -ry * 0.16)
	var sheen_poly: PackedVector2Array = _build_balloon_polygon(sheen_center, rx * 0.66, ry * 0.66, 12)
	var sheen_color: Color = base_color.lightened(0.20)
	sheen_color.a = 0.55
	canvas.draw_colored_polygon(sheen_poly, sheen_color)

	# 6. White specular highlight + tiny glint dot
	var spec_center: Vector2 = center + Vector2(-rx * 0.34, -ry * 0.34)
	var spec_rx: float = maxf(0.6, radius * 0.24)
	var spec_ry: float = maxf(0.8, radius * 0.34)
	var spec_poly: PackedVector2Array = _build_tilted_ellipse(spec_center, spec_rx, spec_ry, -0.45, 10)
	canvas.draw_colored_polygon(spec_poly, Color(1.0, 1.0, 1.0, 0.88))

	if radius >= 3.2:
		var glint_pos: Vector2 = center + Vector2(-rx * 0.46, -ry * 0.02)
		canvas.draw_circle(glint_pos, maxf(0.55, radius * 0.11), Color(1.0, 1.0, 1.0, 0.72))


static func _build_balloon_polygon(center: Vector2, rx: float, ry: float, steps: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(steps):
		var angle: float = (float(i) / float(steps)) * TAU
		var cos_a: float = cos(angle)
		var sin_a: float = sin(angle)
		# Taper slightly toward the bottom knot for an authentic balloon silhouette
		var bottom_taper: float = 1.0 - maxf(0.0, sin_a) * 0.12
		pts.append(center + Vector2(cos_a * rx * bottom_taper, sin_a * ry))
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
