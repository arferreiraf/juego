extends GutTest

const TOUCH_CONTROLS_SCENE: PackedScene = preload("res://src/ui/touch_controls.tscn")
const ORIENTATION_GUARD_SCENE: PackedScene = preload("res://src/ui/orientation_guard.tscn")


func after_each() -> void:
	Input.action_release("p1_left")
	Input.action_release("p1_right")
	Input.action_release("p1_flap")
	Engine.time_scale = 1.0
	if get_tree() != null:
		get_tree().paused = false


func _to_window_pos(tc: TouchControls, canvas_pos: Vector2) -> Vector2:
	if tc.is_inside_tree() and tc.get_viewport() != null:
		return tc.get_viewport().get_final_transform() * canvas_pos
	return canvas_pos


func _make_touch(tc: TouchControls, index: int, canvas_pos: Vector2, pressed: bool) -> InputEventScreenTouch:
	var ev: InputEventScreenTouch = InputEventScreenTouch.new()
	ev.index = index
	ev.position = _to_window_pos(tc, canvas_pos)
	ev.pressed = pressed
	return ev


func _make_drag(tc: TouchControls, index: int, canvas_pos: Vector2) -> InputEventScreenDrag:
	var ev: InputEventScreenDrag = InputEventScreenDrag.new()
	ev.index = index
	ev.position = _to_window_pos(tc, canvas_pos)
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

	# First touch auto-enables controls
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
