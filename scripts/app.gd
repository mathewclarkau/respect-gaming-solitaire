class_name App extends Node

# Shell: build the node tree once, own Settings + run data, switch screens, global keys.

var settings: Settings
var run_data: Dictionary = {}
var audio: GameAudio
var menu: MenuScreen
var table: TableScreen

var _root: Control


func _ready() -> void:
	settings = Settings.new()
	settings.load()
	run_data = Persist.load_run_data()
	_build_tree()
	apply_settings()
	show_menu()


func show_menu() -> void:
	table.visible = false
	menu.visible = true
	var resume_floor := 0
	var run = run_data.get("run", {})
	if run is Dictionary and not run.is_empty():
		resume_floor = int(run.get("floor", 1))
	menu.set_resume_floor(resume_floor)
	var best = run_data.get("best_run", {})
	var best_xp := 0
	if best is Dictionary:
		best_xp = int(best.get("xp", 0))
	menu.set_best(best_xp, int(run_data.get("total_xp", 0)))
	audio.play_music("classic")


func start_classic() -> void:
	menu.visible = false
	table.visible = true
	table.start_classic(settings.draw_mode)
	audio.play_music("classic")


func start_run(run: RunState) -> void:
	menu.visible = false
	table.visible = true
	table.start_run(run)
	audio.play_music("midnight")


func apply_settings() -> void:
	var window := get_window()
	if settings.fullscreen:
		window.mode = Window.MODE_FULLSCREEN
	else:
		window.mode = Window.MODE_WINDOWED
		var usable := DisplayServer.screen_get_usable_rect(
			DisplayServer.window_get_current_screen()
		)
		var target := Vector2i(640, 360) * settings.scale
		target.x = mini(target.x, usable.size.x)
		target.y = mini(target.y, usable.size.y)
		window.size = target
	if audio != null:
		audio.set_muted(settings.muted)
	settings.save()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_M:
			settings.muted = not settings.muted
			apply_settings()
		elif event.keycode == KEY_F11:
			settings.fullscreen = not settings.fullscreen
			apply_settings()


func _build_tree() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	menu = MenuScreen.new()
	menu.name = "MenuScreen"
	_root.add_child(menu)
	table = TableScreen.new()
	table.name = "TableScreen"
	table.visible = false
	_root.add_child(table)
	audio = GameAudio.new()
	audio.name = "GameAudio"
	add_child(audio)
	menu.audio = audio
	menu.overlay.settings = settings
	table.settings = settings
	table.audio = audio
	table.overlay.settings = settings
	table.relic_choice.audio = audio
	menu.classic_requested.connect(start_classic)
	menu.run_requested.connect(_on_new_run_requested)
	menu.resume_requested.connect(_on_resume_requested)
	menu.settings_requested.connect(_on_menu_settings)
	menu.overlay.settings_changed.connect(apply_settings)
	table.exit_requested.connect(_on_table_exit)
	table.run_progressed.connect(_on_run_progressed)
	table.run_ended.connect(_on_run_ended)
	table.overlay.settings_changed.connect(apply_settings)


func _on_new_run_requested() -> void:
	start_run(RunState.new(randi(), settings.draw_mode))


func _on_resume_requested() -> void:
	var stored = run_data.get("run", {})
	if not stored is Dictionary or stored.is_empty():
		return
	start_run(RunState.from_dict(stored))


func _on_menu_settings() -> void:
	menu.overlay.show_settings(settings)


func _on_table_exit() -> void:
	show_menu()


func _on_run_progressed(run: RunState) -> void:
	run_data["run"] = run.to_dict()
	Persist.save_run_data(run_data)


func _on_run_ended(run: RunState) -> void:
	run_data["total_xp"] = int(run_data.get("total_xp", 0)) + run.xp_run
	var best = run_data.get("best_run", {})
	var best_xp := 0
	if best is Dictionary:
		best_xp = int(best.get("xp", 0))
	if run.xp_run > best_xp:
		run_data["best_run"] = {
			"xp": run.xp_run,
			"floor": run.floor,
			"date": Time.get_date_string_from_system(),
		}
	run_data["run"] = {}
	Persist.save_run_data(run_data)
	show_menu()
