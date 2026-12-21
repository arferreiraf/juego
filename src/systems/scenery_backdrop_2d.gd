class_name SceneryBackdrop2D
extends Node2D

## Full-width procedural retro-modern backdrop covering x in [-360, 1000] so
## ultrawide phones and tablets never see black side bars. Renders multi-stop
## themed skies, 2 parallax layers of multi-lobe fluffy cumulus clouds, layered
## distant mountains/islands with palms/pines/landmarks, sea shimmer, celestial
## effects (sun, crescent moon, twinkling stars, aurora, storm rain & lightning),
## slow-motion tint, and subtle screen-wrap cues at x = 0 and x = 640.

const COVERAGE_MIN_X: float = -360.0
const COVERAGE_MAX_X: float = 1000.0
const COVERAGE_WIDTH: float = COVERAGE_MAX_X - COVERAGE_MIN_X
const PLAYFIELD_MIN_X: float = 0.0
const PLAYFIELD_MAX_X: float = 640.0
const PLAYFIELD_HEIGHT: float = 360.0
const WATER_HORIZON_Y: float = 336.0
const SKY_TOP_BLEED_Y: float = -24.0
const SKY_BOTTOM_BLEED_Y: float = 384.0
const WRAP_VIEWPORT_THRESHOLD: float = 640.5

var _theme: StringName = &"day"
var _sky_top: Color = Color(0.14, 0.44, 0.85)
var _sky_bottom: Color = Color(0.58, 0.84, 0.99)
var _scrolling: bool = false
var _scroll_offset: float = 0.0
var _slow_mo_tint: bool = false
var _wrap_guides_enabled: bool = true
var _wrap_guides_forced: bool = false
var _anim_time: float = 0.0
var _lightning_alpha: float = 0.0
var _lightning_cooldown: float = 3.2
var _lightning_x: float = 480.0

var _stars: Array[Dictionary] = []
var _far_clouds: Array[Dictionary] = []
var _near_clouds: Array[Dictionary] = []
var _rain_drops: Array[Dictionary] = []
var _islands: Array[Dictionary] = []
var _far_peaks: PackedVector2Array = PackedVector2Array()


func _init() -> void:
	z_index = -50
	_generate_props()


func configure_from_level(level: LevelDefinition) -> void:
	if level == null:
		configure_custom(&"day", Color(0.14, 0.44, 0.85), Color(0.58, 0.84, 0.99), false, true)
		return
	configure_custom(level.atmosphere_theme, level.sky_top_color, level.sky_bottom_color, false, true)


func configure_custom(
	theme: StringName,
	sky_top: Color,
	sky_bottom: Color,
	scrolling: bool = false,
	show_wrap_guides: bool = true
) -> void:
	_theme = theme
	_sky_top = sky_top
	_sky_bottom = sky_bottom
	_scrolling = scrolling
	_wrap_guides_enabled = show_wrap_guides
	_wrap_guides_forced = false
	if _theme != &"storm":
		_lightning_alpha = 0.0
	queue_redraw()


func set_scroll_offset(offset_px: float) -> void:
	_scroll_offset = offset_px
	queue_redraw()


func set_slow_mo_tint(active: bool) -> void:
	if _slow_mo_tint == active:
		return
	_slow_mo_tint = active
	queue_redraw()


func set_wrap_guides_visible(show_guides: bool) -> void:
	_wrap_guides_enabled = show_guides
	_wrap_guides_forced = show_guides
	queue_redraw()


func get_coverage_bounds() -> Vector2:
	return Vector2(COVERAGE_MIN_X, COVERAGE_MAX_X)


func get_theme() -> StringName:
	return _theme


func get_sky_top_color() -> Color:
	return _sky_top


func get_sky_bottom_color() -> Color:
	return _sky_bottom


func is_scrolling() -> bool:
	return _scrolling


func get_scroll_offset() -> float:
	return _scroll_offset


func is_slow_mo_tint_active() -> bool:
	return _slow_mo_tint


func are_wrap_guides_visible() -> bool:
	return _should_draw_wrap_guides()


func _process(delta: float) -> void:
	_anim_time += delta
	if _theme == &"storm":
		_lightning_cooldown -= delta
		if _lightning_cooldown <= 0.0:
			_lightning_alpha = 0.28
			_lightning_cooldown = 3.8 + fmod(_anim_time * 1.9, 3.4)
			_lightning_x = lerpf(-140.0, 780.0, fposmod(_anim_time * 0.37, 1.0))
		if _lightning_alpha > 0.0:
			_lightning_alpha = maxf(0.0, _lightning_alpha - delta * 1.35)
	else:
		_lightning_alpha = 0.0
	queue_redraw()


func _generate_props() -> void:
	_stars.clear()
	_far_clouds.clear()
	_near_clouds.clear()
	_rain_drops.clear()
	_islands.clear()

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 198404

	# Twinkling starfield across full [-360, 1000] coverage
	for i: int in range(118):
		var layer: int = 0 if (i % 3 != 0) else 1
		_stars.append({
			"x": rng.randf_range(COVERAGE_MIN_X, COVERAGE_MAX_X),
			"y": rng.randf_range(8.0, 248.0),
			"phase": rng.randf_range(0.0, TAU),
			"speed": rng.randf_range(1.6, 4.4),
			"size": 1.3 if layer == 0 else 2.2,
			"glint": (i % 9 == 0),
			"parallax": 0.08 if layer == 0 else 0.16,
		})

	# Far cumulus cloud layer (softer, smaller, slower parallax)
	var far_span: float = COVERAGE_WIDTH + 220.0
	for i: int in range(11):
		var base_x: float = COVERAGE_MIN_X - 100.0 + (float(i) / 11.0) * far_span + rng.randf_range(-28.0, 28.0)
		_far_clouds.append({
			"x": base_x,
			"y": rng.randf_range(52.0, 152.0),
			"scale": rng.randf_range(0.72, 1.08),
			"speed": rng.randf_range(4.2, 7.5),
			"parallax": 0.14,
			"variant": i % 3,
		})

	# Mid-foreground fluffy cumulus cloud layer (rich lit domes + shaded flat bases)
	for j: int in range(9):
		var base_x2: float = COVERAGE_MIN_X - 100.0 + (float(j) / 9.0) * far_span + rng.randf_range(-34.0, 34.0)
		_near_clouds.append({
			"x": base_x2,
			"y": rng.randf_range(92.0, 212.0),
			"scale": rng.randf_range(0.95, 1.42),
			"speed": rng.randf_range(9.0, 15.5),
			"parallax": 0.28,
			"variant": (j + 1) % 3,
		})

	# Storm rain streaks across full width
	for k: int in range(74):
		_rain_drops.append({
			"x": rng.randf_range(COVERAGE_MIN_X, COVERAGE_MAX_X),
			"y": rng.randf_range(0.0, WATER_HORIZON_Y),
			"len": rng.randf_range(11.0, 22.0),
			"speed": rng.randf_range(240.0, 340.0),
			"alpha": rng.randf_range(0.14, 0.30),
		})

	# Distant mountain range ridge points spanning [-380, 1020]
	var peak_pts: PackedVector2Array = PackedVector2Array()
	var steps: int = 28
	peak_pts.append(Vector2(COVERAGE_MIN_X - 40.0, WATER_HORIZON_Y + 6.0))
	for s: int in range(steps + 1):
		var frac: float = float(s) / float(steps)
		var px: float = lerpf(COVERAGE_MIN_X - 40.0, COVERAGE_MAX_X + 40.0, frac)
		var ridge_h: float = 34.0 + sin(frac * TAU * 3.0 + 0.6) * 20.0 + cos(frac * TAU * 7.0) * 11.0
		peak_pts.append(Vector2(px, WATER_HORIZON_Y - maxf(14.0, ridge_h)))
	peak_pts.append(Vector2(COVERAGE_MAX_X + 40.0, WATER_HORIZON_Y + 6.0))
	_far_peaks = peak_pts

	# Mid-distance stylized archipelago islands with palms/pines & landmarks
	var island_specs: Array[Array] = [
		[-275.0, 118.0, 30.0, 1],
		[-95.0, 92.0, 24.0, 0],
		[118.0, 134.0, 34.0, 2],
		[342.0, 108.0, 26.0, 0],
		[556.0, 146.0, 36.0, 1],
		[776.0, 114.0, 28.0, 0],
		[935.0, 126.0, 31.0, 2],
	]
	for idx: int in range(island_specs.size()):
		var spec: Array = island_specs[idx]
		_islands.append({
			"x": float(spec[0]),
			"width": float(spec[1]),
			"height": float(spec[2]),
			"landmark": int(spec[3]), # 0 = trees only, 1 = lighthouse, 2 = coastal tower/windmill
			"seed": idx,
		})


func _should_draw_wrap_guides() -> bool:
	if not _wrap_guides_enabled:
		return false
	if _wrap_guides_forced:
		return true
	var vp: Viewport = get_viewport()
	if vp != null and vp.get_visible_rect().size.x > WRAP_VIEWPORT_THRESHOLD:
		return true
	return false


func _draw() -> void:
	# 1. Full-width multi-stop sky gradient
	_draw_sky_gradient()

	# 2. Celestial backdrop: stars/moon/aurora (night), sun (day/sunset), storm haze (storm)
	_draw_celestial_layer()

	# 3. Far cumulus cloud layer (soft atmospheric parallax)
	_draw_cloud_layer(_far_clouds, true)

	# 4. Distant mountain silhouettes across [-360, 1000]
	_draw_far_mountains()

	# 5. Mid-foreground fluffy cumulus cloud layer (sculpted lit lobes + shaded base)
	_draw_cloud_layer(_near_clouds, false)

	# 6. Mid-distance archipelago islands with stylized palms/pines & landmarks
	_draw_archipelago_islands()

	# 7. Distant horizon sea shimmer band & sun/moon reflections
	_draw_distant_sea_shimmer()

	# 8. Storm rain streaks & subtle lightning flash veil
	if _theme == &"storm":
		_draw_storm_weather()

	# 9. Slow-motion cool cyan atmospheric tint
	if _slow_mo_tint:
		draw_rect(
			Rect2(COVERAGE_MIN_X, SKY_TOP_BLEED_Y, COVERAGE_WIDTH, SKY_BOTTOM_BLEED_Y - SKY_TOP_BLEED_Y),
			Color(0.24, 0.72, 1.0, 0.14)
		)

	# 10. Subtle atmospheric screen-wrap boundary cues at x = 0 and x = 640
	if _should_draw_wrap_guides():
		_draw_wrap_boundary_cues()


func _draw_sky_gradient() -> void:
	var band_count: int = 18
	var total_h: float = WATER_HORIZON_Y - SKY_TOP_BLEED_Y
	var band_h: float = total_h / float(band_count)
	for i: int in range(band_count):
		var t: float = float(i) / float(band_count - 1)
		var col: Color = _sky_top.lerp(_sky_bottom, pow(t, 0.92))
		# Soft warm horizon band near the sea on day/sunset
		if (_theme == &"day" or _theme == &"sunset") and t > 0.72:
			var glow_t: float = (t - 0.72) / 0.28
			var glow_col: Color = Color(1.0, 0.92, 0.74) if _theme == &"day" else Color(1.0, 0.74, 0.42)
			col = col.lerp(glow_col, glow_t * 0.24)
		draw_rect(
			Rect2(COVERAGE_MIN_X, SKY_TOP_BLEED_Y + float(i) * band_h, COVERAGE_WIDTH, band_h + 1.5),
			col
		)
	# Deep ocean backdrop under horizon (in case WaterZone hasn't drawn or shakes)
	var deep_col: Color = _sky_bottom.darkened(0.55)
	draw_rect(
		Rect2(COVERAGE_MIN_X, WATER_HORIZON_Y, COVERAGE_WIDTH, SKY_BOTTOM_BLEED_Y - WATER_HORIZON_Y),
		deep_col
	)


func _draw_celestial_layer() -> void:
	match _theme:
		&"night":
			_draw_aurora_ribbons()
			_draw_twinkling_stars()
			_draw_crescent_moon()
		&"sunset":
			_draw_sunset_sun()
		&"storm":
			_draw_storm_sky_haze()
		_:
			_draw_day_sun()


func _draw_day_sun() -> void:
	var sun_pos: Vector2 = Vector2(516.0, 74.0)
	draw_circle(sun_pos, 58.0, Color(1.0, 0.97, 0.80, 0.10))
	draw_circle(sun_pos, 38.0, Color(1.0, 0.96, 0.76, 0.18))
	draw_circle(sun_pos, 23.0, Color(1.0, 0.95, 0.72, 0.85))
	draw_circle(sun_pos + Vector2(-3.0, -3.0), 15.0, Color(1.0, 0.99, 0.90, 0.92))


func _draw_sunset_sun() -> void:
	var sun_pos: Vector2 = Vector2(320.0, 266.0)
	draw_circle(sun_pos, 118.0, Color(1.0, 0.62, 0.30, 0.12))
	draw_circle(sun_pos, 78.0, Color(1.0, 0.68, 0.34, 0.20))
	draw_circle(sun_pos, 48.0, Color(1.0, 0.78, 0.38, 0.88))
	draw_circle(sun_pos + Vector2(0.0, -5.0), 34.0, Color(1.0, 0.90, 0.56, 0.92))
	# Retro stylized horizon scanline slices across lower sun disc
	for s: int in range(4):
		var sy: float = sun_pos.y + 10.0 + float(s) * 8.5
		var half_w: float = 42.0 - float(s) * 5.0
		draw_rect(Rect2(sun_pos.x - half_w, sy, half_w * 2.0, 2.2 + float(s) * 0.5), Color(_sky_bottom.r, _sky_bottom.g, _sky_bottom.b, 0.52))


func _draw_aurora_ribbons() -> void:
	var ribbon_colors: Array[Color] = [
		Color(0.22, 0.92, 0.76, 0.14),
		Color(0.46, 0.52, 0.98, 0.12),
	]
	for r_idx: int in range(ribbon_colors.size()):
		var base_y: float = 54.0 + float(r_idx) * 28.0
		var col: Color = ribbon_colors[r_idx]
		var top_pts: Array[Vector2] = []
		var bot_pts: Array[Vector2] = []
		var segments: int = 24
		for i: int in range(segments + 1):
			var frac: float = float(i) / float(segments)
			var x: float = lerpf(COVERAGE_MIN_X, COVERAGE_MAX_X, frac)
			var wave: float = sin(frac * TAU * 2.4 + _anim_time * (0.45 + float(r_idx) * 0.15) + float(r_idx) * 1.4) * 16.0
			var thickness: float = 18.0 + sin(frac * TAU * 3.5 - _anim_time * 0.6) * 8.0
			top_pts.append(Vector2(x, base_y + wave))
			bot_pts.append(Vector2(x, base_y + wave + thickness))
		var poly: PackedVector2Array = PackedVector2Array()
		for p: Vector2 in top_pts:
			poly.append(p)
		for idx: int in range(bot_pts.size() - 1, -1, -1):
			poly.append(bot_pts[idx])
		draw_colored_polygon(poly, col)


func _draw_twinkling_stars() -> void:
	for star: Dictionary in _stars:
		var sx: float = float(star["x"])
		if _scrolling:
			sx = _wrap_x(sx - _scroll_offset * float(star["parallax"]), COVERAGE_MIN_X, COVERAGE_MAX_X)
		var sy: float = float(star["y"])
		var twinkle: float = 0.38 + 0.62 * (0.5 + 0.5 * sin(_anim_time * float(star["speed"]) + float(star["phase"])))
		var sz: float = float(star["size"])
		var star_col: Color = Color(0.92, 0.96, 1.0, twinkle)
		draw_circle(Vector2(sx, sy), sz * 0.62, star_col)
		if bool(star["glint"]):
			var arm: float = sz * 1.9 * twinkle
			var glint_col: Color = Color(0.86, 0.95, 1.0, twinkle * 0.72)
			draw_line(Vector2(sx - arm, sy), Vector2(sx + arm, sy), glint_col, 0.9)
			draw_line(Vector2(sx, sy - arm), Vector2(sx, sy + arm), glint_col, 0.9)


func _draw_crescent_moon() -> void:
	var moon_pos: Vector2 = Vector2(528.0, 66.0)
	draw_circle(moon_pos, 42.0, Color(0.84, 0.92, 1.0, 0.08))
	draw_circle(moon_pos, 26.0, Color(0.92, 0.96, 1.0, 0.14))
	draw_circle(moon_pos, 16.5, Color(0.98, 0.96, 0.84, 0.96))
	# Carve crescent shadow using local sky gradient tone
	var carve_col: Color = _sky_top.lerp(_sky_bottom, 0.24)
	draw_circle(moon_pos + Vector2(6.8, -3.6), 14.5, carve_col)


func _draw_storm_sky_haze() -> void:
	# Layered ominous storm clouds bank at top of sky
	for i: int in range(14):
		var frac: float = float(i) / 13.0
		var bx: float = lerpf(COVERAGE_MIN_X, COVERAGE_MAX_X, frac) + sin(_anim_time * 0.35 + float(i)) * 12.0
		var r: float = 44.0 + fmod(float(i) * 19.0, 26.0)
		draw_circle(Vector2(bx, 12.0 + sin(float(i) * 1.7) * 8.0), r, Color(0.06, 0.10, 0.18, 0.42))


func _draw_cloud_layer(clouds: Array[Dictionary], is_far: bool) -> void:
	var lit_col: Color
	var body_col: Color
	var shade_col: Color
	var rim_alpha: float = 0.42 if is_far else 0.78

	match _theme:
		&"sunset":
			lit_col = Color(1.0, 0.88, 0.68, 0.62 if is_far else 0.92)
			body_col = Color(0.98, 0.68, 0.56, 0.58 if is_far else 0.90)
			shade_col = Color(0.56, 0.30, 0.48, 0.55 if is_far else 0.88)
		&"night":
			lit_col = Color(0.42, 0.56, 0.82, 0.32 if is_far else 0.46)
			body_col = Color(0.24, 0.34, 0.58, 0.34 if is_far else 0.52)
			shade_col = Color(0.12, 0.17, 0.34, 0.38 if is_far else 0.58)
		&"storm":
			lit_col = Color(0.36, 0.48, 0.58, 0.44 if is_far else 0.62)
			body_col = Color(0.20, 0.29, 0.38, 0.52 if is_far else 0.74)
			shade_col = Color(0.10, 0.15, 0.22, 0.58 if is_far else 0.82)
		_:
			lit_col = Color(1.0, 1.0, 1.0, 0.66 if is_far else 0.96)
			body_col = Color(0.93, 0.97, 1.0, 0.62 if is_far else 0.94)
			shade_col = Color(0.70, 0.83, 0.96, 0.62 if is_far else 0.90)

	var min_wrap: float = COVERAGE_MIN_X - 110.0
	var max_wrap: float = COVERAGE_MAX_X + 110.0

	for cloud: Dictionary in clouds:
		var base_x: float = float(cloud["x"])
		var drift: float = _anim_time * float(cloud["speed"])
		var scroll_shift: float = -_scroll_offset * float(cloud["parallax"]) if _scrolling else 0.0
		var cx: float = _wrap_x(base_x + drift + scroll_shift, min_wrap, max_wrap)
		var cy: float = float(cloud["y"]) + sin(_anim_time * 0.7 + base_x * 0.02) * (1.2 if is_far else 2.2)
		var sc: float = float(cloud["scale"])
		var variant: int = int(cloud["variant"])
		_draw_cumulus_cloud(Vector2(cx, cy), sc, variant, lit_col, body_col, shade_col, rim_alpha)


func _draw_cumulus_cloud(
	center: Vector2,
	sc: float,
	variant: int,
	lit_col: Color,
	body_col: Color,
	shade_col: Color,
	rim_alpha: float
) -> void:
	# Multi-lobe rounded cumulus silhouette (NO blocky rectangles!)
	var lobes: Array[Vector3]
	if variant == 0:
		lobes = [
			Vector3(-34.0, 4.0, 14.5),
			Vector3(-18.0, -4.0, 20.5),
			Vector3(2.0, -10.0, 24.0),
			Vector3(22.0, -2.0, 18.5),
			Vector3(36.0, 5.0, 13.5),
		]
	elif variant == 1:
		lobes = [
			Vector3(-30.0, 5.0, 13.5),
			Vector3(-12.0, -8.0, 22.0),
			Vector3(10.0, -6.0, 21.0),
			Vector3(28.0, 3.0, 15.0),
			Vector3(0.0, 4.0, 18.0),
		]
	else:
		lobes = [
			Vector3(-38.0, 5.0, 13.0),
			Vector3(-22.0, -2.0, 17.5),
			Vector3(-4.0, -11.0, 23.0),
			Vector3(16.0, -7.0, 20.5),
			Vector3(33.0, 2.0, 15.5),
			Vector3(44.0, 7.0, 11.0),
		]

	# 1. Softly shaded cumulus base cushion
	var base_y: float = center.y + 8.5 * sc
	var base_left: float = center.x + lobes[0].x * sc - lobes[0].z * 0.45 * sc
	var base_right: float = center.x + lobes[lobes.size() - 1].x * sc + lobes[lobes.size() - 1].z * 0.45 * sc
	var base_poly: PackedVector2Array = PackedVector2Array([
		Vector2(base_left, base_y),
		Vector2(lerpf(base_left, base_right, 0.25), base_y + 3.5 * sc),
		Vector2(lerpf(base_left, base_right, 0.50), base_y + 4.5 * sc),
		Vector2(lerpf(base_left, base_right, 0.75), base_y + 3.5 * sc),
		Vector2(base_right, base_y),
		Vector2(base_right - 4.0 * sc, base_y - 10.0 * sc),
		Vector2(base_left + 4.0 * sc, base_y - 10.0 * sc),
	])
	draw_colored_polygon(base_poly, shade_col)

	# 2. Shaded lower lobe offsets for fluffy cloud underbelly
	for lobe: Vector3 in lobes:
		var lp: Vector2 = center + Vector2(lobe.x * sc, (lobe.y + 3.4) * sc)
		draw_circle(lp, lobe.z * sc * 0.96, shade_col)

	# 3. Main creamy cumulus cloud lobes
	for lobe: Vector3 in lobes:
		var lp: Vector2 = center + Vector2(lobe.x * sc, lobe.y * sc)
		draw_circle(lp, lobe.z * sc, body_col)

	# 4. Sunlit top puffs (upper-left bright rims)
	for lobe: Vector3 in lobes:
		var lp_hi: Vector2 = center + Vector2((lobe.x - lobe.z * 0.16) * sc, (lobe.y - lobe.z * 0.22) * sc)
		var hi_col: Color = Color(lit_col.r, lit_col.g, lit_col.b, lit_col.a * rim_alpha)
		draw_circle(lp_hi, lobe.z * sc * 0.68, hi_col)


func _draw_far_mountains() -> void:
	var mtn_col: Color
	var rim_col: Color
	match _theme:
		&"sunset":
			mtn_col = Color(0.38, 0.20, 0.38, 0.68)
			rim_col = Color(0.98, 0.62, 0.36, 0.42)
		&"night":
			mtn_col = Color(0.08, 0.12, 0.26, 0.80)
			rim_col = Color(0.32, 0.52, 0.80, 0.30)
		&"storm":
			mtn_col = Color(0.09, 0.15, 0.22, 0.84)
			rim_col = Color(0.30, 0.54, 0.62, 0.26)
		_:
			mtn_col = Color(0.36, 0.60, 0.84, 0.62)
			rim_col = Color(0.82, 0.94, 1.0, 0.46)

	var scroll_dx: float = 0.0
	if _scrolling:
		scroll_dx = -fposmod(_scroll_offset * 0.08, 340.0)

	var shifted: PackedVector2Array = PackedVector2Array()
	for pt: Vector2 in _far_peaks:
		shifted.append(pt + Vector2(scroll_dx, 0.0))
	draw_colored_polygon(shifted, mtn_col)

	# Soft atmospheric rim line along mountain ridges
	if shifted.size() > 3:
		var ridge: PackedVector2Array = PackedVector2Array()
		for i: int in range(1, shifted.size() - 1):
			ridge.append(shifted[i])
		draw_polyline(ridge, rim_col, 1.4, false)


func _draw_archipelago_islands() -> void:
	var island_col: Color
	var island_hi: Color
	var tree_col: Color
	match _theme:
		&"sunset":
			island_col = Color(0.24, 0.12, 0.26, 0.90)
			island_hi = Color(0.64, 0.30, 0.34, 0.55)
			tree_col = Color(0.18, 0.09, 0.22, 0.94)
		&"night":
			island_col = Color(0.06, 0.09, 0.20, 0.92)
			island_hi = Color(0.18, 0.34, 0.52, 0.44)
			tree_col = Color(0.05, 0.08, 0.18, 0.95)
		&"storm":
			island_col = Color(0.07, 0.11, 0.17, 0.94)
			island_hi = Color(0.18, 0.34, 0.40, 0.40)
			tree_col = Color(0.05, 0.09, 0.14, 0.96)
		_:
			island_col = Color(0.22, 0.52, 0.62, 0.84)
			island_hi = Color(0.44, 0.78, 0.72, 0.62)
			tree_col = Color(0.15, 0.42, 0.48, 0.90)

	var min_wrap: float = COVERAGE_MIN_X - 100.0
	var max_wrap: float = COVERAGE_MAX_X + 100.0
	var horizon_y: float = WATER_HORIZON_Y - 12.0

	for isl: Dictionary in _islands:
		var raw_x: float = float(isl["x"])
		var ix: float = _wrap_x(raw_x - _scroll_offset * 0.18, min_wrap, max_wrap) if _scrolling else raw_x
		var w: float = float(isl["width"])
		var h: float = float(isl["height"])
		var landmark: int = int(isl["landmark"])
		var seed_i: int = int(isl["seed"])

		# Rounded silhouetted island mound sitting on the distant sea horizon
		var mound: PackedVector2Array = PackedVector2Array([
			Vector2(ix - w * 0.5, horizon_y + 4.0),
			Vector2(ix - w * 0.36, horizon_y - h * 0.62),
			Vector2(ix - w * 0.12, horizon_y - h),
			Vector2(ix + w * 0.16, horizon_y - h * 0.88),
			Vector2(ix + w * 0.38, horizon_y - h * 0.46),
			Vector2(ix + w * 0.5, horizon_y + 4.0),
		])
		draw_colored_polygon(mound, island_col)
		# Subtle lit ridge cap on top of island
		var cap: PackedVector2Array = PackedVector2Array([
			Vector2(ix - w * 0.34, horizon_y - h * 0.60),
			Vector2(ix - w * 0.12, horizon_y - h),
			Vector2(ix + w * 0.16, horizon_y - h * 0.88),
			Vector2(ix + w * 0.04, horizon_y - h * 0.68),
		])
		draw_colored_polygon(cap, island_hi)

		# Stylized palms (day/sunset) or pines (night/storm)
		var use_palms: bool = (_theme == &"day" or _theme == &"sunset")
		var tree_base_l: Vector2 = Vector2(ix - w * 0.22, horizon_y - h * 0.68)
		var tree_base_r: Vector2 = Vector2(ix + w * 0.24, horizon_y - h * 0.58)
		if use_palms:
			_draw_stylized_palm(tree_base_l, 15.0 + float(seed_i % 3) * 2.5, -1.0, tree_col)
			_draw_stylized_palm(tree_base_r, 12.5 + float((seed_i + 1) % 3) * 2.0, 1.0, tree_col)
		else:
			_draw_stylized_pine(tree_base_l, 16.0 + float(seed_i % 3) * 2.5, tree_col)
			_draw_stylized_pine(tree_base_r, 13.0 + float((seed_i + 1) % 3) * 2.0, tree_col)

		# Distant landmark (lighthouse or coastal watchtower/windmill)
		var crown_pos: Vector2 = Vector2(ix - w * 0.04, horizon_y - h * 0.94)
		if landmark == 1:
			_draw_distant_lighthouse(crown_pos, tree_col)
		elif landmark == 2:
			_draw_distant_tower(crown_pos, tree_col)


func _draw_stylized_palm(base: Vector2, height: float, lean: float, col: Color) -> void:
	var sway: float = sin(_anim_time * 1.8 + base.x * 0.05) * 1.4
	var mid: Vector2 = base + Vector2(lean * height * 0.22 + sway * 0.4, -height * 0.55)
	var top: Vector2 = base + Vector2(lean * height * 0.40 + sway, -height)
	draw_polyline(PackedVector2Array([base, mid, top]), col, 2.0, false)
	var frond_angles: Array[float] = [-2.6, -2.0, -1.1, -0.4, 0.25]
	for a: float in frond_angles:
		var dir_v: Vector2 = Vector2(cos(a), sin(a))
		var tip: Vector2 = top + dir_v * (height * 0.55) + Vector2(0.0, 2.6)
		var ctrl: Vector2 = top + dir_v * (height * 0.30) + Vector2(0.0, -1.4)
		draw_polyline(PackedVector2Array([top, ctrl, tip]), col, 1.4, false)


func _draw_stylized_pine(base: Vector2, height: float, col: Color) -> void:
	var wind: float = (sin(_anim_time * 5.0 + base.x * 0.04) * 2.0 + 1.8) if _theme == &"storm" else 0.0
	draw_line(base, base + Vector2(wind * 0.2, -height * 0.28), col, 1.8)
	for tier_i: int in range(3):
		var t0: float = 0.20 + float(tier_i) * 0.24
		var t1: float = t0 + 0.38
		var half_w: float = (1.0 - float(tier_i) * 0.26) * (height * 0.36)
		var tri: PackedVector2Array = PackedVector2Array([
			base + Vector2(wind * t1, -height * t1),
			base + Vector2(-half_w + wind * t0, -height * t0),
			base + Vector2(half_w + wind * t0, -height * t0),
		])
		draw_colored_polygon(tri, col)


func _draw_distant_lighthouse(base: Vector2, col: Color) -> void:
	var tower: PackedVector2Array = PackedVector2Array([
		base + Vector2(-4.2, 2.0),
		base + Vector2(-2.6, -18.0),
		base + Vector2(2.6, -18.0),
		base + Vector2(4.2, 2.0),
	])
	draw_colored_polygon(tower, col)
	var lantern: Vector2 = base + Vector2(0.0, -20.5)
	draw_rect(Rect2(lantern.x - 2.6, lantern.y - 2.4, 5.2, 4.4), col)
	# Glowing beacon beam on night & storm levels
	if _theme == &"night" or _theme == &"storm":
		var pulse: float = 0.55 + 0.45 * sin(_anim_time * 2.8 + base.x * 0.03)
		var beam_dir: float = 1.0 if sin(_anim_time * 0.9 + base.x * 0.02) >= 0.0 else -1.0
		var beam_col: Color = Color(1.0, 0.94, 0.58, 0.20 * pulse)
		var beam: PackedVector2Array = PackedVector2Array([
			lantern,
			lantern + Vector2(beam_dir * 46.0, -10.0),
			lantern + Vector2(beam_dir * 46.0, 6.0),
		])
		draw_colored_polygon(beam, beam_col)
		draw_circle(lantern, 2.2, Color(1.0, 0.95, 0.65, 0.92))
	else:
		draw_line(base + Vector2(-3.2, -6.0), base + Vector2(3.2, -6.0), Color(1.0, 0.94, 0.86, 0.55), 2.2)
		draw_line(base + Vector2(-2.8, -12.5), base + Vector2(2.8, -12.5), Color(1.0, 0.94, 0.86, 0.55), 2.0)


func _draw_distant_tower(base: Vector2, col: Color) -> void:
	draw_rect(Rect2(base.x - 4.5, base.y - 14.0, 9.0, 16.0), col)
	var roof: PackedVector2Array = PackedVector2Array([
		base + Vector2(-6.0, -14.0),
		base + Vector2(0.0, -21.0),
		base + Vector2(6.0, -14.0),
	])
	draw_colored_polygon(roof, col)
	if _theme == &"night" or _theme == &"sunset":
		draw_rect(Rect2(base.x - 1.4, base.y - 10.5, 2.8, 3.2), Color(1.0, 0.88, 0.46, 0.88))


func _draw_distant_sea_shimmer() -> void:
	var sea_top_y: float = WATER_HORIZON_Y - 12.0
	var sea_col: Color
	var glint_col: Color
	match _theme:
		&"sunset":
			sea_col = Color(0.28, 0.16, 0.36, 0.88)
			glint_col = Color(1.0, 0.78, 0.44, 0.58)
		&"night":
			sea_col = Color(0.05, 0.10, 0.24, 0.92)
			glint_col = Color(0.70, 0.88, 1.0, 0.42)
		&"storm":
			sea_col = Color(0.06, 0.13, 0.22, 0.94)
			glint_col = Color(0.46, 0.78, 0.86, 0.32)
		_:
			sea_col = Color(0.11, 0.40, 0.72, 0.86)
			glint_col = Color(0.84, 0.96, 1.0, 0.52)

	draw_rect(Rect2(COVERAGE_MIN_X, sea_top_y, COVERAGE_WIDTH, 16.0), sea_col)
	draw_line(
		Vector2(COVERAGE_MIN_X, sea_top_y),
		Vector2(COVERAGE_MAX_X, sea_top_y),
		Color(glint_col.r, glint_col.g, glint_col.b, glint_col.a * 0.55),
		1.0
	)

	# Animated horizontal shimmer ripples across full width
	var ripple_count: int = 26
	for i: int in range(ripple_count):
		var frac: float = float(i) / float(ripple_count)
		var rx: float = lerpf(COVERAGE_MIN_X + 20.0, COVERAGE_MAX_X - 20.0, frac)
		rx += sin(_anim_time * 1.4 + float(i) * 1.7) * 9.0
		var ry: float = sea_top_y + 3.0 + fmod(float(i) * 3.7, 9.5)
		var rw: float = 14.0 + 10.0 * sin(_anim_time * 2.6 + float(i) * 2.3)
		var alpha: float = glint_col.a * (0.45 + 0.55 * absf(sin(_anim_time * 2.1 + float(i))))
		draw_line(
			Vector2(rx - rw * 0.5, ry),
			Vector2(rx + rw * 0.5, ry),
			Color(glint_col.r, glint_col.g, glint_col.b, alpha),
			1.2
		)


func _draw_storm_weather() -> void:
	# Angled drifting storm rain streaks
	var wind_slant: float = -7.0
	for drop: Dictionary in _rain_drops:
		var speed: float = float(drop["speed"])
		var rx: float = _wrap_x(float(drop["x"]) - _anim_time * 68.0, COVERAGE_MIN_X, COVERAGE_MAX_X)
		var ry: float = fposmod(float(drop["y"]) + _anim_time * speed, WATER_HORIZON_Y + 24.0) - 16.0
		var dlen: float = float(drop["len"])
		var alpha: float = float(drop["alpha"])
		draw_line(
			Vector2(rx, ry),
			Vector2(rx + wind_slant, ry + dlen),
			Color(0.72, 0.88, 0.98, alpha),
			1.0
		)

	# Subtle distant lightning flash & faint forked sky bolt
	if _lightning_alpha > 0.01:
		draw_rect(
			Rect2(COVERAGE_MIN_X, SKY_TOP_BLEED_Y, COVERAGE_WIDTH, SKY_BOTTOM_BLEED_Y - SKY_TOP_BLEED_Y),
			Color(0.78, 0.92, 1.0, _lightning_alpha * 0.65)
		)
		var bx: float = _lightning_x
		var bolt_pts: PackedVector2Array = PackedVector2Array([
			Vector2(bx, 10.0),
			Vector2(bx - 12.0, 56.0),
			Vector2(bx + 6.0, 92.0),
			Vector2(bx - 16.0, 146.0),
			Vector2(bx + 4.0, 198.0),
		])
		draw_polyline(bolt_pts, Color(0.88, 0.97, 1.0, _lightning_alpha * 2.2), 2.2, false)


func _draw_wrap_boundary_cues() -> void:
	# Soft atmospheric mist veil outside [0, 640] + delicate drifting breeze lines at x = 0 & x = 640
	var veil_tint: Color = _sky_top.darkened(0.35)
	veil_tint.a = 0.16
	draw_rect(Rect2(COVERAGE_MIN_X, SKY_TOP_BLEED_Y, PLAYFIELD_MIN_X - COVERAGE_MIN_X, SKY_BOTTOM_BLEED_Y - SKY_TOP_BLEED_Y), veil_tint)
	draw_rect(Rect2(PLAYFIELD_MAX_X, SKY_TOP_BLEED_Y, COVERAGE_MAX_X - PLAYFIELD_MAX_X, SKY_BOTTOM_BLEED_Y - SKY_TOP_BLEED_Y), veil_tint)

	var cue_col: Color = Color(0.92, 0.97, 1.0, 0.24) if (_theme == &"day" or _theme == &"sunset") else Color(0.68, 0.88, 1.0, 0.26)
	var mist_strip: Color = Color(cue_col.r, cue_col.g, cue_col.b, 0.08)

	for edge_x: float in [PLAYFIELD_MIN_X, PLAYFIELD_MAX_X]:
		draw_rect(Rect2(edge_x - 3.0, 0.0, 6.0, WATER_HORIZON_Y), mist_strip)
		# Soft animated vertical breeze dashes along the wrap edge
		var dash_count: int = 9
		for d: int in range(dash_count):
			var base_y: float = fposmod(float(d) * 38.0 + _anim_time * 16.0, WATER_HORIZON_Y - 12.0) + 6.0
			var sway: float = sin(_anim_time * 2.4 + float(d) * 1.1) * 1.8
			var seg_h: float = 14.0
			var p0: Vector2 = Vector2(edge_x + sway, base_y)
			var p1: Vector2 = Vector2(edge_x - sway * 0.5, minf(WATER_HORIZON_Y - 4.0, base_y + seg_h))
			draw_line(p0, p1, cue_col, 1.2)


static func _wrap_x(val: float, min_x: float, max_x: float) -> float:
	var span: float = max_x - min_x
	if span <= 0.001:
		return min_x
	return min_x + fposmod(val - min_x, span)
