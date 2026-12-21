class_name OrientationGuard
extends CanvasLayer

## Touch-only portrait orientation warning overlay (640x360) that pauses active
## gameplay in portrait and restores pause/time_scale when rotated to landscape.

signal orientation_changed(is_portrait: bool)

@export var pause_on_portrait: bool = true
@export var force_touch_mode: bool = false

var override_window_size: Vector2 = Vector2.ZERO

var _touch_seen: bool = false
var _is_portrait_blocked: bool = false
var _paused_by_guard: bool = false
var _dismissed: bool = false

@onready var _root: Control = $Root as Control
@onready var _backdrop: ColorRect = $Root/Backdrop as ColorRect
@onready var _panel: PanelContainer = $Root/CenterPanel as PanelContainer
@onready var _title_label: Label = $Root/CenterPanel/Margin/VBox/TitleLabel as Label
@onready var _sub_label: Label = $Root/CenterPanel/Margin/VBox/SubLabel as Label
@onready var _continue_btn: Button = $Root/CenterPanel/Margin/VBox/ContinueButton as Button


static func is_portrait_size(size: Vector2) -> bool:
	return size.x > 0.0 and size.y > 0.0 and size.x < size.y


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_sync_blocking_state(false)
	_apply_styles()
	if _continue_btn != null:
		_continue_btn.focus_mode = Control.FOCUS_NONE
		_continue_btn.pressed.connect(dismiss_warning)
	if get_viewport() != null and not get_viewport().size_changed.is_connected(_on_viewport_size_changed):
		get_viewport().size_changed.connect(_on_viewport_size_changed)
	check_orientation()


func _exit_tree() -> void:
	if is_inside_tree() and get_viewport() != null and get_viewport().size_changed.is_connected(_on_viewport_size_changed):
		get_viewport().size_changed.disconnect(_on_viewport_size_changed)
	_release_pause_if_owned()


func _input(event: InputEvent) -> void:
	if not _touch_seen and (event is InputEventScreenTouch or event is InputEventScreenDrag):
		_touch_seen = true
		check_orientation()


func _process(_delta: float) -> void:
	check_orientation()


func _on_viewport_size_changed() -> void:
	check_orientation()


func enable_touch_mode() -> void:
	_touch_seen = true
	check_orientation()


func is_touch_mode_active() -> bool:
	return force_touch_mode or _touch_seen or DisplayServer.is_touchscreen_available()


func is_portrait_blocked() -> bool:
	return _is_portrait_blocked


func dismiss_warning() -> void:
	_dismissed = true
	_is_portrait_blocked = false
	_sync_blocking_state(false)
	_release_pause_if_owned()
	orientation_changed.emit(false)


func get_root_control() -> Control:
	return _root


func get_backdrop() -> ColorRect:
	return _backdrop


func _sync_blocking_state(should_block: bool) -> void:
	visible = should_block
	if _root != null:
		_root.visible = should_block
		_root.mouse_filter = Control.MOUSE_FILTER_STOP if should_block else Control.MOUSE_FILTER_IGNORE
	if _backdrop != null:
		_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP if should_block else Control.MOUSE_FILTER_IGNORE


func _get_effective_window_size() -> Vector2:
	if override_window_size != Vector2.ZERO:
		return override_window_size
	var win_size: Vector2i = DisplayServer.window_get_size()
	if win_size.x > 0 and win_size.y > 0:
		return Vector2(float(win_size.x), float(win_size.y))
	if get_viewport() != null:
		return get_viewport().get_visible_rect().size
	return Vector2(640.0, 360.0)


func check_orientation() -> bool:
	var portrait_now: bool = is_portrait_size(_get_effective_window_size())
	if not portrait_now:
		_dismissed = false

	var should_block: bool = is_touch_mode_active() and portrait_now and not _dismissed
	var changed: bool = should_block != _is_portrait_blocked
	_is_portrait_blocked = should_block
	_sync_blocking_state(should_block)

	if should_block:
		if pause_on_portrait and is_inside_tree() and get_tree() != null and not get_tree().paused:
			get_tree().paused = true
			_paused_by_guard = true
	else:
		_release_pause_if_owned()

	if changed:
		orientation_changed.emit(should_block)
	return should_block


func _release_pause_if_owned() -> void:
	if _paused_by_guard:
		_paused_by_guard = false
		Engine.time_scale = 1.0
		if is_inside_tree() and get_tree() != null:
			get_tree().paused = false


func _apply_styles() -> void:
	if _panel != null:
		var style: StyleBoxFlat = StyleBoxFlat.new()
		style.bg_color = Color(0.04, 0.07, 0.18, 0.96)
		style.border_color = Color("#26B8FF")
		style.set_border_width_all(2)
		style.set_corner_radius_all(6)
		_panel.add_theme_stylebox_override("panel", style)
	if _title_label != null:
		_title_label.add_theme_font_size_override("font_size", 15)
		_title_label.add_theme_color_override("font_color", Color("#FFD93D"))
	if _sub_label != null:
		_sub_label.add_theme_font_size_override("font_size", 10)
		_sub_label.add_theme_color_override("font_color", Color(0.84, 0.92, 1.0))
	if _continue_btn != null:
		var btn_style: StyleBoxFlat = StyleBoxFlat.new()
		btn_style.bg_color = Color(0.10, 0.16, 0.34, 0.92)
		btn_style.border_color = Color(0.32, 0.56, 0.88, 0.85)
		btn_style.set_border_width_all(1)
		btn_style.set_corner_radius_all(4)
		_continue_btn.add_theme_font_size_override("font_size", 10)
		_continue_btn.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0))
		_continue_btn.add_theme_stylebox_override("normal", btn_style)
		_continue_btn.add_theme_stylebox_override("hover", btn_style)
		_continue_btn.add_theme_stylebox_override("pressed", btn_style)
