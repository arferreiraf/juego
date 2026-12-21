class_name TouchControls
extends CanvasLayer

## Multitouch landscape controls (640x360) shown only on touch-capable devices
## or after receiving an InputEventScreenTouch. Prevents stuck actions on pause/death/exit.

signal pause_pressed

const ORIENTATION_GUARD_SCENE: PackedScene = preload("res://src/ui/orientation_guard.tscn")

const DPAD_RECT: Rect2 = Rect2(12.0, 268.0, 152.0, 80.0)
const DPAD_LEFT_RECT: Rect2 = Rect2(12.0, 268.0, 76.0, 80.0)
const DPAD_RIGHT_RECT: Rect2 = Rect2(88.0, 268.0, 76.0, 80.0)
const DPAD_CENTER_X: float = 88.0

const FLAP_RECT: Rect2 = Rect2(526.0, 258.0, 98.0, 92.0)
const FLAP_CENTER: Vector2 = Vector2(575.0, 304.0)
const FLAP_RADIUS: float = 40.0

const PAUSE_RECT: Rect2 = Rect2(598.0, 30.0, 32.0, 28.0)

const PAUSE_TOUCH_MARGIN: float = 8.0
const DPAD_TOUCH_MARGIN: float = 8.0
const DPAD_DRAG_MARGIN: float = 24.0
const FLAP_TOUCH_MARGIN: float = 10.0
const FLAP_DRAG_MARGIN: float = 22.0
const FLAP_VISUAL_MIN_SEC: float = 0.10

@export var force_enable_for_test: bool = false

var _touch_enabled: bool = false
var _gameplay_blocked: bool = false
var _dpad_touch_index: int = -1
var _dpad_dir: int = 0
var _flap_touch_indices: Array[int] = []
var _pause_pressed_visual: bool = false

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


func _ready() -> void:
	layer = 15
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("touch_controls")

	_touch_enabled = force_enable_for_test or DisplayServer.is_touchscreen_available()

	var passive_controls: Array[Control] = [
		_canvas_view,
		_dpad_zone,
		_left_pad,
		_right_pad,
		_flap_pad,
		_pause_pad,
	]
	for ctrl: Control in passive_controls:
		if ctrl != null:
			ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if _canvas_view != null:
		_canvas_view.draw.connect(_on_canvas_draw)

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
	if _flap_visual_timer > 0.0:
		_flap_visual_timer = maxf(0.0, _flap_visual_timer - delta)
		if _flap_visual_timer <= 0.0:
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
	if _canvas_view != null:
		_canvas_view.visible = show_controls
	visible = _touch_enabled
	_request_redraw()


func _request_redraw() -> void:
	if _canvas_view != null and _canvas_view.visible:
		_canvas_view.queue_redraw()


func _get_control_view_rect(control: Control, fallback: Rect2) -> Rect2:
	if control == null:
		return fallback
	return Rect2(control.position + (control.get_parent() as Control).position if control.get_parent() == _dpad_zone else control.position, control.size)


func _on_canvas_draw() -> void:
	if _canvas_view == null or not _canvas_view.visible:
		return

	# Left / Right split directional pad
	var left_rect: Rect2 = _get_control_view_rect(_left_pad, DPAD_LEFT_RECT)
	var right_rect: Rect2 = _get_control_view_rect(_right_pad, DPAD_RIGHT_RECT)
	_draw_dpad_half(left_rect, -1, _holding_left)
	_draw_dpad_half(right_rect, 1, _holding_right)

	# Large Flap button with immediate feedback
	var flap_active: bool = _holding_flap or _flap_visual_timer > 0.0
	var flap_rect: Rect2 = Rect2(_flap_pad.position, _flap_pad.size) if _flap_pad != null else FLAP_RECT
	var flap_center: Vector2 = flap_rect.get_center()
	var flap_radius: float = FLAP_RADIUS * (1.12 if flap_active else 1.0)
	var flap_fill: Color = Color(1.0, 0.34, 0.42, 0.88) if flap_active else Color(0.10, 0.16, 0.32, 0.42)
	var flap_border: Color = Color(1.0, 0.90, 0.28, 1.0) if flap_active else Color(0.98, 0.34, 0.40, 0.78)
	var flap_border_w: float = 3.5 if flap_active else 2.5

	_canvas_view.draw_circle(flap_center, flap_radius, flap_fill)
	_canvas_view.draw_arc(flap_center, flap_radius, 0.0, TAU, 32, flap_border, flap_border_w)
	_canvas_view.draw_arc(
		flap_center,
		flap_radius - 6.0,
		0.0,
		TAU,
		24,
		Color(1.0, 1.0, 1.0, 0.55 if flap_active else 0.22),
		1.5 if flap_active else 1.0
	)
	var font: Font = ThemeDB.fallback_font
	if font != null:
		var label_col: Color = Color(1.0, 0.98, 0.82, 1.0) if flap_active else Color(1.0, 1.0, 1.0, 0.92)
		_canvas_view.draw_string(font, flap_center + Vector2(-18.0, 5.0), "FLAP", HORIZONTAL_ALIGNMENT_CENTER, -1, 13, label_col)

	# Compact top-right pause button
	var pause_rect: Rect2 = Rect2(_pause_pad.position, _pause_pad.size) if _pause_pad != null else PAUSE_RECT
	var pause_fill: Color = Color(0.28, 0.66, 1.0, 0.88) if _pause_pressed_visual else Color(0.08, 0.12, 0.26, 0.46)
	var pause_border: Color = Color(1.0, 0.90, 0.28, 1.0) if _pause_pressed_visual else Color(0.45, 0.78, 1.0, 0.72)
	_canvas_view.draw_rect(pause_rect, pause_fill, true)
	_canvas_view.draw_rect(pause_rect, pause_border, false, 2.0 if _pause_pressed_visual else 1.5)
	var bar_x1: float = pause_rect.position.x + pause_rect.size.x * 0.32
	var bar_x2: float = pause_rect.position.x + pause_rect.size.x * 0.58
	var bar_y: float = pause_rect.position.y + pause_rect.size.y * 0.25
	var bar_h: float = pause_rect.size.y * 0.50
	_canvas_view.draw_rect(Rect2(bar_x1, bar_y, 4.0, bar_h), Color(0.95, 0.97, 1.0, 0.95), true)
	_canvas_view.draw_rect(Rect2(bar_x2, bar_y, 4.0, bar_h), Color(0.95, 0.97, 1.0, 0.95), true)


func _draw_dpad_half(rect: Rect2, dir: int, pressed: bool) -> void:
	var draw_rect_area: Rect2 = rect.grow(3.0) if pressed else rect
	var fill: Color = Color(0.22, 0.78, 1.0, 0.85) if pressed else Color(0.08, 0.13, 0.28, 0.40)
	var border: Color = Color(1.0, 0.90, 0.28, 1.0) if pressed else Color(0.35, 0.74, 1.0, 0.72)
	var border_w: float = 3.0 if pressed else 2.0
	_canvas_view.draw_rect(draw_rect_area, fill, true)
	_canvas_view.draw_rect(draw_rect_area, border, false, border_w)

	var cx: float = draw_rect_area.position.x + draw_rect_area.size.x * 0.5
	var cy: float = draw_rect_area.position.y + draw_rect_area.size.y * 0.5
	var arrow_col: Color = Color(1.0, 0.96, 0.72, 1.0) if pressed else Color(0.90, 0.95, 1.0, 0.85)
	var pts: PackedVector2Array = PackedVector2Array([
		Vector2(cx + float(dir) * 14.0, cy),
		Vector2(cx - float(dir) * 10.0, cy - 12.0),
		Vector2(cx - float(dir) * 10.0, cy + 12.0),
	])
	_canvas_view.draw_colored_polygon(pts, arrow_col)
