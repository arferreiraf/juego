class_name TripSpawner
extends RefCounted

## Procedural pattern generator for Balloon Trip (640x360).
## Guarantees every generated column leaves at least one unobstructed vertical
## passage gap >= 76.0 px inside the playable corridor [36.0, 296.0].

const CORRIDOR_TOP_Y: float = 36.0
const CORRIDOR_BOTTOM_Y: float = 296.0
const MIN_SAFE_GAP_HEIGHT: float = 76.0

const EASY_SAFE_GAP_HEIGHT: float = 116.0
const HARD_SAFE_GAP_HEIGHT: float = 80.0

const SPARK_RADIUS: float = 8.0
const BALLOON_RADIUS: float = 9.0
const BUBBLE_RADIUS: float = 10.0

const BUBBLE_SPAWN_CHANCE: float = 0.34
const BUBBLE_SLOW_DURATION: float = 2.5
const BUBBLE_SLOW_FACTOR: float = 0.55
const BUBBLE_BONUS_POINTS: int = 300

const BALLOON_PALETTE: Array[Color] = [
	Color(0.98, 0.30, 0.38, 1.0),
	Color(1.00, 0.78, 0.22, 1.0),
	Color(0.24, 0.90, 0.62, 1.0),
	Color(0.28, 0.74, 1.00, 1.0),
	Color(0.92, 0.36, 0.94, 1.0),
]


func generate_pattern(column_x: float, difficulty: float, rng: RandomNumberGenerator) -> Dictionary:
	var diff: float = clampf(difficulty, 0.0, 1.0)
	var active_rng: RandomNumberGenerator = rng
	if active_rng == null:
		active_rng = RandomNumberGenerator.new()
		active_rng.seed = int(absf(column_x) * 31.0) + int(diff * 1000.0) + 1984

	var safe_gap_height: float = maxf(
		MIN_SAFE_GAP_HEIGHT,
		lerpf(EASY_SAFE_GAP_HEIGHT, HARD_SAFE_GAP_HEIGHT, diff)
	)
	var max_gap_top: float = maxf(CORRIDOR_TOP_Y, CORRIDOR_BOTTOM_Y - safe_gap_height)
	var safe_gap_top: float = active_rng.randf_range(CORRIDOR_TOP_Y, max_gap_top)
	var safe_gap_bottom: float = safe_gap_top + safe_gap_height
	var safe_gap_y: float = safe_gap_top + safe_gap_height * 0.5

	var sparks: Array[Dictionary] = _generate_sparks(
		column_x,
		diff,
		safe_gap_top,
		safe_gap_bottom,
		active_rng
	)
	var balloons: Array[Dictionary] = _generate_balloons(
		column_x,
		safe_gap_top,
		safe_gap_bottom,
		active_rng
	)
	var bubble: Dictionary = _generate_bubble(
		column_x,
		safe_gap_top,
		safe_gap_bottom,
		safe_gap_y,
		active_rng
	)

	return {
		"column_x": column_x,
		"sparks": sparks,
		"balloons": balloons,
		"bubble": bubble,
		"safe_gap_y": safe_gap_y,
		"safe_gap_height": safe_gap_height,
		"safe_gap_top": safe_gap_top,
		"safe_gap_bottom": safe_gap_bottom,
	}


func _generate_sparks(
	column_x: float,
	diff: float,
	safe_gap_top: float,
	safe_gap_bottom: float,
	rng: RandomNumberGenerator
) -> Array[Dictionary]:
	var sparks: Array[Dictionary] = []
	var upper_height: float = safe_gap_top - CORRIDOR_TOP_Y
	var lower_height: float = CORRIDOR_BOTTOM_Y - safe_gap_bottom
	var min_band_height: float = SPARK_RADIUS * 2.0 + 2.0

	var target_count: int = clampi(1 + int(floorf(diff * 2.5)) + rng.randi_range(0, 1), 1, 4)
	var osc_chance: float = lerpf(0.22, 0.68, diff)

	for i: int in range(target_count):
		var upper_ok: bool = upper_height >= min_band_height
		var lower_ok: bool = lower_height >= min_band_height
		if not upper_ok and not lower_ok:
			break

		var use_upper: bool = false
		if upper_ok and lower_ok:
			var upper_weight: float = upper_height / maxf(1.0, upper_height + lower_height)
			use_upper = rng.randf() < upper_weight
		else:
			use_upper = upper_ok

		var band_top: float = CORRIDOR_TOP_Y if use_upper else safe_gap_bottom
		var band_bottom: float = safe_gap_top if use_upper else CORRIDOR_BOTTOM_Y
		var band_h: float = band_bottom - band_top

		var want_osc: bool = rng.randf() < osc_chance
		var max_osc: float = (band_h * 0.5) - SPARK_RADIUS - 2.0
		var osc_amp: float = 0.0
		var osc_speed: float = 0.0
		var is_osc: bool = false
		if want_osc and max_osc >= 6.0:
			is_osc = true
			osc_amp = rng.randf_range(6.0, minf(18.0, max_osc))
			osc_speed = rng.randf_range(2.2, 4.4)

		var min_y: float = band_top + SPARK_RADIUS + osc_amp
		var max_y: float = band_bottom - SPARK_RADIUS - osc_amp
		if max_y < min_y:
			is_osc = false
			osc_amp = 0.0
			osc_speed = 0.0
			min_y = band_top + SPARK_RADIUS
			max_y = band_bottom - SPARK_RADIUS
			if max_y < min_y:
				continue

		var chosen_y: float = _pick_spaced_y(min_y, max_y, sparks, rng)
		if is_nan(chosen_y):
			continue

		var spark_x: float = column_x + rng.randf_range(-18.0, 18.0)
		sparks.append({
			"x": spark_x,
			"y": chosen_y,
			"base_y": chosen_y,
			"radius": SPARK_RADIUS,
			"oscillating": is_osc,
			"osc_amp": osc_amp,
			"osc_speed": osc_speed,
			"phase": rng.randf_range(0.0, TAU),
		})

	if sparks.is_empty():
		var fallback_upper: bool = upper_height >= lower_height
		var fb_top: float = CORRIDOR_TOP_Y if fallback_upper else safe_gap_bottom
		var fb_bottom: float = safe_gap_top if fallback_upper else CORRIDOR_BOTTOM_Y
		var fb_y: float = (fb_top + fb_bottom) * 0.5
		sparks.append({
			"x": column_x,
			"y": fb_y,
			"base_y": fb_y,
			"radius": SPARK_RADIUS,
			"oscillating": false,
			"osc_amp": 0.0,
			"osc_speed": 0.0,
			"phase": 0.0,
		})

	return sparks


func _pick_spaced_y(
	min_y: float,
	max_y: float,
	existing_sparks: Array[Dictionary],
	rng: RandomNumberGenerator
) -> float:
	var min_spacing: float = SPARK_RADIUS * 2.6
	for _attempt: int in range(8):
		var candidate: float = rng.randf_range(min_y, max_y)
		var clear: bool = true
		for other: Dictionary in existing_sparks:
			var other_y: float = float(other.get("base_y", 0.0))
			if absf(candidate - other_y) < min_spacing:
				clear = false
				break
		if clear:
			return candidate
	if existing_sparks.is_empty():
		return (min_y + max_y) * 0.5
	return NAN


func _generate_balloons(
	column_x: float,
	safe_gap_top: float,
	safe_gap_bottom: float,
	rng: RandomNumberGenerator
) -> Array[Dictionary]:
	var balloons: Array[Dictionary] = []
	var count: int = rng.randi_range(1, 3)
	var margin: float = BALLOON_RADIUS + 7.0
	var min_y: float = minf(safe_gap_top + margin, (safe_gap_top + safe_gap_bottom) * 0.5)
	var max_y: float = maxf(safe_gap_bottom - margin, (safe_gap_top + safe_gap_bottom) * 0.5)
	var anchor_y: float = rng.randf_range(min_y, max_y)
	var base_color_idx: int = rng.randi_range(0, BALLOON_PALETTE.size() - 1)

	for i: int in range(count):
		var bx: float = column_x + 12.0 + float(i) * 30.0 + rng.randf_range(-4.0, 4.0)
		var arc_offset: float = sin(float(i) * 1.15) * 10.0
		var by: float = clampf(anchor_y + arc_offset, min_y, max_y)
		var col: Color = BALLOON_PALETTE[(base_color_idx + i) % BALLOON_PALETTE.size()]
		balloons.append({
			"x": bx,
			"y": by,
			"base_y": by,
			"radius": BALLOON_RADIUS,
			"color": col,
			"phase": rng.randf_range(0.0, TAU),
			"bob_amp": 3.5,
			"collected": false,
		})

	return balloons


func _generate_bubble(
	column_x: float,
	safe_gap_top: float,
	safe_gap_bottom: float,
	safe_gap_y: float,
	rng: RandomNumberGenerator
) -> Dictionary:
	if rng.randf() > BUBBLE_SPAWN_CHANCE:
		return {}
	var margin: float = BUBBLE_RADIUS + 8.0
	var min_y: float = minf(safe_gap_top + margin, safe_gap_y)
	var max_y: float = maxf(safe_gap_bottom - margin, safe_gap_y)
	var by: float = clampf(safe_gap_y + rng.randf_range(-14.0, 14.0), min_y, max_y)
	return {
		"x": column_x + rng.randf_range(48.0, 74.0),
		"y": by,
		"base_y": by,
		"radius": BUBBLE_RADIUS,
		"slow_duration": BUBBLE_SLOW_DURATION,
		"slow_factor": BUBBLE_SLOW_FACTOR,
		"bonus_points": BUBBLE_BONUS_POINTS,
		"phase": rng.randf_range(0.0, TAU),
		"collected": false,
	}


static func compute_max_vertical_gap(
	sparks: Array[Dictionary],
	top_y: float = CORRIDOR_TOP_Y,
	bottom_y: float = CORRIDOR_BOTTOM_Y
) -> float:
	if sparks.is_empty():
		return maxf(0.0, bottom_y - top_y)

	var intervals: Array[Vector2] = []
	for spark: Dictionary in sparks:
		var base_y: float = float(spark.get("base_y", spark.get("y", 0.0)))
		var radius: float = float(spark.get("radius", SPARK_RADIUS))
		var osc_amp: float = float(spark.get("osc_amp", 0.0))
		var lo: float = clampf(base_y - osc_amp - radius, top_y, bottom_y)
		var hi: float = clampf(base_y + osc_amp + radius, top_y, bottom_y)
		intervals.append(Vector2(lo, hi))

	intervals.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		return a.x < b.x
	)

	var merged: Array[Vector2] = []
	for interval: Vector2 in intervals:
		if merged.is_empty():
			merged.append(interval)
		else:
			var last_idx: int = merged.size() - 1
			var prev: Vector2 = merged[last_idx]
			if interval.x <= prev.y:
				merged[last_idx] = Vector2(prev.x, maxf(prev.y, interval.y))
			else:
				merged.append(interval)

	var max_gap: float = merged[0].x - top_y
	for i: int in range(merged.size() - 1):
		var gap: float = merged[i + 1].x - merged[i].y
		if gap > max_gap:
			max_gap = gap
	var tail_gap: float = bottom_y - merged[merged.size() - 1].y
	if tail_gap > max_gap:
		max_gap = tail_gap

	return maxf(0.0, max_gap)
