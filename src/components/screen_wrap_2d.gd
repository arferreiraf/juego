class_name ScreenWrap2D
extends Node

## Wraps horizontal entity position in [0, arena_width) and syncs an optional mirror visual.

@export var arena_width: float = 640.0
@export var edge_margin: float = 20.0

var is_mirror_active: bool = false
var mirror_offset_x: float = 0.0


static func wrap_x(x: float, width: float) -> float:
	if width <= 0.0:
		return x
	var wrapped: float = fposmod(x, width)
	return wrapped


static func compute_mirror_offset(x: float, width: float, margin: float) -> float:
	if x < margin:
		return width
	if x > width - margin:
		return -width
	return 0.0


func update_wrap(body: Node2D, visual_node: Node2D = null, mirror_node: Node2D = null) -> bool:
	if body == null:
		return false
	var old_x: float = body.global_position.x
	var new_x: float = wrap_x(old_x, arena_width)
	var did_wrap: bool = not is_equal_approx(old_x, new_x)
	if did_wrap:
		body.global_position.x = new_x

	mirror_offset_x = compute_mirror_offset(new_x, arena_width, edge_margin)
	is_mirror_active = not is_zero_approx(mirror_offset_x)

	if mirror_node != null:
		mirror_node.set_process(false)
		mirror_node.visible = is_mirror_active
		if is_mirror_active:
			var base_pos: Vector2 = visual_node.position if visual_node != null else Vector2.ZERO
			mirror_node.position = Vector2(base_pos.x + mirror_offset_x, base_pos.y)
			if visual_node != null:
				mirror_node.scale = visual_node.scale
				mirror_node.rotation = visual_node.rotation
				if mirror_node.has_method("sync_from"):
					mirror_node.call("sync_from", visual_node)

	return did_wrap
