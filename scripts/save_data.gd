## Persistent progress: best star rating per level, keyed by the level's id.
## A level is unlocked once the previous one has been cleared at least once.
extends RefCounted
class_name SaveData

const PATH := "user://save.cfg"
const SECTION := "stars"

## Tests turn this off so they never touch the player's real save file.
static var enabled := true
static var _cfg: ConfigFile


static func best_stars(level_id: String) -> int:
	return int(_config().get_value(SECTION, level_id, 0))


static func record(level_id: String, stars: int) -> void:
	if not enabled or stars <= best_stars(level_id):
		return
	_config().set_value(SECTION, level_id, stars)
	var err := _cfg.save(PATH)
	if err != OK:
		push_warning("Could not save progress: %s" % error_string(err))


static func is_unlocked(index: int) -> bool:
	if index == 0:
		return true
	return best_stars(LevelData.LEVELS[index - 1]["id"]) > 0


static func _config() -> ConfigFile:
	if _cfg == null:
		_cfg = ConfigFile.new()
		if enabled:
			_cfg.load(PATH)  # a missing file just means no progress yet
	return _cfg
