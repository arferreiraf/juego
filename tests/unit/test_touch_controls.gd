extends GutTest

const TOUCH_CONTROLS_SCENE: PackedScene = preload("res://src/ui/touch_controls.tscn")
const ORIENTATION_GUARD_SCENE: PackedScene = preload("res://src/ui/orientation_guard.tscn")
const PLAYER_SCENE: PackedScene = preload("res://src/entities/player/player.tscn")
const HUD_SCENE: PackedScene = preload("res://src/ui/hud.tscn")


func before_each() -> void:
	GameManager.is_game_over = false
	Engine.time_scale = 1.0
	if get_tree() != null:
		get_tree().paused = false


func after_each() -> void:
	Input.action_release("p1_left")
	Input.action_release("p1_right")
	Input.action_release("p1_flap")
	GameManager.is_game_over = false
	Engine.time_scale = 1.0
	if get_tree() != null:
		get_tree().paused = false


func _to_event_pos(control: Control, local_pos: Vector2) -> Vector2:
	if control != null and control.is_inside_tree():
		return control.get_global_transform_with_canvas() * local_pos
	return local_pos


func _make_touch(tc: TouchControls, index: int, canvas_pos: Vector2, pressed: bool) -> InputEventScreenTouch:
	var ev: InputEventScreenTouch = InputEventScreenTouch.new()
	ev.index = index
	ev.position = _to_event_pos(tc.get_controls_view(), canvas_pos)
	ev.pressed = pressed
	return ev


func _make_drag(tc: TouchControls, index: int, canvas_pos: Vector2) -> InputEventScreenDrag:
	var ev: InputEventScreenDrag = InputEventScreenDrag.new()
	ev.index = index
	ev.position = _to_event_pos(tc.get_controls_view(), canvas_pos)
	return ev


func _make_touch_on(control: Control, index: int, local_pos: Vector2, pressed: bool) -> InputEventScreenTouch:
	var ev: InputEventScreenTouch = InputEventScreenTouch.new()
	ev.index = index
	ev.position = _to_event_pos(control, local_pos)
	ev.pressed = pressed
	return ev


func _make_drag_on(control: Control, index: int, local_pos: Vector2) -> InputEventScreenDrag:
	var ev: InputEventScreenDrag = InputEventScreenDrag.new()
	ev.index = index
	ev.position = _to_event_pos(control, local_pos)
	return ev


func test_multitouch_direction_and_flap_simultaneous() -> void:
	var tc: TouchControls = TOUCH_CONTROLS_SCENE.instantiate() as TouchControls
	tc.force_enable_for_test = true
	add_child_autofree(tc)

	var left_pad: Control = tc.get_left_pad()
	var flap_pad: Control = tc.get_flap_pad()

	assert_true(tc.handle_touch_event(_make_touch_on(left_pad, 0, left_pad.size * 0.5, true)))
	assert_true(Input.is_action_pressed("p1_left"), "Finger 0 on left pad should press p1_left")
	assert_false(Input.is_action_pressed("p1_right"))

	assert_true(tc.handle_touch_event(_make_touch_on(flap_pad, 1, flap_pad.size * 0.5, true)))
	assert_true(Input.is_action_pressed("p1_left"), "p1_left must remain pressed while finger 1 flaps")
	assert_true(Input.is_action_pressed("p1_flap"), "Finger 1 on flap button should press p1_flap")

	await get_tree().physics_frame
	await get_tree().physics_frame

	assert_true(tc.handle_touch_event(_make_touch_on(flap_pad, 1, flap_pad.size * 0.5, false)))
	assert_false(Input.is_action_pressed("p1_flap"), "Releasing finger 1 should release p1_flap")
	assert_true(Input.is_action_pressed("p1_left"), "p1_left must stay pressed until finger 0 releases")

	assert_true(tc.handle_touch_event(_make_touch_on(left_pad, 0, left_pad.size * 0.5, false)))
	assert_false(Input.is_action_pressed("p1_left"))


func test_dpad_thumb_slide_left_to_right_releases_previous_direction() -> void:
	var tc: TouchControls = TOUCH_CONTROLS_SCENE.instantiate() as TouchControls
	tc.force_enable_for_test = true
	add_child_autofree(tc)

	var left_pad: Control = tc.get_left_pad()
	var right_pad: Control = tc.get_right_pad()

	tc.handle_touch_event(_make_touch_on(left_pad, 0, left_pad.size * 0.5, true))
	assert_true(Input.is_action_pressed("p1_left"))
	assert_false(Input.is_action_pressed("p1_right"))

	# Slide same finger 0 across center to right half
	tc.handle_touch_event(_make_drag_on(right_pad, 0, right_pad.size * 0.5))
	assert_false(Input.is_action_pressed("p1_left"), "Sliding right must release p1_left")
	assert_true(Input.is_action_pressed("p1_right"), "Sliding right must press p1_right")

	tc.handle_touch_event(_make_touch_on(right_pad, 0, right_pad.size * 0.5, false))
	assert_false(Input.is_action_pressed("p1_right"))


func test_release_all_actions_on_pause_death_and_exit_tree() -> void:
	var tc: TouchControls = TOUCH_CONTROLS_SCENE.instantiate() as TouchControls
	tc.force_enable_for_test = true
	add_child_autofree(tc)

	var left_pad: Control = tc.get_left_pad()
	var right_pad: Control = tc.get_right_pad()
	var flap_pad: Control = tc.get_flap_pad()

	tc.handle_touch_event(_make_touch_on(right_pad, 0, right_pad.size * 0.5, true))
	tc.handle_touch_event(_make_touch_on(flap_pad, 1, flap_pad.size * 0.5, true))
	assert_true(Input.is_action_pressed("p1_right"))
	assert_true(Input.is_action_pressed("p1_flap"))

	# Pausing tree must release all held actions on next process tick
	get_tree().paused = true
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(Input.is_action_pressed("p1_right"), "Pause must release p1_right")
	assert_false(Input.is_action_pressed("p1_flap"), "Pause must release p1_flap")
	get_tree().paused = false
	await get_tree().process_frame

	# Player death signal must release all held actions
	tc.handle_touch_event(_make_touch_on(left_pad, 0, left_pad.size * 0.5, true))
	assert_true(Input.is_action_pressed("p1_left"))
	EventBus.player_died.emit(null, "test")
	assert_false(Input.is_action_pressed("p1_left"), "player_died must release p1_left")

	# Removing from tree must release any active actions
	tc.handle_touch_event(_make_touch_on(flap_pad, 2, flap_pad.size * 0.5, true))
	assert_true(Input.is_action_pressed("p1_flap"))
	remove_child(tc)
	assert_false(Input.is_action_pressed("p1_flap"), "Exiting tree must release p1_flap")
	tc.queue_free()


func test_desktop_hidden_until_touch_and_pause_button_emits_signal() -> void:
	var tc: TouchControls = TOUCH_CONTROLS_SCENE.instantiate() as TouchControls
	add_child_autofree(tc)

	if not DisplayServer.is_touchscreen_available():
		assert_false(tc.is_touch_enabled(), "TouchControls should stay hidden on desktop by default")
		assert_false(tc.is_controls_visible())

	var pause_hits: Array[int] = []
	tc.pause_pressed.connect(func() -> void: pause_hits.append(1))

	var left_pad: Control = tc.get_left_pad()
	var pause_pad: Control = tc.get_pause_pad()

	# First touch auto-enables controls (even if outside a pad, it enables visibility)
	tc.handle_touch_event(_make_touch_on(left_pad, 0, left_pad.size * 0.5, true))
	assert_true(tc.is_touch_enabled(), "First InputEventScreenTouch should enable touch controls")
	assert_true(tc.is_controls_visible())

	# Tapping pause button releases held inputs and emits pause_pressed
	tc.handle_touch_event(_make_touch_on(pause_pad, 1, pause_pad.size * 0.5, true))
	assert_eq(pause_hits.size(), 1, "Pause button tap should emit pause_pressed")
	assert_false(Input.is_action_pressed("p1_left"), "Pause tap must release held direction")


func test_orientation_guard_portrait_vs_landscape_and_pause_restore() -> void:
	assert_true(OrientationGuard.is_portrait_size(Vector2(390.0, 844.0)))
	assert_false(OrientationGuard.is_portrait_size(Vector2(844.0, 390.0)))

	var guard: OrientationGuard = ORIENTATION_GUARD_SCENE.instantiate() as OrientationGuard
	guard.force_touch_mode = true
	guard.pause_on_portrait = true
	add_child_autofree(guard)

	guard.override_window_size = Vector2(390.0, 844.0)
	assert_true(guard.check_orientation(), "Portrait window should trigger orientation warning")
	assert_true(guard.visible)
	assert_true(get_tree().paused, "Portrait warning should pause gameplay when pause_on_portrait=true")

	guard.override_window_size = Vector2(844.0, 390.0)
	assert_false(guard.check_orientation(), "Landscape window should clear orientation warning")
	assert_false(guard.visible)
	assert_false(get_tree().paused, "Rotating back to landscape should restore unpaused state")
	assert_almost_eq(Engine.time_scale, 1.0, 0.001)


func test_mouse_filter_ignore_on_touch_controls_and_landscape_guard() -> void:
	var tc: TouchControls = TOUCH_CONTROLS_SCENE.instantiate() as TouchControls
	tc.force_enable_for_test = true
	add_child_autofree(tc)

	var passive_nodes: Array[Control] = [
		tc.get_controls_view(),
		tc.get_dpad_zone(),
		tc.get_left_pad(),
		tc.get_right_pad(),
		tc.get_flap_pad(),
		tc.get_pause_pad(),
		tc.get_fullscreen_pad(),
	]
	for ctrl: Control in passive_nodes:
		assert_not_null(ctrl)
		assert_eq(ctrl.mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s must use MOUSE_FILTER_IGNORE" % ctrl.name)

	var guard: OrientationGuard = tc.get_orientation_guard()
	assert_not_null(guard)
	guard.override_window_size = Vector2(844.0, 390.0)
	assert_false(guard.check_orientation())
	assert_false(guard.visible)
	assert_false(guard.get_root_control().visible)
	assert_eq(guard.get_root_control().mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(guard.get_backdrop().mouse_filter, Control.MOUSE_FILTER_IGNORE)

	guard.override_window_size = Vector2(390.0, 844.0)
	assert_true(guard.check_orientation())
	assert_true(guard.get_root_control().visible)
	assert_eq(guard.get_root_control().mouse_filter, Control.MOUSE_FILTER_STOP)

	guard.override_window_size = Vector2(844.0, 390.0)
	assert_false(guard.check_orientation())
	assert_false(guard.get_root_control().visible)
	assert_eq(guard.get_root_control().mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_pillarbox_scaled_canvas_transform_hit_testing() -> void:
	var tc: TouchControls = TOUCH_CONTROLS_SCENE.instantiate() as TouchControls
	tc.force_enable_for_test = true
	add_child_autofree(tc)

	# Simulate a 20:9 mobile viewport with scale + horizontal pillarbox offset
	tc.scale = Vector2(2.5, 2.5)
	tc.offset = Vector2(180.0, 0.0)

	var left_pad: Control = tc.get_left_pad()
	var right_pad: Control = tc.get_right_pad()
	var flap_pad: Control = tc.get_flap_pad()
	var pause_pad: Control = tc.get_pause_pad()

	var flap_ev_pos: Vector2 = _to_event_pos(flap_pad, flap_pad.size * 0.5)
	assert_gt(flap_ev_pos.x, 1400.0, "Scaled+offset FlapPad event pos should exceed 640x360 bounds")
	assert_gt(flap_ev_pos.y, 700.0, "Scaled+offset FlapPad event pos should exceed 640x360 bounds")

	var pause_hits: Array[int] = []
	tc.pause_pressed.connect(func() -> void: pause_hits.append(1))

	assert_true(tc.handle_touch_event(_make_touch_on(left_pad, 0, left_pad.size * 0.5, true)))
	assert_true(Input.is_action_pressed("p1_left"))
	assert_true(tc.is_left_pressed())

	# Slide finger 0 to RightPad under scaled + offset transform
	assert_true(tc.handle_touch_event(_make_drag_on(right_pad, 0, right_pad.size * 0.5)))
	assert_false(Input.is_action_pressed("p1_left"))
	assert_true(Input.is_action_pressed("p1_right"))
	assert_true(tc.is_right_pressed())

	# Simultaneous finger 1 on FlapPad under scaled + offset transform
	assert_true(tc.handle_touch_event(_make_touch_on(flap_pad, 1, flap_pad.size * 0.5, true)))
	assert_true(Input.is_action_pressed("p1_flap"))
	assert_true(tc.is_flap_pressed())

	await get_tree().physics_frame
	await get_tree().physics_frame

	assert_true(tc.handle_touch_event(_make_touch_on(flap_pad, 1, flap_pad.size * 0.5, false)))
	assert_false(Input.is_action_pressed("p1_flap"))
	assert_true(Input.is_action_pressed("p1_right"))

	# Pause tap under scaled + offset transform
	assert_true(tc.handle_touch_event(_make_touch_on(pause_pad, 2, pause_pad.size * 0.5, true)))
	assert_eq(pause_hits.size(), 1)
	assert_false(Input.is_action_pressed("p1_right"))


func test_ultrashort_flap_tap_triggers_player_flap_in_physics_process() -> void:
	var tc: TouchControls = TOUCH_CONTROLS_SCENE.instantiate() as TouchControls
	tc.force_enable_for_test = true
	add_child_autofree(tc)

	var player: Player = PLAYER_SCENE.instantiate() as Player
	add_child_autofree(player)
	player.reset_for_spawn(Vector2(200.0, 180.0), false)

	var flap_events: Array[int] = []
	var on_flapped: Callable = func(entity: Node, _pos: Vector2) -> void:
		if entity == player:
			flap_events.append(1)
	EventBus.entity_flapped.connect(on_flapped)

	var flap_pad: Control = tc.get_flap_pad()
	var flap_center_local: Vector2 = flap_pad.size * 0.5

	# Press and immediately release in the same frame before _physics_process runs
	assert_true(tc.handle_touch_event(_make_touch_on(flap_pad, 0, flap_center_local, true)))
	assert_true(tc.handle_touch_event(_make_touch_on(flap_pad, 0, flap_center_local, false)))

	await get_tree().physics_frame
	await get_tree().process_frame

	EventBus.entity_flapped.disconnect(on_flapped)

	assert_gte(flap_events.size(), 1, "Ultra-short FLAP tap must still trigger Player flap in _physics_process")
	assert_lt(player.velocity.y, -40.0, "Player velocity.y must reflect upward flap impulse")
	assert_false(Input.is_action_pressed("p1_flap"), "Deferred release must clear p1_flap after physics tick")


func test_ultrawide_expanded_viewport_hit_testing_800x360_and_860x360() -> void:
	var sizes: Array[Vector2i] = [Vector2i(800, 360), Vector2i(860, 360)]
	for vp_size: Vector2i in sizes:
		var sub_vp: SubViewport = SubViewport.new()
		sub_vp.size = vp_size
		sub_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child_autofree(sub_vp)

		var tc: TouchControls = TOUCH_CONTROLS_SCENE.instantiate() as TouchControls
		tc.force_enable_for_test = true
		sub_vp.add_child(tc)
		await get_tree().process_frame

		var view: Control = tc.get_controls_view()
		var dpad: Control = tc.get_dpad_zone()
		var left_pad: Control = tc.get_left_pad()
		var right_pad: Control = tc.get_right_pad()
		var flap_pad: Control = tc.get_flap_pad()
		var pause_pad: Control = tc.get_pause_pad()
		var fs_pad: Control = tc.get_fullscreen_pad()

		assert_almost_eq(view.size.x, float(vp_size.x), 0.5, "ControlsView must fill expanded width %d" % vp_size.x)
		assert_almost_eq(view.size.y, float(vp_size.y), 0.5, "ControlsView must fill expanded height %d" % vp_size.y)
		assert_almost_eq(dpad.position.x, 12.0, 0.5, "DpadZone stays anchored bottom-left")
		assert_gt(flap_pad.position.x, 640.0, "FlapPad must anchor into expanded right zone at width %d" % vp_size.x)
		assert_gt(pause_pad.position.x, 640.0, "PausePad must anchor into expanded right zone at width %d" % vp_size.x)
		assert_gt(fs_pad.position.x, 640.0, "FullscreenPad must anchor into expanded right zone at width %d" % vp_size.x)
		assert_lt(fs_pad.position.x, pause_pad.position.x, "FullscreenPad sits to the left of PausePad")

		var pause_hits: Array[int] = []
		tc.pause_pressed.connect(func() -> void: pause_hits.append(1))
		var fs_states: Array[bool] = []
		tc.fullscreen_toggled.connect(func(is_fs: bool) -> void: fs_states.append(is_fs))

		# Hit-test using raw expanded viewport coordinates (not only control-local)
		var left_raw_pos: Vector2 = dpad.position + left_pad.position + left_pad.size * 0.5
		var right_raw_pos: Vector2 = dpad.position + right_pad.position + right_pad.size * 0.5
		var flap_raw_pos: Vector2 = flap_pad.position + flap_pad.size * 0.5
		var fs_raw_pos: Vector2 = fs_pad.position + fs_pad.size * 0.5
		var pause_raw_pos: Vector2 = pause_pad.position + pause_pad.size * 0.5

		assert_true(tc.handle_touch_event(_make_touch(tc, 0, left_raw_pos, true)))
		assert_true(Input.is_action_pressed("p1_left"))
		assert_true(tc.handle_touch_event(_make_drag(tc, 0, right_raw_pos)))
		assert_false(Input.is_action_pressed("p1_left"))
		assert_true(Input.is_action_pressed("p1_right"))

		assert_true(tc.handle_touch_event(_make_touch(tc, 1, flap_raw_pos, true)))
		assert_true(Input.is_action_pressed("p1_flap"))
		await get_tree().physics_frame
		await get_tree().physics_frame
		assert_true(tc.handle_touch_event(_make_touch(tc, 1, flap_raw_pos, false)))
		assert_false(Input.is_action_pressed("p1_flap"))

		assert_true(tc.handle_touch_event(_make_touch(tc, 2, fs_raw_pos, true)))
		assert_eq(fs_states.size(), 1, "FullscreenPad must hit-test cleanly at width %d" % vp_size.x)
		assert_true(fs_states[0])

		assert_true(tc.handle_touch_event(_make_touch(tc, 3, pause_raw_pos, true)))
		assert_eq(pause_hits.size(), 1, "PausePad must hit-test cleanly at width %d" % vp_size.x)
		assert_false(Input.is_action_pressed("p1_right"))

		sub_vp.queue_free()
		await get_tree().process_frame


func test_fullscreen_pad_hit_test_and_signal_toggle() -> void:
	var tc: TouchControls = TOUCH_CONTROLS_SCENE.instantiate() as TouchControls
	tc.force_enable_for_test = true
	add_child_autofree(tc)

	var fs_pad: Control = tc.get_fullscreen_pad()
	assert_not_null(fs_pad, "TouchControls must expose FullscreenPad")
	assert_eq(fs_pad.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_false(tc.is_fullscreen_active(), "Fullscreen should start inactive in headless")

	var toggled_values: Array[bool] = []
	tc.fullscreen_toggled.connect(func(is_fs: bool) -> void: toggled_values.append(is_fs))

	# First tap enters fullscreen
	assert_true(tc.handle_touch_event(_make_touch_on(fs_pad, 0, fs_pad.size * 0.5, true)))
	assert_true(tc.is_fullscreen_active())
	assert_eq(toggled_values.size(), 1)
	assert_true(toggled_values[0])
	tc.handle_touch_event(_make_touch_on(fs_pad, 0, fs_pad.size * 0.5, false))

	# Second tap exits fullscreen
	assert_true(tc.handle_touch_event(_make_touch_on(fs_pad, 1, fs_pad.size * 0.5, true)))
	assert_false(tc.is_fullscreen_active())
	assert_eq(toggled_values.size(), 2)
	assert_false(toggled_values[1])

	tc.get_controls_view().queue_redraw()
	await get_tree().process_frame


func test_hud_hides_keyboard_hint_in_touch_mode_and_renders_lives_icons() -> void:
	GameManager.configure_mode(&"classic_1p", true)
	GameManager.reset_game()

	var hud: HUD = HUD_SCENE.instantiate() as HUD
	add_child_autofree(hud)
	await get_tree().process_frame

	assert_not_null(hud.get_root_control())
	assert_eq(hud.get_root_control().mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_not_null(hud.get_lives_label())
	assert_eq(hud.get_lives_label().text, "LIVES: 3")
	assert_not_null(hud.get_lives_icons())
	assert_eq(hud.get_displayed_lives(), 3)

	if not DisplayServer.is_touchscreen_available():
		assert_true(hud.is_hint_visible(), "HintLabel should be visible on desktop before touch")

	hud.set_touch_mode(true)
	assert_false(hud.is_hint_visible(), "set_touch_mode(true) must hide keyboard HintLabel")

	hud.set_touch_mode(false)
	assert_true(hud.is_hint_visible(), "set_touch_mode(false) must restore HintLabel")

	# Receiving InputEventScreenTouch automatically switches HUD to touch mode
	var touch: InputEventScreenTouch = InputEventScreenTouch.new()
	touch.index = 0
	touch.position = Vector2(100.0, 100.0)
	touch.pressed = true
	hud._input(touch)
	assert_false(hud.is_hint_visible(), "InputEventScreenTouch must automatically hide keyboard HintLabel")

	# Lives change updates both LivesLabel and procedural icons cleanly
	EventBus.lives_changed.emit(2)
	assert_eq(hud.get_lives_label().text, "LIVES: 2")
	assert_eq(hud.get_displayed_lives(), 2)
	hud.get_lives_icons().queue_redraw()
	await get_tree().process_frame


func test_responsive_arena_camera_center_and_expanded_visible_rect() -> void:
	var cam: ResponsiveArenaCamera = ResponsiveArenaCamera.new()
	add_child_autofree(cam)
	await get_tree().process_frame

	assert_eq(cam.position, ResponsiveArenaCamera.ARENA_CENTER, "Camera must center on (320, 180)")
	assert_eq(cam.anchor_mode, Camera2D.ANCHOR_MODE_DRAG_CENTER)
	assert_true(cam.enabled)

	# Standard 16:9 (640x360)
	cam.override_viewport_size = Vector2(640.0, 360.0)
	var std_rect: Rect2 = cam.get_expanded_visible_rect()
	assert_eq(std_rect, Rect2(0.0, 0.0, 640.0, 360.0))
	assert_false(cam.is_ultrawide_expanded())

	# Ultrawide 20:9 (800x360) -> symmetric expansion [-80, 720]
	cam.override_viewport_size = Vector2(800.0, 360.0)
	var wide_rect: Rect2 = cam.get_expanded_visible_rect()
	assert_eq(wide_rect, Rect2(-80.0, 0.0, 800.0, 360.0))
	assert_true(cam.is_ultrawide_expanded())

	# Ultrawide 21.5:9 (860x360) -> symmetric expansion [-110, 750]
	cam.override_viewport_size = Vector2(860.0, 360.0)
	var ultra_rect: Rect2 = cam.get_expanded_visible_rect()
	assert_eq(ultra_rect, Rect2(-110.0, 0.0, 860.0, 360.0))
	assert_true(cam.is_ultrawide_expanded())

	# Zoom factor scales visible world rect around (320, 180)
	cam.override_viewport_size = Vector2(800.0, 360.0)
	cam.zoom = Vector2(2.0, 2.0)
	var zoomed_rect: Rect2 = cam.get_expanded_visible_rect()
	assert_eq(zoomed_rect, Rect2(120.0, 90.0, 400.0, 180.0))
	assert_false(cam.is_ultrawide_expanded())
