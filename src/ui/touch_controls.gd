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

var _orientation_guard: OrientationGuard = null

@onready var _canvas_view: Control = $ControlsView as Control


func _ready() -> void:
	layer = 15
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("touch_controls")

	_touch_enabled = force_enable_for_test or DisplayServer.is_touchscreen_available()
	if _canvas_view != null:
		_canvas_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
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


func _process(_delta: float) -> void:
	var tree_paused: bool = is_inside_tree() and get_tree() != null and get_tree().paused
	var portrait_blocked: bool = _orientation_guard != null and _orientation_guard.is_portrait_blocked()
	if tree_paused or _gameplay_blocked or portrait_blocked:
		if _holding_left or _holding_right or _holding_flap or _dpad_touch_index != -1 or not _flap_touch_indices.is_empty():
			release_all_actions()
	_sync_visibility()


func _input(event: InputEvent) -> void:
	handle_touch_event(event)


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


func handle_touch_event(event: InputEvent) -> bool:
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag):
		return false

	if not _touch_enabled:
		_touch_enabled = true
		_sync_visibility()

	if _gameplay_blocked:
		return false
	if is_inside_tree() and get_tree() != null and get_tree().paused:
		return false
	if _orientation_guard != null and _orientation_guard.is_portrait_blocked():
		return false

	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event as InputEventScreenTouch
		var pos: Vector2 = _to_canvas_pos(touch.position)
		if touch.pressed:
			return _on_touch_down(touch.index, pos)
		else:
			return _on_touch_up(touch.index)
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event as InputEventScreenDrag
		var pos: Vector2 = _to_canvas_pos(drag.position)
		return _on_touch_drag(drag.index, pos)

	return false


func _to_canvas_pos(raw_pos: Vector2) -> Vector2:
	if is_inside_tree() and get_viewport() != null:
		var inv: Transform2D = get_viewport().get_final_transform().affine_inverse()
		return inv * raw_pos
	return raw_pos


func _on_touch_down(index: int, pos: Vector2) -> bool:
	if PAUSE_RECT.has_point(pos):
		_pause_pressed_visual = true
		release_all_actions()
		pause_pressed.emit()
		_request_redraw()
		return true

	if DPAD_RECT.has_point(pos):
		_dpad_touch_index = index
		_set_dpad_dir(-1 if pos.x < DPAD_CENTER_X else 1)
		_request_redraw()
		return true

	if FLAP_RECT.has_point(pos) or pos.distance_to(FLAP_CENTER) <= FLAP_RADIUS + 10.0:
		if not _flap_touch_indices.has(index):
			_flap_touch_indices.append(index)
		_set_flap_held(true)
		_request_redraw()
		return true

	return false


func _on_touch_drag(index: int, pos: Vector2) -> bool:
	if index == _dpad_touch_index:
		if DPAD_RECT.grow(24.0).has_point(pos):
			_set_dpad_dir(-1 if pos.x < DPAD_CENTER_X else 1)
		else:
			_dpad_touch_index = -1
			_set_dpad_dir(0)
		_request_redraw()
		return true

	if _flap_touch_indices.has(index):
		if not (FLAP_RECT.grow(22.0).has_point(pos) or pos.distance_to(FLAP_CENTER) <= FLAP_RADIUS + 20.0):
			_flap_touch_indices.erase(index)
			_set_flap_held(not _flap_touch_indices.is_empty())
			_request_redraw()
		return true

	return false


func _on_touch_up(index: int) -> bool:
	var handled: bool = false
	_pause_pressed_visual = false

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
	if held == _holding_flap:
		return
	_holding_flap = held
	if held:
		Input.action_press("p1_flap")
	else:
		Input.action_release("p1_flap")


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
	if _holding_flap:
		_holding_flap = false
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
	var show_controls: bool = _touch_enabled and not _gameplay_blocked and not tree_paused and not portrait_blocked
	if _canvas_view != null:
		_canvas_view.visible = show_controls
	visible = _touch_enabled
	_request_redraw()


func _request_redraw() -> void:
	if _canvas_view != null and _canvas_view.visible:
		_canvas_view.queue_redraw()


func _on_canvas_draw() -> void:
	if _canvas_view == null or not _canvas_view.visible:
		return

	# Left / Right split directional pad
	_draw_dpad_half(DPAD_LEFT_RECT, -1, _holding_left)
	_draw_dpad_half(DPAD_RIGHT_RECT, 1, _holding_right)

	# Large Flap button
	var flap_fill: Color = Color(0.98, 0.34, 0.40, 0.56) if _holding_flap else Color(0.10, 0.16, 0.32, 0.42)
	var flap_border: Color = Color(1.0, 0.85, 0.24, 0.92) if _holding_flap else Color(0.98, 0.34, 0.40, 0.78)
	_canvas_view.draw_circle(FLAP_CENTER, FLAP_RADIUS, flap_fill)
	_canvas_view.draw_arc(FLAP_CENTER, FLAP_RADIUS, 0.0, TAU, 32, flap_border, 2.5)
	_canvas_view.draw_arc(FLAP_CENTER, FLAP_RADIUS - 6.0, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.22), 1.0)
	var font: Font = ThemeDB.fallback_font
	if font != null:
		_canvas_view.draw_string(font, FLAP_CENTER + Vector2(-18.0, 5.0), "FLAP", HORIZONTAL_ALIGNMENT_CENTER, -1, 13, Color(1.0, 1.0, 1.0, 0.92))

	# Compact top-right pause button
	var pause_fill: Color = Color(0.20, 0.34, 0.62, 0.70) if _pause_pressed_visual else Color(0.08, 0.12, 0.26, 0.46)
	_canvas_view.draw_rect(PAUSE_RECT, pause_fill, true)
	_canvas_view.draw_rect(PAUSE_RECT, Color(0.45, 0.78, 1.0, 0.72), false, 1.5)
	var bar_x1: float = PAUSE_RECT.position.x + 10.0
	var bar_x2: float = PAUSE_RECT.position.x + 18.0
	var bar_y: float = PAUSE_RECT.position.y + 7.0
	_canvas_view.draw_rect(Rect2(bar_x1, bar_y, 4.0, 14.0), Color(0.95, 0.97, 1.0, 0.90), true)
	_canvas_view.draw_rect(Rect2(bar_x2, bar_y, 4.0, 14.0), Color(0.95, 0.97, 1.0, 0.90), true)


func _draw_dpad_half(rect: Rect2, dir: int, pressed: bool) -> void:
	var fill: Color = Color(0.20, 0.65, 0.96, 0.56) if pressed else Color(0.08, 0.13, 0.28, 0.42)
	var border: Color = Color(1.0, 0.85, 0.24, 0.92) if pressed else Color(0.35, 0.74, 1.0, 0.72)
	_canvas_view.draw_rect(rect, fill, true)
	_canvas_view.draw_rect(rect, border, false, 2.0)

	var cx: float = rect.position.x + rect.size.x * 0.5
	var cy: float = rect.position.y + rect.size.y * 0.5
	var arrow_col: Color = Color(1.0, 0.95, 0.65, 0.96) if pressed else Color(0.90, 0.95, 1.0, 0.85)
	var pts: PackedVector2Array = PackedVector2Array([
		Vector2(cx + float(dir) * 14.0, cy),
		Vector2(cx - float(dir) * 10.0, cy - 12.0),
		Vector2(cx - float(dir) * 10.0, cy + 12.0),
	])
	_canvas_view.draw_colored_polygon(pts, arrow_col)
