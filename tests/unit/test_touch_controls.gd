extends GutTest

const TOUCH_CONTROLS_SCENE: PackedScene = preload("res://src/ui/touch_controls.tscn")
const ORIENTATION_GUARD_SCENE: PackedScene = preload("res://src/ui/orientation_guard.tscn")
const PLAYER_SCENE: PackedScene = preload("res://src/entities/player/player.tscn")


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

	var left_center: Vector2 = TouchControls.DPAD_LEFT_RECT.get_center()
	var flap_center: Vector2 = TouchControls.FLAP_CENTER

	assert_true(tc.handle_touch_event(_make_touch(tc, 0, left_center, true)))
	assert_true(Input.is_action_pressed("p1_left"), "Finger 0 on left pad should press p1_left")
	assert_false(Input.is_action_pressed("p1_right"))

	assert_true(tc.handle_touch_event(_make_touch(tc, 1, flap_center, true)))
	assert_true(Input.is_action_pressed("p1_left"), "p1_left must remain pressed while finger 1 flaps")
	assert_true(Input.is_action_pressed("p1_flap"), "Finger 1 on flap button should press p1_flap")

	await get_tree().physics_frame
	await get_tree().physics_frame

	assert_true(tc.handle_touch_event(_make_touch(tc, 1, flap_center, false)))
	assert_false(Input.is_action_pressed("p1_flap"), "Releasing finger 1 should release p1_flap")
	assert_true(Input.is_action_pressed("p1_left"), "p1_left must stay pressed until finger 0 releases")

	assert_true(tc.handle_touch_event(_make_touch(tc, 0, left_center, false)))
	assert_false(Input.is_action_pressed("p1_left"))


func test_dpad_thumb_slide_left_to_right_releases_previous_direction() -> void:
	var tc: TouchControls = TOUCH_CONTROLS_SCENE.instantiate() as TouchControls
	tc.force_enable_for_test = true
	add_child_autofree(tc)

	var left_pos: Vector2 = TouchControls.DPAD_LEFT_RECT.get_center()
	var right_pos: Vector2 = TouchControls.DPAD_RIGHT_RECT.get_center()

	tc.handle_touch_event(_make_touch(tc, 0, left_pos, true))
	assert_true(Input.is_action_pressed("p1_left"))
	assert_false(Input.is_action_pressed("p1_right"))

	# Slide same finger 0 across center to right half
	tc.handle_touch_event(_make_drag(tc, 0, right_pos))
	assert_false(Input.is_action_pressed("p1_left"), "Sliding right must release p1_left")
	assert_true(Input.is_action_pressed("p1_right"), "Sliding right must press p1_right")

	tc.handle_touch_event(_make_touch(tc, 0, right_pos, false))
	assert_false(Input.is_action_pressed("p1_right"))


func test_release_all_actions_on_pause_death_and_exit_tree() -> void:
	var tc: TouchControls = TOUCH_CONTROLS_SCENE.instantiate() as TouchControls
	tc.force_enable_for_test = true
	add_child_autofree(tc)

	tc.handle_touch_event(_make_touch(tc, 0, TouchControls.DPAD_RIGHT_RECT.get_center(), true))
	tc.handle_touch_event(_make_touch(tc, 1, TouchControls.FLAP_CENTER, true))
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
	tc.handle_touch_event(_make_touch(tc, 0, TouchControls.DPAD_LEFT_RECT.get_center(), true))
	assert_true(Input.is_action_pressed("p1_left"))
	EventBus.player_died.emit(null, "test")
	assert_false(Input.is_action_pressed("p1_left"), "player_died must release p1_left")

	# Removing from tree must release any active actions
	tc.handle_touch_event(_make_touch(tc, 2, TouchControls.FLAP_CENTER, true))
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

	# First touch auto-enables controls (even if outside a pad, it enables visibility)
	tc.handle_touch_event(_make_touch(tc, 0, TouchControls.DPAD_LEFT_RECT.get_center(), true))
	assert_true(tc.is_touch_enabled(), "First InputEventScreenTouch should enable touch controls")
	assert_true(tc.is_controls_visible())

	# Tapping pause button releases held inputs and emits pause_pressed
	tc.handle_touch_event(_make_touch(tc, 1, TouchControls.PAUSE_RECT.get_center(), true))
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
