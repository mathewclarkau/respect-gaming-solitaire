class_name Settings extends RefCounted

# Local-only settings. scale is the window multiplier (1x..4x), draw_mode is 1 or 3.

var scale := 2
var draw_mode := 1
var muted := false
var fullscreen := false


func load() -> void:
	var d := Persist.load_json(Persist.SETTINGS_PATH)
	if d.is_empty():
		return
	scale = clampi(int(d.get("scale", 2)), 1, 4)
	draw_mode = 3 if int(d.get("draw_mode", 1)) == 3 else 1
	muted = bool(d.get("muted", false))
	fullscreen = bool(d.get("fullscreen", false))


func save() -> void:
	Persist.save_json(Persist.SETTINGS_PATH, to_dict())


func to_dict() -> Dictionary:
	return {
		"scale": scale,
		"draw_mode": draw_mode,
		"muted": muted,
		"fullscreen": fullscreen,
	}
