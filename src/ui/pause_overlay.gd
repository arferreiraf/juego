class_name PauseOverlay
extends CanvasLayer

## Pausable retro overlay (layer 20, PROCESS_MODE_ALWAYS) that freezes the tree
## on pause, exposes persisted Music/SFX toggles, and guarantees
## get_tree().paused = false & Engine.time_scale = 1.0 on exit.

signal resumed
signal restart_requested
signal title_requested
signal music_toggled(enabled: bool)
signal sfx_toggled(enabled: bool)
signal fps_toggled(enabled: bool)

const FPS_UPDATE_INTERVAL_SEC: float = 0.5

static var _show_fps_global: bool = false

@export var allow_input_toggle: bool = true

var _is_paused: bool = false
var _selected_index: int = 0
var _buttons: Array[Button] = []
var _music_enabled: bool = true
var _sfx_enabled: bool = true
var _save_manager: SaveManager = null
var _fps_layer: CanvasLayer = null
var _fps_label: Label = null
var _fps_accum: float = 0.0

@onready var _panel: PanelContainer = $Root/CenterPanel as PanelContainer
@onready var _title_label: Label = $Root/CenterPanel/Margin/VBox/TitleLabel as Label
@onready var _btn_resume: Button = $Root/CenterPanel/Margin/VBox/ResumeButton as Button
@onready var _btn_restart: Button = $Root/CenterPanel/Margin/VBox/RestartButton as Button
@onready var _btn_title: Button = $Root/CenterPanel/Margin/VBox/TitleButton as Button
@onready var _btn_music: Button = $Root/CenterPanel/Margin/VBox/MusicButton as Button
@onready var _btn_sfx: Button = $Root/CenterPanel/Margin/VBox/SfxButton as Button
@onready var _btn_fps: Button = $Root/CenterPanel/Margin/VBox/FpsButton as Button
@onready var _hint_label: Label = $Root/CenterPanel/Margin/VBox/HintLabel as Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	visible = false
	_is_paused = false

	_sync_audio_settings_from_save()
	_ensure_fps_indicator()
	_sync_fps_indicator()

	# Keep indices 0=RESUME, 1=RESTART, 2=TITLE MENU first for 100% compatibility
	_buttons = [_btn_resume, _btn_restart, _btn_title, _btn_music, _btn_sfx, _btn_fps]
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


func set_save_manager(manager: SaveManager) -> void:
	_save_manager = manager
	_sync_audio_settings_from_save()
	if is_node_ready():
		_update_button_visuals()


func _get_save_manager() -> SaveManager:
	if _save_manager != null:
		return _save_manager
	if GameManager != null and GameManager.save_manager != null:
		return GameManager.save_manager
	return null


func _sync_audio_settings_from_save() -> void:
	var mgr: SaveManager = _get_save_manager()
	if mgr != null:
		_music_enabled = mgr.get_music_enabled()
		_sfx_enabled = mgr.get_sfx_enabled()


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
	var is_f3_toggle: bool = false
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.pressed and not key_ev.echo:
			is_p_toggle = (key_ev.keycode == KEY_P)
			is_f3_toggle = (key_ev.keycode == KEY_F3)
	if is_f3_toggle:
		toggle_fps()
		get_viewport().set_input_as_handled()
		return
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
	_sync_audio_settings_from_save()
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


func toggle_music() -> bool:
	_music_enabled = not _music_enabled
	var mgr: SaveManager = _get_save_manager()
	if mgr != null:
		mgr.set_music_enabled(_music_enabled)
	_apply_music_to_tree(_music_enabled)
	_update_button_visuals()
	music_toggled.emit(_music_enabled)
	return _music_enabled


func toggle_sfx() -> bool:
	_sfx_enabled = not _sfx_enabled
	var mgr: SaveManager = _get_save_manager()
	if mgr != null:
		mgr.set_sfx_enabled(_sfx_enabled)
	_apply_sfx_to_tree(_sfx_enabled)
	_update_button_visuals()
	sfx_toggled.emit(_sfx_enabled)
	return _sfx_enabled


func is_music_enabled() -> bool:
	return _music_enabled


func is_sfx_enabled() -> bool:
	return _sfx_enabled


func get_music_button_text() -> String:
	if _btn_music != null:
		return _btn_music.text
	return "MUSIC: %s" % ("ON" if _music_enabled else "OFF")


func get_sfx_button_text() -> String:
	if _btn_sfx != null:
		return _btn_sfx.text
	return "SFX: %s" % ("ON" if _sfx_enabled else "OFF")


func _apply_music_to_tree(enabled: bool) -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	var nodes: Array[Node] = get_tree().get_nodes_in_group("bgm_sequencer")
	for node: Node in nodes:
		if node != null and node.has_method("set_music_enabled"):
			node.call("set_music_enabled", enabled)


func _apply_sfx_to_tree(enabled: bool) -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	var nodes: Array[Node] = get_tree().get_nodes_in_group("sfx_synthesizer")
	for node: Node in nodes:
		if node != null and node.has_method("set_sfx_enabled"):
			node.call("set_sfx_enabled", enabled)


func _process(delta: float) -> void:
	if not _show_fps_global:
		set_process(false)
		return
	_fps_accum += delta
	if _fps_accum >= FPS_UPDATE_INTERVAL_SEC:
		_fps_accum = 0.0
		_refresh_fps_text()


static func set_fps_visible(enabled: bool) -> void:
	_show_fps_global = enabled


func toggle_fps() -> bool:
	_show_fps_global = not _show_fps_global
	_sync_fps_indicator()
	_update_button_visuals()
	fps_toggled.emit(_show_fps_global)
	return _show_fps_global


func is_fps_visible() -> bool:
	return _show_fps_global


func get_fps_button_text() -> String:
	if _btn_fps != null:
		return _btn_fps.text
	return "SHOW FPS: %s" % ("ON" if _show_fps_global else "OFF")


func _ensure_fps_indicator() -> void:
	if _fps_layer != null:
		return
	_fps_layer = CanvasLayer.new()
	_fps_layer.name = "FpsLayer"
	_fps_layer.layer = 25
	_fps_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	_fps_layer.visible = false
	add_child(_fps_layer)

	_fps_label = Label.new()
	_fps_label.name = "FpsLabel"
	_fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fps_label.position = Vector2(10.0, 28.0)
	_fps_label.text = "FPS: 60"
	_fps_label.add_theme_font_size_override("font_size", 10)
	_fps_label.add_theme_color_override("font_color", Color("#7CFF5B"))
	_fps_label.add_theme_color_override("font_outline_color", Color(0.05, 0.07, 0.14))
	_fps_label.add_theme_constant_override("outline_size", 2)
	_fps_layer.add_child(_fps_label)


func _sync_fps_indicator() -> void:
	_ensure_fps_indicator()
	_fps_accum = 0.0
	if _fps_layer != null:
		_fps_layer.visible = _show_fps_global
	set_process(_show_fps_global)
	if _show_fps_global:
		_refresh_fps_text()


func _refresh_fps_text() -> void:
	if _fps_label != null:
		_fps_label.text = "FPS: %d" % int(Engine.get_frames_per_second())


func get_selected_index() -> int:
	return _selected_index


func set_selected_index(index: int) -> void:
	if _buttons.is_empty():
		_selected_index = clampi(index, 0, 5)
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
		3:
			toggle_music()
		4:
			toggle_sfx()
		5:
			toggle_fps()


func _update_button_visuals() -> void:
	if _buttons.is_empty():
		return
	var labels: Array[String] = [
		"RESUME",
		"RESTART",
		"TITLE MENU",
		"MUSIC: %s" % ("ON" if _music_enabled else "OFF"),
		"SFX: %s" % ("ON" if _sfx_enabled else "OFF"),
		"SHOW FPS: %s" % ("ON" if _show_fps_global else "OFF"),
	]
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
			var text_color: Color = Color(0.92, 0.96, 1.0)
			if i == 3:
				text_color = Color("#7CFF5B") if _music_enabled else Color(0.72, 0.76, 0.86)
			elif i == 4:
				text_color = Color("#7CFF5B") if _sfx_enabled else Color(0.72, 0.76, 0.86)
			elif i == 5:
				text_color = Color("#7CFF5B") if _show_fps_global else Color(0.72, 0.76, 0.86)
			btn.add_theme_color_override("font_color", text_color)
			btn.add_theme_color_override("font_hover_color", Color("#FFD93D"))

		btn.add_theme_font_size_override("font_size", 11)
		btn.add_theme_stylebox_override("normal", style)
		btn.add_theme_stylebox_override("hover", style)
		btn.add_theme_stylebox_override("pressed", style)
		btn.add_theme_stylebox_override("focus", style)
