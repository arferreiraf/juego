class_name BalloonHurtbox
extends Area2D

## Vulnerable upper Area2D representing an entity's balloons.

signal popped(attacker: Node, remaining_balloons: int)

@export var max_balloons: int = 2
@export var owner_entity: Node

var current_balloons: int = 2
var is_vulnerable: bool = true
var _last_hit_frame: int = -1


func _ready() -> void:
	current_balloons = max_balloons
	if owner_entity == null:
		owner_entity = get_parent()


func get_owner_entity() -> Node:
	if owner_entity != null:
		return owner_entity
	return get_parent()


func reset_balloons(count: int = -1) -> void:
	if count < 0:
		current_balloons = max_balloons
	else:
		current_balloons = clampi(count, 0, max_balloons)
	_last_hit_frame = -1


func set_vulnerable(active: bool) -> void:
	is_vulnerable = active
	set_deferred("monitorable", active)
	for child: Node in get_children():
		if child is CollisionShape2D:
			(child as CollisionShape2D).set_deferred("disabled", not active)


func receive_hit(attacker: Node) -> bool:
	if not is_vulnerable or current_balloons <= 0:
		return false
	var frame: int = int(Engine.get_physics_frames())
	if frame == _last_hit_frame:
		return false
	_last_hit_frame = frame

	current_balloons = maxi(0, current_balloons - 1)
	popped.emit(attacker, current_balloons)
	EventBus.balloon_popped.emit(get_owner_entity(), attacker, current_balloons)
	return true
