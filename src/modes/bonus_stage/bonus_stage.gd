class_name BonusStage
extends Node2D

## Classic 20-second Bonus Stage with 4 retro floor pipes launching 20 colorful
## swaying balloons, 1P/2P support, +300 per balloon, and +5000 PERFECT BONUS.

signal bonus_stage_finished(bonus_score: int, perfect: bool)

const PLAYER_SCENE: PackedScene = preload("res://src/entities/player/player.tscn")
const TOUCH_CONTROLS_SCENE: PackedScene = preload("res://src/ui/touch_controls.tscn")

const VIEWPORT_WIDTH: float = 640.0
const VIEWPORT_HEIGHT: float = 360.0
const PIPE_X_POSITIONS: Array[float] = [120.0, 250.0, 390.0, 520.0]
const PIPE_TOP_Y: float = 316.0
const PIPE_BOTTOM_Y: float = 360.0
const PIPE_WIDTH: float = 34.0

const POINTS_PER_BALLOON: int = 300
const PERFECT_BONUS_POINTS: int = 5000
const PLAYER_POP_RADIUS: float = 22.0

const VFX_MANAGER_PATH: String = "res://src/systems/vfx_manager.gd"
const SFX_SYNTH_PATH: String = "res://src/systems/sfx_synthesizer.gd"
const BGM_SEQUENCER_PATH: String = "res://src/systems/bgm_sequencer.gd"

const FLOOR_MIN_X: float = -360.0
const FLOOR_MAX_X: float = 1000.0
const FLOOR_WIDTH: float = FLOOR_MAX_X - FLOOR_MIN_X

const BALLOON_COLORS: Array[Color] = [
	Color(0.98, 0.28, 0.36, 1.0),
	Color(1.00, 0.78, 0.20, 1.0),
	Color(0.24, 0.88, 0.56, 1.0),
	Color(0.26, 0.72, 1.00, 1.0),
	Color(0.92, 0.34, 0.92, 1.0),
	Color(1.00, 0.52, 0.20, 1.0),
]

@export var stage_duration_sec: float = 20.0
@export var total_balloons: int = 20
@export var two_player_mode: bool = false

var _elapsed: float = 0.0
var _time_remaining: float = 20.0
var _popped_count: int = 0
var _bonus_score: int = 0
var _is_perfect: bool = false
var _stage_finished: bool = false
var _anim_time: float = 0.0
var _is_ready: bool = false

var _players: Array[Player] = []
var _balloon_records: Array[Dictionary] = []
var _balloon_nodes: Array[Node2D] = []
var _pipe_puff_timers: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _popups: Array[Dictionary] = []
var _bursts: Array[Dictionary] = []

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _arena_camera: ResponsiveArenaCamera = null
var _vfx_manager: Node = null
var _sfx_synth: Node = null
var _bgm_sequencer: BgmSequencer = null
var _touch_controls: TouchControls = null

@onready var _scenery_backdrop: SceneryBackdrop2D = get_node_or_null("SceneryBackdrop") as SceneryBackdrop2D
@onready var _players_root: Node2D = $Players as Node2D
@onready var _balloons_root: Node2D = $Balloons as Node2D
@onready var _hud_root: Control = $HUD/Root as Control
@onready var _time_label: Label = $HUD/Root/TopBar/TimeLabel as Label
@onready var _balloons_label: Label = $HUD/Root/TopBar/BalloonsLabel as Label
@onready var _bonus_label: Label = $HUD/Root/TopBar/BonusLabel as Label
@onready var _banner_label: Label = $HUD/Root/BannerLabel as Label


func _ready() -> void:
	_is_ready = true
	_rng.seed = 4040
	_ensure_camera_and_backdrop()
	_attach_optional_systems()
	_attach_touch_controls_if_needed()
	start_bonus_stage()


func _ensure_camera_and_backdrop() -> void:
	var active_cam: Camera2D = get_viewport().get_camera_2d() if get_viewport() != null else null
	if active_cam == null:
		_arena_camera = ResponsiveArenaCamera.new()
		_arena_camera.name = "ArenaCamera"
		add_child(_arena_camera)
		_arena_camera.recenter()
		_arena_camera.make_current()

	if _scenery_backdrop == null:
		_scenery_backdrop = SceneryBackdrop2D.new()
		_scenery_backdrop.name = "SceneryBackdrop"
		_scenery_backdrop.z_index = -50
		add_child(_scenery_backdrop)
	else:
		_scenery_backdrop.z_index = -50
	_scenery_backdrop.configure_custom(&"night", Color(0.07, 0.06, 0.22), Color(0.16, 0.14, 0.38), false, true)


func _attach_touch_controls_if_needed() -> void:
	if is_inside_tree() and get_tree() != null and not get_tree().get_nodes_in_group("touch_controls").is_empty():
		return
	_touch_controls = TOUCH_CONTROLS_SCENE.instantiate() as TouchControls
	if _touch_controls != null:
		_touch_controls.name = "TouchControls"
		add_child(_touch_controls)


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _attach_optional_systems() -> void:
	if ResourceLoader.exists(VFX_MANAGER_PATH):
		var vfx_script: Script = load(VFX_MANAGER_PATH) as Script
		if vfx_script != null and vfx_script.can_instantiate():
			var vfx_node: Node = vfx_script.new() as Node
			if vfx_node != null:
				vfx_node.name = "VFXManager"
				add_child(vfx_node)
				_vfx_manager = vfx_node
				if vfx_node.has_method("set_shake_target"):
					var cam: Camera2D = _arena_camera
					if cam == null and get_viewport() != null:
						cam = get_viewport().get_camera_2d()
					var shake_target: Node2D = cam if cam != null else self
					vfx_node.call("set_shake_target", shake_target)

	if ResourceLoader.exists(SFX_SYNTH_PATH):
		var sfx_script: Script = load(SFX_SYNTH_PATH) as Script
		if sfx_script != null and sfx_script.can_instantiate():
			var sfx_node: Node = sfx_script.new() as Node
			if sfx_node != null:
				sfx_node.name = "SFXSynthesizer"
				add_child(sfx_node)
				_sfx_synth = sfx_node

	var has_existing_bgm: bool = is_inside_tree() and get_tree() != null and not get_tree().get_nodes_in_group("bgm_sequencer").is_empty()
	if not has_existing_bgm and ResourceLoader.exists(BGM_SEQUENCER_PATH):
		var bgm_script: Script = load(BGM_SEQUENCER_PATH) as Script
		if bgm_script != null and bgm_script.can_instantiate():
			var bgm_node: BgmSequencer = bgm_script.new() as BgmSequencer
			if bgm_node != null:
				bgm_node.name = "BgmSequencer"
				add_child(bgm_node)
				_bgm_sequencer = bgm_node
				_bgm_sequencer.play_theme(BgmSequencer.THEME_BONUS_STAGE)


func setup_mode(is_two_player: bool) -> void:
	two_player_mode = is_two_player
	if _is_ready:
		_spawn_players()


func start_bonus_stage() -> void:
	Engine.time_scale = 1.0
	_elapsed = 0.0
	_time_remaining = maxf(1.0, stage_duration_sec)
	_popped_count = 0
	_bonus_score = 0
	_is_perfect = false
	_stage_finished = false
	_pipe_puff_timers = [0.0, 0.0, 0.0, 0.0]
	_popups.clear()
	_bursts.clear()

	if _banner_label != null:
		_banner_label.visible = false

	_spawn_players()
	_build_bonus_balloons()
	_update_hud()
	queue_redraw()


func _spawn_players() -> void:
	if _players_root == null:
		return
	var existing: Array[Node] = _players_root.get_children()
	for child: Node in existing:
		_players_root.remove_child(child)
		child.queue_free()
	_players.clear()

	var spawn_positions: Array[Vector2] = [Vector2(320.0, 290.0)]
	if two_player_mode:
		spawn_positions = [Vector2(195.0, 290.0), Vector2(445.0, 290.0)]

	for i: int in range(spawn_positions.size()):
		var player_idx: int = i + 1
		var p: Player = PLAYER_SCENE.instantiate() as Player
		p.name = "BonusPlayer_%d" % player_idx
		p.player_index = player_idx
		if "player_id" in p:
			p.set("player_id", player_idx)
		if p.has_method("set_friendly_fire_pop"):
			p.call("set_friendly_fire_pop", false)
		p.add_to_group("players")
		_players_root.add_child(p)
		p.reset_for_spawn(spawn_positions[i], false)
		_players.append(p)


func _build_bonus_balloons() -> void:
	if _balloons_root != null:
		var existing: Array[Node] = _balloons_root.get_children()
		for child: Node in existing:
			_balloons_root.remove_child(child)
			child.queue_free()
	_balloon_records.clear()
	_balloon_nodes.clear()

	var pipe_count: int = PIPE_X_POSITIONS.size()
	var count: int = maxi(1, total_balloons)
	# Balanced wave order cycling through all 4 pipes so every pipe launches evenly
	var pipe_order: Array[int] = [0, 2, 1, 3, 3, 1, 2, 0]
	var launch_window: float = maxf(2.0, stage_duration_sec - 6.0)

	for i: int in range(count):
		var pipe_idx: int = pipe_order[i % pipe_order.size()] % pipe_count
		var pipe_x: float = PIPE_X_POSITIONS[pipe_idx]
		var launch_delay: float = 0.35 + (float(i) / float(maxi(1, count - 1))) * launch_window
		var start_pos: Vector2 = Vector2(pipe_x, PIPE_TOP_Y - 2.0)

		var node: Node2D = Node2D.new()
		node.name = "BonusBalloon_%d" % i
		node.position = start_pos
		node.visible = false
		node.set_meta("balloon_index", i)
		node.set_meta("pipe_index", pipe_idx)
		if _balloons_root != null:
			_balloons_root.add_child(node)
		_balloon_nodes.append(node)

		var color: Color = BALLOON_COLORS[i % BALLOON_COLORS.size()]
		var sway_pattern: int = i % 3
		var sway_amp: float = 22.0 if sway_pattern == 0 else (36.0 if sway_pattern == 1 else 48.0)
		var sway_freq: float = 2.6 if sway_pattern == 0 else (1.9 if sway_pattern == 1 else 3.1)
		var rise_speed: float = 56.0 + float((i * 7) % 5) * 6.5

		_balloon_records.append({
			"index": i,
			"pipe_index": pipe_idx,
			"node": node,
			"base_x": pipe_x,
			"pos": start_pos,
			"launch_delay": launch_delay,
			"launched": false,
			"popped": false,
			"escaped": false,
			"rise_speed": rise_speed,
			"sway_amp": sway_amp,
			"sway_freq": sway_freq,
			"phase": float(i) * 0.85,
			"radius": 10.5,
			"color": color,
		})


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_update_visual_effects(delta)

	for p_i: int in range(_pipe_puff_timers.size()):
		if _pipe_puff_timers[p_i] > 0.0:
			_pipe_puff_timers[p_i] = maxf(0.0, _pipe_puff_timers[p_i] - delta)

	if _stage_finished:
		queue_redraw()
		return

	_elapsed += delta
	_time_remaining = maxf(0.0, stage_duration_sec - _elapsed)

	var all_resolved: bool = true
	for i: int in range(_balloon_records.size()):
		var rec: Dictionary = _balloon_records[i]
		if bool(rec["popped"]) or bool(rec["escaped"]):
			continue
		all_resolved = false

		if not bool(rec["launched"]):
			if _elapsed >= float(rec["launch_delay"]):
				rec["launched"] = true
				var bnode: Node2D = rec["node"] as Node2D
				if is_instance_valid(bnode):
					bnode.visible = true
				var p_idx: int = int(rec["pipe_index"])
				if p_idx >= 0 and p_idx < _pipe_puff_timers.size():
					_pipe_puff_timers[p_idx] = 0.24
				if _sfx_synth != null and _sfx_synth.has_method("play_sfx"):
					_sfx_synth.call("play_sfx", SFXSynthesizer.SOUND_INFLATE)
			else:
				continue

		var pos: Vector2 = rec["pos"] as Vector2
		pos.y -= float(rec["rise_speed"]) * delta
		var sway_t: float = (_elapsed - float(rec["launch_delay"])) * float(rec["sway_freq"]) + float(rec["phase"])
		pos.x = clampf(float(rec["base_x"]) + sin(sway_t) * float(rec["sway_amp"]), 24.0, VIEWPORT_WIDTH - 24.0)
		rec["pos"] = pos

		var bnode2: Node2D = rec["node"] as Node2D
		if is_instance_valid(bnode2):
			bnode2.position = pos

		if pos.y < -22.0:
			rec["escaped"] = true
			if is_instance_valid(bnode2):
				bnode2.visible = false
			continue

		if _check_player_touch(pos, float(rec["radius"])):
			pop_bonus_balloon(i)
			if _stage_finished:
				return

	if _time_remaining <= 0.0 or all_resolved:
		_finish_stage()
		return

	_update_hud()
	queue_redraw()


func _check_player_touch(balloon_pos: Vector2, balloon_radius: float) -> bool:
	var hit_dist: float = balloon_radius + PLAYER_POP_RADIUS
	for p: Player in _players:
		if not is_instance_valid(p) or p.is_dead:
			continue
		if p.global_position.distance_to(balloon_pos) <= hit_dist:
			return true
	return false


func pop_bonus_balloon(index_or_node: Variant) -> bool:
	if _stage_finished:
		return false

	var target_index: int = -1
	if index_or_node is int:
		target_index = int(index_or_node)
	elif index_or_node is Node:
		var node_arg: Node = index_or_node as Node
		for i: int in range(_balloon_records.size()):
			if _balloon_records[i]["node"] == node_arg:
				target_index = i
				break

	if target_index < 0 or target_index >= _balloon_records.size():
		return false

	var rec: Dictionary = _balloon_records[target_index]
	if bool(rec["popped"]) or bool(rec["escaped"]):
		return false

	rec["popped"] = true
	var bnode: Node2D = rec["node"] as Node2D
	if is_instance_valid(bnode):
		bnode.visible = false

	_popped_count += 1
	_bonus_score += POINTS_PER_BALLOON

	var pos: Vector2 = rec["pos"] as Vector2
	var col: Color = rec["color"] as Color
	_spawn_popup(pos, "+%d" % POINTS_PER_BALLOON, Color(1.0, 0.94, 0.42))
	_spawn_burst(pos, col, 10)

	if _sfx_synth != null and _sfx_synth.has_method("play_sfx"):
		_sfx_synth.call("play_sfx", SFXSynthesizer.SOUND_POP)

	for p: Player in _players:
		if is_instance_valid(p):
			var vis: Node = p.get_node_or_null("Visual")
			if vis != null and vis.has_method("trigger_victory"):
				vis.call("trigger_victory", 0.35)

	if _popped_count >= total_balloons:
		_is_perfect = true
		_bonus_score += PERFECT_BONUS_POINTS
		if _sfx_synth != null and _sfx_synth.has_method("play_sfx"):
			_sfx_synth.call("play_sfx", SFXSynthesizer.SOUND_WAVE_CLEAR)
		_finish_stage()
		return true

	_update_hud()
	queue_redraw()
	return true


func force_finish_for_test() -> void:
	if _stage_finished:
		return
	if _popped_count >= total_balloons and not _is_perfect:
		_is_perfect = true
		_bonus_score += PERFECT_BONUS_POINTS
	_finish_stage()


func _finish_stage() -> void:
	if _stage_finished:
		return
	_stage_finished = true
	Engine.time_scale = 1.0
	if _touch_controls != null:
		_touch_controls.set_gameplay_blocked(true)
	_update_hud()

	if _banner_label != null:
		if _is_perfect:
			_banner_label.text = "PERFECT! +5000\nTOTAL BONUS: %d" % _bonus_score
			_banner_label.modulate = Color(1.0, 0.92, 0.34, 1.0)
		else:
			_banner_label.text = "BONUS CLEAR!\n%d / %d BALLOONS - BONUS: %d" % [_popped_count, total_balloons, _bonus_score]
			_banner_label.modulate = Color(0.55, 0.96, 1.0, 1.0)
		_banner_label.visible = true

	bonus_stage_finished.emit(_bonus_score, _is_perfect)
	if EventBus.has_signal("bonus_stage_finished"):
		EventBus.emit_signal("bonus_stage_finished", _bonus_score, _is_perfect)
	Engine.time_scale = 1.0
	queue_redraw()


func get_popped_count() -> int:
	return _popped_count


func get_bonus_score() -> int:
	return _bonus_score


func is_perfect() -> bool:
	return _is_perfect


func is_stage_finished() -> bool:
	return _stage_finished


func get_time_remaining() -> float:
	return _time_remaining


func get_balloon_records() -> Array[Dictionary]:
	return _balloon_records


func get_balloon_nodes() -> Array[Node2D]:
	return _balloon_nodes


func get_pipe_positions() -> Array[float]:
	return PIPE_X_POSITIONS


func get_players() -> Array[Player]:
	return _players


func get_banner_text() -> String:
	if _banner_label != null:
		return _banner_label.text
	return ""


func get_balloons_hud_text() -> String:
	if _balloons_label != null:
		return _balloons_label.text
	return "BALLOONS: %d / %d" % [_popped_count, total_balloons]


func get_arena_camera() -> ResponsiveArenaCamera:
	return _arena_camera


func get_scenery_backdrop() -> SceneryBackdrop2D:
	return _scenery_backdrop


func get_bgm_sequencer() -> BgmSequencer:
	return _bgm_sequencer


func get_hud_root() -> Control:
	return _hud_root


func _spawn_popup(pos: Vector2, text: String, color: Color) -> void:
	_popups.append({
		"pos": pos,
		"text": text,
		"color": color,
		"age": 0.0,
		"lifetime": 0.75,
	})


func _spawn_burst(origin: Vector2, color: Color, count: int) -> void:
	for i: int in range(count):
		var angle: float = (TAU * float(i) / float(count)) + _rng.randf_range(-0.22, 0.22)
		var speed: float = _rng.randf_range(48.0, 124.0)
		_bursts.append({
			"pos": origin,
			"vel": Vector2.from_angle(angle) * speed,
			"color": color,
			"size": _rng.randf_range(2.5, 4.5),
			"age": 0.0,
			"lifetime": _rng.randf_range(0.26, 0.45),
		})


func _update_visual_effects(delta: float) -> void:
	var p_idx: int = _popups.size() - 1
	while p_idx >= 0:
		var pop: Dictionary = _popups[p_idx]
		var age: float = float(pop["age"]) + delta
		pop["age"] = age
		var pos: Vector2 = pop["pos"] as Vector2
		pop["pos"] = pos + Vector2(0.0, -30.0 * delta)
		if age >= float(pop["lifetime"]):
			_popups.remove_at(p_idx)
		p_idx -= 1

	var b_idx: int = _bursts.size() - 1
	while b_idx >= 0:
		var part: Dictionary = _bursts[b_idx]
		var age: float = float(part["age"]) + delta
		part["age"] = age
		var pos: Vector2 = part["pos"] as Vector2
		var vel: Vector2 = part["vel"] as Vector2
		vel.y += 190.0 * delta
		part["vel"] = vel
		part["pos"] = pos + vel * delta
		if age >= float(part["lifetime"]):
			_bursts.remove_at(b_idx)
		b_idx -= 1


func _update_hud() -> void:
	if _time_label != null:
		_time_label.text = "TIME: %04.1f" % _time_remaining
	if _balloons_label != null:
		_balloons_label.text = "BALLOONS: %d / %d" % [_popped_count, total_balloons]
	if _bonus_label != null:
		_bonus_label.text = "BONUS: %04d" % _bonus_score


func _draw() -> void:
	# 1. Solid retro brick floor band extended seamlessly across [-360, 1000]
	draw_rect(Rect2(FLOOR_MIN_X, 342.0, FLOOR_WIDTH, 18.0), Color(0.16, 0.22, 0.32))
	draw_rect(Rect2(FLOOR_MIN_X, 342.0, FLOOR_WIDTH, 3.0), Color(0.36, 0.56, 0.68))
	for sx: int in range(int(FLOOR_MIN_X), int(FLOOR_MAX_X) + 1, 24):
		draw_line(Vector2(float(sx), 345.0), Vector2(float(sx), 360.0), Color(0.10, 0.14, 0.22), 1.0)

	# 2. Launched colorful floating balloons (glossy via BalloonVisual2D)
	for rec: Dictionary in _balloon_records:
		if not bool(rec["launched"]) or bool(rec["popped"]) or bool(rec["escaped"]):
			continue
		var pos: Vector2 = rec["pos"] as Vector2
		var rad: float = float(rec["radius"])
		var col: Color = rec["color"] as Color
		var phase: float = float(rec["phase"])
		BalloonVisual2D.draw_balloon(self, pos + Vector2(0.0, rad + 15.0), pos, rad, col, _anim_time, phase, 0.0)

	# 5. Four retro green/teal launch pipes along floor (x = 120, 250, 390, 520; y = 316..360)
	for p_idx: int in range(PIPE_X_POSITIONS.size()):
		var px: float = PIPE_X_POSITIONS[p_idx]
		var puff: float = _pipe_puff_timers[p_idx] if p_idx < _pipe_puff_timers.size() else 0.0
		_draw_retro_pipe(px, puff)

	# 6. Burst particles and floating score popups
	for part: Dictionary in _bursts:
		var t: float = clampf(float(part["age"]) / maxf(0.01, float(part["lifetime"])), 0.0, 1.0)
		var pcol: Color = part["color"] as Color
		pcol.a = 1.0 - t
		var ppos: Vector2 = part["pos"] as Vector2
		draw_circle(ppos, float(part["size"]) * (1.0 - 0.35 * t), pcol)

	var font: Font = ThemeDB.fallback_font
	if font != null:
		for pop: Dictionary in _popups:
			var t: float = clampf(float(pop["age"]) / maxf(0.01, float(pop["lifetime"])), 0.0, 1.0)
			var pcol: Color = pop["color"] as Color
			pcol.a = 1.0 - t
			var ppos: Vector2 = pop["pos"] as Vector2
			draw_string(font, ppos + Vector2(-14.0, 0.0), str(pop["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, pcol)


func _draw_retro_pipe(center_x: float, puff_timer: float) -> void:
	var half_w: float = PIPE_WIDTH * 0.5
	var rim_half_w: float = half_w + 4.0
	var rim_h: float = 10.0
	var shaft_h: float = PIPE_BOTTOM_Y - (PIPE_TOP_Y + rim_h)

	var outline_col: Color = Color(0.05, 0.14, 0.14)
	var body_col: Color = Color(0.10, 0.58, 0.48)
	var highlight_col: Color = Color(0.38, 0.90, 0.72)
	var shade_col: Color = Color(0.06, 0.36, 0.32)

	# Pipe shaft
	draw_rect(Rect2(center_x - half_w - 1.0, PIPE_TOP_Y + rim_h, PIPE_WIDTH + 2.0, shaft_h), outline_col)
	draw_rect(Rect2(center_x - half_w, PIPE_TOP_Y + rim_h, PIPE_WIDTH, shaft_h), body_col)
	draw_rect(Rect2(center_x - half_w + 3.0, PIPE_TOP_Y + rim_h, 6.0, shaft_h), highlight_col)
	draw_rect(Rect2(center_x + half_w - 7.0, PIPE_TOP_Y + rim_h, 7.0, shaft_h), shade_col)

	# Flanged lip rim at top (y = 316..326)
	draw_rect(Rect2(center_x - rim_half_w - 1.0, PIPE_TOP_Y - 1.0, rim_half_w * 2.0 + 2.0, rim_h + 2.0), outline_col)
	draw_rect(Rect2(center_x - rim_half_w, PIPE_TOP_Y, rim_half_w * 2.0, rim_h), body_col)
	draw_rect(Rect2(center_x - rim_half_w + 4.0, PIPE_TOP_Y + 1.0, 7.0, rim_h - 2.0), highlight_col)
	draw_rect(Rect2(center_x + rim_half_w - 8.0, PIPE_TOP_Y + 1.0, 8.0, rim_h - 2.0), shade_col)
	draw_rect(Rect2(center_x - half_w + 2.0, PIPE_TOP_Y, PIPE_WIDTH - 4.0, 2.5), Color(0.04, 0.12, 0.14))

	# Launch puff ring when firing a balloon
	if puff_timer > 0.0:
		var t: float = 1.0 - clampf(puff_timer / 0.24, 0.0, 1.0)
		var ring_r: float = lerpf(8.0, 20.0, t)
		draw_arc(Vector2(center_x, PIPE_TOP_Y - 3.0), ring_r, PI, TAU, 12, Color(0.75, 1.0, 0.92, (1.0 - t) * 0.85), 1.8)
