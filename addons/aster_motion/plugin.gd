@tool
extends EditorPlugin

const MOTION = preload("aster_motion_3d.gd")

func _enter_tree() -> void:
	var icon := EditorInterface.get_base_control().get_theme_icon("Skeleton3D", "EditorIcons")
	add_custom_type("AsterMotion3D", "Node", MOTION, icon)

func _exit_tree() -> void:
	remove_custom_type("AsterMotion3D")
