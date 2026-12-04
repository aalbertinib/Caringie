class_name Notifications extends RefCounted
## Utility class for toast notifications and snack messages in Caringie.
## Centralizes all toast/snackbar logic currently scattered in main.gd.

const TOAST_MAX := 5
const TOAST_OFFSET := 32.0

signal toast_cleared(index: int)
signal all_toasts_cleared

var toasts_container: VBoxContainer = null
var _toasts: Array = []

## Create a toast notification.
func create_toast(icon: String, text: String, kind: String = "info", duration: float = 3.0) -> Dictionary:
	"""Create a new toast notification. Returns the toast data dict."""
	var toast_data := {
		"icon": icon,
		"text": text,
		"kind": kind,
		"duration": duration,
		"time": Time.get_unix_time_from_system(),
	}
	_toasts.append(toast_data)
	
	if _toasts.size() > TOAST_MAX:
		_remove_oldest()
	
	print("Toast created:", text, "kind:", kind)
	return toast_data

## Remove the oldest toast when capacity is exceeded.
func _remove_oldest() -> void:
	if _toasts.is_empty():
		return
	var old := _toasts.pop_front()
	toast_cleared.emit(old.index if _toasts.size() > 0 else -1)
	print("Toast removed:", old.text)

## Get all active toasts.
func get_active_toasts() -> Array:
	return _toasts.duplicate()

## Check if any toast is currently shown.
func has_active_toasts() -> bool:
	return not _toasts.is_empty()

## Clear all toast notifications.
func clear_all() -> void:
	for i in range(_toasts.size()):
		toast_cleared.emit(i)
	_toasts.clear()
	all_toasts_cleared.emit()
	print("All toasts cleared")

## Get toast at specific index (for UI display).
func get_toast_at(index: int) -> Dictionary or null:
	if index < 0 or index >= _toasts.size():
		return null
	return _toasts[index]

## Convert toast icon name to texture.
func icon_to_texture(icon_name: String, size: int = 24) -> String or null:
	"""Convert icon name string to resource path."""
	var icons: Dictionary = preload("res://scripts/ui/theme/icons.gd").icon_list()
	return icons.get(icon_name)

## Format toast duration to remaining time.
func get_toast_remaining(toast: Dictionary) -> float:
	if toast.duration < 0:
		return -1  # Never auto-dismiss
	
	var elapsed := Time.get_unix_time_from_system() - toast.time
	var remaining := toast.duration - elapsed
	return max(0.0, remaining)
