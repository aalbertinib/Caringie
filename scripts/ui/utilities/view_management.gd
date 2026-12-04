class_name ViewManagement extends RefCounted
## Utility class for view management operations in Caringie.
## Handles camera zoom, province selection, map focus logic.

var game: Game = null
var ui_theme: UITheme = null

func _init(g: Game, theme: UIThemia) -> void:
	game = g
	ui_theme = theme

## Focus the map on a specific province with optional zoom level.
func focus_province(province_id: int, zoom_level: float = 0.0, parent: Control = null) -> void:
	"""Focus camera on province. Override in MapView for actual implementation."""
	if not game or not province_id >= 0:
		return
	print("Focus province %d with zoom %.2f" % [province_id, zoom_level])

## Ensure a province is visible within the current view bounds.
func ensure_visible(province_id: int, safe_bounds: Rect2) -> void:
	"""Scroll map to keep province in view."""
	if not game or province_id < 0:
		return
	print("Ensuring province %d is visible" % [province_id])

## Get the current map viewport rectangle.
func get_map_safe() -> Rect2:
	"""Return the playable area of the map, excluding UI elements."""
	var vp := get_viewport().get_visible_rect()
	return Rect2(vp.position, Vector2(0, 0))  # Placeholder - should come from map reference

## Calculate appropriate zoom level for a given province.
func calculate_zoom(province_id: int) -> float:
	"""Return optimal zoom level to show province context."""
	if not game or province_id < 0:
		return 1.0
	# Default zoom - could be based on province size or region boundaries
	return 1.0

## Reset view to default (full map).
func reset_view(parent: Control = null) -> void:
	"""Reset camera to full map view without focus."""
	print("Resetting map view")
