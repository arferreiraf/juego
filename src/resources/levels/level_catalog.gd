class_name LevelCatalog
extends RefCounted

## Catalog of 6 hand-crafted 640x360 arena levels plus infinite-wave difficulty scaling.

const LEVEL_COUNT: int = 6

const TIER1_PATH: String = "res://src/resources/presets/enemy_tier1.tres"
const TIER2_PATH: String = "res://src/resources/presets/enemy_tier2.tres"
const TIER3_PATH: String = "res://src/resources/presets/enemy_tier3.tres"


static func get_level_count() -> int:
	return LEVEL_COUNT


static func get_all_levels() -> Array[LevelDefinition]:
	return [
		_build_skyline_classic(),
		_build_sunset_arch(),
		_build_starlight_twin_towers(),
		_build_cloud_citadel(),
		_build_thunder_alley(),
		_build_balloon_fortress(),
	]


static func get_level_by_index(index: int) -> LevelDefinition:
	var levels: Array[LevelDefinition] = get_all_levels()
	var wrapped: int = posmod(index, levels.size())
	return levels[wrapped]


static func get_level_for_wave(wave_num: int) -> LevelDefinition:
	var clamped_wave: int = maxi(1, wave_num)
	var index: int = (clamped_wave - 1) % LEVEL_COUNT
	return get_level_by_index(index)


static func get_wave_loop(wave_num: int) -> int:
	var clamped_wave: int = maxi(1, wave_num)
	return int((clamped_wave - 1) / LEVEL_COUNT)


static func get_wave_enemy_spawns(wave_num: int) -> Array[Vector2]:
	var level: LevelDefinition = get_level_for_wave(wave_num)
	var loop_idx: int = get_wave_loop(wave_num)
	var spawns: Array[Vector2] = []
	for pos: Vector2 in level.enemy_spawns:
		spawns.append(pos)

	if loop_idx > 0:
		var extra_count: int = mini(loop_idx, 2)
		var extra_candidates: Array[Vector2] = _compute_extra_spawns(level)
		for i: int in range(mini(extra_count, extra_candidates.size())):
			spawns.append(extra_candidates[i])

	return spawns


static func get_wave_enemy_tiers(wave_num: int) -> Array[int]:
	var level: LevelDefinition = get_level_for_wave(wave_num)
	var loop_idx: int = get_wave_loop(wave_num)
	var total_spawns: int = get_wave_enemy_spawns(wave_num).size()
	var tiers: Array[int] = []

	for i: int in range(level.enemy_spawns.size()):
		var base_tier: int = 1
		if i < level.enemy_tiers.size():
			base_tier = level.enemy_tiers[i]
		tiers.append(clampi(base_tier + loop_idx, 1, 3))

	while tiers.size() < total_spawns:
		tiers.append(clampi(1 + loop_idx, 2, 3))

	return tiers


static func get_tier_config(tier: int) -> FlightConfig:
	var clamped_tier: int = clampi(tier, 1, 3)
	var path: String = TIER1_PATH
	if clamped_tier == 2:
		path = TIER2_PATH
	elif clamped_tier == 3:
		path = TIER3_PATH
	return load(path) as FlightConfig


static func _compute_extra_spawns(level: LevelDefinition) -> Array[Vector2]:
	var extras: Array[Vector2] = []
	for rect: Rect2 in level.platforms:
		# Avoid spawning directly on the player's starting shore
		if rect.position.x < 140.0 and rect.position.y >= 300.0:
			continue
		var candidate: Vector2 = Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y - 22.0)
		var too_close: bool = false
		for existing: Vector2 in level.enemy_spawns:
			if existing.distance_to(candidate) < 28.0:
				too_close = true
				break
		if not too_close:
			extras.append(candidate)
		if extras.size() >= 2:
			break

	# Fallback to slightly shifted copies of upper spawns if all platforms already occupied
	if extras.size() < 2 and level.enemy_spawns.size() > 0:
		for base_pos: Vector2 in level.enemy_spawns:
			var shifted: Vector2 = Vector2(clampf(base_pos.x + 26.0, 40.0, 600.0), base_pos.y)
			extras.append(shifted)
			if extras.size() >= 2:
				break
	return extras


static func _build_skyline_classic() -> LevelDefinition:
	var lvl: LevelDefinition = LevelDefinition.new()
	lvl.level_name = "Skyline Classic"
	lvl.atmosphere_theme = &"day"
	lvl.sky_top_color = Color(0.14, 0.44, 0.85)
	lvl.sky_bottom_color = Color(0.58, 0.84, 0.99)
	lvl.platform_body_color = Color(0.42, 0.27, 0.18)
	lvl.platform_top_color = Color(0.24, 0.74, 0.36)
	lvl.platforms = [
		Rect2(0.0, 316.0, 144.0, 24.0),
		Rect2(496.0, 316.0, 144.0, 24.0),
		Rect2(220.0, 224.0, 200.0, 18.0),
		Rect2(92.0, 128.0, 104.0, 16.0),
		Rect2(444.0, 128.0, 104.0, 16.0),
	]
	lvl.flipper_positions = []
	lvl.player_spawn = Vector2(72.0, 294.0)
	lvl.enemy_spawns = [
		Vector2(320.0, 202.0),
		Vector2(144.0, 106.0),
		Vector2(496.0, 106.0),
	]
	lvl.enemy_tiers = [1, 1, 1]
	return lvl


static func _build_sunset_arch() -> LevelDefinition:
	var lvl: LevelDefinition = LevelDefinition.new()
	lvl.level_name = "Sunset Arch"
	lvl.atmosphere_theme = &"sunset"
	lvl.sky_top_color = Color(0.28, 0.14, 0.38)
	lvl.sky_bottom_color = Color(0.95, 0.50, 0.28)
	lvl.platform_body_color = Color(0.46, 0.22, 0.20)
	lvl.platform_top_color = Color(0.94, 0.64, 0.30)
	lvl.platforms = [
		Rect2(0.0, 316.0, 136.0, 24.0),
		Rect2(504.0, 316.0, 136.0, 24.0),
		Rect2(132.0, 240.0, 104.0, 16.0),
		Rect2(404.0, 240.0, 104.0, 16.0),
		Rect2(224.0, 144.0, 192.0, 18.0),
		Rect2(268.0, 268.0, 104.0, 14.0),
	]
	lvl.flipper_positions = []
	lvl.player_spawn = Vector2(68.0, 294.0)
	lvl.enemy_spawns = [
		Vector2(320.0, 122.0),
		Vector2(184.0, 218.0),
		Vector2(456.0, 218.0),
	]
	lvl.enemy_tiers = [2, 1, 1]
	return lvl


static func _build_starlight_twin_towers() -> LevelDefinition:
	var lvl: LevelDefinition = LevelDefinition.new()
	lvl.level_name = "Starlight Twin Towers"
	lvl.atmosphere_theme = &"night"
	lvl.sky_top_color = Color(0.04, 0.06, 0.16)
	lvl.sky_bottom_color = Color(0.11, 0.15, 0.34)
	lvl.platform_body_color = Color(0.22, 0.25, 0.36)
	lvl.platform_top_color = Color(0.36, 0.72, 0.86)
	lvl.platforms = [
		Rect2(0.0, 316.0, 132.0, 24.0),
		Rect2(508.0, 316.0, 132.0, 24.0),
		Rect2(140.0, 232.0, 96.0, 16.0),
		Rect2(140.0, 136.0, 96.0, 16.0),
		Rect2(404.0, 232.0, 96.0, 16.0),
		Rect2(404.0, 136.0, 96.0, 16.0),
	]
	lvl.flipper_positions = [
		Vector2(320.0, 186.0),
	]
	lvl.player_spawn = Vector2(64.0, 294.0)
	lvl.enemy_spawns = [
		Vector2(188.0, 114.0),
		Vector2(452.0, 114.0),
		Vector2(188.0, 210.0),
		Vector2(452.0, 210.0),
	]
	lvl.enemy_tiers = [1, 2, 1, 2]
	return lvl


static func _build_cloud_citadel() -> LevelDefinition:
	var lvl: LevelDefinition = LevelDefinition.new()
	lvl.level_name = "Cloud Citadel"
	lvl.atmosphere_theme = &"day"
	lvl.sky_top_color = Color(0.10, 0.36, 0.78)
	lvl.sky_bottom_color = Color(0.72, 0.90, 1.00)
	lvl.platform_body_color = Color(0.74, 0.80, 0.88)
	lvl.platform_top_color = Color(0.98, 0.84, 0.38)
	lvl.platforms = [
		Rect2(0.0, 316.0, 128.0, 24.0),
		Rect2(512.0, 316.0, 128.0, 24.0),
		Rect2(240.0, 256.0, 160.0, 16.0),
		Rect2(76.0, 184.0, 120.0, 16.0),
		Rect2(444.0, 184.0, 120.0, 16.0),
		Rect2(236.0, 112.0, 168.0, 16.0),
	]
	lvl.flipper_positions = []
	lvl.player_spawn = Vector2(64.0, 294.0)
	lvl.enemy_spawns = [
		Vector2(136.0, 162.0),
		Vector2(504.0, 162.0),
		Vector2(284.0, 90.0),
		Vector2(356.0, 90.0),
	]
	lvl.enemy_tiers = [2, 2, 2, 2]
	return lvl


static func _build_thunder_alley() -> LevelDefinition:
	var lvl: LevelDefinition = LevelDefinition.new()
	lvl.level_name = "Thunder Alley"
	lvl.atmosphere_theme = &"storm"
	lvl.sky_top_color = Color(0.05, 0.08, 0.16)
	lvl.sky_bottom_color = Color(0.12, 0.24, 0.30)
	lvl.platform_body_color = Color(0.18, 0.22, 0.28)
	lvl.platform_top_color = Color(0.28, 0.84, 0.92)
	lvl.platforms = [
		Rect2(0.0, 316.0, 128.0, 24.0),
		Rect2(512.0, 316.0, 128.0, 24.0),
		Rect2(248.0, 240.0, 144.0, 16.0),
		Rect2(60.0, 140.0, 108.0, 16.0),
		Rect2(472.0, 140.0, 108.0, 16.0),
		Rect2(264.0, 104.0, 112.0, 16.0),
	]
	lvl.flipper_positions = [
		Vector2(204.0, 186.0),
		Vector2(436.0, 186.0),
	]
	lvl.player_spawn = Vector2(64.0, 294.0)
	lvl.enemy_spawns = [
		Vector2(114.0, 118.0),
		Vector2(526.0, 118.0),
		Vector2(320.0, 82.0),
		Vector2(288.0, 218.0),
		Vector2(352.0, 218.0),
	]
	lvl.enemy_tiers = [2, 2, 3, 2, 3]
	return lvl


static func _build_balloon_fortress() -> LevelDefinition:
	var lvl: LevelDefinition = LevelDefinition.new()
	lvl.level_name = "Balloon Fortress"
	lvl.atmosphere_theme = &"night"
	lvl.sky_top_color = Color(0.04, 0.05, 0.16)
	lvl.sky_bottom_color = Color(0.10, 0.26, 0.34)
	lvl.platform_body_color = Color(0.22, 0.16, 0.30)
	lvl.platform_top_color = Color(0.82, 0.36, 0.88)
	lvl.platforms = [
		Rect2(0.0, 316.0, 136.0, 24.0),
		Rect2(504.0, 316.0, 136.0, 24.0),
		Rect2(152.0, 248.0, 108.0, 16.0),
		Rect2(380.0, 248.0, 108.0, 16.0),
		Rect2(84.0, 144.0, 112.0, 16.0),
		Rect2(444.0, 144.0, 112.0, 16.0),
		Rect2(260.0, 104.0, 120.0, 16.0),
	]
	lvl.flipper_positions = [
		Vector2(320.0, 196.0),
	]
	lvl.player_spawn = Vector2(68.0, 294.0)
	lvl.enemy_spawns = [
		Vector2(140.0, 122.0),
		Vector2(500.0, 122.0),
		Vector2(320.0, 82.0),
		Vector2(206.0, 226.0),
		Vector2(434.0, 226.0),
	]
	lvl.enemy_tiers = [2, 3, 3, 2, 3]
	return lvl
