class_name GameOverOverlay
extends CanvasLayer

## Retro game-over summary overlay (layer 21, PROCESS_MODE_ALWAYS) showing final
## score, high score, flashing NEW HIGH SCORE badge, and Play Again / Title actions.

signal play_again_requested
signal title_requested

var _selected_index: int = 0
var _is_new_high: bool = false
var _flash_time: float = 0.0
var _buttons: Array[Button] = []

@onready var _panel: PanelContainer = $Root/CenterPanel as PanelContainer
@onready var _title_label: Label = $Root/CenterPanel/Margin/VBox/TitleLabel as Label
@onready var _new_high_label: Label = $Root/CenterPanel/Margin/VBox/NewHighBadge as Label
@onready var _final_score_label: Label = $Root/CenterPanel/Margin/VBox/FinalScoreLabel as Label
@onready var _high_score_label: Label = $Root/CenterPanel/Margin/VBox/HighScoreLabel as Label
@onready var _btn_play_again: Button = $Root/CenterPanel/Margin/VBox/PlayAgainButton as Button
@onready var _btn_title: Button = $Root/CenterPanel/Margin/VBox/TitleButton as Button
@onready var _hint_label: Label = $Root/CenterPanel/Margin/VBox/HintLabel as Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 21
	visible = false
	_new_high_label.visible = false

	_buttons = [_btn_play_again, _btn_title]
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
	panel_style.bg_color = Color(0.07, 0.05, 0.16, 0.96)
	panel_style.border_color = Color("#FA4757")
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(4)
	_panel.add_theme_stylebox_override("panel", panel_style)

	_title_label.add_theme_font_size_override("font_size", 24)
	_title_label.add_theme_color_override("font_color", Color("#FA4757"))
	_title_label.add_theme_color_override("font_outline_color", Color(0.06, 0.04, 0.10))
	_title_label.add_theme_constant_override("outline_size", 3)

	_new_high_label.add_theme_font_size_override("font_size", 13)
	_new_high_label.add_theme_color_override("font_color", Color("#FFD93D"))

	_final_score_label.add_theme_font_size_override("font_size", 14)
	_final_score_label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))

	_high_score_label.add_theme_font_size_override("font_size", 12)
	_high_score_label.add_theme_color_override("font_color", Color("#26B8FF"))

	_hint_label.add_theme_font_size_override("font_size", 9)
	_hint_label.add_theme_color_override("font_color", Color(0.76, 0.82, 0.94, 0.80))


func _process(delta: float) -> void:
	if not visible or not _is_new_high:
		return
	_flash_time += delta
	var pulse: float = 0.55 + 0.45 * sin(_flash_time * 9.0)
	_new_high_label.modulate = Color(1.0, 1.0, 1.0, pulse)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_up") or event.is_action_pressed("p1_left") or event.is_action_pressed("ui_left"):
		move_selection(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_down") or event.is_action_pressed("p1_right") or event.is_action_pressed("ui_right"):
		move_selection(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("p1_flap"):
		activate_selected()
		get_viewport().set_input_as_handled()


func show_game_over(final_score: int, high_score: int, is_new_high: bool) -> void:
	var safe_final: int = maxi(0, final_score)
	var safe_high: int = maxi(safe_final, high_score) if is_new_high else maxi(0, high_score)
	_is_new_high = is_new_high
	_flash_time = 0.0
	_selected_index = 0

	_final_score_label.text = "FINAL SCORE: %06d" % safe_final
	_high_score_label.text = "HIGH SCORE:  %06d" % safe_high
	_new_high_label.text = "NEW HIGH SCORE!"
	_new_high_label.visible = _is_new_high
	_new_high_label.modulate = Color.WHITE

	visible = true
	_update_button_visuals()


func hide_overlay() -> void:
	visible = false
	_is_new_high = false
	if _new_high_label != null:
		_new_high_label.visible = false
	_restore_runtime_state()


func request_play_again() -> void:
	hide_overlay()
	play_again_requested.emit()


func request_title_menu() -> void:
	hide_overlay()
	title_requested.emit()


func get_selected_index() -> int:
	return _selected_index


func set_selected_index(index: int) -> void:
	if _buttons.is_empty():
		_selected_index = clampi(index, 0, 1)
		return
	_selected_index = posmod(index, _buttons.size())
	_update_button_visuals()


func move_selection(delta_index: int) -> void:
	set_selected_index(_selected_index + delta_index)


func activate_selected() -> void:
	if _selected_index == 0:
		request_play_again()
	else:
		request_title_menu()


func is_new_high_badge_visible() -> bool:
	return _new_high_label != null and _new_high_label.visible


func get_final_score_text() -> String:
	return _final_score_label.text if _final_score_label != null else ""


func get_high_score_text() -> String:
	return _high_score_label.text if _high_score_label != null else ""


func _update_button_visuals() -> void:
	var labels: Array[String] = ["PLAY AGAIN", "TITLE MENU"]
	for i: int in range(_buttons.size()):
		var btn: Button = _buttons[i]
		var is_sel: bool = (i == _selected_index)
		btn.text = ">  %s  <" % labels[i] if is_sel else labels[i]

		var style: StyleBoxFlat = StyleBoxFlat.new()
		style.set_corner_radius_all(3)
		if is_sel:
			style.bg_color = Color(0.24, 0.12, 0.30, 0.96)
			style.border_color = Color("#FFD93D")
			style.set_border_width_all(2)
			btn.add_theme_color_override("font_color", Color("#FFD93D"))
			btn.add_theme_color_override("font_hover_color", Color("#FFD93D"))
		else:
			style.bg_color = Color(0.11, 0.08, 0.22, 0.88)
			style.border_color = Color(0.36, 0.24, 0.48, 0.72)
			style.set_border_width_all(1)
			btn.add_theme_color_override("font_color", Color(0.94, 0.95, 1.0))
			btn.add_theme_color_override("font_hover_color", Color("#FFD93D"))

		btn.add_theme_font_size_override("font_size", 13)
		btn.add_theme_stylebox_override("normal", style)
		btn.add_theme_stylebox_override("hover", style)
		btn.add_theme_stylebox_override("pressed", style)
		btn.add_theme_stylebox_override("focus", style)
