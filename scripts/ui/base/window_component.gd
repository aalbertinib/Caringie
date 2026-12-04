class_name WindowComponent extends Control
## Base class for all window/panel components in Caringie.
## Each component should implement: _build(), _open(), _close() methods.
## 
## Contract:
##   - build(key, title, ...): creates the UI structure
##   - open(): makes the window visible and active
##   - close(): hides the window and cleans up
##   - fill(...): updates content after a game state change
##   - save_state(): returns Dictionary with component state for autosave
##   - load_state(d): restores from saved state

signal changed
signal closed

var key: String = ""
var title: String = ""
var _visible := false
var _content: Control = null

func _ready() -> void:
	pass  # Override in derived classes

func build(key_p: String, title_p: String, ...) -> VBoxContainer:
	"""Initialize the window UI structure. Return root content container."""
	key = key_p
	title = title_p
	_create_structure()
	return _content if _content != null else VBoxContainer.new()

func _create_structure() -> void:
	"""Create internal widget hierarchy. Override in subclasses."""
	pass

func open() -> void:
	"""Make window visible and activate."""
	_visible = true
	show()
	_on_opened.call_deferred()

func close() -> void:
	"""Hide the window and perform cleanup."""
	_visible = false
	hide()
	_on_closed.call_deferred()

func fill(...) -> void:
	"""Update content based on new game state. Override in subclasses."""
	pass

func save_state() -> Dictionary:
	"""Return component state for persistence. Override if needed."""
	return {
		"visible": _visible,
	}

func load_state(d: Dictionary) -> void:
	"""Restore state from dictionary. Override if needed."""
	if d.has("visible"):
		_visible = d["visible"]

func _on_opened():
	"""Override to add logic when window opens."""
	pass

func _on_closed():
	"""Override to add logic when window closes."""
	pass

func set_collapsed(collapsed: bool) -> void:
	"""Optional collapse/expand method. Override if applicable."""
	pass
