extends GutTest


func test_wrap_x_both_edges() -> void:
	assert_almost_eq(ScreenWrap2D.wrap_x(645.0, 640.0), 5.0, 0.001, "Right edge wraps to left")
	assert_almost_eq(ScreenWrap2D.wrap_x(-5.0, 640.0), 635.0, 0.001, "Left edge wraps to right")
	assert_almost_eq(ScreenWrap2D.wrap_x(320.0, 640.0), 320.0, 0.001, "Center stays unchanged")


func test_mirror_activation_and_offset() -> void:
	var wrap: ScreenWrap2D = ScreenWrap2D.new()
	add_child_autofree(wrap)
	var body: Node2D = Node2D.new()
	var visual: Node2D = Node2D.new()
	var mirror: Node2D = Node2D.new()
	body.add_child(visual)
	body.add_child(mirror)
	add_child_autofree(body)

	body.global_position = Vector2(10.0, 100.0)
	wrap.update_wrap(body, visual, mirror)
	assert_true(wrap.is_mirror_active)
	assert_true(mirror.visible)
	assert_almost_eq(wrap.mirror_offset_x, 640.0, 0.001)
	assert_almost_eq(mirror.position.x, 640.0, 0.001)

	body.global_position = Vector2(630.0, 100.0)
	wrap.update_wrap(body, visual, mirror)
	assert_true(wrap.is_mirror_active)
	assert_almost_eq(wrap.mirror_offset_x, -640.0, 0.001)
	assert_almost_eq(mirror.position.x, -640.0, 0.001)

	body.global_position = Vector2(320.0, 100.0)
	wrap.update_wrap(body, visual, mirror)
	assert_false(wrap.is_mirror_active)
	assert_false(mirror.visible)
