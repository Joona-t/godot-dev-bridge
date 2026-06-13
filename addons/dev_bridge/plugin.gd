@tool
extends EditorPlugin

# Registers the DevBridge autoload when the plugin is enabled in
# Project Settings → Plugins, and removes it on disable. Users never hand-edit
# project.godot. The autoload itself is inert unless GODOT_DEV_BRIDGE is set.

const AUTOLOAD_NAME := "DevBridge"
const AUTOLOAD_PATH := "res://addons/dev_bridge/dev_bridge.gd"


func _enable_plugin() -> void:
	add_autoload_singleton(AUTOLOAD_NAME, AUTOLOAD_PATH)


func _disable_plugin() -> void:
	remove_autoload_singleton(AUTOLOAD_NAME)
