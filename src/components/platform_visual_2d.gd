class_name PlatformVisual2D
extends Node2D

## Visual-only renderer for textured floating island platforms (zero colliders).
## Draws relief floating islands with theme-matched tops (grass with blades & tiny
## flowers, warm sunset flora, frosted/glowing night moss, wet storm stone),
## overhanging organic lip, cracked/stoned earth body, and stepped rocky underside.

const OUTLINE_COLOR: Color = Color("#141824")
const WATER_LINE_Y: float = 332.0

var _platforms: Array[Rect2] = []
var _body_color: Color = Color(0.42, 0.27, 0.18)
var _top_color: Color = Color(0.24, 0.74, 0.36)
var _theme: StringName = &"day"


func _init() -> void:
	set_process(false)


func configure_platforms(
	rects: Array[Rect2],
	body_color: Color,
	top_color: Color,
	theme: StringName = &"day"
) -> void:
	_platforms.clear()
	for rect: Rect2 in rects:
		_platforms.append(rect)
	_body_color = body_color
	_top_color = top_color
	_theme = theme
	queue_redraw()


func get_platform_count() -> int:
	return _platforms.size()


func get_platforms() -> Array[Rect2]:
	return _platforms.duplicate()


func get_theme() -> StringName:
	return _theme


func _draw() -> void:
	for i: int in range(_platforms.size()):
		draw_island_platform(self, _platforms[i], _body_color, _top_color, _theme, i)


static func draw_island_platform(
	canvas: CanvasItem,
	rect: Rect2,
	body_color: Color,
	top_color: Color,
	theme: StringName,
	seed_idx: int = 0
) -> void:
	if canvas == null or rect.size.x <= 2.0 or rect.size.y <= 2.0:
		return

	var is_shore: bool = rect.end.y >= WATER_LINE_Y
	var body_dark: Color = body_color.darkened(0.32)
	var body_deep: Color = body_color.darkened(0.48)
	var body_light: Color = body_color.lightened(0.18)
	var top_light: Color = top_color.lightened(0.24)
	var top_dark: Color = top_color.darkened(0.26)
	var is_marble: bool = body_color.get_luminance() > 0.62

	# 1. Stepped / rocky organic underside (for floating islands) or submerged rock footing (for shores)
	if not is_shore:
		_draw_rocky_underside(canvas, rect, body_dark, body_deep, body_color, seed_idx)
	else:
		_draw_shore_embankment(canvas, rect, body_dark, body_deep)

	# 2. Main earth / stone body with crisp #141824 outline
	var body_outline: Rect2 = Rect2(rect.position.x - 1.0, rect.position.y, rect.size.x + 2.0, rect.size.y + 1.0)
	canvas.draw_rect(body_outline, OUTLINE_COLOR)
	canvas.draw_rect(rect, body_color)

	# Horizontal geological strata & subtle lower shadow band
	var strata_h: float = maxf(3.0, rect.size.y * 0.34)
	canvas.draw_rect(Rect2(rect.position.x, rect.end.y - strata_h, rect.size.x, strata_h), body_dark)

	# 3. Cracked & stoned masonry / cobblestone texture inside earth body
	_draw_body_stones_and_cracks(canvas, rect, body_light, body_dark, body_deep, theme, is_marble, seed_idx)

	# 4. Cast shadow directly beneath the overhanging top lip
	var lip_h: float = clampf(rect.size.y * 0.34, 4.5, 7.5)
	canvas.draw_rect(
		Rect2(rect.position.x + 1.0, rect.position.y + lip_h - 0.5, rect.size.x - 2.0, 2.5),
		Color(0.06, 0.08, 0.14, 0.38)
	)

	# 5. Overhanging organic lip (turf / snow / moss / gilded cap)
	_draw_organic_top_lip(canvas, rect, lip_h, top_color, top_light, top_dark, seed_idx)

	# 6. Theme-matched surface relief details (grass blades, flowers, frost crystals, glowing moss)
	_draw_top_surface_details(canvas, rect, top_color, top_light, theme, is_marble, seed_idx)


static func _draw_rocky_underside(
	canvas: CanvasItem,
	rect: Rect2,
	body_dark: Color,
	body_deep: Color,
	body_mid: Color,
	seed_idx: int
) -> void:
	var seg_count: int = clampi(int(rect.size.x / 20.0), 4, 10)
	var max_drop: float = clampf(rect.size.x * 0.095, 7.0, 14.5)
	var poly: PackedVector2Array = PackedVector2Array()
	var facet_pts: Array[Vector2] = []

	poly.append(Vector2(rect.position.x + 3.0, rect.end.y - 1.0))
	for i: int in range(seg_count + 1):
		var frac: float = float(i) / float(seg_count)
		var px: float = lerpf(rect.position.x + 4.0, rect.end.x - 4.0, frac)
		var arch: float = sin(frac * PI)
		var h_hash: float = _hash01(seed_idx * 31 + i * 17)
		var drop: float = (0.35 + 0.65 * h_hash) * max_drop * (0.28 + 0.72 * arch)
		var pt: Vector2 = Vector2(px, rect.end.y + drop)
		poly.append(pt)
		facet_pts.append(pt)
	poly.append(Vector2(rect.end.x - 3.0, rect.end.y - 1.0))

	# Outer rock silhouette fill + deep shadow side
	canvas.draw_colored_polygon(poly, body_deep)

	# Stepped rock facets catching subtle mid-light on left-facing slopes
	for i: int in range(0, facet_pts.size() - 1, 2):
		var p_a: Vector2 = facet_pts[i]
		var p_b: Vector2 = facet_pts[i + 1]
		var top_a: Vector2 = Vector2(p_a.x, rect.end.y - 0.5)
		var top_b: Vector2 = Vector2(p_b.x, rect.end.y - 0.5)
		var facet: PackedVector2Array = PackedVector2Array([top_a, top_b, p_b, p_a])
		canvas.draw_colored_polygon(facet, body_dark if (i % 4 == 0) else body_mid.darkened(0.24))

	# Crisp #141824 outline tracing the organic rocky underside
	var outline_pts: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in poly:
		outline_pts.append(p)
	canvas.draw_polyline(outline_pts, OUTLINE_COLOR, 1.35, false)


static func _draw_shore_embankment(
	canvas: CanvasItem,
	rect: Rect2,
	body_dark: Color,
	body_deep: Color
) -> void:
	var sub_rect: Rect2 = Rect2(rect.position.x, rect.end.y - 1.0, rect.size.x, 12.0)
	canvas.draw_rect(sub_rect, body_deep)
	canvas.draw_rect(Rect2(rect.position.x + 2.0, rect.end.y, rect.size.x - 4.0, 4.0), body_dark)


static func _draw_body_stones_and_cracks(
	canvas: CanvasItem,
	rect: Rect2,
	body_light: Color,
	body_dark: Color,
	body_deep: Color,
	theme: StringName,
	is_marble: bool,
	seed_idx: int
) -> void:
	var inner_top: float = rect.position.y + 6.0
	var inner_h: float = maxf(2.0, rect.size.y - 7.5)
	if inner_h <= 2.5:
		return

	if is_marble:
		# Sky-marble temple block seams for Cloud Citadel
		var block_w: float = 20.0
		var bx: float = rect.position.x + block_w
		while bx < rect.end.x - 6.0:
			canvas.draw_line(Vector2(bx, inner_top), Vector2(bx, rect.end.y - 1.0), body_dark, 1.0)
			canvas.draw_line(Vector2(bx + 1.0, inner_top + 1.0), Vector2(bx + 1.0, rect.end.y - 2.0), body_light, 0.8)
			bx += block_w
		return

	# Rounded embedded stones / pebbles & weathered cracks
	var stone_count: int = clampi(int(rect.size.x / 22.0), 3, 9)
	for i: int in range(stone_count):
		var h1: float = _hash01(seed_idx * 53 + i * 29 + 3)
		var h2: float = _hash01(seed_idx * 71 + i * 19 + 7)
		var sx: float = lerpf(rect.position.x + 8.0, rect.end.x - 14.0, (float(i) + 0.25 + h1 * 0.5) / float(stone_count))
		var sy: float = inner_top + 1.5 + h2 * maxf(1.0, inner_h - 5.5)
		var sw: float = 5.5 + h1 * 5.0
		var sh: float = minf(4.2, inner_h * 0.48)
		var stone_rect: Rect2 = Rect2(sx, sy, sw, sh)
		canvas.draw_rect(stone_rect, body_deep)
		canvas.draw_rect(Rect2(sx + 0.8, sy + 0.6, maxf(1.0, sw - 1.6), maxf(1.0, sh - 1.5)), body_light if (i % 2 == 0) else body_dark)

	# Stylized vertical/diagonal rock cracks
	var crack_count: int = clampi(int(rect.size.x / 46.0), 1, 5)
	for c: int in range(crack_count):
		var hc: float = _hash01(seed_idx * 97 + c * 41)
		var cx: float = lerpf(rect.position.x + 14.0, rect.end.x - 14.0, (float(c) + 0.5) / float(crack_count))
		var cy: float = inner_top + 1.0
		var mid_x: float = cx + (hc - 0.5) * 6.0
		var mid_y: float = cy + inner_h * 0.52
		var end_x: float = mid_x + (0.5 - hc) * 5.0
		var end_y: float = minf(rect.end.y - 1.2, cy + inner_h * 0.92)
		var crack_col: Color = body_deep if theme != &"storm" else Color("#141824", 0.72)
		canvas.draw_polyline(
			PackedVector2Array([Vector2(cx, cy), Vector2(mid_x, mid_y), Vector2(end_x, end_y)]),
			crack_col,
			1.0,
			false
		)


static func _draw_organic_top_lip(
	canvas: CanvasItem,
	rect: Rect2,
	lip_h: float,
	top_color: Color,
	top_light: Color,
	top_dark: Color,
	seed_idx: int
) -> void:
	# Slightly overhanging scalloped turf/cap polygon
	var left_x: float = rect.position.x - 2.0
	var right_x: float = rect.end.x + 2.0
	var top_y: float = rect.position.y - 0.5
	var scallops: int = clampi(int(rect.size.x / 14.0), 4, 14)

	var lip_poly: PackedVector2Array = PackedVector2Array()
	lip_poly.append(Vector2(left_x, top_y))
	lip_poly.append(Vector2(right_x, top_y))
	lip_poly.append(Vector2(right_x, top_y + lip_h * 0.65))

	var bottom_edge: PackedVector2Array = PackedVector2Array()
	bottom_edge.append(Vector2(right_x, top_y + lip_h * 0.65))
	for i: int in range(scallops, -1, -1):
		var frac: float = float(i) / float(scallops)
		var px: float = lerpf(left_x + 1.0, right_x - 1.0, frac)
		var h: float = _hash01(seed_idx * 43 + i * 13)
		var bulge: float = lip_h * (0.72 + h * 0.52) if (i % 2 == 1) else lip_h * (0.52 + h * 0.25)
		var pt: Vector2 = Vector2(px, top_y + bulge)
		lip_poly.append(pt)
		bottom_edge.append(pt)
	lip_poly.append(Vector2(left_x, top_y + lip_h * 0.65))
	bottom_edge.append(Vector2(left_x, top_y + lip_h * 0.65))

	# Draw dark border behind overhanging cap, then fill cap + highlight bevel
	canvas.draw_rect(Rect2(left_x - 0.8, top_y - 1.0, (right_x - left_x) + 1.6, 2.2), OUTLINE_COLOR)
	canvas.draw_colored_polygon(lip_poly, top_color)

	# Shaded lower rim inside lip
	for i: int in range(bottom_edge.size() - 1):
		canvas.draw_line(bottom_edge[i] + Vector2(0.0, -1.0), bottom_edge[i + 1] + Vector2(0.0, -1.0), top_dark, 1.4)

	# Bright top bevel stripe along the exact walkable surface y = rect.position.y
	canvas.draw_line(Vector2(left_x + 1.0, rect.position.y + 0.6), Vector2(right_x - 1.0, rect.position.y + 0.6), top_light, 1.5)
	# Crisp dark ink outline under scallops and along top edge
	canvas.draw_polyline(bottom_edge, OUTLINE_COLOR, 1.15, false)
	canvas.draw_line(Vector2(left_x, top_y), Vector2(left_x, top_y + lip_h * 0.65), OUTLINE_COLOR, 1.15)
	canvas.draw_line(Vector2(right_x, top_y), Vector2(right_x, top_y + lip_h * 0.65), OUTLINE_COLOR, 1.15)


static func _draw_top_surface_details(
	canvas: CanvasItem,
	rect: Rect2,
	top_color: Color,
	top_light: Color,
	theme: StringName,
	is_marble: bool,
	seed_idx: int
) -> void:
	var tuft_count: int = clampi(int(rect.size.x / 18.0), 3, 10)
	for i: int in range(tuft_count):
		var h1: float = _hash01(seed_idx * 61 + i * 23 + 5)
		var h2: float = _hash01(seed_idx * 89 + i * 11 + 2)
		var tx: float = lerpf(rect.position.x + 8.0, rect.end.x - 8.0, (float(i) + 0.2 + h1 * 0.6) / float(tuft_count))
		var ty: float = rect.position.y

		if is_marble:
			# Subtle golden ornamental trim studs along marble citadel ledges
			if i % 2 == 0:
				canvas.draw_circle(Vector2(tx, ty + 2.5), 1.1, Color("#FFF3B0"))
			continue

		match theme:
			&"day":
				# Crisp grass blades poking 2-3px above surface + occasional cheerful tiny flowers
				canvas.draw_line(Vector2(tx, ty), Vector2(tx - 1.6, ty - 2.8 - h2 * 1.2), top_light, 1.1)
				canvas.draw_line(Vector2(tx, ty), Vector2(tx + 1.5, ty - 2.4 - h1 * 1.0), top_color, 1.1)
				if i % 3 == 1:
					var flower_col: Color = Color("#FFE359") if (i % 2 == 0) else Color("#FF8FA3")
					canvas.draw_circle(Vector2(tx + 2.4, ty - 1.8), 1.25, flower_col)
					canvas.draw_circle(Vector2(tx + 2.4, ty - 1.8), 0.5, Color.WHITE)
			&"sunset":
				# Warm ochre grass blades + amber/coral blossom buds
				canvas.draw_line(Vector2(tx, ty), Vector2(tx - 1.5, ty - 2.6), top_light, 1.1)
				canvas.draw_line(Vector2(tx, ty), Vector2(tx + 1.6, ty - 2.2), top_color, 1.1)
				if i % 3 == 0:
					canvas.draw_circle(Vector2(tx - 2.0, ty - 1.6), 1.15, Color("#FFE799"))
			&"night":
				# Frosted crystal moss glint / tiny luminescent mushroom cap
				canvas.draw_line(Vector2(tx - 2.0, ty + 0.4), Vector2(tx + 2.0, ty + 0.4), Color(0.86, 0.98, 1.0, 0.72), 1.1)
				if i % 3 == 1:
					canvas.draw_line(Vector2(tx, ty), Vector2(tx, ty - 2.0), Color("#D6E4FF"), 1.0)
					canvas.draw_circle(Vector2(tx, ty - 2.4), 1.35, top_light)
			&"storm":
				# Wet moss blades + raindrop sheen glints
				canvas.draw_line(Vector2(tx, ty), Vector2(tx - 2.2, ty - 2.2), top_light, 1.0)
				canvas.draw_line(Vector2(tx + 1.0, ty), Vector2(tx - 0.8, ty - 2.5), top_color, 1.0)
				if i % 2 == 0:
					canvas.draw_circle(Vector2(tx + 2.8, ty + 0.5), 0.9, Color(0.75, 0.96, 1.0, 0.80))
			_:
				canvas.draw_line(Vector2(tx, ty), Vector2(tx - 1.4, ty - 2.4), top_light, 1.0)


static func _hash01(n: int) -> float:
	var x: float = sin(float(n) * 12.9898 + 78.233) * 43758.5453
	return x - floor(x)
