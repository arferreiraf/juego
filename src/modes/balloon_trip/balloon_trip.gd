class_name BalloonTrip
extends Node2D

## Endless horizontal-scrolling Balloon Trip mode (640x360).
## Reuses FlightMotor2D, PlayerVisual, VFXManager, and SFXSynthesizer.

signal trip_finished(final_score: int, distance_m: int)

const VIEWPORT_WIDTH: float = 640.0
const VIEWPORT_HEIGHT: float = 360.0
const WATER_SURFACE_Y: float = 336.0
const PLAYER_START_POS: Vector2 = Vector2(112.0, 168.0)

const PIXELS_PER_METER: float = 16.0
const COLUMN_SPACING_MIN: float = 168.0
const COLUMN_SPACING_MAX: float = 196.0
const RUNNER_MIN_X: float = 28.0
const RUNNER_MAX_X: float = 588.0
const RUNNER_MIN_Y: float = 24.0
const SPARK_HIT_PADDING: float = 10.0
const BALLOON_COLLECT_PADDING: float = 15.0
const BUBBLE_COLLECT_PADDING: float = 15.0

const PLAYER_FLIGHT_PATH: String = "res://src/resources/presets/player_flight.tres"
const VFX_MANAGER_PATH: String = "res://src/systems/vfx_manager.gd"
const SFX_SYNTH_PATH: String = "res://src/systems/sfx_synthesizer.gd"
const BGM_SEQUENCER_PATH: String = "res://src/systems/bgm_sequencer.gd"
const SAVE_MANAGER_PATH: String = "res://src/systems/save_manager.gd"
const TITLE_SCREEN_SCENE: String = "res://src/ui/title_screen.tscn"
const PAUSE_OVERLAY_SCENE: PackedScene = preload("res://src/ui/pause_overlay.tscn")
const GAME_OVER_OVERLAY_SCENE: PackedScene = preload("res://src/ui/game_over_overlay.tscn")
const TOUCH_CONTROLS_SCENE: PackedScene = preload("res://src/ui/touch_controls.tscn")

const WATER_VISUAL_MIN_X: float = -360.0
const WATER_VISUAL_MAX_X: float = 1000.0
const WATER_VISUAL_WIDTH: float = WATER_VISUAL_MAX_X - WATER_VISUAL_MIN_X

@export var base_scroll_speed: float = 68.0
@export var max_scroll_speed: float = 155.0
@export var invulnerability_duration: float = 1.25
@export var persist_high_score: bool = true

var _spawner: TripSpawner = TripSpawner.new()
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _score: int = 0
var _best_score: int = 0
var _distance_px: float = 0.0
var _distance_m: int = 0
var _combo: int = 0
var _balloons: int = 2
var _run_over: bool = false
var _invuln_timer: float = 0.0
var _slow_timer: float = 0.0
var _slow_factor: float = 0.55
var _anim_time: float = 0.0
var _scroll_offset: float = 0.0
var _next_spawn_x: float = 340.0

var _sparks: Array[Dictionary] = []
var _bonus_balloons: Array[Dictionary] = []
var _bubbles: Array[Dictionary] = []
var _popups: Array[Dictionary] = []
var _bursts: Array[Dictionary] = []

var _vfx_manager: Node = null
var _sfx_synth: Node = null
var _bgm_sequencer: BgmSequencer = null
var _flap_tween: Tween = null
var _pause_overlay: PauseOverlay = null
var _game_over_overlay: GameOverOverlay = null
var _touch_controls: TouchControls = null

@onready var _arena_camera: ResponsiveArenaCamera = get_node_or_null("ArenaCamera") as ResponsiveArenaCamera
@onready var _scenery_backdrop: SceneryBackdrop2D = get_node_or_null("SceneryBackdrop") as SceneryBackdrop2D
@onready var _runner: CharacterBody2D = $Runner as CharacterBody2D
@onready var _flight_motor: FlightMotor2D = $Runner/FlightMotor2D as FlightMotor2D
@onready var _visual: PlayerVisual = $Runner/Visual as PlayerVisual
@onready var _hud_root: Control = $HUD/Root as Control
@onready var _score_label: Label = $HUD/Root/TopBar/ScoreLabel as Label
@onready var _dist_label: Label = $HUD/Root/TopBar/DistLabel as Label
@onready var _rank_label: Label = $HUD/Root/TopBar/RankLabel as Label
@onready var _best_label: Label = $HUD/Root/TopBar/BestLabel as Label
@onready var _combo_label: Label = $HUD/Root/TopBar/ComboLabel as Label
@onready var _slow_label: Label = $HUD/Root/SlowMoLabel as Label
@onready var _banner_label: Label = $HUD/Root/BannerLabel as Label
@onready var _hint_label: Label = $HUD/Root/HintLabel as Label


func _ready() -> void:
	_rng.randomize()
	if _flight_motor != null and _flight_motor.config == null:
		_flight_motor.config = load(PLAYER_FLIGHT_PATH) as FlightConfig
	_ensure_camera_and_backdrop()
	_attach_optional_systems()
	_attach_overlays()
	if _hint_label != null and DisplayServer.is_touchscreen_available():
		_hint_label.visible = false
	_best_score = _load_saved_best_score()
	restart_trip()


func _ensure_camera_and_backdrop() -> void:
	if _arena_camera == null:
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
	_scenery_backdrop.configure_custom(&"night", Color(0.02, 0.03, 0.11), Color(0.06, 0.10, 0.25), true, false)


func _input(event: InputEvent) -> void:
	if _hint_label != null and _hint_label.visible and (event is InputEventScreenTouch or event is InputEventScreenDrag):
		_hint_label.visible = false


func _exit_tree() -> void:
	_restore_runtime_state()
	if _flap_tween != null and _flap_tween.is_valid():
		_flap_tween.kill()


func _restore_runtime_state() -> void:
	Engine.time_scale = 1.0
	if is_inside_tree() and get_tree() != null:
		get_tree().paused = false


func _attach_overlays() -> void:
	_pause_overlay = PAUSE_OVERLAY_SCENE.instantiate() as PauseOverlay
	if _pause_overlay != null:
		_pause_overlay.name = "PauseOverlay"
		add_child(_pause_overlay)
		_pause_overlay.restart_requested.connect(restart_trip)
		_pause_overlay.title_requested.connect(_go_to_title)

	_game_over_overlay = GAME_OVER_OVERLAY_SCENE.instantiate() as GameOverOverlay
	if _game_over_overlay != null:
		_game_over_overlay.name = "GameOverOverlay"
		add_child(_game_over_overlay)
		_game_over_overlay.play_again_requested.connect(restart_trip)
		_game_over_overlay.title_requested.connect(_go_to_title)

	_touch_controls = TOUCH_CONTROLS_SCENE.instantiate() as TouchControls
	if _touch_controls != null:
		_touch_controls.name = "TouchControls"
		add_child(_touch_controls)
		if _pause_overlay != null:
			_touch_controls.pause_pressed.connect(_pause_overlay.toggle_pause)


func _go_to_title() -> void:
	_restore_runtime_state()
	if is_inside_tree() and get_tree() != null and ResourceLoader.exists(TITLE_SCREEN_SCENE):
		get_tree().change_scene_to_file(TITLE_SCREEN_SCENE)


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
					var shake_target: Node2D = _arena_camera if _arena_camera != null else self
					vfx_node.call("set_shake_target", shake_target)

	if ResourceLoader.exists(SFX_SYNTH_PATH):
		var sfx_script: Script = load(SFX_SYNTH_PATH) as Script
		if sfx_script != null and sfx_script.can_instantiate():
			var sfx_node: Node = sfx_script.new() as Node
			if sfx_node != null:
				sfx_node.name = "SFXSynthesizer"
				add_child(sfx_node)
				_sfx_synth = sfx_node

	if ResourceLoader.exists(BGM_SEQUENCER_PATH):
		var bgm_script: Script = load(BGM_SEQUENCER_PATH) as Script
		if bgm_script != null and bgm_script.can_instantiate():
			var bgm_node: BgmSequencer = bgm_script.new() as BgmSequencer
			if bgm_node != null:
				bgm_node.name = "BgmSequencer"
				add_child(bgm_node)
				_bgm_sequencer = bgm_node


func _load_saved_best_score() -> int:
	if not persist_high_score:
		return _best_score
	if GameManager.save_manager != null:
		return maxi(_best_score, GameManager.save_manager.get_high_score("balloon_trip"))
	if not ResourceLoader.exists(SAVE_MANAGER_PATH):
		return _best_score
	var save_mgr: SaveManager = SaveManager.new()
	return maxi(_best_score, save_mgr.get_high_score("balloon_trip"))


func _save_best_score(final_score: int) -> Dictionary:
	var prev_best: int = _best_score
	if persist_high_score:
		var result: Dictionary = GameManager.submit_high_score("balloon_trip", final_score)
		var persisted_high: int = int(result.get("high_score", final_score))
		var is_new: bool = bool(result.get("is_new_high", false))
		_best_score = maxi(_best_score, persisted_high)
		return {
			"high_score": _best_score,
			"is_new_high": is_new,
		}
	var local_is_new: bool = final_score > prev_best
	_best_score = maxi(_best_score, final_score)
	return {
		"high_score": _best_score,
		"is_new_high": local_is_new,
	}


func restart_trip() -> void:
	_restore_runtime_state()
	if _pause_overlay != null:
		_pause_overlay.allow_input_toggle = true
		if _pause_overlay.is_paused():
			_pause_overlay.close_pause()
	if _game_over_overlay != null:
		_game_over_overlay.hide_overlay()
	if _touch_controls != null:
		_touch_controls.set_gameplay_blocked(false)
	_score = 0
	_distance_px = 0.0
	_distance_m = 0
	_combo = 0
	_balloons = 2
	_run_over = false
	_invuln_timer = 0.0
	_slow_timer = 0.0
	_slow_factor = 0.55
	_scroll_offset = 0.0
	_next_spawn_x = 340.0

	if _scenery_backdrop != null:
		_scenery_backdrop.set_scroll_offset(0.0)
		_scenery_backdrop.set_slow_mo_tint(false)
	if _bgm_sequencer != null:
		_bgm_sequencer.play_theme(BgmSequencer.THEME_BALLOON_TRIP)
		_bgm_sequencer.set_tension_mode(false)

	_sparks.clear()
	_bonus_balloons.clear()
	_bubbles.clear()
	_popups.clear()
	_bursts.clear()

	if _runner != null:
		_runner.position = PLAYER_START_POS
		_runner.velocity = Vector2.ZERO
	if _flight_motor != null:
		_flight_motor.reset_cooldown()
	if _visual != null:
		_visual.player_index = 1
		_visual.balloon_count = 2
		_visual.facing_dir = 1.0
		_visual.velocity = Vector2.ZERO
		_visual.is_invulnerable = false
		_visual.flap_timer = 0.0
		_visual.victory_timer = 0.0
		_visual.scale = Vector2.ONE
		_visual.update_expression()

	if _banner_label != null:
		_banner_label.visible = false
	if _slow_label != null:
		_slow_label.visible = false

	# Pre-seed upcoming columns so gameplay starts immediately with collectibles and hazards
	while _next_spawn_x <= VIEWPORT_WIDTH + 96.0:
		_spawn_next_column()

	_update_hud()
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart_game"):
		restart_trip()


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_update_visual_effects(delta)

	if _run_over:
		if _scenery_backdrop != null:
			_scenery_backdrop.set_slow_mo_tint(false)
		queue_redraw()
		return

	if _invuln_timer > 0.0:
		_invuln_timer = maxf(0.0, _invuln_timer - delta)
		if _visual != null:
			_visual.is_invulnerable = _invuln_timer > 0.0

	if _slow_timer > 0.0:
		_slow_timer = maxf(0.0, _slow_timer - delta)

	var scroll_speed: float = get_scroll_speed()
	var dx: float = scroll_speed * delta
	_distance_px += dx
	_distance_m = int(_distance_px / PIXELS_PER_METER)
	_scroll_offset += dx

	if _scenery_backdrop != null:
		_scenery_backdrop.set_scroll_offset(_scroll_offset)
		_scenery_backdrop.set_slow_mo_tint(_slow_timer > 0.0 and not _run_over)

	_step_runner(delta)
	_step_world_objects(delta, dx)

	_next_spawn_x -= dx
	while _next_spawn_x <= VIEWPORT_WIDTH + 72.0:
		_spawn_next_column()

	if _runner != null and _runner.position.y >= WATER_SURFACE_Y - 10.0:
		EventBus.hazard_triggered.emit(&"water_splash", _runner, _runner.global_position)
		_balloons = 0
		if _visual != null:
			_visual.balloon_count = 0
		_finish_trip("water")
		return

	_update_hud()
	queue_redraw()


func _step_runner(delta: float) -> void:
	if _runner == null or _flight_motor == null:
		return

	var input_x: float = Input.get_axis("p1_left", "p1_right")
	var flap_pressed: bool = Input.is_action_pressed("p1_flap")

	if _visual != null and absf(input_x) > 0.05:
		_visual.facing_dir = signf(input_x)

	_runner.velocity = _flight_motor.step_with_cooldown(
		_runner.velocity,
		input_x,
		flap_pressed,
		false,
		_balloons,
		delta
	)

	if _flight_motor.did_flap_this_step:
		_play_flap_squash()
		if EventBus.has_signal("entity_flapped"):
			EventBus.emit_signal("entity_flapped", _runner, _runner.global_position)

	_runner.move_and_slide()
	_runner.position.x = clampf(_runner.position.x, RUNNER_MIN_X, RUNNER_MAX_X)
	if _runner.position.y < RUNNER_MIN_Y:
		_runner.position.y = RUNNER_MIN_Y
		_runner.velocity.y = maxf(0.0, _runner.velocity.y)

	if _visual != null:
		_visual.velocity = _runner.velocity
		_visual.balloon_count = _balloons


func _step_world_objects(_delta: float, dx: float) -> void:
	var runner_pos: Vector2 = _runner.position if _runner != null else PLAYER_START_POS

	# 1. Sparks
	var s_idx: int = _sparks.size() - 1
	while s_idx >= 0:
		var spark: Dictionary = _sparks[s_idx]
		var sx: float = float(spark["x"]) - dx
		spark["x"] = sx
		var base_y: float = float(spark["base_y"])
		var sy: float = base_y
		if bool(spark.get("oscillating", false)):
			var amp: float = float(spark.get("osc_amp", 0.0))
			var spd: float = float(spark.get("osc_speed", 0.0))
			var phase: float = float(spark.get("phase", 0.0))
			sy = base_y + sin(_anim_time * spd + phase) * amp
		spark["y"] = sy

		if sx < -36.0:
			_sparks.remove_at(s_idx)
		elif not _run_over and _invuln_timer <= 0.0:
			var radius: float = float(spark.get("radius", TripSpawner.SPARK_RADIUS))
			var dist: float = runner_pos.distance_to(Vector2(sx, sy))
			if dist <= radius + SPARK_HIT_PADDING:
				apply_spark_hit()
		s_idx -= 1

	# 2. Bonus balloons
	var b_idx: int = _bonus_balloons.size() - 1
	while b_idx >= 0:
		var balloon: Dictionary = _bonus_balloons[b_idx]
		var bx: float = float(balloon["x"]) - dx
		balloon["x"] = bx
		var by: float = float(balloon["base_y"]) + sin(_anim_time * 3.4 + float(balloon["phase"])) * float(balloon.get("bob_amp", 3.5))
		balloon["y"] = by

		if bool(balloon.get("collected", false)):
			_bonus_balloons.remove_at(b_idx)
		elif bx < -24.0:
			# Missing a bonus balloon resets the combo streak
			_combo = 0
			_bonus_balloons.remove_at(b_idx)
		elif not _run_over:
			var b_rad: float = float(balloon.get("radius", TripSpawner.BALLOON_RADIUS))
			if runner_pos.distance_to(Vector2(bx, by)) <= b_rad + BALLOON_COLLECT_PADDING:
				collect_bonus_balloon(b_idx)
				_bonus_balloons.remove_at(b_idx)
		b_idx -= 1

	# 3. Slow-mo / bonus bubbles
	var bub_idx: int = _bubbles.size() - 1
	while bub_idx >= 0:
		var bubble: Dictionary = _bubbles[bub_idx]
		var ux: float = float(bubble["x"]) - dx
		bubble["x"] = ux
		var uy: float = float(bubble["base_y"]) + sin(_anim_time * 2.8 + float(bubble["phase"])) * 5.0
		bubble["y"] = uy

		if bool(bubble.get("collected", false)) or ux < -28.0:
			_bubbles.remove_at(bub_idx)
		elif not _run_over:
			var u_rad: float = float(bubble.get("radius", TripSpawner.BUBBLE_RADIUS))
			if runner_pos.distance_to(Vector2(ux, uy)) <= u_rad + BUBBLE_COLLECT_PADDING:
				collect_bubble(bub_idx)
				_bubbles.remove_at(bub_idx)
		bub_idx -= 1


func _spawn_next_column() -> void:
	var difficulty: float = clampf(float(_distance_m) / 320.0, 0.0, 1.0)
	var pattern: Dictionary = _spawner.generate_pattern(_next_spawn_x, difficulty, _rng)

	var new_sparks: Array = pattern.get("sparks", []) as Array
	for item: Variant in new_sparks:
		if item is Dictionary:
			_sparks.append(item as Dictionary)

	var new_balloons: Array = pattern.get("balloons", []) as Array
	for item: Variant in new_balloons:
		if item is Dictionary:
			_bonus_balloons.append(item as Dictionary)

	var new_bubble: Dictionary = pattern.get("bubble", {}) as Dictionary
	if not new_bubble.is_empty():
		_bubbles.append(new_bubble)

	var spacing: float = lerpf(COLUMN_SPACING_MAX, COLUMN_SPACING_MIN, difficulty)
	_next_spawn_x += spacing


func apply_spark_hit() -> void:
	if _run_over:
		return
	_balloons = maxi(0, _balloons - 1)
	if _visual != null:
		_visual.balloon_count = _balloons

	var hit_node: Node = _runner if _runner != null else self
	EventBus.balloon_popped.emit(hit_node, null, _balloons)

	if _balloons <= 0:
		_finish_trip("sparks")
	else:
		if _balloons == 1 and _bgm_sequencer != null:
			_bgm_sequencer.set_tension_mode(true)
		_invuln_timer = invulnerability_duration
		if _visual != null:
			_visual.is_invulnerable = true
		if _runner != null:
			_runner.velocity = Vector2(-48.0, -72.0)
	_update_hud()
	queue_redraw()


func collect_bonus_balloon(index: int = 0) -> bool:
	if _run_over or index < 0 or index >= _bonus_balloons.size():
		return false
	var balloon: Dictionary = _bonus_balloons[index]
	if bool(balloon.get("collected", false)):
		return false
	balloon["collected"] = true

	var points: int = 100 + _combo * 50
	_score += points
	_combo += 1
	_best_score = maxi(_best_score, _score)

	var pos: Vector2 = Vector2(float(balloon["x"]), float(balloon["y"]))
	var col: Color = balloon.get("color", Color(1.0, 0.8, 0.25)) as Color
	var text: String = "+%d" % points if _combo < 2 else "+%d x%d" % [points, _combo]
	_spawn_popup(pos, text, Color(1.0, 0.94, 0.42))
	_spawn_burst(pos, col, 8)
	if _visual != null:
		_visual.trigger_victory(0.35)
	if _sfx_synth != null and _sfx_synth.has_method("play_sfx"):
		_sfx_synth.call("play_sfx", SFXSynthesizer.SOUND_POP)

	_update_hud()
	queue_redraw()
	return true


func collect_bubble(index: int = 0) -> bool:
	if _run_over or index < 0 or index >= _bubbles.size():
		return false
	var bubble: Dictionary = _bubbles[index]
	if bool(bubble.get("collected", false)):
		return false
	bubble["collected"] = true

	_slow_timer = float(bubble.get("slow_duration", TripSpawner.BUBBLE_SLOW_DURATION))
	_slow_factor = float(bubble.get("slow_factor", TripSpawner.BUBBLE_SLOW_FACTOR))
	var bonus_pts: int = int(bubble.get("bonus_points", TripSpawner.BUBBLE_BONUS_POINTS))
	_score += bonus_pts
	_best_score = maxi(_best_score, _score)

	var pos: Vector2 = Vector2(float(bubble["x"]), float(bubble["y"]))
	_spawn_popup(pos, "+%d SLOW!" % bonus_pts, Color(0.50, 0.96, 1.0))
	_spawn_burst(pos, Color(0.55, 0.94, 1.0), 10)
	if _sfx_synth != null and _sfx_synth.has_method("play_sfx"):
		_sfx_synth.call("play_sfx", SFXSynthesizer.SOUND_BOUNCE)

	_update_hud()
	queue_redraw()
	return true


func _finish_trip(_cause: String) -> void:
	if _run_over:
		return
	_run_over = true
	_invuln_timer = 0.0
	if _visual != null:
		_visual.is_invulnerable = false
		_visual.balloon_count = _balloons

	# Guarantee hitstop and pause never leak when finishing the run
	_restore_runtime_state()
	if _pause_overlay != null:
		_pause_overlay.allow_input_toggle = false
		if _pause_overlay.is_paused():
			_pause_overlay.close_pause()
	if _touch_controls != null:
		_touch_controls.set_gameplay_blocked(true)
	var score_result: Dictionary = _save_best_score(_score)
	_update_hud()

	if _banner_label != null:
		_banner_label.text = "TRIP OVER - %06d PTS (%dm)\nPRESS R TO RETRY" % [_score, _distance_m]
		_banner_label.visible = true

	if _game_over_overlay != null:
		_game_over_overlay.show_game_over(
			_score,
			int(score_result.get("high_score", _best_score)),
			bool(score_result.get("is_new_high", false))
		)

	trip_finished.emit(_score, _distance_m)
	EventBus.game_over.emit(_score)
	if EventBus.has_signal("game_over_triggered"):
		EventBus.emit_signal("game_over_triggered", _score)
	_restore_runtime_state()


func get_score() -> int:
	return _score


func get_balloons() -> int:
	return _balloons


func is_run_over() -> bool:
	return _run_over


func get_combo() -> int:
	return _combo


func get_distance_m() -> int:
	return _distance_m


func get_rank_text() -> String:
	if _score >= 10000:
		return "S+"
	if _score >= 5000:
		return "S"
	if _score >= 2500:
		return "A"
	if _score >= 1000:
		return "B"
	return "C"


func get_scroll_speed() -> float:
	var raw_speed: float = minf(max_scroll_speed, base_scroll_speed + float(_distance_m) * 0.22)
	if _slow_timer > 0.0:
		return raw_speed * _slow_factor
	return raw_speed


func get_sparks() -> Array[Dictionary]:
	return _sparks


func get_bonus_balloons() -> Array[Dictionary]:
	return _bonus_balloons


func get_bubbles() -> Array[Dictionary]:
	return _bubbles


func get_pause_overlay() -> PauseOverlay:
	return _pause_overlay


func get_game_over_overlay() -> GameOverOverlay:
	return _game_over_overlay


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
		var angle: float = (TAU * float(i) / float(count)) + _rng.randf_range(-0.2, 0.2)
		var speed: float = _rng.randf_range(44.0, 112.0)
		_bursts.append({
			"pos": origin,
			"vel": Vector2.from_angle(angle) * speed,
			"color": color,
			"size": _rng.randf_range(2.2, 4.0),
			"age": 0.0,
			"lifetime": _rng.randf_range(0.24, 0.42),
		})


func _update_visual_effects(delta: float) -> void:
	var p_idx: int = _popups.size() - 1
	while p_idx >= 0:
		var pop: Dictionary = _popups[p_idx]
		var age: float = float(pop["age"]) + delta
		pop["age"] = age
		var pos: Vector2 = pop["pos"] as Vector2
		pop["pos"] = pos + Vector2(0.0, -28.0 * delta)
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
		vel.y += 180.0 * delta
		part["vel"] = vel
		part["pos"] = pos + vel * delta
		if age >= float(part["lifetime"]):
			_bursts.remove_at(b_idx)
		b_idx -= 1


func _play_flap_squash() -> void:
	if _visual == null:
		return
	_visual.trigger_flap(0.16)
	if _flap_tween != null and _flap_tween.is_valid():
		_flap_tween.kill()
	_visual.scale = Vector2(1.16, 0.85)
	_flap_tween = create_tween()
	_flap_tween.tween_property(_visual, "scale", Vector2.ONE, 0.12)


func _update_hud() -> void:
	if _score_label != null:
		_score_label.text = "SCORE: %06d" % _score
	if _dist_label != null:
		_dist_label.text = "DIST: %03dm" % _distance_m
	if _rank_label != null:
		_rank_label.text = "RANK: %s" % get_rank_text()
	if _best_label != null:
		_best_label.text = "BEST: %06d" % _best_score
	if _combo_label != null:
		_combo_label.text = "COMBO: x%d" % _combo
		_combo_label.modulate = Color(1.0, 0.88, 0.30) if _combo >= 2 else Color(0.88, 0.94, 1.0)
	if _slow_label != null:
		_slow_label.visible = _slow_timer > 0.0 and not _run_over
		if _slow_label.visible:
			_slow_label.text = "SLOW-MO %.1fs" % _slow_timer


func _draw() -> void:
	# 1. Bonus balloons (glossy via BalloonVisual2D)
	for balloon: Dictionary in _bonus_balloons:
		if bool(balloon.get("collected", false)):
			continue
		var pos: Vector2 = Vector2(float(balloon["x"]), float(balloon["y"]))
		var rad: float = float(balloon.get("radius", TripSpawner.BALLOON_RADIUS))
		var col: Color = balloon.get("color", Color(0.98, 0.35, 0.42)) as Color
		var phase: float = float(balloon.get("phase", 0.0))
		BalloonVisual2D.draw_balloon(self, pos + Vector2(0.0, rad + 13.0), pos, rad, col, _anim_time, phase, -1.2)

	# 2. Slow-mo / bonus bubbles
	for bubble: Dictionary in _bubbles:
		if bool(bubble.get("collected", false)):
			continue
		var bpos: Vector2 = Vector2(float(bubble["x"]), float(bubble["y"]))
		var brad: float = float(bubble.get("radius", TripSpawner.BUBBLE_RADIUS))
		var pulse: float = 1.0 + sin(_anim_time * 5.0 + float(bubble["phase"])) * 0.07
		var r: float = brad * pulse
		draw_circle(bpos, r, Color(0.32, 0.88, 1.0, 0.34))
		draw_arc(bpos, r, 0.0, TAU, 20, Color(0.84, 0.98, 1.0, 0.92), 1.6)
		draw_arc(bpos, r * 0.72, 0.4, 2.2, 10, Color(0.92, 0.64, 1.0, 0.55), 1.2)
		draw_circle(bpos + Vector2(-r * 0.34, -r * 0.34), maxf(1.4, r * 0.24), Color(1.0, 1.0, 1.0, 0.90))

	# 3. Electric lightning sparks
	for spark: Dictionary in _sparks:
		var spos: Vector2 = Vector2(float(spark["x"]), float(spark["y"]))
		var srad: float = float(spark.get("radius", TripSpawner.SPARK_RADIUS))
		var phase: float = float(spark.get("phase", 0.0))
		_draw_spark(spos, srad, phase, bool(spark.get("oscillating", false)))

	# 4. Lightweight burst particles and floating popups
	for part: Dictionary in _bursts:
		var t: float = clampf(float(part["age"]) / maxf(0.01, float(part["lifetime"])), 0.0, 1.0)
		var pcol: Color = part["color"] as Color
		pcol.a = 1.0 - t
		var ppos: Vector2 = part["pos"] as Vector2
		draw_circle(ppos, float(part["size"]) * (1.0 - 0.4 * t), pcol)

	var font: Font = ThemeDB.fallback_font
	if font != null:
		for pop: Dictionary in _popups:
			var t: float = clampf(float(pop["age"]) / maxf(0.01, float(pop["lifetime"])), 0.0, 1.0)
			var pcol: Color = pop["color"] as Color
			pcol.a = 1.0 - t
			var ppos: Vector2 = pop["pos"] as Vector2
			draw_string(font, ppos + Vector2(-18.0, 0.0), str(pop["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, pcol)

	# 5. Animated scrolling water extended seamlessly across [-360, 1000]
	draw_rect(Rect2(WATER_VISUAL_MIN_X, WATER_SURFACE_Y, WATER_VISUAL_WIDTH, VIEWPORT_HEIGHT - WATER_SURFACE_Y + 24.0), Color(0.05, 0.22, 0.54, 0.94))
	var wave_pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(69):
		var wx: float = WATER_VISUAL_MIN_X + float(i) * 20.0
		var wy: float = WATER_SURFACE_Y + sin(_anim_time * 4.4 + (wx + _scroll_offset) * 0.045) * 2.5
		wave_pts.append(Vector2(wx, wy))
	draw_polyline(wave_pts, Color(0.36, 0.80, 1.0), 2.4)
	for s: int in range(22):
		var rx: float = WATER_VISUAL_MIN_X + fposmod(float(s) * 64.0 - _scroll_offset * 0.65, WATER_VISUAL_WIDTH)
		var ry: float = WATER_SURFACE_Y + 7.0 + float(s % 3) * 5.0
		draw_rect(Rect2(rx, ry, 18.0, 2.0), Color(0.42, 0.84, 1.0, 0.28))


func _draw_spark(center: Vector2, radius: float, phase: float, oscillating: bool) -> void:
	var halo_col: Color = Color(1.0, 0.48, 0.16, 0.28) if oscillating else Color(0.30, 0.88, 1.0, 0.26)
	var ray_col: Color = Color(1.0, 0.78, 0.22, 0.95) if oscillating else Color(0.55, 0.96, 1.0, 0.95)
	draw_circle(center, radius * 1.45, halo_col)

	var spin: float = _anim_time * (6.5 if oscillating else 4.2) + phase
	var spikes: int = 8
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(spikes * 2):
		var angle: float = spin + float(i) * (PI / float(spikes))
		var r: float = radius * (1.28 if (i % 2 == 0) else 0.48)
		pts.append(center + Vector2.from_angle(angle) * r)
	draw_colored_polygon(pts, ray_col)
	draw_circle(center, radius * 0.45, Color(1.0, 0.99, 0.88, 1.0))
