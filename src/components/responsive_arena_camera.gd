class_name ResponsiveArenaCamera
extends Camera2D

## Fixed-center arena Camera2D for stretch/aspect="expand" viewports.
## Keeps the 640x360 gameplay arena centered at (320, 180) while expanding
## visible world scenery symmetrically on ultrawide mobile screens.

signal viewport_rect_changed(visible_rect: Rect2)

const BASE_ARENA_SIZE: Vector2 = Vector2(640.0, 360.0)
const ARENA_CENTER: Vector2 = Vector2(320.0, 180.0)
const ULTRAWIDE_THRESHOLD_X: float = 640.5

@export var override_viewport_size: Vector2 = Vector2.ZERO


func _init() -> void:
	position = ARENA_CENTER
	anchor_mode = Camera2D.ANCHOR_MODE_DRAG_CENTER
	enabled = true


func _ready() -> void:
	recenter()
	if enabled:
		make_current()
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_size_changed):
		vp.size_changed.connect(_on_viewport_size_changed)


func _exit_tree() -> void:
	if is_inside_tree():
		var vp: Viewport = get_viewport()
		if vp != null and vp.size_changed.is_connected(_on_viewport_size_changed):
			vp.size_changed.disconnect(_on_viewport_size_changed)


func recenter() -> void:
	position = ARENA_CENTER
	anchor_mode = Camera2D.ANCHOR_MODE_DRAG_CENTER
	enabled = true


func get_effective_viewport_size() -> Vector2:
	if override_viewport_size.x > 0.0 and override_viewport_size.y > 0.0:
		return override_viewport_size
	if is_inside_tree():
		var vp: Viewport = get_viewport()
		if vp != null:
			var rect_size: Vector2 = vp.get_visible_rect().size
			if rect_size.x > 0.0 and rect_size.y > 0.0:
				return rect_size
	return BASE_ARENA_SIZE


func get_expanded_visible_rect() -> Rect2:
	var vp_size: Vector2 = get_effective_viewport_size()
	var zx: float = zoom.x if zoom.x > 0.0 else 1.0
	var zy: float = zoom.y if zoom.y > 0.0 else 1.0
	var world_size: Vector2 = Vector2(vp_size.x / zx, vp_size.y / zy)
	var center: Vector2 = global_position if is_inside_tree() else position
	return Rect2(center - world_size * 0.5, world_size)


func is_ultrawide_expanded() -> bool:
	return get_expanded_visible_rect().size.x > ULTRAWIDE_THRESHOLD_X


func _on_viewport_size_changed() -> void:
	viewport_rect_changed.emit(get_expanded_visible_rect())
