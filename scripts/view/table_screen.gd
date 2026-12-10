class_name TableScreen extends Control

# Placeholder table screen: the menu shell lands first (T9), the playable table
# (layout, card layer, HUD, FX) is built on top of this class in T10-T12.

signal exit_requested
signal run_ended(run: RunState)
signal run_progressed(run: RunState)

var overlay: Overlay


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay = Overlay.new()
	overlay.name = "Overlay"
	add_child(overlay)


func start_classic(_draw_mode: int) -> void:
	visible = true


func start_run(_run: RunState) -> void:
	visible = true
