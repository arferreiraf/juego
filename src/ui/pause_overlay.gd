class_name PauseOverlay
extends CanvasLayer

## Pausable retro overlay (layer 20, PROCESS_MODE_ALWAYS) that freezes the tree
## on pause and guarantees get_tree().paused = false & Engine.time_scale = 1.0 on exit.

signal resumed
signal restart_requested
signal title_requested

@export var allow_input_toggle: bool = true

var _is_paused: bool = false
var _selected_index: int = 0
var _buttons: Array[Button] = []

@onready var _panel: PanelContainer = $Root/CenterPanel as PanelContainer
@onready var _title_label: Label = $Root/CenterPanel/Margin/VBox/TitleLabel as Label
@onready var _btn_resume: Button = $Root/CenterPanel/Margin/VBox/ResumeButton as Button
@onready var _btn_restart: Button = $Root/CenterPanel/Margin/VBox/RestartButton as Button
@onready var _btn_title: Button = $Root/CenterPanel/Margin/VBox/TitleButton as Button
@onready var _hint_label: Label = $Root/CenterPanel/Margin/VBox/HintLabel as Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	visible = false
	_is_paused = false

	_buttons = [_btn_resume, _btn_restart, _btn_title]
	for i: int in range(_buttons.size()):
		var idx: int = i
		var btn: Button = _buttons[i]
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_entered.connect(func() -> void: set_selected_index(idx))
		btn.pressed.connect(func() -> void:
			set_selected_index(idx)
			activate_selected()
		)

	_apply_retro_styles()
	_update_button_visuals()


func _exit_tree() -> void:
	_restore_runtime_state()


func _restore_runtime_state() -> void:
	Engine.time_scale = 1.0
	if is_inside_tree() and get_tree() != null:
		get_tree().paused = false


func _apply_retro_styles() -> void:
	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.05, 0.08, 0.20, 0.95)
	panel_style.border_color = Color("#26B8FF")
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(4)
	_panel.add_theme_stylebox_override("panel", panel_style)

	_title_label.add_theme_font_size_override("font_size", 22)
	_title_label.add_theme_color_override("font_color", Color("#FFD93D"))
	_title_label.add_theme_color_override("font_outline_color", Color(0.06, 0.08, 0.16))
	_title_label.add_theme_constant_override("outline_size", 3)

	_hint_label.add_theme_font_size_override("font_size", 9)
	_hint_label.add_theme_color_override("font_color", Color(0.75, 0.84, 0.98, 0.82))


func _unhandled_input(event: InputEvent) -> void:
	var is_p_toggle: bool = false
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		is_p_toggle = key_ev.pressed and not key_ev.echo and key_ev.keycode == KEY_P
	if allow_input_toggle and (event.is_action_pressed("ui_cancel") or is_p_toggle):
		toggle_pause()
		get_viewport().set_input_as_handled()
		return

	if not _is_paused or not visible:
		return

	if event.is_action_pressed("ui_up"):
		move_selection(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_down"):
		move_selection(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("p1_flap"):
		activate_selected()
		get_viewport().set_input_as_handled()


func open_pause() -> void:
	_is_paused = true
	visible = true
	_selected_index = 0
	if is_inside_tree() and get_tree() != null:
		get_tree().paused = true
	_update_button_visuals()


func close_pause() -> void:
	var was_paused: bool = _is_paused
	_is_paused = false
	visible = false
	_restore_runtime_state()
	if was_paused:
		resumed.emit()


func toggle_pause() -> void:
	if _is_paused:
		close_pause()
	else:
		open_pause()


func is_paused() -> bool:
	return _is_paused


func request_restart() -> void:
	_is_paused = false
	visible = false
	_restore_runtime_state()
	restart_requested.emit()


func request_title_menu() -> void:
	_is_paused = false
	visible = false
	_restore_runtime_state()
	title_requested.emit()


func get_selected_index() -> int:
	return _selected_index


func set_selected_index(index: int) -> void:
	if _buttons.is_empty():
		_selected_index = clampi(index, 0, 2)
		return
	_selected_index = posmod(index, _buttons.size())
	_update_button_visuals()


func move_selection(delta_index: int) -> void:
	set_selected_index(_selected_index + delta_index)


func activate_selected() -> void:
	match _selected_index:
		0:
			close_pause()
		1:
			request_restart()
		2:
			request_title_menu()


func _update_button_visuals() -> void:
	var labels: Array[String] = ["RESUME", "RESTART", "TITLE MENU"]
	for i: int in range(_buttons.size()):
		var btn: Button = _buttons[i]
		var is_sel: bool = (i == _selected_index)
		btn.text = ">  %s  <" % labels[i] if is_sel else labels[i]

		var style: StyleBoxFlat = StyleBoxFlat.new()
		style.set_corner_radius_all(3)
		if is_sel:
			style.bg_color = Color(0.14, 0.24, 0.46, 0.96)
			style.border_color = Color("#FFD93D")
			style.set_border_width_all(2)
			btn.add_theme_color_override("font_color", Color("#FFD93D"))
			btn.add_theme_color_override("font_hover_color", Color("#FFD93D"))
		else:
			style.bg_color = Color(0.08, 0.12, 0.26, 0.88)
			style.border_color = Color(0.24, 0.38, 0.60, 0.72)
			style.set_border_width_all(1)
			btn.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0))
			btn.add_theme_color_override("font_hover_color", Color("#FFD93D"))

		btn.add_theme_font_size_override("font_size", 13)
		btn.add_theme_stylebox_override("normal", style)
		btn.add_theme_stylebox_override("hover", style)
		btn.add_theme_stylebox_override("pressed", style)
		btn.add_theme_stylebox_override("focus", style)
