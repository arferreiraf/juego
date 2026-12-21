class_name SaveManager
extends RefCounted

## Local JSON persistence for per-mode high scores, 2P friendly-fire pop, and audio settings.

const DEFAULT_SAVE_PATH: String = "user://balloon_fight_scores.json"
const DEFAULT_MODE_KEYS: Array[String] = ["classic_1p", "classic_2p", "balloon_trip"]

var save_path: String = DEFAULT_SAVE_PATH
var _data: Dictionary = {}


func _init(custom_save_path: String = DEFAULT_SAVE_PATH) -> void:
	if custom_save_path.is_empty():
		save_path = DEFAULT_SAVE_PATH
	else:
		save_path = custom_save_path
	_data = _create_default_data()
	load_data()


func _create_default_data() -> Dictionary:
	return {
		"high_scores": {
			"classic_1p": 0,
			"classic_2p": 0,
			"balloon_trip": 0,
		},
		"friendly_fire_pop": true,
		"music_enabled": true,
		"sfx_enabled": true,
	}


func _get_high_scores_dict() -> Dictionary:
	var raw: Variant = _data.get("high_scores", null)
	if raw is Dictionary:
		return raw as Dictionary
	var fallback: Dictionary = {
		"classic_1p": 0,
		"classic_2p": 0,
		"balloon_trip": 0,
	}
	_data["high_scores"] = fallback
	return fallback


func load_data() -> Dictionary:
	var merged: Dictionary = _create_default_data()
	if FileAccess.file_exists(save_path):
		var file: FileAccess = FileAccess.open(save_path, FileAccess.READ)
		if file != null:
			var raw_text: String = file.get_as_text()
			file.close()
			var json: JSON = JSON.new()
			var parse_err: Error = json.parse(raw_text)
			if parse_err == OK and json.data is Dictionary:
				var parsed: Dictionary = json.data as Dictionary
				var parsed_scores_var: Variant = parsed.get("high_scores", null)
				if parsed_scores_var is Dictionary:
					var parsed_scores: Dictionary = parsed_scores_var as Dictionary
					var target_scores: Dictionary = merged["high_scores"] as Dictionary
					for key_var: Variant in parsed_scores.keys():
						var key_str: String = String(key_var)
						if not key_str.is_empty():
							target_scores[key_str] = maxi(0, int(parsed_scores[key_var]))
				if parsed.has("friendly_fire_pop"):
					merged["friendly_fire_pop"] = bool(parsed["friendly_fire_pop"])
				if parsed.has("music_enabled"):
					merged["music_enabled"] = bool(parsed["music_enabled"])
				if parsed.has("sfx_enabled"):
					merged["sfx_enabled"] = bool(parsed["sfx_enabled"])
	_data = merged
	return _data.duplicate(true)


func save_data() -> bool:
	var file: FileAccess = FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		return false
	var serialized: String = JSON.stringify(_data, "\t")
	file.store_string(serialized)
	file.close()
	return true


func get_high_score(mode_key: String) -> int:
	if mode_key.is_empty():
		return 0
	var scores: Dictionary = _get_high_scores_dict()
	return maxi(0, int(scores.get(mode_key, 0)))


func submit_score(mode_key: String, new_score: int) -> bool:
	if mode_key.is_empty():
		return false
	var sanitized: int = maxi(0, new_score)
	var scores: Dictionary = _get_high_scores_dict()
	var current_best: int = maxi(0, int(scores.get(mode_key, 0)))
	if sanitized > current_best:
		scores[mode_key] = sanitized
		_data["high_scores"] = scores
		save_data()
		return true
	return false


func get_friendly_fire_pop() -> bool:
	return bool(_data.get("friendly_fire_pop", true))


func set_friendly_fire_pop(enabled: bool) -> void:
	_data["friendly_fire_pop"] = enabled
	save_data()


func get_music_enabled() -> bool:
	return bool(_data.get("music_enabled", true))


func set_music_enabled(enabled: bool) -> void:
	_data["music_enabled"] = enabled
	save_data()


func get_sfx_enabled() -> bool:
	return bool(_data.get("sfx_enabled", true))


func set_sfx_enabled(enabled: bool) -> void:
	_data["sfx_enabled"] = enabled
	save_data()
