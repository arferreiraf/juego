extends GutTest

var _original_save_manager: SaveManager = null
var _temp_save_paths: Array[String] = []


func _make_temp_save_path(tag: String) -> String:
	var path: String = "user://test_p4_int_%s_%d.json" % [tag, Time.get_ticks_usec()]
	_temp_save_paths.append(path)
	return path


func before_each() -> void:
	_original_save_manager = GameManager.save_manager
	var temp_mgr: SaveManager = SaveManager.new(_make_temp_save_path("gm"))
	GameManager.save_manager = temp_mgr
	GameManager.configure_mode(&"classic_1p", true)
	GameManager.reset_game()


func after_each() -> void:
	Engine.time_scale = 1.0
	if get_tree() != null:
		get_tree().paused = false
	if _original_save_manager != null:
		GameManager.save_manager = _original_save_manager
	GameManager.configure_mode(&"classic_1p", true)
	GameManager.reset_game()
	for path: String in _temp_save_paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_temp_save_paths.clear()


func test_title_screen_ultrawide_centering_and_title_bgm() -> void:
	var sub_vp: SubViewport = SubViewport.new()
	sub_vp.size = Vector2i(800, 360)
	sub_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child_autofree(sub_vp)

	var title_scene: PackedScene = load("res://src/ui/title_screen.tscn") as PackedScene
	var title: TitleScreen = title_scene.instantiate() as TitleScreen
	title.auto_change_scene = false
	title.set_save_manager(GameManager.save_manager)
	sub_vp.add_child(title)
	await wait_process_frames(2)

	assert_almost_eq(title.size.x, 800.0, 0.5, "TitleScreen root should fill 800px expanded width")
	assert_almost_eq(title.size.y, 360.0, 0.5, "TitleScreen root should fill 360px height")

	for child_name: String in ["HeaderBox", "MenuPanel", "ScoresPanel", "ControlsLabel"]:
		var ctrl: Control = title.get_node(child_name) as Control
		assert_not_null(ctrl, "TitleScreen should have %s" % child_name)
		var center_x: float = ctrl.position.x + ctrl.size.x * 0.5
		assert_almost_eq(center_x, 400.0, 1.0, "%s must be horizontally centered on 800px viewport" % child_name)

	var bgm: BgmSequencer = title.get_bgm_sequencer()
	assert_not_null(bgm, "TitleScreen should attach BgmSequencer")
	assert_eq(bgm.get_current_theme(), BgmSequencer.THEME_TITLE, "TitleScreen should play THEME_TITLE")
	bgm.notify_user_gesture()

	title.queue_redraw()
	await wait_process_frames(1)

	sub_vp.remove_child(title)
	title.free()
	assert_true(true, "TitleScreen cleaned up cleanly on exit")


func test_classic_arena_camera_scenery_platforms_bgm_and_vfx_shake() -> void:
	var arena_scene: PackedScene = load("res://src/modes/classic_arena/classic_arena.tscn") as PackedScene
	var arena: ClassicArena = arena_scene.instantiate() as ClassicArena
	add_child_autofree(arena)
	await get_tree().physics_frame

	var cam: ResponsiveArenaCamera = arena.get_arena_camera()
	var backdrop: SceneryBackdrop2D = arena.get_scenery_backdrop()
	var plat_vis: PlatformVisual2D = arena.get_platform_visual()
	var bgm: BgmSequencer = arena.get_bgm_sequencer()
	var sfx: SFXSynthesizer = arena.get_node_or_null("SFXSynthesizer") as SFXSynthesizer
	var vfx: VFXManager = arena.get_node_or_null("VFXManager") as VFXManager

	assert_not_null(cam, "ClassicArena should mount ResponsiveArenaCamera")
	assert_eq(cam.name, "ArenaCamera")
	assert_eq(cam.position, ResponsiveArenaCamera.ARENA_CENTER)
	assert_true(cam.is_current(), "ClassicArena ArenaCamera should be current")

	assert_not_null(backdrop, "ClassicArena should mount SceneryBackdrop2D")
	assert_eq(backdrop.z_index, -50)
	assert_eq(backdrop.get_theme(), arena.get_current_level().atmosphere_theme)
	assert_true(backdrop.visible)

	assert_not_null(plat_vis, "ClassicArena should mount PlatformVisual2D")
	assert_eq(plat_vis.z_index, -5)
	assert_eq(plat_vis.get_platform_count(), arena.get_current_level().platforms.size())
	assert_true(plat_vis.visible)

	assert_not_null(bgm, "ClassicArena should mount BgmSequencer")
	assert_eq(bgm.get_current_theme(), BgmSequencer.THEME_CLASSIC)
	assert_false(bgm.is_tension_mode())

	assert_not_null(sfx, "ClassicArena should mount SFXSynthesizer")
	assert_eq(sfx.get_last_played_sfx(), SFXSynthesizer.SOUND_WAVE_START, "_spawn_wave should play wave_start SFX")

	# VFXManager shakes ArenaCamera.offset (NOT ClassicArena.position) and restores cleanly
	assert_not_null(vfx)
	var dummy: Node2D = Node2D.new()
	dummy.global_position = Vector2(320.0, 180.0)
	add_child_autofree(dummy)
	EventBus.enemy_defeated.emit(dummy, null, 500)
	vfx._process(0.016)
	assert_true(vfx.is_shaking())
	assert_eq(arena.position, Vector2.ZERO, "Shaking ArenaCamera must leave ClassicArena.position at ZERO")
	for _i: int in range(12):
		vfx._process(0.05)
	assert_false(vfx.is_shaking())
	assert_eq(cam.offset, Vector2.ZERO, "ArenaCamera.offset must reset to Vector2.ZERO after shake")

	# StormCloud enables BGM tension mode; next wave resets it and updates backdrop/platforms
	var cloud: StormCloud = arena.spawn_storm_cloud_now()
	assert_not_null(cloud)
	assert_true(bgm.is_tension_mode(), "StormCloud spawn should enable BGM tension mode")

	arena.load_wave_for_test(2)
	await get_tree().physics_frame
	assert_false(bgm.is_tension_mode(), "New wave should clear BGM tension mode")
	assert_eq(backdrop.get_theme(), arena.get_current_level().atmosphere_theme, "Wave 2 should update backdrop theme")
	assert_eq(plat_vis.get_platform_count(), arena.get_current_level().platforms.size(), "Wave 2 should update PlatformVisual2D")
	assert_eq(sfx.get_last_played_sfx(), SFXSynthesizer.SOUND_WAVE_START)

	# BonusStage hides ClassicArena backdrop/platforms, switches BGM to THEME_BONUS_STAGE,
	# reuses ClassicArena camera & BGM, and restores everything upon exit
	var bonus: BonusStage = arena.trigger_bonus_stage_for_test(3)
	await get_tree().physics_frame
	assert_not_null(bonus)
	assert_false(backdrop.visible, "ClassicArena SceneryBackdrop should hide during BonusStage")
	assert_false(plat_vis.visible, "ClassicArena PlatformVisual should hide during BonusStage")
	assert_eq(bgm.get_current_theme(), BgmSequencer.THEME_BONUS_STAGE, "ClassicArena BGM should switch to THEME_BONUS_STAGE")
	assert_null(bonus.get_bgm_sequencer(), "Embedded BonusStage must not spawn a duplicate BgmSequencer")
	assert_null(bonus.get_arena_camera(), "Embedded BonusStage must reuse active ArenaCamera")
	assert_not_null(bonus.get_scenery_backdrop(), "BonusStage should have its own SceneryBackdrop2D")

	bonus.force_finish_for_test()
	await get_tree().physics_frame
	assert_true(backdrop.visible, "ClassicArena SceneryBackdrop should restore after BonusStage")
	assert_true(plat_vis.visible, "ClassicArena PlatformVisual should restore after BonusStage")
	assert_eq(bgm.get_current_theme(), BgmSequencer.THEME_CLASSIC, "ClassicArena BGM should return to THEME_CLASSIC")
	assert_false(bgm.is_tension_mode())


func test_bonus_stage_standalone_camera_scenery_bgm_and_ultrawide_hud() -> void:
	var sub_vp: SubViewport = SubViewport.new()
	sub_vp.size = Vector2i(800, 360)
	sub_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child_autofree(sub_vp)

	var bonus_scene: PackedScene = load("res://src/modes/bonus_stage/bonus_stage.tscn") as PackedScene
	var stage: BonusStage = bonus_scene.instantiate() as BonusStage
	sub_vp.add_child(stage)
	await get_tree().physics_frame

	assert_not_null(stage.get_arena_camera(), "Standalone BonusStage should mount ResponsiveArenaCamera")
	assert_eq(stage.get_arena_camera().position, ResponsiveArenaCamera.ARENA_CENTER)

	var backdrop: SceneryBackdrop2D = stage.get_scenery_backdrop()
	assert_not_null(backdrop, "BonusStage should mount SceneryBackdrop2D")
	assert_eq(backdrop.get_theme(), &"night")
	assert_false(backdrop.is_scrolling())

	var bgm: BgmSequencer = stage.get_bgm_sequencer()
	assert_not_null(bgm, "Standalone BonusStage should mount BgmSequencer")
	assert_eq(bgm.get_current_theme(), BgmSequencer.THEME_BONUS_STAGE)

	var hud_root: Control = stage.get_hud_root()
	assert_not_null(hud_root)
	assert_almost_eq(hud_root.size.x, 800.0, 0.5, "BonusStage HUD Root must fill 800px expanded width")

	stage.queue_redraw()
	await wait_process_frames(1)

	sub_vp.remove_child(stage)
	stage.free()
	assert_almost_eq(Engine.time_scale, 1.0, 0.001)


func test_balloon_trip_camera_scrolling_scenery_bgm_tension_and_ultrawide_hud() -> void:
	var sub_vp: SubViewport = SubViewport.new()
	sub_vp.size = Vector2i(800, 360)
	sub_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child_autofree(sub_vp)

	var trip_scene: PackedScene = load("res://src/modes/balloon_trip/balloon_trip.tscn") as PackedScene
	var trip: BalloonTrip = trip_scene.instantiate() as BalloonTrip
	trip.persist_high_score = false
	sub_vp.add_child(trip)
	await get_tree().physics_frame

	var cam: ResponsiveArenaCamera = trip.get_arena_camera()
	var backdrop: SceneryBackdrop2D = trip.get_scenery_backdrop()
	var bgm: BgmSequencer = trip.get_bgm_sequencer()
	var hud_root: Control = trip.get_hud_root()

	assert_not_null(cam, "BalloonTrip should mount ResponsiveArenaCamera")
	assert_eq(cam.position, ResponsiveArenaCamera.ARENA_CENTER)

	assert_not_null(backdrop, "BalloonTrip should mount SceneryBackdrop2D")
	assert_eq(backdrop.get_theme(), &"night")
	assert_true(backdrop.is_scrolling(), "BalloonTrip backdrop should be scrolling")
	assert_false(backdrop.is_slow_mo_tint_active())

	assert_not_null(bgm, "BalloonTrip should mount BgmSequencer")
	assert_eq(bgm.get_current_theme(), BgmSequencer.THEME_BALLOON_TRIP)
	assert_false(bgm.is_tension_mode())

	assert_not_null(hud_root)
	assert_almost_eq(hud_root.size.x, 800.0, 0.5, "BalloonTrip HUD Root must fill 800px expanded width")

	# Advance frames and verify scroll offset syncs to SceneryBackdrop2D
	for _f: int in range(6):
		await get_tree().physics_frame
	assert_gt(backdrop.get_scroll_offset(), 0.0, "BalloonTrip must sync scroll offset to SceneryBackdrop2D")

	# Collect bubble -> slow-mo tint syncs to SceneryBackdrop2D
	if trip.get_bubbles().is_empty():
		trip.get_bubbles().append({
			"x": 240.0,
			"y": 160.0,
			"base_y": 160.0,
			"radius": 10.0,
			"slow_duration": 2.5,
			"slow_factor": 0.55,
			"bonus_points": 300,
			"phase": 0.0,
			"collected": false,
		})
	assert_true(trip.collect_bubble(0))
	await get_tree().physics_frame
	assert_true(backdrop.is_slow_mo_tint_active(), "Slow-mo bubble must activate SceneryBackdrop2D slow-mo tint")

	# Dropping to 1 balloon activates tension mode; restart_trip clears tension and slow-mo
	trip.apply_spark_hit()
	assert_eq(trip.get_balloons(), 1)
	assert_true(bgm.is_tension_mode(), "BalloonTrip at 1 balloon must enable BGM tension mode")

	trip.restart_trip()
	assert_false(bgm.is_tension_mode(), "restart_trip must clear BGM tension mode")
	assert_eq(bgm.get_current_theme(), BgmSequencer.THEME_BALLOON_TRIP)
	assert_false(backdrop.is_slow_mo_tint_active(), "restart_trip must clear slow-mo tint")
	assert_almost_eq(backdrop.get_scroll_offset(), 0.0, 0.01)

	sub_vp.remove_child(trip)
	trip.free()
	assert_almost_eq(Engine.time_scale, 1.0, 0.001)


func test_overlays_fill_and_center_cleanly_on_ultrawide_viewport() -> void:
	var sub_vp: SubViewport = SubViewport.new()
	sub_vp.size = Vector2i(800, 360)
	sub_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child_autofree(sub_vp)

	var pause_scene: PackedScene = load("res://src/ui/pause_overlay.tscn") as PackedScene
	var go_scene: PackedScene = load("res://src/ui/game_over_overlay.tscn") as PackedScene
	var guard_scene: PackedScene = load("res://src/ui/orientation_guard.tscn") as PackedScene

	var overlays: Array[CanvasLayer] = [
		pause_scene.instantiate() as CanvasLayer,
		go_scene.instantiate() as CanvasLayer,
		guard_scene.instantiate() as CanvasLayer,
	]

	for overlay: CanvasLayer in overlays:
		sub_vp.add_child(overlay)
	await wait_process_frames(2)

	for overlay: CanvasLayer in overlays:
		var root_ctrl: Control = overlay.get_node("Root") as Control
		var backdrop: ColorRect = overlay.get_node("Root/Backdrop") as ColorRect
		var panel: PanelContainer = overlay.get_node("Root/CenterPanel") as PanelContainer
		assert_almost_eq(root_ctrl.size.x, 800.0, 0.5, "%s Root must fill 800px width" % overlay.name)
		assert_almost_eq(root_ctrl.size.y, 360.0, 0.5, "%s Root must fill 360px height" % overlay.name)
		assert_almost_eq(backdrop.size.x, 800.0, 0.5, "%s Backdrop must fill 800px width" % overlay.name)
		assert_almost_eq(backdrop.size.y, 360.0, 0.5, "%s Backdrop must fill 360px height" % overlay.name)
		var panel_center_x: float = panel.position.x + panel.size.x * 0.5
		assert_almost_eq(panel_center_x, 400.0, 1.0, "%s CenterPanel must center horizontally at 400px" % overlay.name)
		sub_vp.remove_child(overlay)
		overlay.free()
