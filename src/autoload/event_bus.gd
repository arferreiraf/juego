extends Node

## Global typed signal bus decoupling combat, hazards, entities, and UI/game state.

signal balloon_popped(victim: Node, attacker: Node, remaining_balloons: int)
signal player_died(player: Node, cause: String)
signal enemy_defeated(enemy: Node, attacker: Node, points: int)
signal enemy_state_changed(enemy: Node, old_state: StringName, new_state: StringName)
signal score_changed(new_score: int, delta_points: int)
signal lives_changed(new_lives: int)
signal wave_cleared(wave_number: int)
signal hazard_triggered(hazard_type: StringName, target: Node, world_position: Vector2)
signal game_over(final_score: int)
signal entity_flapped(entity: Node, world_position: Vector2)
signal body_bounced(entity: Node, other: Node, world_position: Vector2)
