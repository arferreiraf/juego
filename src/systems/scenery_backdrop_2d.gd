class_name SceneryBackdrop2D
extends Node2D

## Full-width procedural retro-modern backdrop covering x in [-360, 1000] so
## ultrawide phones and tablets never see black side bars.
## Uses cached static layers for sky/stars/glints, clouds, and terrain (zero
## per-frame redraws), plus two pre-drawn rain panels scrolled by transform
## only when atmosphere_theme == &"storm" (0 _process() on non-storm themes).

const COVERAGE_MIN_X: float = -360.0
const COVERAGE_MAX_X: float = 1000.0
const COVERAGE_WIDTH: float = COVERAGE_MAX_X - COVERAGE_MIN_X
const TERRAIN_TILE_SPAN: float = 680.0
const WATER_HORIZON_Y: float = 336.0
const SKY_TOP_BLEED_Y: float = -24.0
const SKY_BOTTOM_BLEED_Y: float = 384.0
const RAIN_PANEL_HEIGHT: float = 360.0
const CLOUD_COUNT: int = 7
const CLOUD_STRIP_PERIOD: float = 1480.0
const CLOUD_FAR_SPEED_PX: float = 6.0
const CLOUD_NEAR_SPEED_PX: float = 13.0

static var _unit_circle_10: PackedVector2Array = PackedVector2Array()

var _theme: StringName = &"day"
var _sky_top: Color = Color(0.14, 0.44, 0.85)
var _sky_bottom: Color = Color(0.58, 0.84, 0.99)
var _scrolling: bool = false
var _scroll_offset: float = 0.0
var _slow_mo_tint: bool = false
var _anim_time: float = 0.0
var _rain_offset_y: float = 0.0
var _rain_offset_x: float = 0.0
var _cloud_far_offset: float = 0.0
var _cloud_near_offset: float = 0.0
var _lightning_alpha: float = 0.0
var _lightning_cooldown: float = 3.2

var _layers_ready: bool = false
var _sky_layer: _StaticSkyLayer = null
var _clouds_far_layer: _CloudStripLayer = null
var _clouds_near_layer: _CloudStripLayer = null
var _terrain_layer: _StaticTerrainLayer = null
var _rain_panel_a: _RainPanelNode = null
var _rain_panel_b: _RainPanelNode = null
var _lightning_flash_rect: ColorRect = null
var _slow_mo_rect: ColorRect = null

var _stars: Array[Dictionary] = []
var _clouds: Array[Dictionary] = []
var _rain_lines: PackedVector2Array = PackedVector2Array()
var _islands: Array[Dictionary] = []
var _far_peaks: PackedVector2Array = PackedVector2Array()


class _StaticSkyLayer:
	extends Node2D

	var owner_backdrop: SceneryBackdrop2D = null
	var draw_count: int = 0

	func _init() -> void:
		set_process(false)

	func _draw() -> void:
		draw_count += 1
		if owner_backdrop != null:
			owner_backdrop._draw_static_sky(self)


class _CloudStripLayer:
	extends Node2D

	var owner_backdrop: SceneryBackdrop2D = null
	var is_far_strip: bool = false
	var draw_count: int = 0

	func _init() -> void:
		set_process(false)

	func _draw() -> void:
		draw_count += 1
		if owner_backdrop != null:
			owner_backdrop._draw_cloud_strip(self, is_far_strip)


class _StaticTerrainLayer:
	extends Node2D

	var owner_backdrop: SceneryBackdrop2D = null

	func _init() -> void:
		set_process(false)

	func _draw() -> void:
		if owner_backdrop != null:
			owner_backdrop._draw_static_terrain(self)


class _RainPanelNode:
	extends Node2D

	var owner_backdrop: SceneryBackdrop2D = null
	var draw_count: int = 0

	func _init() -> void:
		set_process(false)

	func _draw() -> void:
		draw_count += 1
		if owner_backdrop != null:
			owner_backdrop._draw_static_rain_panel(self)


func _init() -> void:
	z_index = -50
	_ensure_unit_circle()
	_generate_props()
	_ensure_layers()
	_rebuild_static_layers()
	set_process(true)


func _ensure_unit_circle() -> void:
	if not _unit_circle_10.is_empty():
		return
	var steps: int = 10
	for i: int in range(steps):
		var a: float = (float(i) / float(steps)) * TAU
		_unit_circle_10.append(Vector2(cos(a), sin(a)))


func _ensure_layers() -> void:
	if _layers_ready:
		return
	_layers_ready = true

	_sky_layer = _StaticSkyLayer.new()
	_sky_layer.name = "StaticSkyLayer"
	_sky_layer.z_index = 0
	_sky_layer.owner_backdrop = self
	add_child(_sky_layer)

	_clouds_far_layer = _CloudStripLayer.new()
	_clouds_far_layer.name = "FarCloudStrip"
	_clouds_far_layer.z_index = 1
	_clouds_far_layer.is_far_strip = true
	_clouds_far_layer.owner_backdrop = self
	add_child(_clouds_far_layer)

	_clouds_near_layer = _CloudStripLayer.new()
	_clouds_near_layer.name = "NearCloudStrip"
	_clouds_near_layer.z_index = 2
	_clouds_near_layer.is_far_strip = false
	_clouds_near_layer.owner_backdrop = self
	add_child(_clouds_near_layer)

	_terrain_layer = _StaticTerrainLayer.new()
	_terrain_layer.name = "StaticTerrainLayer"
	_terrain_layer.z_index = 3
	_terrain_layer.owner_backdrop = self
	add_child(_terrain_layer)

	_rain_panel_a = _RainPanelNode.new()
	_rain_panel_a.name = "RainPanelA"
	_rain_panel_a.z_index = 4
	_rain_panel_a.owner_backdrop = self
	_rain_panel_a.visible = false
	add_child(_rain_panel_a)

	_rain_panel_b = _RainPanelNode.new()
	_rain_panel_b.name = "RainPanelB"
	_rain_panel_b.z_index = 4
	_rain_panel_b.owner_backdrop = self
	_rain_panel_b.position = Vector2(0.0, -RAIN_PANEL_HEIGHT)
	_rain_panel_b.visible = false
	add_child(_rain_panel_b)

	_lightning_flash_rect = ColorRect.new()
	_lightning_flash_rect.name = "LightningFlash"
	_lightning_flash_rect.z_index = 5
	_lightning_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lightning_flash_rect.position = Vector2(COVERAGE_MIN_X, SKY_TOP_BLEED_Y)
	_lightning_flash_rect.size = Vector2(COVERAGE_WIDTH, SKY_BOTTOM_BLEED_Y - SKY_TOP_BLEED_Y)
	_lightning_flash_rect.color = Color(0.80, 0.93, 1.0, 1.0)
	_lightning_flash_rect.modulate.a = 0.0
	_lightning_flash_rect.visible = false
	add_child(_lightning_flash_rect)

	_slow_mo_rect = ColorRect.new()
	_slow_mo_rect.name = "SlowMoTint"
	_slow_mo_rect.z_index = 6
	_slow_mo_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slow_mo_rect.position = Vector2(COVERAGE_MIN_X, SKY_TOP_BLEED_Y)
	_slow_mo_rect.size = Vector2(COVERAGE_WIDTH, SKY_BOTTOM_BLEED_Y - SKY_TOP_BLEED_Y)
	_slow_mo_rect.color = Color(0.24, 0.72, 1.0, 0.14)
	_slow_mo_rect.visible = _slow_mo_tint
	add_child(_slow_mo_rect)


func configure_from_level(level: LevelDefinition) -> void:
	if level == null:
		configure_custom(&"day", Color(0.14, 0.44, 0.85), Color(0.58, 0.84, 0.99), false, false)
		return
	configure_custom(level.atmosphere_theme, level.sky_top_color, level.sky_bottom_color, false, false)


func configure_custom(
	theme: StringName,
	sky_top: Color,
	sky_bottom: Color,
	scrolling: bool = false,
	_show_wrap_guides: bool = false
) -> void:
	_ensure_layers()
	var theme_changed: bool = (_theme != theme) or (_sky_top != sky_top) or (_sky_bottom != sky_bottom)
	_theme = theme
	_sky_top = sky_top
	_sky_bottom = sky_bottom
	_scrolling = scrolling

	var is_storm: bool = (_theme == &"storm")
	set_process(true)
	if not is_storm:
		_lightning_alpha = 0.0
		if _lightning_flash_rect != null:
			_lightning_flash_rect.visible = false
	if _rain_panel_a != null:
		_rain_panel_a.visible = is_storm
	if _rain_panel_b != null:
		_rain_panel_b.visible = is_storm

	if not _scrolling and _terrain_layer != null:
		_terrain_layer.position.x = 0.0
	_update_cloud_strip_positions()

	if theme_changed:
		_rebuild_static_layers()


func set_scroll_offset(offset_px: float) -> void:
	_scroll_offset = offset_px
	if _scrolling and _terrain_layer != null:
		_terrain_layer.position.x = -fposmod(_scroll_offset * 0.14, TERRAIN_TILE_SPAN)
	_update_cloud_strip_positions()


func _update_cloud_strip_positions() -> void:
	var far_scroll: float = (_scroll_offset * 0.04) if _scrolling else 0.0
	var near_scroll: float = (_scroll_offset * 0.09) if _scrolling else 0.0
	if _clouds_far_layer != null:
		_clouds_far_layer.position.x = -fposmod(_cloud_far_offset + far_scroll, CLOUD_STRIP_PERIOD)
	if _clouds_near_layer != null:
		_clouds_near_layer.position.x = -fposmod(_cloud_near_offset + near_scroll, CLOUD_STRIP_PERIOD)


func set_slow_mo_tint(active: bool) -> void:
	if _slow_mo_tint == active:
		return
	_slow_mo_tint = active
	if _slow_mo_rect != null:
		_slow_mo_rect.visible = _slow_mo_tint


func set_wrap_guides_visible(_show_guides: bool) -> void:
	pass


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
	return false


func get_static_draw_count() -> int:
	return _sky_layer.draw_count if _sky_layer != null else 0


func get_clouds_draw_count() -> int:
	var total: int = 0
	if _clouds_far_layer != null:
		total += _clouds_far_layer.draw_count
	if _clouds_near_layer != null:
		total += _clouds_near_layer.draw_count
	return total


func get_cloud_strip_nodes() -> Array[Node2D]:
	var strips: Array[Node2D] = []
	if _clouds_far_layer != null:
		strips.append(_clouds_far_layer)
	if _clouds_near_layer != null:
		strips.append(_clouds_near_layer)
	return strips


func are_rain_panels_visible() -> bool:
	return _rain_panel_a != null and _rain_panel_a.visible


func get_rain_draw_count() -> int:
	var total: int = 0
	if _rain_panel_a != null:
		total += _rain_panel_a.draw_count
	if _rain_panel_b != null:
		total += _rain_panel_b.draw_count
	return total


func get_cloud_node_count() -> int:
	return _clouds.size()


func _process(delta: float) -> void:
	# Zero queue_redraw() calls: cloud strips and storm rain scroll strictly by transform.
	_anim_time += delta
	_cloud_far_offset = fposmod(_cloud_far_offset + CLOUD_FAR_SPEED_PX * delta, CLOUD_STRIP_PERIOD)
	_cloud_near_offset = fposmod(_cloud_near_offset + CLOUD_NEAR_SPEED_PX * delta, CLOUD_STRIP_PERIOD)
	_update_cloud_strip_positions()

	if _theme != &"storm":
		return

	_rain_offset_y = fposmod(_rain_offset_y + 285.0 * delta, RAIN_PANEL_HEIGHT)
	_rain_offset_x = fposmod(_rain_offset_x - 56.0 * delta, 120.0) - 60.0

	if _rain_panel_a != null:
		_rain_panel_a.position = Vector2(_rain_offset_x, _rain_offset_y)
	if _rain_panel_b != null:
		_rain_panel_b.position = Vector2(_rain_offset_x, _rain_offset_y - RAIN_PANEL_HEIGHT)

	_lightning_cooldown -= delta
	if _lightning_cooldown <= 0.0:
		_lightning_alpha = 0.22
		_lightning_cooldown = 4.0 + fmod(_anim_time * 1.9, 3.5)
	if _lightning_alpha > 0.0:
		_lightning_alpha = maxf(0.0, _lightning_alpha - delta * 1.35)
		if _lightning_flash_rect != null:
			_lightning_flash_rect.visible = _lightning_alpha > 0.005
			_lightning_flash_rect.modulate.a = _lightning_alpha
	elif _lightning_flash_rect != null and _lightning_flash_rect.visible:
		_lightning_flash_rect.visible = false


func _rebuild_static_layers() -> void:
	if _sky_layer != null:
		_sky_layer.queue_redraw()
	if _clouds_far_layer != null:
		_clouds_far_layer.queue_redraw()
	if _clouds_near_layer != null:
		_clouds_near_layer.queue_redraw()
	if _terrain_layer != null:
		_terrain_layer.queue_redraw()


func _generate_props() -> void:
	_stars.clear()
	_clouds.clear()
	_islands.clear()

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 198404

	# Static starfield across [-360, 1000]
	for i: int in range(44):
		_stars.append({
			"x": rng.randf_range(COVERAGE_MIN_X, COVERAGE_MAX_X),
			"y": rng.randf_range(8.0, 248.0),
			"size": 1.5 if (i % 3 != 0) else 2.2,
			"alpha": rng.randf_range(0.45, 0.92),
		})

	# 7 cumulus clouds distributed across two periodic strips (4 far, 3 near)
	var far_specs: Array[Array] = [
		[-260.0, 74.0, 0.88, 0],
		[110.0, 118.0, 0.96, 1],
		[480.0, 66.0, 0.84, 2],
		[850.0, 134.0, 1.04, 0],
	]
	for f_spec: Array in far_specs:
		_clouds.append({
			"x": float(f_spec[0]),
			"y": float(f_spec[1]),
			"scale": float(f_spec[2]),
			"variant": int(f_spec[3]),
			"is_far": true,
		})

	var near_specs: Array[Array] = [
		[-120.0, 148.0, 1.12, 1],
		[373.0, 102.0, 1.22, 2],
		[866.0, 168.0, 1.02, 0],
	]
	for n_spec: Array in near_specs:
		_clouds.append({
			"x": float(n_spec[0]),
			"y": float(n_spec[1]),
			"scale": float(n_spec[2]),
			"variant": int(n_spec[3]),
			"is_far": false,
		})

	# Pre-built diagonal rain segment pairs (24 streaks = 48 points) for single draw_multiline()
	_rain_lines = PackedVector2Array()
	_rain_lines.resize(48)
	for k: int in range(24):
		var rx: float = lerpf(COVERAGE_MIN_X - 60.0, COVERAGE_MAX_X + 60.0, (float(k) + 0.5) / 24.0)
		var ry: float = rng.randf_range(4.0, RAIN_PANEL_HEIGHT - 24.0)
		var dlen: float = rng.randf_range(13.0, 20.0)
		_rain_lines[k * 2] = Vector2(rx, ry)
		_rain_lines[k * 2 + 1] = Vector2(rx - 5.0, ry + dlen)

	# Repeating mountain ridge spanning [-380, 1700]
	var peak_pts: PackedVector2Array = PackedVector2Array()
	var total_span_min: float = COVERAGE_MIN_X - 40.0
	var total_span_max: float = COVERAGE_MAX_X + TERRAIN_TILE_SPAN + 40.0
	var steps: int = 32
	peak_pts.append(Vector2(total_span_min, WATER_HORIZON_Y + 6.0))
	for s: int in range(steps + 1):
		var px: float = lerpf(total_span_min, total_span_max, float(s) / float(steps))
		var tile_phase: float = (px / TERRAIN_TILE_SPAN) * TAU
		var ridge_h: float = 34.0 + sin(tile_phase + 0.6) * 19.0 + cos(tile_phase * 2.0) * 11.0
		peak_pts.append(Vector2(px, WATER_HORIZON_Y - maxf(14.0, ridge_h)))
	peak_pts.append(Vector2(total_span_max, WATER_HORIZON_Y + 6.0))
	_far_peaks = peak_pts

	# Archipelago islands repeated every TERRAIN_TILE_SPAN across [-360, 1680]
	var base_specs: Array[Array] = [
		[-275.0, 118.0, 30.0, 1],
		[-95.0, 92.0, 24.0, 0],
		[118.0, 134.0, 34.0, 2],
		[342.0, 108.0, 26.0, 0],
		[556.0, 146.0, 36.0, 1],
	]
	for tile_rep: int in range(3):
		var offset_x: float = float(tile_rep) * TERRAIN_TILE_SPAN
		for idx: int in range(base_specs.size()):
			var spec: Array = base_specs[idx]
			var ix: float = float(spec[0]) + offset_x
			if ix < COVERAGE_MIN_X - 100.0 or ix > COVERAGE_MAX_X + TERRAIN_TILE_SPAN + 100.0:
				continue
			_islands.append({
				"x": ix,
				"width": float(spec[1]),
				"height": float(spec[2]),
				"landmark": int(spec[3]),
				"seed": idx,
			})


func _draw_static_sky(canvas: CanvasItem) -> void:
	var mid_y: float = lerpf(SKY_TOP_BLEED_Y, WATER_HORIZON_Y, 0.72)
	var mid_col: Color = _sky_top.lerp(_sky_bottom, 0.70)
	var horizon_col: Color = _sky_bottom
	if _theme == &"day":
		horizon_col = _sky_bottom.lerp(Color(1.0, 0.92, 0.74), 0.24)
	elif _theme == &"sunset":
		horizon_col = _sky_bottom.lerp(Color(1.0, 0.74, 0.42), 0.26)

	var sky_pts: PackedVector2Array = PackedVector2Array([
		Vector2(COVERAGE_MIN_X, SKY_TOP_BLEED_Y),
		Vector2(COVERAGE_MAX_X, SKY_TOP_BLEED_Y),
		Vector2(COVERAGE_MAX_X, mid_y),
		Vector2(COVERAGE_MIN_X, mid_y),
	])
	canvas.draw_polygon(sky_pts, PackedColorArray([_sky_top, _sky_top, mid_col, mid_col]))

	var lower_pts: PackedVector2Array = PackedVector2Array([
		Vector2(COVERAGE_MIN_X, mid_y),
		Vector2(COVERAGE_MAX_X, mid_y),
		Vector2(COVERAGE_MAX_X, WATER_HORIZON_Y + 2.0),
		Vector2(COVERAGE_MIN_X, WATER_HORIZON_Y + 2.0),
	])
	canvas.draw_polygon(lower_pts, PackedColorArray([mid_col, mid_col, horizon_col, horizon_col]))

	var deep_col: Color = _sky_bottom.darkened(0.55)
	canvas.draw_rect(
		Rect2(COVERAGE_MIN_X, WATER_HORIZON_Y, COVERAGE_WIDTH, SKY_BOTTOM_BLEED_Y - WATER_HORIZON_Y),
		deep_col
	)

	var sea_top_y: float = WATER_HORIZON_Y - 12.0
	var sea_col: Color
	match _theme:
		&"sunset":
			sea_col = Color(0.28, 0.16, 0.36, 0.92)
		&"night":
			sea_col = Color(0.05, 0.10, 0.24, 0.94)
		&"storm":
			sea_col = Color(0.06, 0.13, 0.22, 0.95)
		_:
			sea_col = Color(0.11, 0.40, 0.72, 0.90)
	canvas.draw_rect(Rect2(COVERAGE_MIN_X, sea_top_y, COVERAGE_WIDTH, 16.0), sea_col)

	match _theme:
		&"night":
			_draw_static_aurora_and_stars(canvas)
			var moon_pos: Vector2 = Vector2(528.0, 66.0)
			canvas.draw_circle(moon_pos, 38.0, Color(0.84, 0.92, 1.0, 0.08))
			canvas.draw_circle(moon_pos, 24.0, Color(0.92, 0.96, 1.0, 0.14))
			canvas.draw_circle(moon_pos, 16.5, Color(0.98, 0.96, 0.84, 0.96))
			var carve_col: Color = _sky_top.lerp(_sky_bottom, 0.24)
			canvas.draw_circle(moon_pos + Vector2(6.8, -3.6), 14.5, carve_col)
		&"sunset":
			var s_pos: Vector2 = Vector2(320.0, 266.0)
			canvas.draw_circle(s_pos, 112.0, Color(1.0, 0.62, 0.30, 0.12))
			canvas.draw_circle(s_pos, 74.0, Color(1.0, 0.68, 0.34, 0.20))
			canvas.draw_circle(s_pos, 48.0, Color(1.0, 0.78, 0.38, 0.90))
			canvas.draw_circle(s_pos + Vector2(0.0, -5.0), 34.0, Color(1.0, 0.90, 0.56, 0.94))
			for s: int in range(4):
				var sy: float = s_pos.y + 10.0 + float(s) * 8.5
				var half_w: float = 42.0 - float(s) * 5.0
				canvas.draw_rect(Rect2(s_pos.x - half_w, sy, half_w * 2.0, 2.2 + float(s) * 0.5), Color(horizon_col.r, horizon_col.g, horizon_col.b, 0.55))
			_draw_static_sea_glints(canvas, sea_top_y, Color(1.0, 0.78, 0.44, 0.46))
		&"storm":
			for i: int in range(12):
				var frac: float = float(i) / 11.0
				var bx: float = lerpf(COVERAGE_MIN_X, COVERAGE_MAX_X, frac)
				var r: float = 46.0 + fmod(float(i) * 19.0, 24.0)
				canvas.draw_circle(Vector2(bx, 12.0 + sin(float(i) * 1.7) * 8.0), r, Color(0.06, 0.10, 0.18, 0.44))
		_:
			var d_pos: Vector2 = Vector2(516.0, 74.0)
			canvas.draw_circle(d_pos, 54.0, Color(1.0, 0.97, 0.80, 0.10))
			canvas.draw_circle(d_pos, 36.0, Color(1.0, 0.96, 0.76, 0.18))
			canvas.draw_circle(d_pos, 23.0, Color(1.0, 0.95, 0.72, 0.88))
			canvas.draw_circle(d_pos + Vector2(-3.0, -3.0), 15.0, Color(1.0, 0.99, 0.90, 0.94))
			_draw_static_sea_glints(canvas, sea_top_y, Color(0.84, 0.96, 1.0, 0.44))


func _draw_static_aurora_and_stars(canvas: CanvasItem) -> void:
	var base_y: float = 60.0
	var top_pts: Array[Vector2] = []
	var bot_pts: Array[Vector2] = []
	var segments: int = 16
	for i: int in range(segments + 1):
		var frac: float = float(i) / float(segments)
		var x: float = lerpf(COVERAGE_MIN_X, COVERAGE_MAX_X, frac)
		var wave: float = sin(frac * TAU * 2.2) * 14.0
		top_pts.append(Vector2(x, base_y + wave))
		bot_pts.append(Vector2(x, base_y + wave + 20.0))
	var poly: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in top_pts:
		poly.append(p)
	for idx: int in range(bot_pts.size() - 1, -1, -1):
		poly.append(bot_pts[idx])
	canvas.draw_colored_polygon(poly, Color(0.24, 0.88, 0.78, 0.10))

	for star: Dictionary in _stars:
		var sx: float = float(star["x"])
		var sy: float = float(star["y"])
		var sz: float = float(star["size"])
		var alpha: float = float(star["alpha"])
		canvas.draw_rect(Rect2(sx - sz * 0.5, sy - sz * 0.5, sz, sz), Color(0.92, 0.96, 1.0, alpha))


func _draw_static_sea_glints(canvas: CanvasItem, sea_top_y: float, glint_col: Color) -> void:
	var ripple_count: int = 12
	for i: int in range(ripple_count):
		var frac: float = float(i) / float(ripple_count)
		var rx: float = lerpf(COVERAGE_MIN_X + 30.0, COVERAGE_MAX_X - 30.0, frac)
		var ry: float = sea_top_y + 3.0 + fmod(float(i) * 3.7, 9.0)
		var rw: float = 14.0 + 8.0 * sin(float(i) * 2.1)
		canvas.draw_line(
			Vector2(rx - rw * 0.5, ry),
			Vector2(rx + rw * 0.5, ry),
			glint_col,
			1.2,
			false
		)


func _draw_cloud_strip(canvas: CanvasItem, is_far_strip: bool) -> void:
	var mid_sky: Color = _sky_top.lerp(_sky_bottom, 0.45)
	var lit_raw: Color
	var body_raw: Color
	var shade_raw: Color
	var far_blend: float
	var near_blend: float

	match _theme:
		&"sunset":
			lit_raw = Color(1.0, 0.90, 0.72)
			body_raw = Color(0.98, 0.70, 0.56)
			shade_raw = Color(0.58, 0.34, 0.50)
			far_blend = 0.42
			near_blend = 0.10
		&"night":
			lit_raw = Color(0.36, 0.48, 0.74)
			body_raw = Color(0.22, 0.31, 0.54)
			shade_raw = Color(0.12, 0.18, 0.35)
			far_blend = 0.48
			near_blend = 0.18
		&"storm":
			lit_raw = Color(0.34, 0.45, 0.56)
			body_raw = Color(0.20, 0.29, 0.38)
			shade_raw = Color(0.11, 0.16, 0.24)
			far_blend = 0.44
			near_blend = 0.14
		_:
			lit_raw = Color(1.0, 1.0, 1.0)
			body_raw = Color(0.94, 0.97, 1.0)
			shade_raw = Color(0.74, 0.85, 0.97)
			far_blend = 0.36
			near_blend = 0.04

	var blend: float = far_blend if is_far_strip else near_blend
	var strip_lit: Color = lit_raw.lerp(mid_sky, blend)
	var strip_body: Color = body_raw.lerp(mid_sky, blend)
	var strip_shade: Color = shade_raw.lerp(mid_sky, blend)

	for cloud: Dictionary in _clouds:
		if bool(cloud["is_far"]) != is_far_strip:
			continue
		var cx: float = float(cloud["x"])
		var cy: float = float(cloud["y"])
		var sc: float = float(cloud["scale"])
		var variant: int = int(cloud["variant"])
		_draw_opaque_cumulus_cloud(canvas, Vector2(cx, cy), sc, variant, strip_lit, strip_body, strip_shade)
		_draw_opaque_cumulus_cloud(canvas, Vector2(cx + CLOUD_STRIP_PERIOD, cy), sc, variant, strip_lit, strip_body, strip_shade)


func _draw_static_terrain(canvas: CanvasItem) -> void:
	var mtn_col: Color
	var rim_col: Color
	match _theme:
		&"sunset":
			mtn_col = Color(0.38, 0.20, 0.38, 0.75)
			rim_col = Color(0.98, 0.62, 0.36, 0.42)
		&"night":
			mtn_col = Color(0.08, 0.12, 0.26, 0.84)
			rim_col = Color(0.32, 0.52, 0.80, 0.30)
		&"storm":
			mtn_col = Color(0.09, 0.15, 0.22, 0.86)
			rim_col = Color(0.30, 0.54, 0.62, 0.26)
		_:
			mtn_col = Color(0.36, 0.60, 0.84, 0.68)
			rim_col = Color(0.82, 0.94, 1.0, 0.46)

	canvas.draw_colored_polygon(_far_peaks, mtn_col)
	if _far_peaks.size() > 3:
		var ridge: PackedVector2Array = PackedVector2Array()
		for i: int in range(1, _far_peaks.size() - 1):
			ridge.append(_far_peaks[i])
		canvas.draw_polyline(ridge, rim_col, 1.4, false)

	var island_col: Color
	var island_hi: Color
	var tree_col: Color
	match _theme:
		&"sunset":
			island_col = Color(0.24, 0.12, 0.26, 0.92)
			island_hi = Color(0.64, 0.30, 0.34, 0.55)
			tree_col = Color(0.18, 0.09, 0.22, 0.95)
		&"night":
			island_col = Color(0.06, 0.09, 0.20, 0.94)
			island_hi = Color(0.18, 0.34, 0.52, 0.44)
			tree_col = Color(0.05, 0.08, 0.18, 0.96)
		&"storm":
			island_col = Color(0.07, 0.11, 0.17, 0.95)
			island_hi = Color(0.18, 0.34, 0.40, 0.40)
			tree_col = Color(0.05, 0.09, 0.14, 0.96)
		_:
			island_col = Color(0.22, 0.52, 0.62, 0.88)
			island_hi = Color(0.44, 0.78, 0.72, 0.62)
			tree_col = Color(0.15, 0.42, 0.48, 0.92)

	var horizon_y: float = WATER_HORIZON_Y - 12.0
	var use_palms: bool = (_theme == &"day" or _theme == &"sunset")

	for isl: Dictionary in _islands:
		var ix: float = float(isl["x"])
		var w: float = float(isl["width"])
		var h: float = float(isl["height"])
		var landmark: int = int(isl["landmark"])
		var seed_i: int = int(isl["seed"])

		var mound: PackedVector2Array = PackedVector2Array([
			Vector2(ix - w * 0.5, horizon_y + 4.0),
			Vector2(ix - w * 0.36, horizon_y - h * 0.62),
			Vector2(ix - w * 0.12, horizon_y - h),
			Vector2(ix + w * 0.16, horizon_y - h * 0.88),
			Vector2(ix + w * 0.38, horizon_y - h * 0.46),
			Vector2(ix + w * 0.5, horizon_y + 4.0),
		])
		canvas.draw_colored_polygon(mound, island_col)

		var cap: PackedVector2Array = PackedVector2Array([
			Vector2(ix - w * 0.34, horizon_y - h * 0.60),
			Vector2(ix - w * 0.12, horizon_y - h),
			Vector2(ix + w * 0.16, horizon_y - h * 0.88),
			Vector2(ix + w * 0.04, horizon_y - h * 0.68),
		])
		canvas.draw_colored_polygon(cap, island_hi)

		var tree_base_l: Vector2 = Vector2(ix - w * 0.22, horizon_y - h * 0.68)
		var tree_base_r: Vector2 = Vector2(ix + w * 0.24, horizon_y - h * 0.58)
		if use_palms:
			_draw_static_palm(canvas, tree_base_l, 15.0 + float(seed_i % 3) * 2.5, -1.0, tree_col)
			_draw_static_palm(canvas, tree_base_r, 12.5 + float((seed_i + 1) % 3) * 2.0, 1.0, tree_col)
		else:
			_draw_static_pine(canvas, tree_base_l, 16.0 + float(seed_i % 3) * 2.5, tree_col)
			_draw_static_pine(canvas, tree_base_r, 13.0 + float((seed_i + 1) % 3) * 2.0, tree_col)

		var crown_pos: Vector2 = Vector2(ix - w * 0.04, horizon_y - h * 0.94)
		if landmark == 1:
			_draw_static_lighthouse(canvas, crown_pos, tree_col)
		elif landmark == 2:
			_draw_static_tower(canvas, crown_pos, tree_col)


func _draw_static_rain_panel(canvas: CanvasItem) -> void:
	if _rain_lines.is_empty():
		return
	canvas.draw_multiline(_rain_lines, Color(0.74, 0.89, 0.99, 0.22), 1.0, false)


static func _draw_static_palm(canvas: CanvasItem, base: Vector2, height: float, lean: float, col: Color) -> void:
	var mid: Vector2 = base + Vector2(lean * height * 0.22, -height * 0.55)
	var top: Vector2 = base + Vector2(lean * height * 0.40, -height)
	canvas.draw_polyline(PackedVector2Array([base, mid, top]), col, 2.0, false)
	var frond_angles: Array[float] = [-2.5, -1.8, -0.9, -0.25]
	for a: float in frond_angles:
		var dir_v: Vector2 = Vector2(cos(a), sin(a))
		var tip: Vector2 = top + dir_v * (height * 0.52) + Vector2(0.0, 2.4)
		canvas.draw_line(top, tip, col, 1.4, false)


static func _draw_static_pine(canvas: CanvasItem, base: Vector2, height: float, col: Color) -> void:
	canvas.draw_line(base, base + Vector2(0.0, -height * 0.28), col, 1.8, false)
	for tier_i: int in range(3):
		var t0: float = 0.20 + float(tier_i) * 0.24
		var t1: float = t0 + 0.38
		var half_w: float = (1.0 - float(tier_i) * 0.26) * (height * 0.36)
		var tri: PackedVector2Array = PackedVector2Array([
			base + Vector2(0.0, -height * t1),
			base + Vector2(-half_w, -height * t0),
			base + Vector2(half_w, -height * t0),
		])
		canvas.draw_colored_polygon(tri, col)


static func _draw_static_lighthouse(canvas: CanvasItem, base: Vector2, col: Color) -> void:
	var tower: PackedVector2Array = PackedVector2Array([
		base + Vector2(-4.2, 2.0),
		base + Vector2(-2.6, -18.0),
		base + Vector2(2.6, -18.0),
		base + Vector2(4.2, 2.0),
	])
	canvas.draw_colored_polygon(tower, col)
	canvas.draw_rect(Rect2(base.x - 2.6, base.y - 22.4, 5.2, 4.4), col)
	canvas.draw_circle(base + Vector2(0.0, -20.2), 1.8, Color(1.0, 0.95, 0.65, 0.88))


static func _draw_static_tower(canvas: CanvasItem, base: Vector2, col: Color) -> void:
	canvas.draw_rect(Rect2(base.x - 4.5, base.y - 14.0, 9.0, 16.0), col)
	var roof: PackedVector2Array = PackedVector2Array([
		base + Vector2(-6.0, -14.0),
		base + Vector2(0.0, -21.0),
		base + Vector2(6.0, -14.0),
	])
	canvas.draw_colored_polygon(roof, col)
	canvas.draw_rect(Rect2(base.x - 1.4, base.y - 10.5, 2.8, 3.2), Color(1.0, 0.88, 0.46, 0.82))


static func _draw_opaque_cumulus_cloud(
	canvas: CanvasItem,
	center: Vector2,
	sc: float,
	variant: int,
	lit_col: Color,
	body_col: Color,
	shade_col: Color
) -> void:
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

	var base_y: float = center.y + 8.5 * sc
	var base_left: float = center.x + lobes[0].x * sc - lobes[0].z * 0.45 * sc
	var base_right: float = center.x + lobes[lobes.size() - 1].x * sc + lobes[lobes.size() - 1].z * 0.45 * sc
	var base_poly: PackedVector2Array = PackedVector2Array([
		Vector2(base_left, base_y),
		Vector2(lerpf(base_left, base_right, 0.50), base_y + 4.0 * sc),
		Vector2(base_right, base_y),
		Vector2(base_right - 4.0 * sc, base_y - 10.0 * sc),
		Vector2(base_left + 4.0 * sc, base_y - 10.0 * sc),
	])
	canvas.draw_colored_polygon(base_poly, shade_col)
	for lobe: Vector3 in lobes:
		_draw_circle_10(canvas, center + Vector2(lobe.x * sc, (lobe.y + 3.4) * sc), lobe.z * sc * 0.96, shade_col)

	for lobe: Vector3 in lobes:
		_draw_circle_10(canvas, center + Vector2(lobe.x * sc, lobe.y * sc), lobe.z * sc, body_col)

	for lobe: Vector3 in lobes:
		_draw_circle_10(
			canvas,
			center + Vector2((lobe.x - lobe.z * 0.16) * sc, (lobe.y - lobe.z * 0.22) * sc),
			lobe.z * sc * 0.68,
			lit_col
		)


static func _draw_circle_10(canvas: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(_unit_circle_10.size())
	for i: int in range(_unit_circle_10.size()):
		pts[i] = center + _unit_circle_10[i] * radius
	canvas.draw_colored_polygon(pts, color)
