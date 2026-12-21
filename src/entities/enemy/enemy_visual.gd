class_name EnemyVisual
extends Node2D

## Detailed retro-modern 3-tier mischievous aviator birds (~1.25x visual presence)
## with crisp #141824 outlines, arcing feathered wings, beaks, crests, tier gear
## (Tier 1: teal/green scout with goggles; Tier 2: crimson ace with bandana/crest;
## Tier 3: purple-gold baron with winged helmet & cape), billowed paneled parachute,
## puffed inflate pump animation, and glossy balloons via BalloonVisual2D.

const OUTLINE_COLOR: Color = Color("#141824")
const IDLE_REDRAW_INTERVAL: float = 0.036

static var _luts_ready: bool = false
static var _unit_oval_12: PackedVector2Array = PackedVector2Array()
static var _unit_half_dome_8: PackedVector2Array = PackedVector2Array()

@export_range(1, 3) var tier: int = 1 : set = _set_tier

var state_name: StringName = &"INFLATE"
var inflate_progress: float = 0.0
var facing_dir: float = 1.0
var anim_time: float = 0.0
var flap_timer: float = 0.0
var velocity: Vector2 = Vector2.ZERO
var _redraw_accum: float = 0.0


func _set_tier(value: int) -> void:
	tier = clampi(value, 1, 3)
	queue_redraw()


func get_body_color() -> Color:
	match tier:
		2:
			return Color("#D92B3A") # Tier 2: Crimson Ace
		3:
			return Color("#6C3CE0") # Tier 3: Purple-Gold Baron
		_:
			return Color("#1EB886") # Tier 1: Teal/Green Scout


func get_balloon_color() -> Color:
	match tier:
		2:
			return Color("#F533A5") # Electric magenta-pink ace balloon
		3:
			return Color("#2CE4EB") # Royal cyan-gold boss balloon
		_:
			return Color("#FF9A26") # Bright tangerine scout balloon


func sync_from(other: EnemyVisual) -> void:
	tier = other.tier
	state_name = other.state_name
	inflate_progress = other.inflate_progress
	facing_dir = other.facing_dir
	anim_time = other.anim_time
	flap_timer = other.flap_timer
	velocity = other.velocity
	queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	anim_time += delta
	if flap_timer > 0.0:
		flap_timer = maxf(0.0, flap_timer - delta)
	var is_idle: bool = (state_name == &"LANDED" and velocity.length_squared() <= 25.0)
	if not is_idle:
		_redraw_accum = 0.0
		queue_redraw()
	else:
		_redraw_accum += delta
		if _redraw_accum >= IDLE_REDRAW_INTERVAL:
			_redraw_accum = 0.0
			queue_redraw()


func _draw() -> void:
	var dir: float = 1.0 if facing_dir >= 0.0 else -1.0
	var body_color: Color = get_body_color()
	var balloon_color: Color = get_balloon_color()
	var belly_color: Color = _get_belly_color()
	var feet_color: Color = _get_feet_color()
	var outline_color: Color = OUTLINE_COLOR

	var body_offset_y: float = 0.0
	var pump_pulse: float = 0.0
	if state_name == &"INFLATE":
		pump_pulse = absf(sin(anim_time * 10.5))
		body_offset_y = pump_pulse * 1.15
	elif state_name == &"LANDED":
		body_offset_y = sin(anim_time * 6.5) * 0.75

	# 1. Overhead balloon or billowed paneled parachute canopy
	var vel_sway_x: float = clampf(-velocity.x * 0.03, -3.6, 3.6)
	if state_name == &"INFLATE" or state_name == &"FLY":
		var scale_b: float = clampf(inflate_progress, 0.20, 1.0) if state_name == &"INFLATE" else 1.0
		var bob: float = sin(anim_time * 5.0) * 1.4 if state_name == &"FLY" else -pump_pulse * 0.6
		var radius: float = 8.0 * scale_b + (pump_pulse * 0.45 if state_name == &"INFLATE" else 0.0)
		var b_pos: Vector2 = Vector2(vel_sway_x * 0.45, -19.5 + bob)
		var b_anchor: Vector2 = Vector2(0.0, -7.8 + body_offset_y)
		BalloonVisual2D.draw_balloon(self, b_anchor, b_pos, radius, balloon_color, anim_time, float(tier) * 0.9, vel_sway_x)
		# Tier 3 royal gold chevron band across balloon
		if tier == 3 and radius >= 3.2:
			var band_y: float = b_pos.y + radius * 0.14
			draw_line(
				Vector2(b_pos.x - radius * 0.80, band_y),
				Vector2(b_pos.x + radius * 0.80, band_y),
				Color("#FFD84D", 0.92),
				1.9
			)
			draw_circle(Vector2(b_pos.x, band_y), 1.4, Color("#FFF4B8"))
		# Inflate air puffs + small air pump nozzle visual
		if state_name == &"INFLATE":
			_draw_inflate_puffs(dir, body_offset_y, pump_pulse)
	elif state_name == &"PARACHUTE":
		_draw_parachute_canopy(balloon_color, outline_color)

	# 2. Tier 3 royal flowing cape or Tier 2 ace bandana tail behind body
	if tier == 3:
		_draw_baron_cape(dir, body_offset_y, outline_color)
	elif tier == 2:
		_draw_ace_bandana_tail(dir, body_offset_y, outline_color)

	# 3. Tail feathers poking behind torso
	_draw_tail_feathers(dir, body_color, outline_color, body_offset_y)

	# 4. Arcing feathered wings (behind/flanking torso)
	_draw_feathered_wings(body_color, outline_color, body_offset_y)

	# 5. Taloned aviator bird feet
	_draw_feet(dir, feet_color, outline_color, body_offset_y)

	# 6. Plump rounded bird torso, feathered belly & tier chest trim
	_draw_bird_torso(dir, body_color, belly_color, outline_color, body_offset_y, pump_pulse)

	# 7. Rounded bird head + crest feathers
	_draw_bird_head(dir, body_color, outline_color, body_offset_y)

	# 8. Tier headgear & signature accessories
	_draw_tier_headgear(dir, body_offset_y, outline_color)

	# 9. Expressive eyes, brows, cheeks & articulated beak
	_draw_face_expression(dir, body_offset_y, pump_pulse, outline_color)


func _get_belly_color() -> Color:
	match tier:
		2:
			return Color("#FFE2A8") # Warm cream-gold belly for Crimson Ace
		3:
			return Color("#FFD95A") # Royal gold belly for Purple-Gold Baron
		_:
			return Color("#B8FAD8") # Fresh mint-cream belly for Teal Scout


func _get_feet_color() -> Color:
	match tier:
		2:
			return Color("#FFB833")
		3:
			return Color("#FFD84D")
		_:
			return Color("#FF9429")


func _draw_inflate_puffs(dir: float, offset_y: float, pump_pulse: float) -> void:
	# Small hand-pump bellows puffing air up toward the balloon
	var pump_base: Vector2 = Vector2(dir * 5.8, -1.5 + offset_y)
	var bellows_h: float = 3.8 - pump_pulse * 1.4
	draw_rect(Rect2(pump_base.x - 2.2, pump_base.y - bellows_h, 4.4, bellows_h), OUTLINE_COLOR)
	draw_rect(Rect2(pump_base.x - 1.5, pump_base.y - bellows_h + 0.6, 3.0, maxf(0.8, bellows_h - 1.2)), Color("#F2A83B"))
	# Rising air puffs from beak/pump into balloon knot
	for i: int in range(2):
		var cycle: float = fposmod(anim_time * 3.2 + float(i) * 0.5, 1.0)
		var puff_pos: Vector2 = Vector2(dir * (2.2 - cycle * 1.4), -10.5 - cycle * 5.6)
		var puff_r: float = 1.0 + cycle * 0.9
		var alpha: float = (1.0 - cycle) * 0.85
		draw_circle(puff_pos, puff_r, Color(0.95, 0.99, 1.0, alpha))


func _draw_parachute_canopy(accent_color: Color, outline_color: Color) -> void:
	var sway_x: float = sin(anim_time * 4.8) * 1.8
	var canopy_center: Vector2 = Vector2(sway_x, -17.0)
	var rx: float = 15.0
	var ry: float = 12.6
	var rim_y: float = canopy_center.y - 0.8

	# 4 taut shroud cords converging cleanly to harness shoulders
	var cord_col: Color = Color(0.94, 0.96, 1.0, 0.92)
	draw_line(Vector2(-4.8, -5.5), Vector2(canopy_center.x - rx * 0.92, rim_y), outline_color, 1.7)
	draw_line(Vector2(-4.8, -5.5), Vector2(canopy_center.x - rx * 0.92, rim_y), cord_col, 0.95)
	draw_line(Vector2(-1.6, -6.2), Vector2(canopy_center.x - rx * 0.34, rim_y - 0.6), cord_col, 0.9)
	draw_line(Vector2(1.6, -6.2), Vector2(canopy_center.x + rx * 0.34, rim_y - 0.6), cord_col, 0.9)
	draw_line(Vector2(4.8, -5.5), Vector2(canopy_center.x + rx * 0.92, rim_y), outline_color, 1.7)
	draw_line(Vector2(4.8, -5.5), Vector2(canopy_center.x + rx * 0.92, rim_y), cord_col, 0.95)

	# Dark underside interior rim of billowed canopy
	var inner_rim: PackedVector2Array = PackedVector2Array([
		Vector2(canopy_center.x - rx, rim_y),
		Vector2(canopy_center.x - rx * 0.5, rim_y + 2.2),
		Vector2(canopy_center.x, rim_y + 2.6),
		Vector2(canopy_center.x + rx * 0.5, rim_y + 2.2),
		Vector2(canopy_center.x + rx, rim_y),
		Vector2(canopy_center.x, rim_y - 2.6),
	])
	draw_colored_polygon(inner_rim, accent_color.darkened(0.55))

	# 5 alternating two-tone billowed canopy panels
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
		var bm: Vector2 = Vector2(canopy_center.x + cos(a_mid) * rx * 0.96, rim_y - 1.5)
		var b1: Vector2 = Vector2(canopy_center.x + cos(a1) * rx * 0.96, rim_y)

		var panel_poly: PackedVector2Array = PackedVector2Array([p0, pm, p1, b1, bm, b0])
		draw_colored_polygon(panel_poly, panel_colors[s])
		# Seam rib between panels
		draw_line(p0, b0, outline_color, 0.85)
		if s == 0:
			outer_arch.append(p0)
		outer_arch.append(pm)
		outer_arch.append(p1)

	# Crisp outer canopy arch + scalloped bottom rim outline + top vent button
	draw_polyline(outer_arch, outline_color, 1.65, false)
	draw_line(Vector2(canopy_center.x - rx, rim_y), Vector2(canopy_center.x + rx, rim_y), outline_color, 1.35)
	draw_circle(canopy_center + Vector2(0.0, -ry - 0.2), 1.8, outline_color)
	draw_circle(canopy_center + Vector2(0.0, -ry - 0.2), 1.1, Color("#FFD84D"))


func _draw_ace_bandana_tail(dir: float, offset_y: float, outline_color: Color) -> void:
	var anchor: Vector2 = Vector2(-dir * 5.2, -10.4 + offset_y)
	var flutter1: float = sin(anim_time * 13.5) * 2.0
	var flutter2: float = sin(anim_time * 13.5 - 1.2) * 2.8
	var mid: Vector2 = anchor + Vector2(-dir * 5.6, -1.0 + flutter1)
	var tip: Vector2 = anchor + Vector2(-dir * 10.8, 0.8 + flutter2)
	var tail_pts: PackedVector2Array = PackedVector2Array([anchor, mid, tip])
	draw_polyline(tail_pts, outline_color, 4.2, false)
	draw_polyline(tail_pts, Color("#FF3355"), 2.5, false)
	draw_circle(mid.lerp(tip, 0.55), 0.9, Color("#FFF7E4"))


func _draw_baron_cape(dir: float, offset_y: float, outline_color: Color) -> void:
	var shoulder_back: Vector2 = Vector2(-dir * 4.6, -5.0 + offset_y)
	var billow: float = sin(anim_time * 9.5) * 2.0
	var tail_reach: float = clampf(9.2 - dir * velocity.x * 0.03, 6.2, 12.6)
	var cape_poly: PackedVector2Array = PackedVector2Array([
		shoulder_back,
		shoulder_back + Vector2(-dir * (tail_reach * 0.78), 2.2 + billow * 0.5),
		shoulder_back + Vector2(-dir * tail_reach, 9.8 + billow),
		shoulder_back + Vector2(-dir * (tail_reach * 0.42), 11.4 + billow * 0.4),
		Vector2(-dir * 2.0, 5.2 + offset_y),
	])
	draw_colored_polygon(cape_poly, Color("#B81D4E"))
	# Royal gold hem trim & dark outline
	draw_line(cape_poly[2], cape_poly[3], Color("#FFD84D"), 1.6)
	var loop: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in cape_poly:
		loop.append(p)
	loop.append(cape_poly[0])
	draw_polyline(loop, outline_color, 1.2, false)


func _draw_tail_feathers(dir: float, body_color: Color, outline_color: Color, offset_y: float) -> void:
	var base: Vector2 = Vector2(-dir * 5.2, 2.0 + offset_y)
	var wag: float = sin(anim_time * 9.0) * 1.1
	var tail: PackedVector2Array = PackedVector2Array([
		base + Vector2(0.0, -2.2),
		base + Vector2(-dir * 5.2, -2.8 + wag),
		base + Vector2(-dir * 4.0, -0.4 + wag * 0.6),
		base + Vector2(-dir * 5.8, 1.8 + wag),
		base + Vector2(0.0, 2.6),
	])
	draw_colored_polygon(tail, body_color.darkened(0.22))
	var loop: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in tail:
		loop.append(p)
	loop.append(tail[0])
	draw_polyline(loop, outline_color, 1.1, false)


func _draw_feathered_wings(body_color: Color, outline_color: Color, offset_y: float) -> void:
	var wing_color: Color = body_color.darkened(0.14)
	var wing_tip_hi: Color = body_color.lightened(0.18)
	var angle_rad: float = 0.0
	var reach: float = 11.8

	match state_name:
		&"FLY":
			var flap_speed: float = 23.0 if flap_timer > 0.0 else 10.5
			var flap_amp: float = 0.72 if flap_timer > 0.0 else 0.44
			angle_rad = -0.18 + sin(anim_time * flap_speed) * flap_amp
			reach = 13.4 if flap_timer > 0.0 else 12.2
		&"PARACHUTE":
			angle_rad = -0.58 + sin(anim_time * 21.0) * 0.35
			reach = 11.6
		&"INFLATE":
			angle_rad = 0.05 + absf(sin(anim_time * 10.5)) * 0.25
			reach = 10.2
		&"LANDED":
			angle_rad = 0.45
			reach = 9.0
		&"DEFEATED":
			angle_rad = -0.72
			reach = 12.8

	for side: float in [-1.0, 1.0]:
		var shoulder: Vector2 = Vector2(side * 5.6, -2.8 + offset_y)
		var ca: float = cos(angle_rad)
		var sa: float = sin(angle_rad)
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
		draw_line(shoulder, mid_top.lerp(tip_main, 0.7), wing_tip_hi, 1.25)

		var loop: PackedVector2Array = PackedVector2Array()
		for p: Vector2 in wing_poly:
			loop.append(p)
		loop.append(wing_poly[0])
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
	var center: Vector2 = Vector2(0.0, 0.0 + offset_y)
	var outer: PackedVector2Array = _build_oval_poly(center, 7.6 + puff_x, 7.0, 16)
	var inner: PackedVector2Array = _build_oval_poly(center, 6.4 + puff_x, 5.8, 16)
	draw_colored_polygon(outer, outline_color)
	draw_colored_polygon(inner, body_color)

	# Plump lighter belly patch
	var belly: PackedVector2Array = _build_oval_poly(Vector2(dir * 0.8, 1.2 + offset_y), 4.3 + puff_x * 0.6, 4.1, 14)
	draw_colored_polygon(belly, belly_color)

	# Tier-specific chest harness / baron sash
	if tier == 1:
		# Scout strap across chest
		draw_line(Vector2(-4.5, -3.4 + offset_y), Vector2(4.4, 3.6 + offset_y), Color("#5E3A22"), 1.6)
		draw_circle(Vector2(0.2, 0.2 + offset_y), 1.1, Color("#FFD84D"))
	elif tier == 2:
		# Ace scarf band around neck
		draw_line(Vector2(-5.4, -4.6 + offset_y), Vector2(5.4, -4.6 + offset_y), outline_color, 2.8)
		draw_line(Vector2(-4.8, -4.6 + offset_y), Vector2(4.8, -4.6 + offset_y), Color("#FF3355"), 1.5)
	elif tier == 3:
		# Royal gold baron epaulets & chest medallion
		draw_line(Vector2(-5.6, -4.2 + offset_y), Vector2(5.6, -4.2 + offset_y), Color("#FFD84D"), 2.0)
		draw_circle(Vector2(0.0, -3.4 + offset_y), 1.75, outline_color)
		draw_circle(Vector2(0.0, -3.4 + offset_y), 1.15, Color("#FF2E54"))


func _draw_bird_head(dir: float, body_color: Color, outline_color: Color, offset_y: float) -> void:
	var head_center: Vector2 = Vector2(0.0, -8.8 + offset_y)
	var head_outer: PackedVector2Array = _build_oval_poly(head_center, 6.4, 4.9, 16)
	var head_inner: PackedVector2Array = _build_oval_poly(head_center, 5.3, 3.85, 16)
	draw_colored_polygon(head_outer, outline_color)
	draw_colored_polygon(head_inner, body_color.lightened(0.08))

	# Swept feather crest tufts behind crown (two clean convex triangles)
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
			# Tier 1 Scout: Leather aviator cap + bright brass scout goggles
			var cap_center: Vector2 = Vector2(0.0, -10.8 + offset_y)
			var cap_outer: PackedVector2Array = _build_half_dome(cap_center, 6.3, 4.2)
			var cap_inner: PackedVector2Array = _build_half_dome(cap_center, 5.2, 3.2)
			draw_colored_polygon(cap_outer, outline_color)
			draw_colored_polygon(cap_inner, Color("#734526"))
			draw_line(Vector2(-5.4, -10.8 + offset_y), Vector2(5.4, -10.8 + offset_y), Color("#F5E7C6"), 1.35)
			# Scout goggles perched on cap
			var gx: float = dir * 1.1
			for offset_x: float in [-1.5, 2.0]:
				var gc: Vector2 = Vector2(offset_x + gx, -12.2 + offset_y)
				draw_circle(gc, 2.2, outline_color)
				draw_circle(gc, 1.6, Color("#D8A648"))
				draw_circle(gc, 1.1, Color("#96F2FF"))
				draw_circle(gc + Vector2(-0.35, -0.35), 0.38, Color.WHITE)
		2:
			# Tier 2 Crimson Ace: Tied red bandana with white speed-stripe + sharp visor goggles
			draw_rect(Rect2(-5.8, -13.0 + offset_y, 11.6, 3.0), outline_color)
			draw_rect(Rect2(-5.0, -12.4 + offset_y, 10.0, 1.9), Color("#FF2E4D"))
			draw_line(Vector2(-4.4, -11.5 + offset_y), Vector2(4.4, -11.5 + offset_y), Color("#FFF7E4"), 0.8)
			# Swept metallic ace goggles
			var gx2: float = dir * 1.2
			for offset_x2: float in [-1.4, 2.2]:
				var gc2: Vector2 = Vector2(offset_x2 + gx2, -11.9 + offset_y)
				draw_circle(gc2, 2.35, outline_color)
				draw_circle(gc2, 1.65, Color("#24293D"))
				draw_circle(gc2, 1.15, Color("#FFE14D"))
				draw_circle(gc2 + Vector2(-0.35, -0.35), 0.4, Color.WHITE)
		3:
			# Tier 3 Purple-Gold Baron: Winged golden helmet with ruby jewel
			var helm_center: Vector2 = Vector2(0.0, -10.8 + offset_y)
			var helm_outer: PackedVector2Array = _build_half_dome(helm_center, 6.6, 5.2)
			var helm_inner: PackedVector2Array = _build_half_dome(helm_center, 5.5, 4.1)
			draw_colored_polygon(helm_outer, outline_color)
			draw_colored_polygon(helm_inner, Color("#F5C231"))
			draw_line(Vector2(-3.2, -13.6 + offset_y), Vector2(1.4, -14.2 + offset_y), Color("#FFF6BD"), 1.2)
			# Ornate ivory-gold side wings on helmet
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
			# Center crown crest & ruby gem
			draw_circle(Vector2(0.0, -12.2 + offset_y), 1.9, outline_color)
			draw_circle(Vector2(0.0, -12.2 + offset_y), 1.25, Color("#FF294D"))
			draw_circle(Vector2(-0.35, -12.55 + offset_y), 0.4, Color.WHITE)


func _draw_face_expression(dir: float, offset_y: float, pump_pulse: float, ink: Color) -> void:
	var fx: float = dir * 1.15
	var left_eye: Vector2 = Vector2(-1.6 + fx, -8.8 + offset_y)
	var right_eye: Vector2 = Vector2(2.3 + fx, -8.8 + offset_y)
	var beak_root: Vector2 = Vector2(dir * 4.5, -7.8 + offset_y)
	var beak_col: Color = Color("#FFBF24")
	var beak_shade: Color = Color("#E68A19")

	match state_name:
		&"INFLATE":
			# Puffed rosy cheeks pumping air + squinted focused eyes + puckered blowing beak
			var cheek_r: float = 1.9 + pump_pulse * 1.35
			draw_circle(Vector2(-3.6 + fx * 0.4, -6.9 + offset_y), cheek_r, Color(0.99, 0.52, 0.54, 0.92))
			draw_circle(Vector2(3.6 + fx * 0.4, -6.9 + offset_y), cheek_r, Color(0.99, 0.52, 0.54, 0.92))
			draw_line(left_eye + Vector2(-1.3, -0.1), left_eye + Vector2(1.1, 0.1), ink, 1.45)
			draw_line(right_eye + Vector2(-1.1, 0.1), right_eye + Vector2(1.3, -0.1), ink, 1.45)
			# Puckered blowing beak
			draw_circle(beak_root + Vector2(dir * 0.6, 0.0), 2.0, ink)
			draw_circle(beak_root + Vector2(dir * 0.6, 0.0), 1.35, beak_col)

		&"FLY":
			# Mischievous glare eyes + sharp angled brows + hooked sly beak
			draw_circle(left_eye, 1.75, ink)
			draw_circle(right_eye, 1.75, ink)
			draw_circle(left_eye, 1.35, Color.WHITE)
			draw_circle(right_eye, 1.35, Color.WHITE)
			draw_circle(left_eye + Vector2(0.35 * dir, 0.1), 0.78, ink)
			draw_circle(right_eye + Vector2(0.35 * dir, 0.1), 0.78, ink)
			draw_circle(left_eye + Vector2(-0.25, -0.35), 0.35, Color.WHITE)
			draw_circle(right_eye + Vector2(-0.25, -0.35), 0.35, Color.WHITE)
			# Mischievous inward-slanted eyebrows
			draw_line(left_eye + Vector2(-1.6, -1.9), left_eye + Vector2(1.3, -0.8), ink, 1.35)
			draw_line(right_eye + Vector2(1.6, -1.9), right_eye + Vector2(-1.3, -0.8), ink, 1.35)
			# Pointed hooked aviator beak with grin line
			_draw_closed_beak(beak_root, dir, beak_col, beak_shade, ink)

		&"PARACHUTE":
			# Wide terrified eyes + open screaming beak!
			draw_circle(left_eye, 2.05, ink)
			draw_circle(right_eye, 2.05, ink)
			draw_circle(left_eye, 1.65, Color.WHITE)
			draw_circle(right_eye, 1.65, Color.WHITE)
			var jitter: float = sin(anim_time * 24.0) * 0.3
			draw_circle(left_eye + Vector2(jitter, 0.2), 0.68, ink)
			draw_circle(right_eye + Vector2(jitter, 0.2), 0.68, ink)
			# Open screaming upper & lower beak halves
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
			# Determined catching-breath face + rhythmic breath puffs
			draw_circle(left_eye, 1.65, ink)
			draw_circle(right_eye, 1.65, ink)
			draw_circle(left_eye, 1.25, Color.WHITE)
			draw_circle(right_eye, 1.25, Color.WHITE)
			draw_circle(left_eye + Vector2(0.25 * dir, 0.05), 0.72, ink)
			draw_circle(right_eye + Vector2(0.25 * dir, 0.05), 0.72, ink)
			draw_line(left_eye + Vector2(-1.4, -1.4), left_eye + Vector2(1.2, -1.1), ink, 1.2)
			draw_line(right_eye + Vector2(-1.2, -1.1), right_eye + Vector2(1.4, -1.4), ink, 1.2)
			_draw_closed_beak(beak_root, dir, beak_col, beak_shade, ink)
			var breath_cycle: float = fmod(anim_time * 1.8, 1.0)
			if breath_cycle < 0.6:
				var puff_alpha: float = 1.0 - (breath_cycle / 0.6)
				var puff_pos: Vector2 = beak_root + Vector2(dir * (3.6 + breath_cycle * 4.8), -breath_cycle * 1.8)
				draw_circle(puff_pos, 1.3 + breath_cycle * 0.9, Color(0.95, 0.98, 1.0, puff_alpha * 0.72))

		&"DEFEATED":
			# Spinning spiral dizzy eyes + dazed beak
			_draw_spiral_eye(left_eye, 1.9, anim_time * 15.0, ink)
			_draw_spiral_eye(right_eye, 1.9, -anim_time * 15.0, ink)
			_draw_closed_beak(beak_root, dir, beak_col, beak_shade, ink)
			draw_circle(beak_root + Vector2(dir * 1.8, 1.6), 1.0, Color("#FF4D6A"))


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
	var loop: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in beak_poly:
		loop.append(p)
	loop.append(beak_poly[0])
	draw_polyline(loop, ink, 1.05, false)
	draw_line(root + Vector2(0.0, 0.2), root + Vector2(dir * 3.8, -0.1), ink, 0.85)


func _draw_feet(dir: float, feet_color: Color, outline_color: Color, offset_y: float) -> void:
	var kick_l: float = 0.0
	var kick_r: float = 0.0
	if state_name == &"PARACHUTE":
		kick_l = sin(anim_time * 20.0) * 3.0
		kick_r = -kick_l
	elif state_name == &"FLY":
		kick_l = sin(anim_time * 8.5) * 1.0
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
		var loop: PackedVector2Array = PackedVector2Array()
		for p: Vector2 in foot_poly:
			loop.append(p)
		loop.append(foot_poly[0])
		draw_polyline(loop, outline_color, 1.15, false)


func _draw_spiral_eye(center: Vector2, radius: float, phase: float, ink: Color) -> void:
	draw_circle(center, radius + 0.45, ink)
	draw_circle(center, radius, Color.WHITE)
	var pts: PackedVector2Array = PackedVector2Array()
	var steps: int = 14
	for i: int in range(steps):
		var t: float = float(i) / float(steps - 1)
		var angle: float = phase + t * TAU * 1.5
		var r: float = t * (radius * 0.90)
		pts.append(center + Vector2(cos(angle) * r, sin(angle) * r))
	draw_polyline(pts, ink, 1.0, false)


static func _ensure_luts() -> void:
	if _luts_ready:
		return
	_luts_ready = true
	var o_steps: int = 12
	_unit_oval_12.resize(o_steps)
	for i: int in range(o_steps):
		var a: float = (float(i) / float(o_steps)) * TAU
		_unit_oval_12[i] = Vector2(cos(a), sin(a))
	var d_steps: int = 8
	_unit_half_dome_8.resize(d_steps + 1)
	for j: int in range(d_steps + 1):
		var a2: float = PI + (float(j) / float(d_steps)) * PI
		_unit_half_dome_8[j] = Vector2(cos(a2), sin(a2))


static func _build_oval_poly(center: Vector2, rx: float, ry: float, _steps: int) -> PackedVector2Array:
	_ensure_luts()
	var count: int = _unit_oval_12.size()
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(count)
	for i: int in range(count):
		var u: Vector2 = _unit_oval_12[i]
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
