class_name TouchControls
extends CanvasLayer

## Multitouch landscape controls anchored to the full expanded viewport.
## Shown only on touch-capable devices or after receiving an InputEventScreenTouch.
## Prevents stuck actions on pause, death, game over, portrait lock, or tree exit.

signal pause_pressed
signal fullscreen_toggled(is_fullscreen: bool)

const ORIENTATION_GUARD_SCENE: PackedScene = preload("res://src/ui/orientation_guard.tscn")

const DPAD_RECT: Rect2 = Rect2(12.0, 268.0, 152.0, 80.0)
const DPAD_LEFT_RECT: Rect2 = Rect2(12.0, 268.0, 76.0, 80.0)
const DPAD_RIGHT_RECT: Rect2 = Rect2(88.0, 268.0, 76.0, 80.0)
const DPAD_CENTER_X: float = 88.0

const FLAP_RECT: Rect2 = Rect2(526.0, 258.0, 98.0, 92.0)
const FLAP_CENTER: Vector2 = Vector2(575.0, 304.0)
const FLAP_RADIUS: float = 40.0

const PAUSE_RECT: Rect2 = Rect2(598.0, 30.0, 32.0, 28.0)
const FULLSCREEN_RECT: Rect2 = Rect2(544.0, 30.0, 32.0, 28.0)

const PAUSE_TOUCH_MARGIN: float = 8.0
const FULLSCREEN_TOUCH_MARGIN: float = 5.0
const DPAD_TOUCH_MARGIN: float = 8.0
const DPAD_DRAG_MARGIN: float = 24.0
const FLAP_TOUCH_MARGIN: float = 10.0
const FLAP_DRAG_MARGIN: float = 22.0
const FLAP_VISUAL_MIN_SEC: float = 0.10
const FULLSCREEN_VISUAL_MIN_SEC: float = 0.14

@export var force_enable_for_test: bool = false

var _touch_enabled: bool = false
var _gameplay_blocked: bool = false
var _dpad_touch_index: int = -1
var _dpad_dir: int = 0
var _flap_touch_indices: Array[int] = []
var _pause_pressed_visual: bool = false
var _fullscreen_pressed_visual: bool = false
var _fullscreen_visual_timer: float = 0.0
var _is_fullscreen: bool = false

var _holding_left: bool = false
var _holding_right: bool = false
var _holding_flap: bool = false
var _flap_action_active: bool = false
var _flap_pending_release: bool = false
var _flap_held_physics_ticks: int = 0
var _flap_visual_timer: float = 0.0

var _orientation_guard: OrientationGuard = null

@onready var _canvas_view: Control = $ControlsView as Control
@onready var _dpad_zone: Control = $ControlsView/DpadZone as Control
@onready var _left_pad: Control = $ControlsView/DpadZone/LeftPad as Control
@onready var _right_pad: Control = $ControlsView/DpadZone/RightPad as Control
@onready var _flap_pad: Control = $ControlsView/FlapPad as Control
@onready var _pause_pad: Control = $ControlsView/PausePad as Control
@onready var _fullscreen_pad: Control = $ControlsView/FullscreenPad as Control


func _ready() -> void:
	layer = 15
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("touch_controls")

	_touch_enabled = force_enable_for_test or DisplayServer.is_touchscreen_available()
	if DisplayServer.get_name() != "headless":
		var mode: DisplayServer.WindowMode = DisplayServer.window_get_mode()
		_is_fullscreen = (
			mode == DisplayServer.WINDOW_MODE_FULLSCREEN
			or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		)

	var passive_controls: Array[Control] = [
		_canvas_view,
		_dpad_zone,
		_left_pad,
		_right_pad,
		_flap_pad,
		_pause_pad,
		_fullscreen_pad,
	]
	for ctrl: Control in passive_controls:
		if ctrl != null:
			ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if _canvas_view != null:
		_canvas_view.draw.connect(_on_canvas_draw)
		_canvas_view.resized.connect(_request_redraw)

	_orientation_guard = ORIENTATION_GUARD_SCENE.instantiate() as OrientationGuard
	if _orientation_guard != null:
		_orientation_guard.name = "OrientationGuard"
		_orientation_guard.pause_on_portrait = true
		_orientation_guard.force_touch_mode = force_enable_for_test
		add_child(_orientation_guard)
		_orientation_guard.orientation_changed.connect(_on_orientation_changed)

	EventBus.player_died.connect(_on_player_died)
	EventBus.game_over.connect(_on_game_over)
	_sync_visibility()


func _exit_tree() -> void:
	release_all_actions()
	if EventBus.player_died.is_connected(_on_player_died):
		EventBus.player_died.disconnect(_on_player_died)
	if EventBus.game_over.is_connected(_on_game_over):
		EventBus.game_over.disconnect(_on_game_over)


func _process(delta: float) -> void:
	var needs_redraw: bool = false
	if _flap_visual_timer > 0.0:
		_flap_visual_timer = maxf(0.0, _flap_visual_timer - delta)
		if _flap_visual_timer <= 0.0:
			needs_redraw = true
	if _fullscreen_visual_timer > 0.0:
		_fullscreen_visual_timer = maxf(0.0, _fullscreen_visual_timer - delta)
		if _fullscreen_visual_timer <= 0.0:
			needs_redraw = true
	if needs_redraw:
		_request_redraw()

	var tree_paused: bool = is_inside_tree() and get_tree() != null and get_tree().paused
	var portrait_blocked: bool = _orientation_guard != null and _orientation_guard.is_portrait_blocked()
	if tree_paused or _gameplay_blocked or GameManager.is_game_over or portrait_blocked:
		if (
			_holding_left
			or _holding_right
			or _holding_flap
			or _flap_action_active
			or _dpad_touch_index != -1
			or not _flap_touch_indices.is_empty()
		):
			release_all_actions()
	_sync_visibility()


func _physics_process(_delta: float) -> void:
	if _flap_action_active:
		_flap_held_physics_ticks += 1
		if _flap_pending_release and _flap_held_physics_ticks >= 1:
			call_deferred("_complete_deferred_flap_release")


func _input(event: InputEvent) -> void:
	var consumed: bool = handle_touch_event(event)
	if consumed and is_inside_tree() and get_viewport() != null:
		get_viewport().set_input_as_handled()


func enable_for_test() -> void:
	force_enable_for_test = true
	_touch_enabled = true
	if _orientation_guard != null:
		_orientation_guard.force_touch_mode = true
		_orientation_guard.enable_touch_mode()
	_sync_visibility()


func is_touch_enabled() -> bool:
	return _touch_enabled


func is_controls_visible() -> bool:
	return _canvas_view != null and _canvas_view.visible


func set_gameplay_blocked(blocked: bool) -> void:
	_gameplay_blocked = blocked
	if blocked:
		release_all_actions()
	_sync_visibility()


func get_orientation_guard() -> OrientationGuard:
	return _orientation_guard


func get_controls_view() -> Control:
	return _canvas_view


func get_dpad_zone() -> Control:
	return _dpad_zone


func get_left_pad() -> Control:
	return _left_pad


func get_right_pad() -> Control:
	return _right_pad


func get_flap_pad() -> Control:
	return _flap_pad


func get_pause_pad() -> Control:
	return _pause_pad


func get_fullscreen_pad() -> Control:
	return _fullscreen_pad


func is_fullscreen_active() -> bool:
	return _is_fullscreen


func toggle_fullscreen() -> bool:
	var target_fullscreen: bool = not _is_fullscreen
	_is_fullscreen = target_fullscreen
	if DisplayServer.get_name() != "headless":
		var target_mode: DisplayServer.WindowMode = (
			DisplayServer.WINDOW_MODE_FULLSCREEN
			if target_fullscreen
			else DisplayServer.WINDOW_MODE_WINDOWED
		)
		DisplayServer.window_set_mode(target_mode)
	fullscreen_toggled.emit(_is_fullscreen)
	_request_redraw()
	return _is_fullscreen


func is_left_pressed() -> bool:
	return _holding_left


func is_right_pressed() -> bool:
	return _holding_right


func is_flap_pressed() -> bool:
	return _holding_flap or _flap_action_active


func handle_touch_event(event: InputEvent) -> bool:
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag):
		return false

	if not _touch_enabled:
		_touch_enabled = true
		_sync_visibility()

	if not is_controls_visible():
		return false
	if _gameplay_blocked or GameManager.is_game_over:
		return false
	if is_inside_tree() and get_tree() != null and get_tree().paused:
		return false
	if _orientation_guard != null and _orientation_guard.is_portrait_blocked():
		return false

	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event as InputEventScreenTouch
		if touch.pressed:
			return _on_touch_down(touch.index, touch.position)
		return _on_touch_up(touch.index)

	if event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event as InputEventScreenDrag
		return _on_touch_drag(drag.index, drag.position)

	return false


func _to_control_local_pos(control: Control, event_pos: Vector2) -> Vector2:
	var canvas_xform: Transform2D = control.get_global_transform_with_canvas()
	return canvas_xform.affine_inverse() * event_pos


func _hit_test_control(control: Control, event_pos: Vector2, margin: float = 0.0) -> bool:
	if control == null:
		return false
	var local_pos: Vector2 = _to_control_local_pos(control, event_pos)
	return Rect2(Vector2.ZERO, control.size).grow(margin).has_point(local_pos)


func _is_point_in_flap_pad(event_pos: Vector2, rect_margin: float, radius_margin: float) -> bool:
	if _flap_pad == null:
		return false
	var local_pos: Vector2 = _to_control_local_pos(_flap_pad, event_pos)
	if Rect2(Vector2.ZERO, _flap_pad.size).grow(rect_margin).has_point(local_pos):
		return true
	var center: Vector2 = _flap_pad.size * 0.5
	return local_pos.distance_to(center) <= FLAP_RADIUS + radius_margin


func _on_touch_down(index: int, event_pos: Vector2) -> bool:
	if _hit_test_control(_pause_pad, event_pos, PAUSE_TOUCH_MARGIN):
		_pause_pressed_visual = true
		release_all_actions()
		pause_pressed.emit()
		_request_redraw()
		return true

	if _hit_test_control(_fullscreen_pad, event_pos, FULLSCREEN_TOUCH_MARGIN):
		_fullscreen_pressed_visual = true
		_fullscreen_visual_timer = FULLSCREEN_VISUAL_MIN_SEC
		toggle_fullscreen()
		return true

	if _hit_test_control(_dpad_zone, event_pos, DPAD_TOUCH_MARGIN):
		_dpad_touch_index = index
		var local_dpad: Vector2 = _to_control_local_pos(_dpad_zone, event_pos)
		var half_x: float = _dpad_zone.size.x * 0.5
		_set_dpad_dir(-1 if local_dpad.x < half_x else 1)
		_request_redraw()
		return true

	if _is_point_in_flap_pad(event_pos, FLAP_TOUCH_MARGIN, 12.0):
		if not _flap_touch_indices.has(index):
			_flap_touch_indices.append(index)
		_set_flap_held(true)
		_request_redraw()
		return true

	return false


func _on_touch_drag(index: int, event_pos: Vector2) -> bool:
	if index == _dpad_touch_index:
		if _hit_test_control(_dpad_zone, event_pos, DPAD_DRAG_MARGIN):
			var local_dpad: Vector2 = _to_control_local_pos(_dpad_zone, event_pos)
			var half_x: float = _dpad_zone.size.x * 0.5
			_set_dpad_dir(-1 if local_dpad.x < half_x else 1)
		else:
			_dpad_touch_index = -1
			_set_dpad_dir(0)
		_request_redraw()
		return true

	if _flap_touch_indices.has(index):
		if not _is_point_in_flap_pad(event_pos, FLAP_DRAG_MARGIN, 20.0):
			_flap_touch_indices.erase(index)
			_set_flap_held(not _flap_touch_indices.is_empty())
			_request_redraw()
		return true

	return false


func _on_touch_up(index: int) -> bool:
	var handled: bool = false
	if _pause_pressed_visual:
		_pause_pressed_visual = false
		_request_redraw()
	if _fullscreen_pressed_visual:
		_fullscreen_pressed_visual = false
		_request_redraw()

	if index == _dpad_touch_index:
		_dpad_touch_index = -1
		_set_dpad_dir(0)
		handled = true

	if _flap_touch_indices.has(index):
		_flap_touch_indices.erase(index)
		_set_flap_held(not _flap_touch_indices.is_empty())
		handled = true

	if handled:
		_request_redraw()
	return handled


func _set_dpad_dir(new_dir: int) -> void:
	if new_dir == _dpad_dir:
		return
	_dpad_dir = new_dir

	var want_left: bool = (_dpad_dir < 0)
	var want_right: bool = (_dpad_dir > 0)

	if _holding_left and not want_left:
		_holding_left = false
		Input.action_release("p1_left")
	if _holding_right and not want_right:
		_holding_right = false
		Input.action_release("p1_right")

	if want_left and not _holding_left:
		_holding_left = true
		Input.action_press("p1_left")
	if want_right and not _holding_right:
		_holding_right = true
		Input.action_press("p1_right")


func _set_flap_held(held: bool) -> void:
	if held:
		_holding_flap = true
		_flap_pending_release = false
		_flap_visual_timer = FLAP_VISUAL_MIN_SEC
		if not _flap_action_active:
			_flap_action_active = true
			_flap_held_physics_ticks = 0
			Input.action_press("p1_flap")
		return

	_holding_flap = false
	if not _flap_action_active:
		return

	if _flap_held_physics_ticks >= 1:
		_flap_pending_release = false
		_flap_action_active = false
		Input.action_release("p1_flap")
	else:
		# Keep p1_flap pressed until at least one _physics_process tick consumes it
		_flap_pending_release = true


func _complete_deferred_flap_release() -> void:
	if _flap_pending_release and not _holding_flap and _flap_action_active:
		_flap_pending_release = false
		_flap_action_active = false
		Input.action_release("p1_flap")
		_request_redraw()


func release_all_actions() -> void:
	_dpad_touch_index = -1
	_dpad_dir = 0
	_flap_touch_indices.clear()
	_pause_pressed_visual = false
	_fullscreen_pressed_visual = false

	if _holding_left:
		_holding_left = false
		Input.action_release("p1_left")
	if _holding_right:
		_holding_right = false
		Input.action_release("p1_right")

	_holding_flap = false
	_flap_pending_release = false
	_flap_held_physics_ticks = 0
	_flap_visual_timer = 0.0
	if _flap_action_active:
		_flap_action_active = false
		Input.action_release("p1_flap")

	_request_redraw()


func _on_player_died(_player: Node, _cause: String) -> void:
	release_all_actions()


func _on_game_over(_final_score: int) -> void:
	set_gameplay_blocked(true)


func _on_orientation_changed(is_portrait: bool) -> void:
	if is_portrait:
		release_all_actions()
	_sync_visibility()


func _sync_visibility() -> void:
	var tree_paused: bool = is_inside_tree() and get_tree() != null and get_tree().paused
	var portrait_blocked: bool = _orientation_guard != null and _orientation_guard.is_portrait_blocked()
	var show_controls: bool = _touch_enabled and not _gameplay_blocked and not GameManager.is_game_over and not tree_paused and not portrait_blocked
	var changed: bool = (visible != _touch_enabled)
	if _canvas_view != null:
		if _canvas_view.visible != show_controls:
			changed = true
		_canvas_view.visible = show_controls
	visible = _touch_enabled
	if changed:
		_request_redraw()


func _request_redraw() -> void:
	if _canvas_view != null and _canvas_view.visible:
		_canvas_view.queue_redraw()


func _get_control_view_rect(control: Control, fallback: Rect2) -> Rect2:
	if control == null:
		return fallback
	if control.get_parent() == _dpad_zone and _dpad_zone != null:
		return Rect2(_dpad_zone.position + control.position, control.size)
	return Rect2(control.position, control.size)


func _on_canvas_draw() -> void:
	if _canvas_view == null or not _canvas_view.visible:
		return

	# Left / Right circular arcade medallions with subtle connecting slide rail
	var left_rect: Rect2 = _get_control_view_rect(_left_pad, DPAD_LEFT_RECT)
	var right_rect: Rect2 = _get_control_view_rect(_right_pad, DPAD_RIGHT_RECT)
	_draw_dpad_bridge(left_rect.get_center(), right_rect.get_center())
	_draw_dpad_medallion(left_rect, -1, _holding_left)
	_draw_dpad_medallion(right_rect, 1, _holding_right)

	# Large arcade Flap medallion with upward arrow icon + label
	var flap_active: bool = _holding_flap or _flap_visual_timer > 0.0
	var flap_rect: Rect2 = _get_control_view_rect(_flap_pad, FLAP_RECT)
	_draw_flap_medallion(flap_rect.get_center(), flap_active)

	# Top-right discreet circular medallions: Fullscreen and Pause
	var pause_rect: Rect2 = _get_control_view_rect(_pause_pad, PAUSE_RECT)
	_draw_pause_medallion(pause_rect.get_center(), _pause_pressed_visual)

	var fs_rect: Rect2 = _get_control_view_rect(_fullscreen_pad, FULLSCREEN_RECT)
	var fs_active_flash: bool = _fullscreen_pressed_visual or _fullscreen_visual_timer > 0.0
	_draw_fullscreen_medallion(fs_rect.get_center(), fs_active_flash, _is_fullscreen)


func _draw_dpad_bridge(left_center: Vector2, right_center: Vector2) -> void:
	var rail_h: float = 28.0
	var rail_rect: Rect2 = Rect2(
		left_center.x,
		left_center.y - rail_h * 0.5,
		right_center.x - left_center.x,
		rail_h
	)
	_canvas_view.draw_rect(
		Rect2(rail_rect.position + Vector2(0.0, 2.5), rail_rect.size),
		Color(0.02, 0.04, 0.10, 0.25),
		true
	)
	_canvas_view.draw_rect(rail_rect, Color(0.06, 0.10, 0.20, 0.34), true)
	_canvas_view.draw_line(
		Vector2(rail_rect.position.x, rail_rect.position.y),
		Vector2(rail_rect.end.x, rail_rect.position.y),
		Color(0.95, 0.78, 0.36, 0.28),
		1.0
	)
	_canvas_view.draw_line(
		Vector2(rail_rect.position.x, rail_rect.end.y),
		Vector2(rail_rect.end.x, rail_rect.end.y),
		Color(0.95, 0.78, 0.36, 0.28),
		1.0
	)


func _draw_medallion_base(
	center: Vector2,
	radius: float,
	fill: Color,
	rim_color: Color,
	glow_color: Color,
	pressed: bool
) -> void:
	# Soft drop shadow for readability over bright clouds and dark skies
	_canvas_view.draw_circle(center + Vector2(0.0, 3.0), radius + 1.0, Color(0.02, 0.04, 0.10, 0.42))

	# Immediate outer glow halo when pressed
	if pressed:
		_canvas_view.draw_circle(center, radius + 6.5, Color(glow_color.r, glow_color.g, glow_color.b, 0.22))
		_canvas_view.draw_arc(center, radius + 3.5, 0.0, TAU, 36, Color(glow_color.r, glow_color.g, glow_color.b, 0.60), 2.0)

	# Translucent medallion body
	_canvas_view.draw_circle(center, radius, fill)

	# Subtle dark inner bevel + warm/gold metallic outer rim
	_canvas_view.draw_arc(center, radius - 3.5, 0.0, TAU, 32, Color(0.04, 0.06, 0.14, 0.38), 1.5)
	_canvas_view.draw_arc(center, radius, 0.0, TAU, 36, rim_color, 3.0 if pressed else 2.2)

	# Top-half specular gloss highlight
	_canvas_view.draw_arc(
		center,
		radius - 5.0,
		PI * 1.15,
		PI * 1.85,
		18,
		Color(1.0, 0.98, 0.90, 0.45 if pressed else 0.24),
		1.8 if pressed else 1.3
	)


func _draw_dpad_medallion(rect: Rect2, dir: int, pressed: bool) -> void:
	var center: Vector2 = rect.get_center()
	var base_radius: float = minf(rect.size.x, rect.size.y) * 0.43
	var radius: float = base_radius * (1.09 if pressed else 1.0)
	var fill: Color = Color(0.18, 0.66, 0.92, 0.88) if pressed else Color(0.07, 0.12, 0.24, 0.58)
	var rim: Color = Color(1.0, 0.94, 0.46, 1.0) if pressed else Color(0.95, 0.78, 0.36, 0.78)
	var glow: Color = Color(0.42, 0.90, 1.0, 1.0)
	_draw_medallion_base(center, radius, fill, rim, glow, pressed)

	# Crisp directional arrow with dark drop shadow
	var dir_f: float = float(dir)
	var tip_x: float = center.x + dir_f * 13.0
	var tail_x: float = center.x - dir_f * 9.0
	var half_h: float = 11.5
	var shadow_pts: PackedVector2Array = PackedVector2Array([
		Vector2(tip_x, center.y + 1.8),
		Vector2(tail_x, center.y - half_h + 1.8),
		Vector2(tail_x, center.y + half_h + 1.8),
	])
	var arrow_pts: PackedVector2Array = PackedVector2Array([
		Vector2(tip_x, center.y),
		Vector2(tail_x, center.y - half_h),
		Vector2(tail_x, center.y + half_h),
	])
	var arrow_col: Color = Color(1.0, 0.98, 0.78, 1.0) if pressed else Color(0.96, 0.97, 1.0, 0.92)
	_canvas_view.draw_colored_polygon(shadow_pts, Color(0.04, 0.06, 0.12, 0.55))
	_canvas_view.draw_colored_polygon(arrow_pts, arrow_col)


func _draw_flap_medallion(center: Vector2, pressed: bool) -> void:
	var radius: float = FLAP_RADIUS * (1.10 if pressed else 1.0)
	var fill: Color = Color(0.98, 0.30, 0.38, 0.92) if pressed else Color(0.46, 0.12, 0.22, 0.58)
	var rim: Color = Color(1.0, 0.95, 0.52, 1.0) if pressed else Color(0.98, 0.80, 0.38, 0.86)
	var glow: Color = Color(1.0, 0.78, 0.34, 1.0)
	_draw_medallion_base(center, radius, fill, rim, glow, pressed)

	# Crisp upward triangle icon above FLAP label
	var tri_y: float = center.y - 12.0
	var shadow_tri: PackedVector2Array = PackedVector2Array([
		Vector2(center.x, tri_y - 9.0 + 1.5),
		Vector2(center.x - 10.5, tri_y + 5.5 + 1.5),
		Vector2(center.x + 10.5, tri_y + 5.5 + 1.5),
	])
	var up_tri: PackedVector2Array = PackedVector2Array([
		Vector2(center.x, tri_y - 9.0),
		Vector2(center.x - 10.5, tri_y + 5.5),
		Vector2(center.x + 10.5, tri_y + 5.5),
	])
	var icon_col: Color = Color(1.0, 0.98, 0.80, 1.0) if pressed else Color(1.0, 0.96, 0.92, 0.95)
	_canvas_view.draw_colored_polygon(shadow_tri, Color(0.08, 0.02, 0.06, 0.55))
	_canvas_view.draw_colored_polygon(up_tri, icon_col)

	var font: Font = ThemeDB.fallback_font
	if font != null:
		var text_pos: Vector2 = center + Vector2(-18.0, 15.0)
		_canvas_view.draw_string(font, text_pos + Vector2(1.0, 1.5), "FLAP", HORIZONTAL_ALIGNMENT_CENTER, -1, 13, Color(0.06, 0.02, 0.06, 0.65))
		_canvas_view.draw_string(font, text_pos, "FLAP", HORIZONTAL_ALIGNMENT_CENTER, -1, 13, icon_col)


func _draw_pause_medallion(center: Vector2, pressed: bool) -> void:
	var radius: float = 16.0 if pressed else 14.5
	var fill: Color = Color(0.24, 0.64, 0.95, 0.88) if pressed else Color(0.07, 0.11, 0.22, 0.54)
	var rim: Color = Color(1.0, 0.94, 0.48, 1.0) if pressed else Color(0.95, 0.78, 0.38, 0.72)
	_draw_medallion_base(center, radius, fill, rim, Color(0.45, 0.88, 1.0, 1.0), pressed)

	var bar_col: Color = Color(1.0, 0.98, 0.82, 1.0) if pressed else Color(0.96, 0.97, 1.0, 0.94)
	var bar_w: float = 3.2
	var bar_h: float = 11.0
	var top_y: float = center.y - bar_h * 0.5
	_canvas_view.draw_rect(Rect2(center.x - 5.2, top_y + 1.0, bar_w, bar_h), Color(0.02, 0.04, 0.10, 0.5), true)
	_canvas_view.draw_rect(Rect2(center.x + 2.0, top_y + 1.0, bar_w, bar_h), Color(0.02, 0.04, 0.10, 0.5), true)
	_canvas_view.draw_rect(Rect2(center.x - 5.2, top_y, bar_w, bar_h), bar_col, true)
	_canvas_view.draw_rect(Rect2(center.x + 2.0, top_y, bar_w, bar_h), bar_col, true)


func _draw_fullscreen_medallion(center: Vector2, pressed: bool, is_fs: bool) -> void:
	var radius: float = 16.0 if pressed else 14.5
	var fill: Color = (
		Color(0.24, 0.68, 0.92, 0.88)
		if pressed
		else (Color(0.14, 0.22, 0.38, 0.64) if is_fs else Color(0.07, 0.11, 0.22, 0.54))
	)
	var rim: Color = (
		Color(1.0, 0.94, 0.48, 1.0)
		if (pressed or is_fs)
		else Color(0.95, 0.78, 0.38, 0.72)
	)
	_draw_medallion_base(center, radius, fill, rim, Color(1.0, 0.86, 0.40, 1.0), pressed)

	# Crisp geometric corner brackets (⛶ expand / contract when fullscreen active)
	var icon_col: Color = Color(1.0, 0.96, 0.72, 1.0) if (pressed or is_fs) else Color(0.96, 0.97, 1.0, 0.94)
	var outer: float = 6.2
	var leg: float = 3.8
	var stroke: float = 1.8
	var corners: Array[Vector2] = [
		Vector2(-1.0, -1.0),
		Vector2(1.0, -1.0),
		Vector2(-1.0, 1.0),
		Vector2(1.0, 1.0),
	]
	for s: Vector2 in corners:
		if not is_fs:
			var corner: Vector2 = center + Vector2(s.x * outer, s.y * outer)
			_canvas_view.draw_line(corner, corner + Vector2(-s.x * leg, 0.0), icon_col, stroke)
			_canvas_view.draw_line(corner, corner + Vector2(0.0, -s.y * leg), icon_col, stroke)
		else:
			var inner: Vector2 = center + Vector2(s.x * (outer - leg), s.y * (outer - leg))
			_canvas_view.draw_line(inner, inner + Vector2(s.x * leg, 0.0), icon_col, stroke)
			_canvas_view.draw_line(inner, inner + Vector2(0.0, s.y * leg), icon_col, stroke)
