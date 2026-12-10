class_name Persist extends RefCounted

# Versioned JSON on the local filesystem only. No cloud, no network, no telemetry:
# the save is a plain human-inspectable file under user://.

const SAVE_VERSION := 1
const RUNS_PATH := "user://saves/runs.json"
const SETTINGS_PATH := "user://settings.json"


static func save_json(path: String, data: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	data["save_version"] = SAVE_VERSION
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	return true


static func load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var text := file.get_as_text()
	file.close()
	var parsed = JSON.parse_string(text)
	if not parsed is Dictionary:
		return {}
	if int(parsed.get("save_version", -1)) != SAVE_VERSION:
		return {}
	return parsed


static func load_run_data() -> Dictionary:
	var stored := load_json(RUNS_PATH)
	var data := {
		"best_run": {"xp": 0, "floor": 0, "date": ""},
		"total_xp": 0,
		"run": {},
	}
	var best = stored.get("best_run", {})
	if best is Dictionary:
		for key in data["best_run"].keys():
			data["best_run"][key] = best.get(key, data["best_run"][key])
	data["total_xp"] = int(stored.get("total_xp", 0))
	var run = stored.get("run", {})
	data["run"] = run if run is Dictionary else {}
	return data


static func save_run_data(d: Dictionary) -> bool:
	return save_json(RUNS_PATH, d)
