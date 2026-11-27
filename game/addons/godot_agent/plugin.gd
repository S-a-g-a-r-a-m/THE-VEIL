@tool
extends EditorPlugin

const MainScreenScript := preload("res://addons/godot_agent/ui/main_screen.gd")

var _main_screen: Control = null


func _enter_tree() -> void:
	_main_screen = MainScreenScript.new()
	_main_screen.name = "AI Agent"
	_main_screen.plugin = self
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, _main_screen)


func _exit_tree() -> void:
	if is_instance_valid(_main_screen):
		remove_control_from_docks(_main_screen)
		_main_screen.queue_free()
		_main_screen = null

