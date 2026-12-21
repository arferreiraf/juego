class_name ClassicArena
extends Node2D

## Multi-level Classic Arena with procedural atmospheres, dynamic platforms/flippers,
## enemy tier escalation, 1P/2P co-op, StormCloud hazards, Bonus Stage transitions,
## pause/game-over overlays, and optional VFX/SFX system hooks.

const PLAYER_SCENE: PackedScene = preload("res://src/entities/player/player.tscn")
const ENEMY_SCENE: PackedScene = preload("res://src/entities/enemy/enemy.tscn")
const STORM_CLOUD_SCENE: PackedScene = preload("res://src/entities/hazards/storm_cloud.tscn")
const BONUS_STAGE_SCENE: PackedScene = preload("res://src/modes/bonus_stage/bonus_stage.tscn")
const PAUSE_OVERLAY_SCENE: PackedScene = preload("res://src/ui/pause_overlay.tscn")
const GAME_OVER_OVERLAY_SCENE: PackedScene = preload("res://src/ui/game_over_overlay.tscn")
const TOUCH_CONTROLS_SCENE: PackedScene = preload("res://src/ui/touch_controls.tscn")

const TITLE_SCREEN_SCENE: String = "res://src/ui/title_screen.tscn"
const VFX_MANAGER_PATH: String = "res://src/systems/vfx_manager.gd"
const SFX_SYNTH_PATH: String = "res://src/systems/sfx_synthesizer.gd"
const BGM_SEQUENCER_PATH: String = "res://src/systems/bgm_sequencer.gd"

const VIEWPORT_WIDTH: float = 640.0
const VIEWPORT_HEIGHT: float = 360.0
const WATER_SURFACE_Y: float = 336.0
const DEFAULT_PLAYER_SPAWN: Vector2 = Vector2(72.0, 294.0)

@export var storm_cloud_delay_sec: float = 25.0
@export var bonus_stage_entry_delay_sec: float = 1.2

var _player: Player = null
var _players: Array[Player] = []
var _current_wave: int = 1
var _current_level: LevelDefinition = null
var _wave_pending: bool = false
var _wave_token: int = 0
var _dynamic_platforms: Array[StaticBody2D] = []
var _active_flippers: Array[FlipperBumper] = []

var _storm_cloud: StormCloud = null
var _storm_elapsed: float = 0.0
var _storm_spawned_for_wave: bool = false

var _bonus_stage: BonusStage = null
var _in_bonus_stage: bool = false
var _pending_wave_after_bonus: int = 1

var _pause_overlay: PauseOverlay = null
var _game_over_overlay: GameOverOverlay = null
var _touch_controls: TouchControls = null
var _sfx_synth: Node = null
var _bgm_sequencer: BgmSequencer = null

@onready var _arena_camera: ResponsiveArenaCamera = get_node_or_null("ArenaCamera") as ResponsiveArenaCamera
@onready var _scenery_backdrop: SceneryBackdrop2D = get_node_or_null("SceneryBackdrop") as SceneryBackdrop2D
@onready var _platform_visual: PlatformVisual2D = get_node_or_null("PlatformVisual") as PlatformVisual2D
@onready var _platforms_root: Node2D = $Platforms as Node2D
@onready var _flippers_root: Node2D = $Flippers as Node2D
@onready var _entities_root: Node2D = $Entities as Node2D
@onready var _hud: HUD = $HUD as HUD
@onready var _water_zone: WaterZone = $WaterZone as WaterZone


func _ready() -> void:
	# Ensure standalone classic_arena.tscn boot runs cleanly in 1P if mode was left on BALLOON_TRIP
	if GameManager.current_mode == GameManager.GameMode.BALLOON_TRIP:
		GameManager.configure_mode(&"classic_1p", GameManager.friendly_fire_pop)

	_ensure_visual_and_camera_nodes()
	_attach_optional_systems()
	_attach_overlays()
	EventBus.player_died.connect(_on_player_died)
	EventBus.wave_cleared.connect(_on_wave_cleared)
	EventBus.enemy_defeated.connect(_on_enemy_defeated)
	EventBus.game_over.connect(_on_game_over)
	start_new_game()


func _ensure_visual_and_camera_nodes() -> void:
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

	if _platform_visual == null:
		_platform_visual = PlatformVisual2D.new()
		_platform_visual.name = "PlatformVisual"
		_platform_visual.z_index = -5
		add_child(_platform_visual)
	else:
		_platform_visual.z_index = -5


func _exit_tree() -> void:
	if EventBus.player_died.is_connected(_on_player_died):
		EventBus.player_died.disconnect(_on_player_died)
	if EventBus.wave_cleared.is_connected(_on_wave_cleared):
		EventBus.wave_cleared.disconnect(_on_wave_cleared)
	if EventBus.enemy_defeated.is_connected(_on_enemy_defeated):
		EventBus.enemy_defeated.disconnect(_on_enemy_defeated)
	if EventBus.game_over.is_connected(_on_game_over):
		EventBus.game_over.disconnect(_on_game_over)
	_restore_runtime_state()


func _restore_runtime_state() -> void:
	Engine.time_scale = 1.0
	if is_inside_tree() and get_tree() != null:
		get_tree().paused = false


func _attach_optional_systems() -> void:
	if ResourceLoader.exists(VFX_MANAGER_PATH):
		var vfx_script: Script = load(VFX_MANAGER_PATH) as Script
		if vfx_script != null and vfx_script.can_instantiate():
			var vfx_node: Node = vfx_script.new() as Node
			if vfx_node != null:
				vfx_node.name = "VFXManager"
				add_child(vfx_node)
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


func _attach_overlays() -> void:
	_pause_overlay = PAUSE_OVERLAY_SCENE.instantiate() as PauseOverlay
	if _pause_overlay != null:
		_pause_overlay.name = "PauseOverlay"
		add_child(_pause_overlay)
		_pause_overlay.restart_requested.connect(start_new_game)
		_pause_overlay.title_requested.connect(_go_to_title)

	_game_over_overlay = GAME_OVER_OVERLAY_SCENE.instantiate() as GameOverOverlay
	if _game_over_overlay != null:
		_game_over_overlay.name = "GameOverOverlay"
		add_child(_game_over_overlay)
		_game_over_overlay.play_again_requested.connect(start_new_game)
		_game_over_overlay.title_requested.connect(_go_to_title)

	_touch_controls = TOUCH_CONTROLS_SCENE.instantiate() as TouchControls
	if _touch_controls != null:
		_touch_controls.name = "TouchControls"
		add_child(_touch_controls)
		if _pause_overlay != null:
			_touch_controls.pause_pressed.connect(_pause_overlay.toggle_pause)


func _process(delta: float) -> void:
	if _in_bonus_stage:
		return

	if not GameManager.is_game_over and not _wave_pending and not _storm_spawned_for_wave and storm_cloud_delay_sec > 0.0:
		_storm_elapsed += delta
		if _storm_elapsed >= storm_cloud_delay_sec:
			spawn_storm_cloud_now()


func start_new_game() -> void:
	_restore_runtime_state()
	_cleanup_bonus_stage()
	_clear_storm_hazards()

	if _pause_overlay != null:
		_pause_overlay.allow_input_toggle = true
		if _pause_overlay.is_paused():
			_pause_overlay.close_pause()
	if _game_over_overlay != null:
		_game_over_overlay.hide_overlay()
	if _touch_controls != null:
		_touch_controls.set_gameplay_blocked(false)

	_wave_pending = false
	_wave_token += 1
	_clear_entities()
	GameManager.reset_game()
	_current_level = LevelCatalog.get_level_for_wave(1)
	if _scenery_backdrop != null:
		_scenery_backdrop.configure_from_level(_current_level)
	if _bgm_sequencer != null:
		_bgm_sequencer.play_theme(BgmSequencer.THEME_CLASSIC)
	_hud.set_level_name(_current_level.level_name)
	_hud.refresh_from_manager()
	_spawn_players()
	_spawn_wave(1)


func load_wave_for_test(wave_num: int) -> void:
	_wave_pending = false
	_wave_token += 1
	_spawn_wave(wave_num)


func spawn_storm_cloud_now() -> StormCloud:
	if is_instance_valid(_storm_cloud):
		return _storm_cloud
	var cloud: StormCloud = STORM_CLOUD_SCENE.instantiate() as StormCloud
	if cloud == null:
		return null
	cloud.name = "StormCloud"
	cloud.position = Vector2(VIEWPORT_WIDTH * 0.5, 62.0)
	cloud.spark_container = _entities_root
	add_child(cloud)
	_storm_cloud = cloud
	_storm_spawned_for_wave = true
	if _bgm_sequencer != null:
		_bgm_sequencer.set_tension_mode(true)
	return cloud


func trigger_bonus_stage_for_test(next_wave: int) -> BonusStage:
	_wave_pending = true
	_wave_token += 1
	return _enter_bonus_stage(next_wave)


func _clear_storm_hazards() -> void:
	if is_instance_valid(_storm_cloud):
		if _storm_cloud.get_parent() != null:
			_storm_cloud.get_parent().remove_child(_storm_cloud)
		_storm_cloud.queue_free()
	_storm_cloud = null
	_storm_elapsed = 0.0
	_storm_spawned_for_wave = false

	var containers: Array[Node] = [self, _entities_root]
	for container: Node in containers:
		if container == null:
			continue
		var children: Array[Node] = container.get_children()
		for child: Node in children:
			if child is LightningSpark:
				container.remove_child(child)
				child.queue_free()


func _clear_entities() -> void:
	var children: Array[Node] = _entities_root.get_children()
	for child: Node in children:
		_entities_root.remove_child(child)
		child.queue_free()
	_player = null
	_players.clear()


func _clear_enemies() -> void:
	var children: Array[Node] = _entities_root.get_children()
	for child: Node in children:
		if child.is_in_group("enemies"):
			_entities_root.remove_child(child)
			child.queue_free()


func _get_player_spawn_position(player_id: int) -> Vector2:
	var base_spawn: Vector2 = _current_level.player_spawn if _current_level != null else DEFAULT_PLAYER_SPAWN
	if player_id == 2:
		return Vector2(VIEWPORT_WIDTH - base_spawn.x, base_spawn.y)
	return base_spawn


func _spawn_players() -> void:
	_players.clear()
	_player = _spawn_single_player(1, _get_player_spawn_position(1))
	if GameManager.is_two_player_mode():
		_spawn_single_player(2, _get_player_spawn_position(2))


func _spawn_single_player(p_id: int, spawn_pos: Vector2) -> Player:
	var p: Player = PLAYER_SCENE.instantiate() as Player
	p.name = "Player%d" % p_id
	p.player_id = p_id
	p.friendly_fire_pop = GameManager.friendly_fire_pop
	p.add_to_group("players")
	_entities_root.add_child(p)
	p.reset_for_spawn(spawn_pos, true)
	_players.append(p)
	return p


func _rebuild_level_geometry(level: LevelDefinition) -> void:
	# Remove previous dynamic platforms while keeping Ceiling intact
	var plat_children: Array[Node] = _platforms_root.get_children()
	for child: Node in plat_children:
		if child.name == "Ceiling":
			continue
		_platforms_root.remove_child(child)
		child.queue_free()
	_dynamic_platforms.clear()

	# Remove previous flippers
	var flip_children: Array[Node] = _flippers_root.get_children()
	for child: Node in flip_children:
		_flippers_root.remove_child(child)
		child.queue_free()
	_active_flippers.clear()

	# Build StaticBody2D platforms (Layer 1, Mask 0)
	for i: int in range(level.platforms.size()):
		var rect: Rect2 = level.platforms[i]
		var body: StaticBody2D = StaticBody2D.new()
		body.name = "Platform_%d" % i
		body.position = rect.position + rect.size * 0.5
		body.collision_layer = 1
		body.collision_mask = 0

		var shape_node: CollisionShape2D = CollisionShape2D.new()
		shape_node.name = "CollisionShape2D"
		var box: RectangleShape2D = RectangleShape2D.new()
		box.size = rect.size
		shape_node.shape = box
		body.add_child(shape_node)

		_platforms_root.add_child(body)
		_dynamic_platforms.append(body)

	# Build spinning FlipperBumpers
	for j: int in range(level.flipper_positions.size()):
		var flipper: FlipperBumper = FlipperBumper.new()
		flipper.name = "FlipperBumper_%d" % j
		flipper.position = level.flipper_positions[j]
		_flippers_root.add_child(flipper)
		_active_flippers.append(flipper)

	if _platform_visual != null:
		_platform_visual.configure_platforms(
			level.platforms,
			level.platform_body_color,
			level.platform_top_color,
			level.atmosphere_theme
		)


func _spawn_wave(wave_num: int) -> void:
	_wave_pending = false
	_current_wave = maxi(1, wave_num)
	_current_level = LevelCatalog.get_level_for_wave(_current_wave)

	_clear_storm_hazards()
	_clear_enemies()
	_rebuild_level_geometry(_current_level)
	if _scenery_backdrop != null:
		_scenery_backdrop.configure_from_level(_current_level)
	if _bgm_sequencer != null:
		_bgm_sequencer.set_tension_mode(false)
	if _sfx_synth != null and _sfx_synth.has_method("play_sfx"):
		_sfx_synth.call("play_sfx", SFXSynthesizer.SOUND_WAVE_START)

	for p: Player in _players:
		if not is_instance_valid(p):
			continue
		var player_has_lives: bool = true
		if GameManager.is_two_player_mode():
			player_has_lives = (GameManager.lives_p2 > 0) if p.player_id == 2 else (GameManager.lives_p1 > 0)
		else:
			player_has_lives = GameManager.lives > 0
		if not p.is_dead or player_has_lives:
			p.reset_for_spawn(_get_player_spawn_position(p.player_id), true)

	var spawns: Array[Vector2] = LevelCatalog.get_wave_enemy_spawns(_current_wave)
	var tiers: Array[int] = LevelCatalog.get_wave_enemy_tiers(_current_wave)

	GameManager.start_wave(_current_wave, spawns.size())
	_hud.set_level_name(_current_level.level_name)
	_hud.refresh_from_manager()
	_hud.show_banner("WAVE %d - %s" % [_current_wave, _current_level.level_name], 1.6)

	for i: int in range(spawns.size()):
		var tier_id: int = tiers[i] if i < tiers.size() else 1
		var tier_cfg: FlightConfig = LevelCatalog.get_tier_config(tier_id)
		var enemy: Enemy = ENEMY_SCENE.instantiate() as Enemy
		enemy.position = spawns[i]
		enemy.flight_config = tier_cfg
		if enemy.has_method("configure_tier"):
			enemy.call("configure_tier", tier_id, tier_cfg)
		enemy.add_to_group("enemies")
		_entities_root.add_child(enemy)


func _enter_bonus_stage(next_wave: int) -> BonusStage:
	_restore_runtime_state()
	_cleanup_bonus_stage()
	_clear_storm_hazards()
	_clear_enemies()

	_in_bonus_stage = true
	_pending_wave_after_bonus = maxi(1, next_wave)
	_set_arena_gameplay_active(false)
	if _bgm_sequencer != null:
		_bgm_sequencer.play_theme(BgmSequencer.THEME_BONUS_STAGE)

	var stage: BonusStage = BONUS_STAGE_SCENE.instantiate() as BonusStage
	stage.name = "BonusStage"
	stage.setup_mode(GameManager.is_two_player_mode())
	stage.bonus_stage_finished.connect(_on_bonus_stage_finished)
	add_child(stage)
	_bonus_stage = stage
	return stage


func _on_bonus_stage_finished(bonus_score: int, _perfect: bool) -> void:
	if not _in_bonus_stage:
		return
	_restore_runtime_state()
	if bonus_score > 0:
		GameManager.add_score(bonus_score)
	var next_wave: int = _pending_wave_after_bonus
	_cleanup_bonus_stage()
	if _bgm_sequencer != null:
		_bgm_sequencer.play_theme(BgmSequencer.THEME_CLASSIC)
	if is_inside_tree() and not GameManager.is_game_over:
		_spawn_wave(next_wave)


func _cleanup_bonus_stage() -> void:
	if is_instance_valid(_bonus_stage):
		if _bonus_stage.bonus_stage_finished.is_connected(_on_bonus_stage_finished):
			_bonus_stage.bonus_stage_finished.disconnect(_on_bonus_stage_finished)
		if _bonus_stage.get_parent() != null:
			_bonus_stage.get_parent().remove_child(_bonus_stage)
		_bonus_stage.queue_free()
	_bonus_stage = null
	_in_bonus_stage = false
	_set_arena_gameplay_active(true)


func _set_arena_gameplay_active(active: bool) -> void:
	var mode: Node.ProcessMode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	if _scenery_backdrop != null:
		_scenery_backdrop.visible = active
		_scenery_backdrop.process_mode = mode
	if _platform_visual != null:
		_platform_visual.visible = active
	if _platforms_root != null:
		_platforms_root.visible = active
		_platforms_root.process_mode = mode
	if _flippers_root != null:
		_flippers_root.visible = active
		_flippers_root.process_mode = mode
	if _water_zone != null:
		_water_zone.visible = active
		_water_zone.process_mode = mode
	if _entities_root != null:
		_entities_root.visible = active
		_entities_root.process_mode = mode
	if _hud != null:
		_hud.visible = active


func _go_to_title() -> void:
	_restore_runtime_state()
	_cleanup_bonus_stage()
	if is_inside_tree() and get_tree() != null and ResourceLoader.exists(TITLE_SCREEN_SCENE):
		get_tree().change_scene_to_file(TITLE_SCREEN_SCENE)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart_game"):
		start_new_game()


func _on_player_died(player_node: Node, _cause: String) -> void:
	if _in_bonus_stage:
		return

	var dying_player: Player = player_node as Player
	if dying_player != null:
		if GameManager.consume_life_for_player(dying_player.player_id):
			var token_snapshot: int = _wave_token
			var respawn_id: int = dying_player.player_id
			var t: SceneTreeTimer = get_tree().create_timer(1.0)
			t.timeout.connect(func() -> void:
				if is_instance_valid(dying_player) and token_snapshot == _wave_token and not GameManager.is_game_over and not _in_bonus_stage:
					dying_player.reset_for_spawn(_get_player_spawn_position(respawn_id), true)
			)
	else:
		if GameManager.consume_player_life():
			var token_snapshot: int = _wave_token
			var t: SceneTreeTimer = get_tree().create_timer(1.0)
			t.timeout.connect(func() -> void:
				if is_instance_valid(_player) and token_snapshot == _wave_token and not GameManager.is_game_over and not _in_bonus_stage:
					_player.reset_for_spawn(_get_player_spawn_position(1), true)
			)


func _on_wave_cleared(wave_number: int) -> void:
	if _wave_pending or GameManager.is_game_over or _in_bonus_stage:
		return
	_wave_pending = true
	var token_snapshot: int = _wave_token
	if GameManager.should_trigger_bonus_stage(wave_number):
		_hud.show_banner("WAVE %d CLEAR! BONUS STAGE!" % wave_number, bonus_stage_entry_delay_sec)
		var bt: SceneTreeTimer = get_tree().create_timer(bonus_stage_entry_delay_sec)
		bt.timeout.connect(func() -> void:
			if is_inside_tree() and token_snapshot == _wave_token and not GameManager.is_game_over:
				_enter_bonus_stage(wave_number + 1)
		)
	else:
		var t: SceneTreeTimer = get_tree().create_timer(1.6)
		t.timeout.connect(func() -> void:
			if is_inside_tree() and token_snapshot == _wave_token and not GameManager.is_game_over:
				_spawn_wave(wave_number + 1)
		)


func _on_game_over(final_score: int) -> void:
	_clear_storm_hazards()
	_restore_runtime_state()
	if _pause_overlay != null:
		_pause_overlay.allow_input_toggle = false
		if _pause_overlay.is_paused():
			_pause_overlay.close_pause()
	if _touch_controls != null:
		_touch_controls.set_gameplay_blocked(true)
	var score_result: Dictionary = GameManager.submit_high_score("", final_score)
	if _game_over_overlay != null:
		_game_over_overlay.show_game_over(
			final_score,
			int(score_result.get("high_score", final_score)),
			bool(score_result.get("is_new_high", false))
		)


func _on_enemy_defeated(enemy: Node, _attacker: Node, points: int) -> void:
	if not (enemy is Node2D):
		return
	var e2d: Node2D = enemy as Node2D
	var popup: Label = Label.new()
	popup.text = "+%d" % points
	popup.position = e2d.global_position + Vector2(-14.0, -24.0)
	add_child(popup)
	var tw: Tween = create_tween()
	tw.tween_property(popup, "position:y", popup.position.y - 22.0, 0.7)
	tw.parallel().tween_property(popup, "modulate:a", 0.0, 0.7)
	tw.tween_callback(popup.queue_free)


func get_water_zone() -> WaterZone:
	return _water_zone


func get_arena_camera() -> ResponsiveArenaCamera:
	return _arena_camera


func get_scenery_backdrop() -> SceneryBackdrop2D:
	return _scenery_backdrop


func get_platform_visual() -> PlatformVisual2D:
	return _platform_visual


func get_bgm_sequencer() -> BgmSequencer:
	return _bgm_sequencer


func get_current_level() -> LevelDefinition:
	return _current_level


func get_current_wave() -> int:
	return _current_wave


func get_dynamic_platforms() -> Array[StaticBody2D]:
	return _dynamic_platforms


func get_active_flippers() -> Array[FlipperBumper]:
	return _active_flippers


func get_hud() -> HUD:
	return _hud


func get_players() -> Array[Player]:
	return _players


func get_storm_cloud() -> StormCloud:
	return _storm_cloud


func get_bonus_stage() -> BonusStage:
	return _bonus_stage


func is_in_bonus_stage() -> bool:
	return _in_bonus_stage


func get_pause_overlay() -> PauseOverlay:
	return _pause_overlay


func get_game_over_overlay() -> GameOverOverlay:
	return _game_over_overlay
